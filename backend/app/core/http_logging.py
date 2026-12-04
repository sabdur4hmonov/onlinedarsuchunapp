import json
import logging
import re
import time
import uuid
from datetime import UTC, datetime

from starlette.requests import Request

_logger = logging.getLogger("app.http")
_request_id = re.compile(r"[A-Za-z0-9_-]{1,64}")


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        data = {
            "timestamp": datetime.fromtimestamp(record.created, UTC).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        for key in ("request_id", "method", "route", "status", "duration_ms"):
            if hasattr(record, key):
                data[key] = getattr(record, key)
        # Provider exceptions may contain URLs or credentials. Request logs omit exception text.
        return json.dumps(data, ensure_ascii=False)


async def log_request(request: Request, call_next):
    supplied = request.headers.get("x-request-id", "")
    request_id = supplied if _request_id.fullmatch(supplied) else uuid.uuid4().hex
    request.state.request_id = request_id
    started = time.monotonic()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        response.headers["X-Request-ID"] = request_id
        return response
    finally:
        _logger.info("request", extra={
            "request_id": request_id,
            "method": request.method,
            "route": getattr(request.scope.get("route"), "path", "<unmatched>"),
            "status": status,
            "duration_ms": round((time.monotonic() - started) * 1000, 1),
        })
