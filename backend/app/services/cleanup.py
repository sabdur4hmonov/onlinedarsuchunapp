from datetime import UTC, datetime, timedelta

from sqlalchemy import delete, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.models import UsedBindingToken, UsedRefreshToken, UserSession
from app.services.audit import AuditEvent, log_event


async def cleanup(db: AsyncSession, *, now: datetime | None = None) -> dict[str, int]:
    now = now or datetime.now(UTC)
    cutoff = now - timedelta(days=get_settings().session_cleanup_retention_days)
    stale = select(UserSession.id).where(
        or_(UserSession.expires_at < cutoff, UserSession.revoked_at < cutoff)
    )
    expired = select(UserSession.id).where(UserSession.expires_at <= now)
    refresh = await db.execute(delete(UsedRefreshToken).where(
        or_(UsedRefreshToken.session_id.in_(expired), UsedRefreshToken.session_id.in_(stale))
    ).execution_options(synchronize_session=False))
    removed = await db.execute(delete(UserSession).where(UserSession.id.in_(stale))
                               .execution_options(synchronize_session=False))
    bindings = await db.execute(delete(UsedBindingToken).where(UsedBindingToken.expires_at <= now))
    counts = {"refresh_tokens": refresh.rowcount, "sessions": removed.rowcount, "binding_tokens": bindings.rowcount}
    if any(counts.values()):
        log_event(db, AuditEvent.AUTH_RECORDS_CLEANED, **counts)
    await db.commit()
    return counts
