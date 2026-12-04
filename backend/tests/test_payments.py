import base64
import hashlib
import uuid
from urllib.parse import parse_qs, unquote, urlsplit

from sqlalchemy import select

from app.core.config import get_settings
from app.models import Course, Enrollment, EnrollmentStatus, Order
from app.services import payments
from tests.conftest import PASSWORD, audit_events, create_teacher, register_student

PHONE = "+998901246810"
ORIGIN = "http://localhost"


async def placed(client, db, monkeypatch, provider):
    cfg = get_settings()
    key = uuid.uuid4().hex
    for name, value in {
        "checkout_public_url": ORIGIN + "/checkout", "payme_key": key,
        "payme_merchant_id": "test-kassa", "payme_test_mode": True,
        "click_service_id": "10", "click_merchant_id": "20", "click_secret_key": key,
    }.items():
        monkeypatch.setattr(cfg, name, value)
    student = await register_student(client, PHONE)
    teacher = await create_teacher(db)
    course = Course(title="Matematika", teacher_id=teacher.id, price_uzs=12_345,
                    fiscal_settings={"code": "00123456789012345", "package_code": "123", "vat_percent": 0})
    db.add(course)
    await db.commit()
    login = await client.post("/checkout/login", data={"phone": PHONE, "password": PASSWORD}, headers={"Origin": ORIGIN})
    assert login.status_code == 303, login.text
    denied = await client.post("/checkout/orders", data={"course": str(course.id), "provider": provider},
                               headers={"Origin": "https://other.example"})
    assert denied.status_code == 403
    response = await client.post("/checkout/orders", data={"course": str(course.id), "provider": provider},
                                 headers={"Origin": ORIGIN})
    assert response.status_code == 303, response.text
    link = urlsplit(response.headers["location"])
    if provider == "payme":
        assert link.netloc == "test.paycom.uz"
        decoded = base64.b64decode(unquote(link.path[1:])).decode()
        fields = dict(part.split("=", 1) for part in decoded.split(";"))
        assert fields["a"] == "1234500"
        order_id = fields["ac.order_id"]
    else:
        assert link.netloc == "my.click.uz"
        fields = parse_qs(link.query)
        assert fields["amount"] == ["12345.00"]
        order_id = fields["transaction_param"][0]
    status = await client.get(f"/checkout/orders/{order_id}")
    assert status.status_code == 200 and "To'lov kutilmoqda" in status.text
    return uuid.UUID(student["id"]), course.id, order_id, key


async def payme_call(client, key, method, params):
    auth = "Basic " + base64.b64encode(f"Paycom:{key}".encode()).decode()
    response = await client.post("/payments/payme", headers={"Authorization": auth}, json={
        "jsonrpc": "2.0", "id": 10, "method": method, "params": params,
    })
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["id"] == 10
    return body.get("result", body.get("error"))


async def test_payme_merchant_flow_and_reversal(client, db, monkeypatch):
    student, course, order, key = await placed(client, db, monkeypatch, "payme")
    info = {"account": {"order_id": order}, "amount": 1234500, "id": "payme-123", "time": payments.clock_ms()}
    assert (await payme_call(client, "wrong", "CheckPerformTransaction", info))["code"] == -32504
    assert (await payme_call(client, key, "CheckPerformTransaction", {**info, "amount": 1234501}))["code"] == -31001
    fiscal = await payme_call(client, key, "CheckPerformTransaction", info)
    assert fiscal["allow"] and fiscal["detail"]["items"][0]["package_code"] == "123"
    created = await payme_call(client, key, "CreateTransaction", info)
    assert created["state"] == 1
    assert (await payme_call(client, key, "CreateTransaction", info)) == created
    assert (await payme_call(client, key, "CheckTransaction", info))["state"] == 1
    performed = await payme_call(client, key, "PerformTransaction", info)
    assert performed["state"] == 2
    assert (await payme_call(client, key, "PerformTransaction", info)) == performed
    enrollment = await db.get(Enrollment, (student, course), populate_existing=True)
    assert enrollment.status == EnrollmentStatus.ACTIVE
    statement = await payme_call(client, key, "GetStatement", {"from": info["time"], "to": info["time"]})
    assert statement["transactions"][0]["id"] == info["id"]
    cancel = await payme_call(client, key, "CancelTransaction", {"id": info["id"], "reason": 5})
    assert cancel["state"] == -2
    assert (await payme_call(client, key, "CancelTransaction", {"id": info["id"], "reason": 5})) == cancel
    await db.refresh(enrollment)
    assert enrollment.status == EnrollmentStatus.SUSPENDED
    assert len(await audit_events(db, "payment_enrollment_changed")) == 2


async def test_payme_expired_transaction_cannot_be_performed(client, db, monkeypatch):
    _, _, order, key = await placed(client, db, monkeypatch, "payme")
    clock = payments.clock_ms()
    monkeypatch.setattr(payments, "clock_ms", lambda: clock)
    info = {"account": {"order_id": order}, "amount": 1234500, "id": "payme-stale", "time": clock}
    assert (await payme_call(client, key, "CreateTransaction", info))["state"] == 1
    clock += payments.PAYME_TIMEOUT_MS
    assert (await payme_call(client, key, "PerformTransaction", info))["code"] == -31008
    result = await payme_call(client, key, "CheckTransaction", info)
    assert result["state"] == -1 and result["reason"] == 4


def click_signature(fields, key):
    return hashlib.md5("".join([
        fields["click_trans_id"], fields["service_id"], key, fields["merchant_trans_id"],
        fields.get("merchant_prepare_id", ""), fields["amount"], fields["action"], fields["sign_time"],
    ]).encode(), usedforsecurity=False).hexdigest()


async def click_call(client, fields, key):
    operation = "prepare" if fields["action"] == "0" else "complete"
    response = await client.post("/payments/click/" + operation,
                                 data={**fields, "sign_string": click_signature(fields, key)})
    assert response.status_code == 200
    return response.json()


async def test_click_signed_prepare_complete_duplicates_and_cancellation(client, db, monkeypatch):
    student, course, order, key = await placed(client, db, monkeypatch, "click")
    fields = {"click_trans_id": "1234", "service_id": "10", "click_paydoc_id": "1234", "merchant_trans_id": order,
              "amount": "12345.00", "action": "0", "error": "0", "sign_time": "2026-12-05 10:00:00"}
    assert (await click_call(client, fields, "wrong"))["error"] == -1
    assert (await click_call(client, {**fields, "amount": "12345.01"}, key))["error"] == -2
    prepared = await click_call(client, fields, key)
    assert prepared["error"] == 0
    assert (await click_call(client, fields, key)) == prepared
    complete = {**fields, "action": "1", "merchant_prepare_id": str(prepared["merchant_prepare_id"])}
    assert (await click_call(client, {**complete, "merchant_prepare_id": "10000000"}, key))["error"] == -6
    assert (await click_call(client, complete, key))["error"] == 0
    assert (await click_call(client, complete, key))["error"] == -4
    enrollment = await db.get(Enrollment, (student, course))
    assert enrollment.status == EnrollmentStatus.ACTIVE
    cancelled = {**complete, "error": "-9"}
    assert (await click_call(client, cancelled, key))["error"] == -9
    assert (await click_call(client, cancelled, key))["error"] == -9
    await db.refresh(enrollment)
    assert enrollment.status == EnrollmentStatus.SUSPENDED
    assert await db.scalar(select(Order.status).where(Order.id == uuid.UUID(order))) == "refunded"
