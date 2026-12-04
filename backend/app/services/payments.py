import base64
import uuid
from datetime import UTC, datetime
from urllib.parse import quote, urlencode, urlsplit

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert

from app.core.config import get_settings
from app.core.errors import api_error
from app.models import Course, Enrollment, EnrollmentStatus, Order, PaymentTransaction, User
from app.services.audit import AuditEvent, log_event

PAYME_TIMEOUT_MS = 43_200_000


def clock_ms() -> int:
    return int(datetime.now(UTC).timestamp() * 1000)


def valid_origin() -> str:
    url = urlsplit(get_settings().checkout_public_url)
    if (url.scheme not in {"https", "http"} or not url.hostname or url.username is not None
            or url.query or url.fragment or url.path.rstrip("/") != "/checkout"):
        return ""
    if url.scheme != "https" and (get_settings().environment == "production" or url.hostname not in {"localhost", "127.0.0.1"}):
        return ""
    return f"{url.scheme}://{url.netloc}"


def configured_providers() -> set[str]:
    settings = get_settings()
    providers = set()
    if settings.payme_merchant_id and settings.payme_key:
        providers.add("payme")
    if settings.click_service_id and settings.click_merchant_id and settings.click_secret_key:
        providers.add("click")
    return providers


def redirect_url(order: Order) -> str:
    settings = get_settings()
    callback = f"{valid_origin()}/checkout/orders/{order.id}"
    if order.provider == "payme":
        # https://developer.help.paycom.uz/initsializatsiya-platezhey/otpravka-cheka-po-metodu-get/
        host = "test.paycom.uz" if settings.payme_test_mode else "checkout.paycom.uz"
        options = f"m={settings.payme_merchant_id};ac.order_id={order.id};a={order.amount_tiyin};l=uz;c={callback}"
        encoded = base64.b64encode(options.encode()).decode()
        return f"https://{host}/{quote(encoded, safe='')}"
    # https://docs.click.uz/en/click-button/
    # https://github.com/click-llc/click-integration-php
    amount = f"{order.amount_tiyin // 100}.{order.amount_tiyin % 100:02d}"
    items = {"service_id": settings.click_service_id, "merchant_id": settings.click_merchant_id,
             "amount": amount, "transaction_param": order.id, "return_url": callback}
    return "https://my.click.uz/services/pay?" + urlencode(items)


def fiscal_detail(course: Course) -> dict | None:
    if not course.fiscal_settings:
        return None
    # https://developer.help.paycom.uz/metody-merchant-api/checktransaction/
    return {"receipt_type": 0, "items": [{
        "title": course.title, "count": 1, "price": course.price_uzs * 100, **course.fiscal_settings,
    }]}


async def create_order(db, student: User, course_id: uuid.UUID, provider: str, ip: str | None):
    if provider not in configured_providers():
        raise api_error(503, "provider_unavailable", "To'lov usuli hozir ishlamayapti")
    await db.scalar(select(User.id).where(User.id == student.id).with_for_update())
    course = await db.scalar(select(Course).where(Course.id == course_id).with_for_update())
    if course is None or course.price_uzs is None:
        raise api_error(404, "course_not_for_sale", "Kurs sotuvda topilmadi")
    current = await db.scalar(select(Order).where(
        Order.student_id == student.id, Order.course_id == course.id, Order.status.in_(("created", "pending")),
    ).with_for_update())
    enrollment = await db.get(Enrollment, (student.id, course.id))
    if enrollment and enrollment.status == EnrollmentStatus.ACTIVE:
        raise api_error(409, "already_enrolled", "Siz bu kursga yozilgansiz")
    if current:
        if current.status == "pending":
            if current.provider != provider:
                raise api_error(409, "payment_pending", "Bu kurs uchun boshqa to'lov hozir jarayonda")
            return current
        if current.provider == provider and current.amount_tiyin == course.price_uzs * 100:
            return current
        current.status = "cancelled"
        await db.flush()
        log_event(db, AuditEvent.PAYMENT_STATE_CHANGED, user_id=student.id, ip=ip,
                  order_id=current.id, course_id=course.id, provider=current.provider, status="cancelled")
    order = Order(student_id=student.id, course_id=course.id, amount_tiyin=course.price_uzs * 100,
                  provider=provider, fiscal_detail=fiscal_detail(course), status="created")
    db.add(order)
    await db.flush()
    log_event(db, AuditEvent.PAYMENT_ORDER_CREATED, user_id=student.id, ip=ip,
              order_id=order.id, course_id=course.id, provider=provider, amount_tiyin=order.amount_tiyin)
    return order


