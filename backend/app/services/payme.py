import base64
import hmac

from sqlalchemy import select

from app.core.config import get_settings
from app.models import PaymentTransaction
from app.services import payments

# https://developer.help.paycom.uz/metody-merchant-api/oshibki-errors/
_MESSAGES = {
    -32300: "Faqat POST so'rovi qabul qilinadi",
    -32700: "JSON shakli noto'g'ri",
    -32600: "So'rov maydonlari noto'g'ri",
    -32601: "Metod topilmadi",
    -32504: "So'rov uchun ruxsat yo'q",
    -32400: "Server xatosi",
    -31001: "To'lov miqdori mos kelmadi",
    -31003: "Tranzaksiya topilmadi",
    -31007: "Tranzaksiyani bekor qilib bo'lmadi",
    -31008: "Tranzaksiya holati bu amalni bajarishga ruxsat bermaydi",
    -31050: "Buyurtma topilmadi",
}


class PaymeError(Exception):
    def __init__(self, code: int):
        self.code = code

    def response(self):
        result = {"code": self.code, "message": {"uz": _MESSAGES[self.code]}}
        if self.code == -31050:
            result["message"].update(ru="Заказ не найден", en="Order not found")
            result["data"] = "order_id"
        return result


def authorized(header: str) -> bool:
    key = get_settings().payme_key
    expected = "Basic " + base64.b64encode(f"Paycom:{key}".encode()).decode()
    return bool(key and "payme" in payments.configured_providers()
                and hmac.compare_digest(header.encode(), expected.encode()))


def field(params, key, typ):
    value = params.get(key)
    if type(value) is not typ or (typ is str and not 1 <= len(value) <= 128):
        raise PaymeError(-32600)
    if typ is int and not 0 <= value < 2**63:
        raise PaymeError(-32600)
    return value


async def validate_order(db, params, *, lock=True):
    account = field(params, "account", dict)
    order = await payments.lookup_order(db, account.get("order_id"), "payme", lock=lock)
    if not order:
        raise PaymeError(-31050)
    if field(params, "amount", int) != order.amount_tiyin:
        raise PaymeError(-31001)
    return order


async def expire(db, order, tx):
    # https://developer.help.paycom.uz/metody-merchant-api/createtransaction/
    if tx.state == 1 and payments.clock_ms() - tx.provider_time_ms >= payments.PAYME_TIMEOUT_MS:
        await payments.cancel(db, order, tx, 4)
        return True
    return False


def transaction_result(tx, *fields):
    times = {"create_time": tx.create_time_ms, "perform_time": tx.perform_time_ms, "cancel_time": tx.cancel_time_ms}
    return {"transaction": str(tx.id), "state": tx.state, **{key: times[key] for key in fields}}


async def execute(db, method, params):
    # https://developer.help.paycom.uz/metody-merchant-api/
    if method == "CheckPerformTransaction":
        order = await validate_order(db, params, lock=False)
        if order.status not in {"created", "pending"}:
            raise PaymeError(-31008)
        result = {"allow": True}
        if order.fiscal_detail:
            result["detail"] = order.fiscal_detail
        return result
    if method == "GetStatement":
        start = field(params, "from", int)
        end = field(params, "to", int)
        if start > end:
            raise PaymeError(-32600)
        rows = await db.scalars(select(PaymentTransaction).where(
            PaymentTransaction.provider == "payme", PaymentTransaction.provider_time_ms.between(start, end),
        ).order_by(PaymentTransaction.provider_time_ms, PaymentTransaction.id))
        return {"transactions": [
            {
                **transaction_result(tx, "create_time", "perform_time", "cancel_time"),
                "id": tx.external_id, "time": tx.provider_time_ms, "amount": tx.amount_tiyin,
                "account": {"order_id": str(tx.order_id)}, "reason": tx.reason,
            } for tx in rows
        ]}
    if method not in {"CreateTransaction", "CheckTransaction", "PerformTransaction", "CancelTransaction"}:
        raise PaymeError(-32601)
    external_id = field(params, "id", str)
    if method == "CreateTransaction":
        return await create(db, external_id, params)
    tx = await payments.lookup_transaction(db, "payme", external_id)
    if tx is None:
        raise PaymeError(-31003)
    order = await payments.lookup_order(db, tx.order_id, "payme")
    await db.refresh(tx)
    if method == "CheckTransaction":
        await expire(db, order, tx)
        return {**transaction_result(tx, "create_time", "perform_time", "cancel_time"), "reason": tx.reason}
    if method == "CancelTransaction":
        reason = field(params, "reason", int)
        if reason not in {1, 2, 3, 4, 5, 10}:
            raise PaymeError(-32600)
        await payments.cancel(db, order, tx, reason)
        return transaction_result(tx, "cancel_time")
    if await expire(db, order, tx) or tx.state < 0:
        raise PaymeError(-31008)
    if tx.state == 1:
        await payments.complete(db, order, tx)
    return transaction_result(tx, "perform_time")


async def create(db, external_id, params):
    order = await validate_order(db, params)
    provider_time = field(params, "time", int)
    tx = await payments.lookup_transaction(db, "payme", external_id)
    if tx is not None:
        if tx.order_id != order.id or tx.state != 1 or await expire(db, order, tx):
            raise PaymeError(-31008)
        return transaction_result(tx, "create_time")
    at = payments.clock_ms()
    if order.status != "created" or not at - payments.PAYME_TIMEOUT_MS < provider_time <= at + 60_000:
        raise PaymeError(-31008)
    tx = await payments.register_transaction(db, order, external_id, provider_time)
    if tx is None:
        raise PaymeError(-31008)
    return transaction_result(tx, "create_time")
