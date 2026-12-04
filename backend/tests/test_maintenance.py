import asyncio
import os
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from sqlalchemy import select, text

from app.core.config import get_settings
from app.core.rate_limit import SlidingWindowRateLimiter
from app.core.redis_client import redis_client
from app.models import AuditLog, UsedBindingToken, UsedRefreshToken, UserSession
from app.services.cleanup import cleanup
from tests.conftest import create_teacher


async def test_cleanup_preserves_live_sessions_and_is_idempotent(db):
    user = await create_teacher(db)
    now = datetime.now(UTC)
    old = now - timedelta(days=get_settings().session_cleanup_retention_days + 2)
    sessions = [
        UserSession(user_id=user.id, device_id="expired", refresh_token_hash="1" * 64, expires_at=old),
        UserSession(user_id=user.id, device_id="recent", refresh_token_hash="2" * 64,
                    expires_at=now - timedelta(hours=1)),
        UserSession(user_id=user.id, device_id="active", refresh_token_hash="3" * 64,
                    expires_at=now + timedelta(days=1)),
        UserSession(user_id=user.id, device_id="revoked", refresh_token_hash="4" * 64,
                    expires_at=now + timedelta(days=1), revoked_at=old),
    ]
    db.add_all(sessions)
    await db.flush()
    for index, session in enumerate(sessions):
        db.add(UsedRefreshToken(token_hash=str(index + 5) * 64, user_id=user.id, session_id=session.id))
    db.add_all([UsedBindingToken(token_id="expired", expires_at=now),
                UsedBindingToken(token_id="valid", expires_at=now + timedelta(minutes=1))])
    await db.commit()

    assert await cleanup(db, now=now) == {"refresh_tokens": 3, "sessions": 2, "binding_tokens": 1}
    assert set(await db.scalars(select(UserSession.device_id))) == {"recent", "active"}
    assert set(await db.scalars(select(UsedBindingToken.token_id))) == {"valid"}
    assert set(await db.scalars(select(UsedRefreshToken.session_id))) == {sessions[2].id}
    assert await cleanup(db, now=now) == {"refresh_tokens": 0, "sessions": 0, "binding_tokens": 0}
    assert len(list(await db.scalars(select(AuditLog).where(AuditLog.event_type == "auth_records_cleaned")))) == 1


@pytest.mark.parametrize("field", ["course_id", "lesson_id", "live_session_id", "student_id"])
async def test_journal_expression_indexes_are_usable(db, field):
    await db.execute(text("SET LOCAL enable_seqscan = off"))
    plan = await db.scalars(text(f"EXPLAIN SELECT id FROM audit_logs WHERE (details ->> '{field}') = :id"),
                            {"id": str(uuid4())})
    assert f"ix_audit_details_{field}" in "\n".join(plan)


async def test_redis_limiting_is_atomic_across_instances(monkeypatch):
    url = os.getenv("TEST_REDIS_URL")
    if not url:
        pytest.skip("TEST_REDIS_URL is not configured")
    monkeypatch.setattr(get_settings(), "redis_url", url)
    namespace = f"test-{uuid4()}"
    first = SlidingWindowRateLimiter(3, 1, namespace=namespace)
    second = SlidingWindowRateLimiter(3, 1, namespace=namespace)
    try:
        admitted = await asyncio.gather(*(limiter.hit("same-account") for limiter in [first, second] * 10))
        assert sum(admitted) == 3
        assert await second.hit("different-account")
        await asyncio.sleep(1.05)
        assert await first.hit("same-account")
    finally:
        await redis_client(url).aclose()
        redis_client.cache_clear()
