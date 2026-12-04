import random
from datetime import UTC, datetime, timedelta

from sqlalchemy import func, select

from app.core.config import get_settings
from app.core.errors import api_error
from app.models import Enrollment, EnrollmentStatus, Exam, ExamAnswer, ExamAttempt, ExamQuestion, User
from app.services.audit import AuditEvent, log_event


def now():
    return datetime.now(UTC)


def invalid(code, message, status=409):
    return api_error(status, code, message)


def public_exam(exam):
    return {field: getattr(exam, field) for field in (
        "id", "course_id", "title", "description", "opens_at", "closes_at", "duration_minutes", "proctoring_enabled",
    )}


def teacher_exam(exam, locked):
    return {
        **public_exam(exam), "locked": locked, "max_attempts": exam.max_attempts,
        "pass_score_percent": exam.pass_score_percent, "shuffle_questions": exam.shuffle_questions,
        "shuffle_options": exam.shuffle_options, "show_results": exam.show_results,
        "questions": [{
            "id": question.id, "prompt": question.prompt, "kind": question.kind, "points": question.points,
            "options": [{"id": option.id, "text": option.text, "is_correct": option.is_correct}
                        for option in question.options],
        } for question in exam.questions],
    }


def exam_fields(body):
    if body.closes_at <= body.opens_at:
        raise invalid("invalid_exam_dates", "Imtihonning yopilish vaqti ochilish vaqtidan keyin bo'lishi kerak", 422)
    settings = get_settings()
    fields = body.model_dump()
    for name, value in fields.items():
        if value is None:
            fields[name] = getattr(settings, f"exam_default_{name}")
    return fields


async def enrolled(db, student_id, course_id):
    active = await db.scalar(select(Enrollment.student_id).where(
        Enrollment.student_id == student_id, Enrollment.course_id == course_id,
        Enrollment.status == EnrollmentStatus.ACTIVE,
    ))
    if not active:
        raise invalid("course_not_found", "Kurs topilmadi yoki siz unga yozilmagansiz", 404)


async def load_exam(db, exam_id, *, lock=False):
    query = select(Exam).where(Exam.id == exam_id)
    exam = await db.scalar(query.with_for_update() if lock else query)
    if exam is None:
        raise invalid("exam_not_found", "Imtihon topilmadi", 404)
    return exam


async def attempted(db, exam):
    return bool(await db.scalar(select(ExamAttempt.id).where(ExamAttempt.exam_id == exam.id).limit(1)))


def require_editable(locked):
    if locked:
        raise invalid("exam_locked", "Birinchi urinishdan keyin faqat matn va sanalarni o'zgartirish mumkin")


def require_binding(attempt, auth):
    if attempt.device_id != auth.session.device_id or attempt.session_id != auth.session.id:
        raise invalid("exam_attempt_bound", "Urinishni uni boshlagan qurilma va sessiyada davom ettiring", 403)


async def load_attempt(db, attempt_id, *, lock=False):
    query = select(ExamAttempt).where(ExamAttempt.id == attempt_id)
    attempt = await db.scalar(query.with_for_update() if lock else query)
    if attempt is None:
        raise invalid("attempt_not_found", "Urinish topilmadi", 404)
    return attempt


async def student_attempt(db, attempt_id, auth):
    attempt = await load_attempt(db, attempt_id, lock=True)
    if attempt.student_id != auth.user.id:
        raise invalid("attempt_not_found", "Urinish topilmadi", 404)
    exam = await load_exam(db, attempt.exam_id)
    await enrolled(db, auth.user.id, exam.course_id)
    require_binding(attempt, auth)
    await expire(db, attempt, exam, at=now())
    return attempt, exam


async def start(db, exam_id, auth, *, camera_consent=False):
    # Serialize starts across courses for a student and against the teacher's exam edits.
    # https://docs.sqlalchemy.org/en/20/core/selectable.html#sqlalchemy.sql.expression.Select.with_for_update
    await db.scalar(select(User.id).where(User.id == auth.user.id).with_for_update())
    exam = await load_exam(db, exam_id, lock=True)
    await enrolled(db, auth.user.id, exam.course_id)
    active = await db.scalar(select(ExamAttempt).where(
        ExamAttempt.student_id == auth.user.id, ExamAttempt.status == "in_progress",
    ).with_for_update())
    at = now()
    if active:
        other = exam if active.exam_id == exam.id else await load_exam(db, active.exam_id)
        if await expire(db, active, other, at=at):
            await db.flush()
        elif active.exam_id == exam.id:
            require_binding(active, auth)
            return active, exam
        else:
            raise invalid("another_exam_active", "Avval davom etayotgan imtihonni yakunlang")
    if not exam.opens_at <= at < exam.closes_at or not exam.questions:
        if active:
            await db.commit()
        raise invalid("exam_unavailable", "Imtihon hozir ochiq emas")
    count = await db.scalar(select(func.count()).select_from(ExamAttempt).where(
        ExamAttempt.exam_id == exam.id, ExamAttempt.student_id == auth.user.id,
    ))
    if count >= exam.max_attempts:
        if active:
            await db.commit()
        raise invalid("exam_attempts_exhausted", "Imtihon urinishlari tugagan")

    if exam.proctoring_enabled and not camera_consent:
        if active:
            await db.commit()
        raise invalid("exam_camera_consent_required", "Imtihonni boshlash uchun kamera nazoratiga rozilik bering", 403)
    rng = random.SystemRandom()
    question_ids = [str(question.id) for question in exam.questions]
    if exam.shuffle_questions:
        rng.shuffle(question_ids)
    order = {"questions": question_ids}
    for question in exam.questions:
        options = [str(option.id) for option in question.options]
        if exam.shuffle_options:
            rng.shuffle(options)
        order[str(question.id)] = options
    attempt = ExamAttempt(
        exam_id=exam.id, student_id=auth.user.id, session_id=auth.session.id, device_id=auth.session.device_id,
        number=count + 1, status="in_progress", started_at=at,
        camera_consent_at=at if exam.proctoring_enabled else None,
        deadline_at=min(at + timedelta(minutes=exam.duration_minutes), exam.closes_at), order=order,
    )
    db.add(attempt)
    await db.flush()
    log_event(db, AuditEvent.EXAM_STARTED, user_id=auth.user.id, course_id=exam.course_id,
              exam_id=exam.id, attempt_id=attempt.id)
    if attempt.camera_consent_at:
        log_event(db, AuditEvent.EXAM_CAMERA_CONSENT, user_id=auth.user.id, course_id=exam.course_id,
                  exam_id=exam.id, attempt_id=attempt.id)
    return attempt, exam


