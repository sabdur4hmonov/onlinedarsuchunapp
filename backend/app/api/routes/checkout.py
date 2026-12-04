import hmac
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from html import escape
from urllib.parse import parse_qsl

import jwt
from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse
from sqlalchemy import select

from app.api.deps import ClientIp, DbSession
from app.api.routes.payment_callbacks import small_body
from app.core.config import get_settings
from app.core.phone import normalize_phone
from app.core.rate_limit import SlidingWindowRateLimiter
from app.core.security import verify_password
from app.models import Course, Order, User, UserRole
from app.services import payments
from app.services.audit import AuditEvent, log_event

router = APIRouter(prefix="/checkout", tags=["checkout"], include_in_schema=False)
_COOKIE = "od_checkout"
_TTL = 900
_LOGIN_LIMIT = SlidingWindowRateLimiter(5, 60, namespace="checkout-login")
_PROVIDERS = {"payme": "Payme", "click": "Click"}
_STATUS = {"created": "To'lov kutilmoqda", "pending": "To'lov jarayonda", "paid": "To'landi",
           "cancelled": "Bekor qilindi", "refunded": "Pul qaytarildi"}

_STYLES = """
:root{font:16px system-ui;color:#182333;background:#f2f7f9;color-scheme:light}
body{margin:0;padding:24px}main{margin:6vh auto;max-width:640px;background:white;
border:1px solid #d5e1ea;border-radius:16px;padding:clamp(16px,5vw,32px)}
a{color:#176263}h1,h2{line-height:1.15}h1{margin-top:0}h2{font-size:1.15rem}
section{border-top:1px solid #d5e1ea;margin-top:18px;padding:5px 0 10px}
label{display:block;margin:14px 0}input{display:block;padding:10px;font:inherit;
box-sizing:border-box;width:100%;border:1px solid #8799ab;border-radius:8px;margin-top:4px}
button,.button{display:inline-block;border:0;border-radius:8px;background:#155f62;color:white;
font:inherit;padding:9px 14px;margin:4px 8px 0 0;cursor:pointer;text-decoration:none}
.error{color:#97251b}.muted{color:#4c6070}.logout{margin-top:22px}
"""


def page(content: str, *, status_code: int = 200):
    nonce = secrets.token_urlsafe(18)
    hosts = "https://checkout.paycom.uz https://test.paycom.uz https://my.click.uz"
    csp = (f"default-src 'none'; style-src 'nonce-{nonce}'; form-action 'self' {hosts}; "
           "base-uri 'none'; object-src 'none'; frame-ancestors 'none'")
    return HTMLResponse(
        '<!doctype html><html lang="uz"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        f'<title>Online Dars · Kurs to’lovi</title><style nonce="{nonce}">{_STYLES}</style>'
        f'</head><body><main>{content}</main></body></html>',
        status_code=status_code,
        headers={"Content-Security-Policy": csp, "Cache-Control": "no-store", "Referrer-Policy": "same-origin",
                 "X-Content-Type-Options": "nosniff", "X-Frame-Options": "DENY"},
    )


def sign_key():
    return hmac.digest(get_settings().jwt_secret.encode(), b"checkout-session-v1", "sha256")


def cookie_token(student):
    return jwt.encode({"sub": str(student.id), "exp": datetime.now(UTC) + timedelta(seconds=_TTL),
                       "aud": "checkout"}, sign_key(), algorithm="HS256")


async def student_for(request, db):
    token = request.cookies.get(_COOKIE)
    if not token:
        return None
    try:
        payload = jwt.decode(token, sign_key(), algorithms=["HS256"], audience="checkout",
                             options={"require": ["sub", "exp", "aud"]})
        student = await db.get(User, uuid.UUID(payload["sub"]))
    except (jwt.InvalidTokenError, ValueError):
        return None
    return student if student is not None and student.role == UserRole.STUDENT else None


def available():
    return payments.valid_origin() and payments.configured_providers()


def require_origin(request):
    origin = payments.valid_origin()
    # A no-referrer checkout document makes Chromium serialize form POST origins as null.
    if not origin or request.headers.get("origin") != origin:
        raise HTTPException(403, "Bu manbadan yuborilgan so'rovga ruxsat yo'q")


async def form(request):
    require_origin(request)
    if request.headers.get("content-type", "").split(";", 1)[0] != "application/x-www-form-urlencoded":
        raise HTTPException(415, "Forma kerak")
    try:
        pairs = parse_qsl((await small_body(request, 4096)).decode(), strict_parsing=True, max_num_fields=6)
        fields = dict(pairs)
        if len(fields) != len(pairs):
            raise ValueError
        return fields
    except (ValueError, UnicodeError):
        raise HTTPException(422, "Forma noto'g'ri") from None


def login_page(*, course: str = "", order: str = "", error: str = "", status_code: int = 200):
    notice = f'<p role="alert" class="error">{escape(error)}</p>' if error else ""
    return page(
        "<h1>Kurs uchun to'lov</h1><p>O'quvchi akkauntingiz bilan kiring.</p>" + notice +
        '<form method="post" action="/checkout/login">'
        f'<input type="hidden" name="course" value="{escape(course)}">'
        f'<input type="hidden" name="order" value="{escape(order)}">'
        '<label>Telefon raqam <input type="tel" name="phone" autocomplete="username" maxlength="32" required></label>'
        '<label>Parol <input type="password" name="password" autocomplete="current-password" maxlength="128" required></label>'
        '<button type="submit">Kirish</button></form>',
        status_code=status_code,
    )


