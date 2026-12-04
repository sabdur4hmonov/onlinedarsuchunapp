import csv
import io
import uuid

from fastapi import APIRouter, Response
from sqlalchemy import select

from app.api.deps import ClientIp, DbSession, TeacherAuth
from app.models import Course, Exam, ExamAnswer, ExamAttempt, ExamOption, ExamQuestion, User
from app.schemas.exam import ExamIn, GradeIn, QuestionIn, QuestionTextIn
from app.services import exam_service as service, lesson_service, proctoring
from app.services.audit import AuditEvent, log_event

router = APIRouter(prefix="/teacher", tags=["teacher exams"])


async def owned(db, auth, exam_id, *, lock=False):
    owner_id = await db.scalar(select(Course.teacher_id).join(Exam, Exam.course_id == Course.id)
                               .where(Exam.id == exam_id))
    if owner_id != auth.user.id:
        raise service.invalid("exam_not_found", "Imtihon topilmadi", 404)
    return await service.load_exam(db, exam_id, lock=lock)


async def saved(db, auth, exam, ip, action, *, locked=None):
    if locked is None:
        locked = await service.attempted(db, exam)
    log_event(db, AuditEvent.EXAM_CHANGED, user_id=auth.user.id, ip=ip, exam_id=exam.id,
              course_id=exam.course_id, action=action)
    output = service.teacher_exam(exam, locked)
    await db.commit()
    return output


@router.get("/courses/{course_id}/exams")
async def list_exams(course_id: uuid.UUID, auth: TeacherAuth, db: DbSession):
    await lesson_service.get_own_course(db, teacher=auth.user, course_id=course_id)
    exams = list(await db.scalars(select(Exam).where(Exam.course_id == course_id).order_by(Exam.opens_at.desc())))
    locked = set(await db.scalars(select(ExamAttempt.exam_id).where(
        ExamAttempt.exam_id.in_([exam.id for exam in exams]),
    ).distinct()))
    return [service.teacher_exam(exam, exam.id in locked) for exam in exams]