async def answers_for(db, attempt):
    return {answer.question_id: answer for answer in await db.scalars(
        select(ExamAnswer).where(ExamAnswer.attempt_id == attempt.id)
    )}


def find_question(exam, question_id) -> ExamQuestion:
    for question in exam.questions:
        if question.id == question_id:
            return question
    raise invalid("question_not_found", "Savol topilmadi", 404)


async def finish(db, attempt, exam, at, *, expired=False):
    answers = await answers_for(db, attempt)
    for question in exam.questions:
        answer = answers.get(question.id)
        if answer is None:
            continue
        if question.kind == "short_text":
            if not (answer.text or "").strip():
                answer.points = 0
        else:
            expected = {str(option.id) for option in question.options if option.is_correct}
            answer.points = question.points if set(answer.option_ids) == expected else 0
    attempt.submitted_at = at
    award_score(attempt, exam, answers, final_status="expired" if expired else "submitted")
    log_event(db, AuditEvent.EXAM_EXPIRED if expired else AuditEvent.EXAM_SUBMITTED,
              user_id=attempt.student_id, course_id=exam.course_id, exam_id=exam.id, attempt_id=attempt.id)


def award_score(attempt, exam, answers, *, final_status):
    pending = any(answer.points is None for answer in answers.values())
    attempt.score = None if pending else round(100 * sum(answer.points for answer in answers.values()) /
                                                sum(question.points for question in exam.questions), 2)
    attempt.status = "graded" if not pending and final_status != "expired" else final_status


async def expire(db, attempt, exam, *, at):
    if attempt.status != "in_progress" or at < attempt.deadline_at:
        return False
    await finish(db, attempt, exam, attempt.deadline_at, expired=True)
    return True


async def save_answer(db, attempt, exam, question_id, body):
    if attempt.status != "in_progress" or await expire(db, attempt, exam, at=now()):
        await db.commit()
        raise invalid("exam_attempt_closed", "Urinish yakunlangan. Javobni saqlab bo'lmaydi")
    question = find_question(exam, question_id)
    options = set(map(str, body.option_ids))
    if (len(options) != len(body.option_ids)
            or not options <= set(attempt.order[str(question_id)])
            or question.kind == "single_choice" and len(options) > 1
            or question.kind == "short_text" and options
            or question.kind != "short_text" and body.text is not None):
        raise invalid("invalid_exam_answer", "Javob savol turiga mos kelmadi", 422)
    answer = await db.get(ExamAnswer, (attempt.id, question_id))
    if answer is None:
        answer = ExamAnswer(attempt_id=attempt.id, question_id=question_id, revision=0)
        db.add(answer)
    if body.revision > answer.revision:
        answer.revision = body.revision
        answer.option_ids = sorted(options)
        answer.text = body.text
    return answer.revision


def attempt_summary(attempt):
    return {field: getattr(attempt, field) for field in (
        "id", "exam_id", "number", "status", "started_at", "deadline_at", "submitted_at",
    )}


async def student_view(db, attempt, exam, *, include_questions):
    data = {**attempt_summary(attempt), "server_now": now(), "proctoring_enabled": exam.proctoring_enabled}
    if include_questions and attempt.status == "in_progress":
        questions = {str(question.id): question for question in exam.questions}
        answers = await answers_for(db, attempt)
        data["questions"] = []
        for question_id in attempt.order["questions"]:
            question = questions[question_id]
            options = {str(option.id): option.text for option in question.options}
            answer = answers.get(question.id)
            data["questions"].append({
                "id": question.id, "prompt": question.prompt, "kind": question.kind, "points": question.points,
                "options": [{"id": key, "text": options[key]} for key in attempt.order[question_id]],
                "answer": {"revision": answer.revision, "text": answer.text, "option_ids": answer.option_ids}
                if answer else None,
            })
    results_allowed = (attempt.status != "in_progress" and exam.show_results != "never"
                       and (exam.show_results == "after_submit" or now() >= exam.closes_at))
    if results_allowed and attempt.score is not None:
        data.update(
            score=attempt.score, passed=attempt.score >= exam.pass_score_percent,
            correct_options={str(question.id): [option.id for option in question.options if option.is_correct]
                             for question in exam.questions if question.kind != "short_text"},
        )
    return data
