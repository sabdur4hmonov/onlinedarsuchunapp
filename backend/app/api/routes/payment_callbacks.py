import json
import logging
from urllib.parse import parse_qsl

from fastapi import APIRouter, Request
from sqlalchemy.exc import SQLAlchemyError

from app.api.deps import ClientIp, DbSession
from app.services import click, payme
from app.services.audit import AuditEvent, log_event

router = APIRouter(prefix="/payments", tags=["payments"])
logger = logging.getLogger(__name__)


async def small_body(request: Request, limit: int = 16_384) -> bytes:
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > limit:
            raise ValueError("Body limit exceeded")
        body.extend(chunk)
    return bytes(body)


async def reject(db, provider, ip, code):
    log_event(db, AuditEvent.PAYMENT_CALLBACK_REJECTED, ip=ip, provider=provider, code=code)


@router.api_route("/payme", methods=["GET", "POST"])
async def receive_payme(request: Request, db: DbSession, ip: ClientIp):
    request_id = None
    try:
        if request.method != "POST":
            raise payme.PaymeError(-32300)
        try:
            data = json.loads(await small_body(request))
        except (ValueError, UnicodeError):
            raise payme.PaymeError(-32700) from None
        if isinstance(data, dict) and type(data.get("id")) in {str, int}:
            request_id = data["id"]
        if not payme.authorized(request.headers.get("authorization", "")):
            await reject(db, "payme", ip, -32504)
            raise payme.PaymeError(-32504)
        if (not isinstance(data, dict) or request_id is None or not isinstance(data.get("method"), str)
                or not isinstance(data.get("params"), dict) or data.get("jsonrpc", "2.0") != "2.0"):
            raise payme.PaymeError(-32600)
        result = {"result": await payme.execute(db, data["method"], data["params"])}
    except payme.PaymeError as error:
        result = {"error": error.response()}
    except SQLAlchemyError:
        await db.rollback()
        logger.error("Payme payment transaction failed")
        return {"jsonrpc": "2.0", "id": request_id, "error": payme.PaymeError(-32400).response()}
    try:
        await db.commit()
    except SQLAlchemyError:
        await db.rollback()
        logger.error("Payme payment transaction commit failed")
        result = {"error": payme.PaymeError(-32400).response()}
    return {"jsonrpc": "2.0", "id": request_id, **result}


async def receive_click(request, db, ip, action):
    if request.headers.get("content-type", "").split(";", 1)[0] != "application/x-www-form-urlencoded":
        return click.click_response({}, -8)
    try:
        pairs = parse_qsl((await small_body(request)).decode("utf-8"), keep_blank_values=True,
                          strict_parsing=True, max_num_fields=24, errors="strict")
        params = dict(pairs)
        if len(params) != len(pairs):
            return click.click_response({}, -8)
    except (UnicodeError, ValueError):
        return click.click_response({}, -8)
    try:
        response = await click.execute(db, params, action)
        if response["error"] == -1:
            await reject(db, "click", ip, -1)
        await db.commit()
    except SQLAlchemyError:
        await db.rollback()
        logger.error("Click payment transaction failed")
        return click.click_response(params, -7)
    return response


@router.post("/click/prepare")
async def click_prepare(request: Request, db: DbSession, ip: ClientIp):
    return await receive_click(request, db, ip, "0")


@router.post("/click/complete")
async def click_complete(request: Request, db: DbSession, ip: ClientIp):
    return await receive_click(request, db, ip, "1")
