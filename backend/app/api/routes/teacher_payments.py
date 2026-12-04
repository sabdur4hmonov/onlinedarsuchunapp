import uuid
from typing import Annotated

from fastapi import APIRouter
from pydantic import BaseModel, ConfigDict, Field, StringConstraints
from sqlalchemy import select

from app.api.deps import ClientIp, DbSession, TeacherAuth
from app.core.errors import api_error
from app.models import Order, User
from app.services import lesson_service, payments
from app.services.audit import AuditEvent, log_event

router = APIRouter(prefix="/teacher", tags=["teacher payments"])


class FiscalSettings(BaseModel):
    model_config = ConfigDict(extra="forbid")
    code: Annotated[str, StringConstraints(pattern=r"^[0-9]{17}$")]
    package_code: Annotated[str, StringConstraints(pattern=r"^[0-9]{1,32}$")]
    vat_percent: int = Field(ge=0, le=100)
    units: int | None = Field(default=None, gt=0)


class PricingIn(BaseModel):
    price_uzs: int | None = Field(ge=1, le=2_000_000_000)
    fiscal_settings: FiscalSettings | None = None


@router.put("/courses/{course_id}/pricing")
async def save_pricing(course_id: uuid.UUID, body: PricingIn, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    course = await lesson_service.get_own_course(db, teacher=auth.user, course_id=course_id)
    await db.refresh(course, with_for_update=True)
    if body.price_uzs is None and body.fiscal_settings is not None:
        raise api_error(422, "price_required", "Fiskal sozlama uchun narx kiriting")
    course.price_uzs = body.price_uzs
    course.fiscal_settings = body.fiscal_settings.model_dump(exclude_none=True) if body.fiscal_settings else None
    log_event(db, AuditEvent.COURSE_PRICING_UPDATED, user_id=auth.user.id, ip=ip, course_id=course.id,
              price_uzs=course.price_uzs)
    await db.commit()
    return {"price_uzs": course.price_uzs, "fiscal_settings": course.fiscal_settings}


@router.get("/courses/{course_id}/payments")
async def orders(course_id: uuid.UUID, auth: TeacherAuth, db: DbSession, offset: int = 0):
    if not 0 <= offset <= 100_000:
        raise api_error(422, "invalid_offset", "Natija sahifasi noto'g'ri")
    course = await lesson_service.get_own_course(db, teacher=auth.user, course_id=course_id)
    rows = (await db.execute(select(Order, User.full_name).join(User, User.id == Order.student_id)
                             .where(Order.course_id == course.id)
                             .order_by(Order.created_at.desc(), Order.id).offset(offset).limit(100))).all()
    origin = payments.valid_origin()
    checkout_url = f"{origin}/checkout?course={course.id}" if origin and course.price_uzs else None
    return {"price_uzs": course.price_uzs, "fiscal_settings": course.fiscal_settings, "checkout_url": checkout_url,
            "orders": [
        {"id": order.id, "student_name": student_name, "amount_tiyin": order.amount_tiyin, "status": order.status,
         "provider": order.provider, "provider_transaction_id": order.provider_transaction_id,
         "created_at": order.created_at, "paid_at": order.paid_at}
        for order, student_name in rows
    ]}
