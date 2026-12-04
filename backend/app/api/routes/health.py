import asyncio

from fastapi import APIRouter
from fastapi.responses import JSONResponse
from redis.exceptions import RedisError
from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from app.core.config import get_settings
from app.core.redis_client import redis_client
from app.db.session import engine

router = APIRouter(tags=["system"])


@router.get("/healthz")
async def liveness():
    return {"status": "ok"}


async def database_ready() -> bool:
    try:
        async with asyncio.timeout(2), engine.connect() as connection:
            await connection.execute(text("SELECT 1"))
        return True
    except (SQLAlchemyError, OSError, TimeoutError):
        return False


async def redis_ready() -> str:
    settings = get_settings()
    if not settings.redis_url:
        return "unavailable" if settings.environment == "production" else "disabled"
    try:
        async with asyncio.timeout(2):
            return "ok" if await redis_client(settings.redis_url).ping() else "unavailable"
    except (RedisError, OSError, TimeoutError, ValueError):
        return "unavailable"


@router.get("/readyz")
async def readiness():
    db, redis = await asyncio.gather(database_ready(), redis_ready())
    ready = db and redis != "unavailable"
    return JSONResponse({"status": "ok" if ready else "unavailable",
                         "database": "ok" if db else "unavailable", "redis": redis}, status_code=200 if ready else 503)