@router.post("/courses/{course_id}/exams", status_code=201)
async def create_exam(course_id: uuid.UUID, body: ExamIn, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    await lesson_service.get_own_course(db, teacher=auth.user, course_id=course_id)
    exam = Exam(course_id=course_id, questions=[], **service.exam_fields(body))
    db.add(exam)
    await db.flush()
    return await saved(db, auth, exam, ip, "created", locked=False)


@router.put("/exams/{exam_id}")
async def update_exam(exam_id: uuid.UUID, body: ExamIn, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    exam = await owned(db, auth, exam_id, lock=True)
    locked = await service.attempted(db, exam)
    fields = service.exam_fields(body)
    if locked and any(name not in {"title", "description", "opens_at", "closes_at"} and
                      value is not None and getattr(exam, name) != value for name, value in body.model_dump().items()):
        service.require_editable(locked)
    for name, value in fields.items():
        if not locked or name in {"title", "description", "opens_at", "closes_at"}:
            setattr(exam, name, value)
    return await saved(db, auth, exam, ip, "updated", locked=locked)


@router.delete("/exams/{exam_id}", status_code=204)
async def delete_exam(exam_id: uuid.UUID, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    exam = await owned(db, auth, exam_id, lock=True)
    service.require_editable(await service.attempted(db, exam))
    log_event(db, AuditEvent.EXAM_CHANGED, user_id=auth.user.id, ip=ip, exam_id=exam.id,
              course_id=exam.course_id, action="deleted")
    await db.delete(exam)
    await db.commit()
    return Response(status_code=204)


def set_question(question, body):
    question.prompt = body.prompt
    question.kind = body.kind
    question.points = body.points
    question.options = [ExamOption(position=index, **option.model_dump())
                        for index, option in enumerate(body.options)]


@router.post("/exams/{exam_id}/questions", status_code=201)
async def add_question(exam_id: uuid.UUID, body: QuestionIn, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    exam = await owned(db, auth, exam_id, lock=True)
    service.require_editable(await service.attempted(db, exam))
    if len(exam.questions) >= 100:
        raise service.invalid("question_limit", "Imtihonga ko'pi bilan 100 ta savol qo'shish mumkin")
    question = ExamQuestion(position=max((q.position for q in exam.questions), default=-1) + 1)
    set_question(question, body)
    exam.questions.append(question)
    await db.flush()
    return await saved(db, auth, exam, ip, "question_added", locked=False)


@router.put("/exams/{exam_id}/questions/{question_id}")
async def update_question(
    exam_id: uuid.UUID, question_id: uuid.UUID, body: QuestionIn, auth: TeacherAuth, db: DbSession, ip: ClientIp,
):
    exam = await owned(db, auth, exam_id, lock=True)
    service.require_editable(await service.attempted(db, exam))
    set_question(service.find_question(exam, question_id), body)
    await db.flush()
    return await saved(db, auth, exam, ip, "question_updated", locked=False)


@router.patch("/exams/{exam_id}/questions/{question_id}")
async def update_question_text(
    exam_id: uuid.UUID, question_id: uuid.UUID, body: QuestionTextIn, auth: TeacherAuth, db: DbSession, ip: ClientIp,
):
    exam = await owned(db, auth, exam_id, lock=True)
    question = service.find_question(exam, question_id)
    options = {option.id: option for option in question.options}
    if not set(body.option_texts) <= options.keys():
        raise service.invalid("option_not_found", "Javob varianti topilmadi", 404)
    question.prompt = body.prompt
    for option_id, value in body.option_texts.items():
        options[option_id].text = value
    return await saved(db, auth, exam, ip, "question_text_updated")


@router.delete("/exams/{exam_id}/questions/{question_id}")
async def delete_question(exam_id: uuid.UUID, question_id: uuid.UUID, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    exam = await owned(db, auth, exam_id, lock=True)
    service.require_editable(await service.attempted(db, exam))
    exam.questions.remove(service.find_question(exam, question_id))
    return await saved(db, auth, exam, ip, "question_deleted", locked=False)


async def results_for(db, exam):
    rows = (await db.execute(select(ExamAttempt, User.full_name).join(User, User.id == ExamAttempt.student_id)
                             .where(ExamAttempt.exam_id == exam.id)
                             .order_by(ExamAttempt.started_at.desc()).with_for_update(of=ExamAttempt))).all()
    clock = service.now()
    for attempt, _ in rows:
        await service.expire(db, attempt, exam, at=clock)
    return rows


@router.get("/exams/{exam_id}/attempts")
async def attempts(exam_id: uuid.UUID, auth: TeacherAuth, db: DbSession):
    exam = await owned(db, auth, exam_id)
    rows = await results_for(db, exam)
    summaries = await proctoring.summaries(db, [attempt.id for attempt, _ in rows])
    output = [{**service.attempt_summary(attempt), "student_name": name, "score": attempt.score,
               "risk": summaries.get(attempt.id, {})} for attempt, name in rows]
    await db.commit()
    return output


@router.get("/exams/{exam_id}/attempts/export")
async def export(exam_id: uuid.UUID, auth: TeacherAuth, db: DbSession, ip: ClientIp):
    exam = await owned(db, auth, exam_id)
    rows = await results_for(db, exam)
    stream = io.StringIO()
    writer = csv.writer(stream)
    writer.writerow(["O'quvchi", "Urinish", "Holat", "Natija (%)", "Boshlangan vaqt"])
    for attempt, name in rows:
        # Treat student-controlled text as text when the CSV is opened in a spreadsheet.
        safe_name = "'" + name if name.lstrip().startswith(("=", "+", "-", "@")) or name.startswith(("\t", "\r", "\n")) else name
        writer.writerow([safe_name, attempt.number, attempt.status, attempt.score, attempt.started_at.isoformat()])
    log_event(db, AuditEvent.EXAM_CHANGED, user_id=auth.user.id, ip=ip, exam_id=exam.id, course_id=exam.course_id,
              action="results_exported")
    await db.commit()
    return Response("\ufeff" + stream.getvalue(), media_type="text/csv",
                    headers={"Content-Disposition": 'attachment; filename="exam-results.csv"', "Cache-Control": "no-store"})


async def owned_attempt(db, auth, exam_id, attempt_id):
    exam = await owned(db, auth, exam_id)
    attempt = await service.load_attempt(db, attempt_id, lock=True)
    if attempt.exam_id != exam.id:
        raise service.invalid("attempt_not_found", "Urinish topilmadi", 404)
    await service.expire(db, attempt, exam, at=service.now())
    return exam, attempt


@router.get("/exams/{exam_id}/attempts/{attempt_id}")
async def attempt_detail(exam_id: uuid.UUID, attempt_id: uuid.UUID, auth: TeacherAuth, db: DbSession):
    exam, attempt = await owned_attempt(db, auth, exam_id, attempt_id)
    answers = await service.answers_for(db, attempt) if attempt.status != "in_progress" else {}
    timeline = await proctoring.timeline(db, attempt.id)
    output = {**service.attempt_summary(attempt), "score": attempt.score, "timeline": timeline, "answers": [
        {"question_id": q.id, "prompt": q.prompt, "max_points": q.points, "kind": q.kind,
         "points": answers[q.id].points, "text": answers[q.id].text, "option_ids": answers[q.id].option_ids}
        for q in exam.questions if q.id in answers
    ]}
    await db.commit()
    return output


@router.put("/exams/{exam_id}/attempts/{attempt_id}/grades/{question_id}")
async def grade(
    exam_id: uuid.UUID, attempt_id: uuid.UUID, question_id: uuid.UUID, body: GradeIn,
    auth: TeacherAuth, db: DbSession, ip: ClientIp,
):
    exam, attempt = await owned_attempt(db, auth, exam_id, attempt_id)
    question = service.find_question(exam, question_id)
    if attempt.status == "in_progress":
        raise service.invalid("grading_too_early", "Urinish yakunlangach baholang")
    answers = await service.answers_for(db, attempt)
    answer = answers.get(question.id)
    if question.kind != "short_text" or not answer or not (answer.text or "").strip() or body.points > question.points:
        raise service.invalid("invalid_grade", "Bu javobni berilgan ball bilan baholab bo'lmaydi", 422)
    answer.points = body.points
    service.award_score(attempt, exam, answers, final_status="expired" if attempt.status == "expired" else "submitted")
    log_event(db, AuditEvent.EXAM_GRADED, user_id=auth.user.id, ip=ip, exam_id=exam.id, course_id=exam.course_id,
              attempt_id=attempt.id, question_id=question.id, points=body.points)
    await db.commit()
    return {**service.attempt_summary(attempt), "score": attempt.score}