async def lookup_order(db, order_id, provider, *, lock=True):
    try:
        order_id = uuid.UUID(str(order_id))
    except ValueError:
        return None
    query = select(Order).where(Order.id == order_id, Order.provider == provider)
    return await db.scalar(query.with_for_update() if lock else query)


async def lookup_transaction(db, provider, external_id):
    return await db.scalar(select(PaymentTransaction).where(
        PaymentTransaction.provider == provider, PaymentTransaction.external_id == external_id,
    ))


async def register_transaction(db, order, external_id, provider_time):
    # All callers hold the order lock. The unique constraint also serializes attempts to
    # attach the same provider ID to unrelated orders.
    # https://docs.sqlalchemy.org/en/20/dialects/postgresql.html#insert-on-conflict-upsert
    tx = await db.scalar(insert(PaymentTransaction).values(
        order_id=order.id, provider=order.provider, external_id=external_id, amount_tiyin=order.amount_tiyin,
        state=1, provider_time_ms=provider_time, create_time_ms=clock_ms(), perform_time_ms=0, cancel_time_ms=0,
    ).on_conflict_do_nothing(constraint="uq_payment_provider_external").returning(PaymentTransaction))
    if tx:
        order.provider_transaction_id = external_id
        record_state(db, order, "pending")
    return tx


def record_state(db, order, status):
    order.status = status
    log_event(db, AuditEvent.PAYMENT_STATE_CHANGED, user_id=order.student_id, course_id=order.course_id,
              order_id=order.id, provider=order.provider, status=status)


async def complete(db, order, tx):
    tx.state = 2
    tx.perform_time_ms = clock_ms()
    order.paid_at = datetime.now(UTC)
    record_state(db, order, "paid")
    enrollment = await db.get(Enrollment, (order.student_id, order.course_id), with_for_update=True)
    if enrollment is None:
        # Keep independently granted manual access if a teacher enrolled the student concurrently.
        await db.execute(insert(Enrollment).values(
            student_id=order.student_id, course_id=order.course_id, paid_order_id=order.id,
            status=EnrollmentStatus.ACTIVE,
        ).on_conflict_do_nothing())
        enrollment = await db.get(Enrollment, (order.student_id, order.course_id), with_for_update=True)
    if enrollment.status != EnrollmentStatus.ACTIVE:
        enrollment.status = EnrollmentStatus.ACTIVE
        enrollment.paid_order_id = order.id
    if enrollment.paid_order_id == order.id:
        log_event(db, AuditEvent.PAYMENT_ENROLLMENT_CHANGED, user_id=order.student_id, course_id=order.course_id,
                  order_id=order.id, status="active")


async def cancel(db, order, tx, reason):
    if tx.state < 0:
        return
    paid = tx.state == 2
    tx.state = -2 if paid else -1
    tx.cancel_time_ms = clock_ms()
    tx.reason = reason
    record_state(db, order, "refunded" if paid else "cancelled")
    if paid:
        enrollment = await db.get(Enrollment, (order.student_id, order.course_id), with_for_update=True)
        if enrollment and enrollment.paid_order_id == order.id:
            enrollment.status = EnrollmentStatus.SUSPENDED
            enrollment.paid_order_id = None
            log_event(db, AuditEvent.PAYMENT_ENROLLMENT_CHANGED, user_id=order.student_id, course_id=order.course_id,
                      order_id=order.id, status="suspended")