def parse_id(value):
    try:
        return uuid.UUID(value)
    except (ValueError, TypeError, AttributeError):
        return None


def display_amount(tiyin):
    sums, remainder = divmod(tiyin, 100)
    amount = f"{sums:,}".replace(",", " ")
    return f"{amount},{remainder:02d} so'm" if remainder else f"{amount} so'm"


@router.get("")
async def index(request: Request, db: DbSession, course: str = ""):
    if not available():
        return page("<h1>To'lov hozir mavjud emas</h1>", status_code=503)
    if await student_for(request, db) is None:
        return login_page(course=course if parse_id(course) else "")
    query = select(Course).where(Course.price_uzs.is_not(None)).order_by(Course.title).limit(100)
    if course:
        course_id = parse_id(course)
        if course_id is None:
            return page("<h1>Kurs topilmadi</h1>", status_code=404)
        query = query.where(Course.id == course_id)
    courses = await db.scalars(query)
    sections = []
    for item in courses:
        buttons = "".join(f'<button type="submit" name="provider" value="{key}">{name}</button>'
                          for key, name in _PROVIDERS.items() if key in payments.configured_providers())
        description = f"<p>{escape(item.description)}</p>" if item.description else ""
        sections.append(f"<section><h2>{escape(item.title)}</h2>{description}"
                        f"<p>{display_amount(item.price_uzs * 100)}</p>"
                        '<form method="post" action="/checkout/orders">'
                        f'<input type="hidden" name="course" value="{item.id}">{buttons}</form></section>')
    listing = "".join(sections) or "<p>Hozircha sotuvda kurs yo'q.</p>"
    return page("<h1>Kurs uchun to'lov</h1>" + listing +
                '<form class="logout" method="post" action="/checkout/logout"><button type="submit">Chiqish</button></form>')


@router.post("/login")
async def login(request: Request, db: DbSession, ip: ClientIp):
    if not available():
        return page("<h1>To'lov hozir mavjud emas</h1>", status_code=503)
    fields = await form(request)
    course, order = (str(parse_id(fields.get(name)) or "") for name in ("course", "order"))
    try:
        phone = normalize_phone(fields.get("phone", ""))
    except ValueError:
        phone = ""
    if not await _LOGIN_LIMIT.hit("ip:" + (ip or "unknown"), "phone:" + phone):
        return login_page(course=course, order=order, error="Urinishlar ko'paydi. Keyinroq qayta urinib ko'ring.",
                          status_code=429)
    student = await db.scalar(select(User).where(User.phone == phone, User.role == UserRole.STUDENT))
    password = fields.get("password", "")
    password_ok = verify_password(password[:129], student.password_hash if student else None)
    success = student is not None and password_ok and len(password) <= 128
    log_event(db, AuditEvent.CHECKOUT_LOGIN, user_id=student.id if student else None, ip=ip, accepted=success)
    await db.commit()
    if not success:
        return login_page(course=course, order=order, error="Telefon raqam yoki parol noto'g'ri", status_code=401)
    path = f"/checkout/orders/{order}" if order else f"/checkout?course={course}" if course else "/checkout"
    response = RedirectResponse(path, status_code=303, headers={"Cache-Control": "no-store"})
    response.set_cookie(_COOKIE, cookie_token(student), max_age=_TTL, path="/checkout", httponly=True,
                        secure=payments.valid_origin().startswith("https://"), samesite="lax")
    return response


@router.post("/logout")
async def logout(request: Request):
    require_origin(request)
    response = RedirectResponse("/checkout", status_code=303, headers={"Cache-Control": "no-store"})
    response.delete_cookie(_COOKIE, path="/checkout")
    return response


@router.post("/orders")
async def order_checkout(request: Request, db: DbSession, ip: ClientIp):
    fields = await form(request)
    student = await student_for(request, db)
    if student is None:
        return RedirectResponse("/checkout", status_code=303)
    try:
        course_id = parse_id(fields.get("course"))
        if course_id is None:
            raise HTTPException(404, {"message": "Kurs topilmadi"})
        order = await payments.create_order(db, student, course_id, fields.get("provider", ""), ip)
        url = payments.redirect_url(order)
        await db.commit()
    except HTTPException as error:
        message = error.detail["message"]
        return page(f'<h1>To’lov</h1><p role="alert">{escape(message)}</p><a href="/checkout">Kurslar</a>',
                    status_code=error.status_code)
    return RedirectResponse(url, status_code=303, headers={"Cache-Control": "no-store", "Referrer-Policy": "no-referrer"})


@router.get("/orders/{order_id}")
async def order_status(order_id: uuid.UUID, request: Request, db: DbSession):
    student = await student_for(request, db)
    if student is None:
        return login_page(order=str(order_id))
    row = (await db.execute(select(Order, Course.title).join(Course, Course.id == Order.course_id).where(
        Order.id == order_id, Order.student_id == student.id,
    ))).one_or_none()
    if row is None:
        return page("<h1>Buyurtma topilmadi</h1>", status_code=404)
    order, title = row
    actions = '<a href="/checkout">Kurslar</a>'
    if order.status in {"created", "pending"}:
        actions = f'<a class="button" href="/checkout/orders/{order.id}">Holatni yangilash</a>' + actions
    return page(f"<h1>{escape(title)}</h1><p>{display_amount(order.amount_tiyin)}</p>"
                f"<p>{_STATUS[order.status]}</p>{actions}")
