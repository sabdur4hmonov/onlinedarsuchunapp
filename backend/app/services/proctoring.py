from datetime import timedelta

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert

from app.core.config import get_settings
from app.models import ExamProctoringEvent
from app.services.audit import AuditEvent, log_event
from app.services.exam_service import invalid, now

CAMERA_EVENTS = {"no_face", "multiple_faces", "looking_away", "camera_blocked", "camera_error"}


def config():
    settings = get_settings()
    return {
        "face_hold_ms": settings.proctor_face_hold_ms, "away_hold_ms": settings.proctor_away_hold_ms,
        "yaw_degrees": settings.proctor_yaw_degrees, "pitch_degrees": settings.proctor_pitch_degrees,
    }


async def add_events(db, exam, attempt, batch):
    if attempt.status != "in_progress":
        await db.commit()
        raise invalid("exam_attempt_closed", "Urinish yakunlangan")
    clock = now()
    tolerance = timedelta(seconds=3)
    thresholds = config()
    values = {}
    for event in batch.events:
        kind = event.event_type
        if kind in CAMERA_EVENTS and (not exam.proctoring_enabled or attempt.camera_consent_at is None):
            raise invalid("proctoring_consent_required", "Kamera nazoratiga rozilik berilmagan", 403)
        end = event.started_at + timedelta(milliseconds=event.duration_ms)
        if (event.started_at < attempt.started_at - tolerance or
                end > min(clock, attempt.deadline_at) + tolerance):
            raise invalid("invalid_proctoring_time", "Hodisa imtihon davomida yuz bergan bo'lishi kerak", 422)
        if kind in {"no_face", "multiple_faces"} and event.duration_ms < thresholds["face_hold_ms"]:
            raise invalid("invalid_proctoring_duration", "Kamera hodisasi juda qisqa", 422)
        if kind == "looking_away" and (
            event.duration_ms < thresholds["away_hold_ms"] or
            abs(event.details.yaw or 0) < thresholds["yaw_degrees"] and
            abs(event.details.pitch or 0) < thresholds["pitch_degrees"]
        ):
            raise invalid("invalid_proctoring_duration", "Kamera hodisasi chegaradan o'tmagan", 422)
        values[event.id] = {
            "attempt_id": attempt.id, "id": event.id, "event_type": kind, "started_at": event.started_at,
            "duration_ms": event.duration_ms, "details": event.details.model_dump(exclude_none=True),
        }
    # https://docs.sqlalchemy.org/en/20/dialects/postgresql.html#insert-on-conflict-upsert
    added = list(await db.scalars(
        insert(ExamProctoringEvent).values(list(values.values())).on_conflict_do_nothing()
        .returning(ExamProctoringEvent.id)
    ))
    if added:
        log_event(db, AuditEvent.EXAM_PROCTORING_EVENTS, user_id=attempt.student_id,
                  course_id=exam.course_id, exam_id=exam.id, attempt_id=attempt.id, count=len(added))
    await db.commit()
    return {"accepted": len(values)}


async def summaries(db, ids):
    grouped = (await db.execute(
        select(ExamProctoringEvent.attempt_id, ExamProctoringEvent.event_type, func.count(),
               func.sum(ExamProctoringEvent.duration_ms))
        .where(ExamProctoringEvent.attempt_id.in_(ids))
        .group_by(ExamProctoringEvent.attempt_id, ExamProctoringEvent.event_type)
    )).all()
    result = {}
    for attempt_id, kind, count, duration in grouped:
        result.setdefault(attempt_id, {})[kind] = {"count": count, "duration_ms": duration}
    return result


async def timeline(db, attempt_id):
    events = list(await db.scalars(select(ExamProctoringEvent).where(ExamProctoringEvent.attempt_id == attempt_id)
                                   .order_by(ExamProctoringEvent.started_at.desc(), ExamProctoringEvent.id)
                                   .limit(250)))
    return [{field: getattr(event, field) for field in ("id", "event_type", "started_at", "duration_ms", "details")}
            for event in events]
