import hashlib
import hmac
import re

from app.core.config import get_settings
from app.services import payments

# https://docs.click.uz/en/shop-api/
# https://github.com/click-llc/click-integration-php
ERRORS = {
    0: "Success", -1: "SIGN CHECK FAILED", -2: "Incorrect parameter amount", -3: "Action not found",
    -4: "Already paid", -5: "User does not exist", -6: "Transaction does not exist",
    -7: "Failed to update user", -8: "Error in request from click", -9: "Transaction cancelled",
}


def click_response(fields, error: int, **extra):
    return {"click_trans_id": int(fields.get("click_trans_id", "0")) if transaction_id(fields) else 0,
            "merchant_trans_id": fields.get("merchant_trans_id", ""), "error": error,
            "error_note": ERRORS[error], **extra}


def transaction_id(fields):
    return re.fullmatch(r"[0-9]{1,18}", fields.get("click_trans_id", ""))


def signature_valid(fields, action):
    settings = get_settings()
    if "click" not in payments.configured_providers() or fields.get("service_id") != settings.click_service_id:
        return False
    prepare = fields.get("merchant_prepare_id", "") if action == "1" else ""
    try:
        signing_values = [fields["click_trans_id"], fields["service_id"], settings.click_secret_key,
                          fields["merchant_trans_id"], prepare, fields["amount"], action, fields["sign_time"]]
    except KeyError:
        return False
    # The provider defines this digest format. The endpoint is served only via HTTPS in production.
    expected = hashlib.md5("".join(signing_values).encode(), usedforsecurity=False).hexdigest()
    return hmac.compare_digest(expected.encode(), fields.get("sign_string", "").lower().encode())


def amount_in_tiyin(raw):
    match = re.fullmatch(r"([0-9]{1,12})(?:\.([0-9]{1,2}))?", raw)
    if not match:
        return None
    fractional = (match[2] or "").ljust(2, "0")
    return int(match[1]) * 100 + int(fractional)


async def execute(db, fields, expected_action):
    action = fields.get("action")
    if action != expected_action:
        return click_response(fields, -3)
    if not transaction_id(fields) or not re.fullmatch(r"-?[0-9]{1,8}", fields.get("error", "")):
        return click_response(fields, -8)
    if not signature_valid(fields, action):
        return click_response(fields, -1)
    order = await payments.lookup_order(db, fields["merchant_trans_id"], "click")
    if order is None:
        return click_response(fields, -5)
    if amount_in_tiyin(fields["amount"]) != order.amount_tiyin:
        return click_response(fields, -2)
    key = fields["click_trans_id"]
    tx = await payments.lookup_transaction(db, "click", key)
    if tx is not None and tx.order_id != order.id:
        return click_response(fields, -6)
    error = int(fields["error"])
    if action == "0":
        if error != 0:
            return click_response(fields, -8)
        if order.status == "paid":
            return click_response(fields, -4)
        if order.status in {"cancelled", "refunded"}:
            return click_response(fields, -9)
        if tx is None and order.status == "created":
            tx = await payments.register_transaction(db, order, key, payments.clock_ms())
        if tx is None:
            return click_response(fields, -6)
        return click_response(fields, 0, merchant_prepare_id=tx.id)
    if tx is None or fields.get("merchant_prepare_id") != str(tx.id):
        return click_response(fields, -6)
    if tx.state < 0:
        return click_response(fields, -9)
    if error < 0:
        await payments.cancel(db, order, tx, error)
        return click_response(fields, -9)
    if error > 0:
        return click_response(fields, -8)
    if tx.state == 2:
        return click_response(fields, -4)
    await payments.complete(db, order, tx)
    return click_response(fields, 0, merchant_confirm_id=tx.id)
