import uuid

from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import ContentAuth, DbSession
from app.models import Exam, ExamAttempt
from app.schemas.exam import AnswerIn
from app.services import exam_service as service

router = APIRouter(tags=["student exams"])


@router.get("/courses/{course_id}/exams")
async def list_exams(course_id: uuid.UUID, auth: ContentAuth, db: DbSession):
    await service.enrolled(db, auth.user.id, course_id)
    exams = list(await db.scalars(select(Exam).where(Exam.course_id == course_id).order_by(Exam.opens_at)))
    attempts = list(await db.scalars(select(ExamAttempt).where(
        ExamAttempt.student_id == auth.user.id, ExamAttempt.exam_id.in_([exam.id for exam in exams]),
    ).order_by(ExamAttempt.number).with_for_update()))
    by_exam = {exam.id: [] for exam in exams}
    by_id = {exam.id: exam for exam in exams}
    clock = service.now()
    for attempt in attempts:
        await service.expire(db, attempt, by_id[attempt.exam_id], at=clock)
        by_exam[attempt.exam_id].append(attempt)
    output = []
    for exam in exams:
        history = by_exam[exam.id]
        output.append({
            **service.public_exam(exam), "server_now": clock,
            "can_start": bool(exam.questions and exam.opens_at <= clock < exam.closes_at
                              and len(history) < exam.max_attempts),
            "attempts": [service.attempt_summary(attempt) for attempt in history],
        })
    await db.commit()
    return output


@router.post("/exams/{exam_id}/start")
async def start_attempt(exam_id: uuid.UUID, auth: ContentAuth, db: DbSession):
    attempt, exam = await service.start(db, exam_id, auth)
    output = await service.student_view(db, attempt, exam, include_questions=True)
    await db.commit()
    return output


@router.get("/exam-attempts/{attempt_id}")
async def read_attempt(attempt_id: uuid.UUID, auth: ContentAuth, db: DbSession):
    attempt, exam = await service.student_attempt(db, attempt_id, auth)
    output = await service.student_view(db, attempt, exam, include_questions=True)
    await db.commit()
    return output


@router.put("/exam-attempts/{attempt_id}/answers/{question_id}")
async def autosave(attempt_id: uuid.UUID, question_id: uuid.UUID, body: AnswerIn, auth: ContentAuth, db: DbSession):
    attempt, exam = await service.student_attempt(db, attempt_id, auth)
    revision = await service.save_answer(db, attempt, exam, question_id, body)
    await db.commit()
    return {"revision": revision}


@router.post("/exam-attempts/{attempt_id}/submit")
async def submit_attempt(attempt_id: uuid.UUID, auth: ContentAuth, db: DbSession):
    attempt, exam = await service.student_attempt(db, attempt_id, auth)
    clock = service.now()
    if attempt.status == "in_progress" and not await service.expire(db, attempt, exam, at=clock):
        await service.finish(db, attempt, exam, clock)
    output = await service.student_view(db, attempt, exam, include_questions=False)
    await db.commit()
    return output


@router.get("/exam-attempts/{attempt_id}/result")
async def result(attempt_id: uuid.UUID, auth: ContentAuth, db: DbSession):
    attempt, exam = await service.student_attempt(db, attempt_id, auth)
    output = await service.student_view(db, attempt, exam, include_questions=False)
    await db.commit()
    return output
