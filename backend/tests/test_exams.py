from datetime import UTC, datetime, timedelta

from sqlalchemy import select

from app.models import ExamAttempt
from tests.conftest import create_course_with_student, create_teacher, login_and_bind, register_student

STUDENT = "+998902223333"


async def setup_exam(client, db, *, visibility="after_submit", kinds=("single_choice", "short_text"), max_attempts=None,
                     proctoring=False):
    student = await register_student(client, STUDENT)
    teacher = await create_teacher(db)
    course = await create_course_with_student(db, teacher, student["id"])
    teacher_session = await login_and_bind(client, teacher.phone)
    session = await login_and_bind(client, STUDENT)
    for consent in ("camera", "data_processing"):
        response = await client.post("/consents", headers=session.headers(), json={"type": consent})
        assert response.status_code in (200, 201), response.text
    now = datetime.now(UTC)
    response = await client.post(f"/teacher/courses/{course.id}/exams", headers=teacher_session.headers(), json={
        "title": "Nazorat", "opens_at": (now - timedelta(minutes=1)).isoformat(),
        "closes_at": (now + timedelta(minutes=5)).isoformat(), "duration_minutes": 30,
        "show_results": visibility, "max_attempts": max_attempts, "proctoring_enabled": proctoring,
    })
    assert response.status_code == 201, response.text
    exam = response.json()
    for kind in kinds:
        choices = [{"text": "A", "is_correct": True}, {"text": "B", "is_correct": kind == "multiple_choice"},
                   {"text": "C", "is_correct": False}]
        response = await client.post(f"/teacher/exams/{exam['id']}/questions", headers=teacher_session.headers(), json={
            "kind": kind, "prompt": f"Savol {kind}", "points": 4, "options": choices if kind != "short_text" else [],
        })
        assert response.status_code == 201, response.text
        exam = response.json()
    return course, exam, session, teacher_session


async def start(client, exam, session):
    response = await client.post(f"/exams/{exam['id']}/start", headers=session.headers())
    assert response.status_code == 200, response.text
    return response.json()


async def save(client, attempt, question, session, revision, **answer):
    return await client.put(f"/exam-attempts/{attempt['id']}/answers/{question['id']}", headers=session.headers(), json={
        "revision": revision, **answer,
    })


async def test_exam_autosave_manual_grading_and_correct_answer_gate(client, db):
    _, exam, session, teacher = await setup_exam(client, db, kinds=("single_choice", "multiple_choice", "short_text"))
    attempt = await start(client, exam, session)
    assert datetime.fromisoformat(attempt["deadline_at"]) == datetime.fromisoformat(exam["closes_at"])
    assert "is_correct" not in str(attempt) and "correct_options" not in attempt
    assert (await start(client, exam, session))["id"] == attempt["id"]
    q1, q2, q3 = exam["questions"]
    assert (await save(client, attempt, q1, session, 2, option_ids=[q1["options"][0]["id"]])).status_code == 200
    old = await save(client, attempt, q1, session, 1, option_ids=[q1["options"][1]["id"]])
    assert old.json() == {"revision": 2}
    assert (await save(client, attempt, q2, session, 1, option_ids=[q2["options"][0]["id"]])).status_code == 200
    assert (await save(client, attempt, q3, session, 1, text="Javob")).status_code == 200

    base = f"/exam-attempts/{attempt['id']}"
    result = (await client.post(base + "/submit", headers=session.headers())).json()
    assert result["status"] == "submitted" and "score" not in result and "correct_options" not in result
    res = await client.put(f"/teacher/exams/{exam['id']}/attempts/{attempt['id']}/grades/{q3['id']}",
                           headers=teacher.headers(), json={"points": 4})
    assert res.status_code == 200, res.text
    result = (await client.get(base + "/result", headers=session.headers())).json()
    assert result["status"] == "graded" and result["score"] == 66.67 and result["passed"]
    assert len(result["correct_options"][q2["id"]]) == 2
    exported = await client.get(f"/teacher/exams/{exam['id']}/attempts/export", headers=teacher.headers())
    assert exported.status_code == 200 and "66.67" in exported.text
    assert (await client.delete(f"/teacher/exams/{exam['id']}", headers=teacher.headers())).status_code == 409
    denied = await client.post(f"/exams/{exam['id']}/start", headers=session.headers())
    assert denied.status_code == 409 and denied.json()["detail"]["code"] == "exam_attempts_exhausted"


async def test_exam_deadline_expires_with_last_saved_answers(client, db, monkeypatch):
    _, exam, session, _ = await setup_exam(client, db, kinds=("single_choice",), visibility="after_close")
    attempt = await start(client, exam, session)
    question = exam["questions"][0]
    assert (await save(client, attempt, question, session, 1, option_ids=[question["options"][0]["id"]])).status_code == 200
    from app.services import exam_service
    monkeypatch.setattr(exam_service, "now", lambda: datetime.fromisoformat(attempt["deadline_at"]))
    response = await save(client, attempt, question, session, 2, option_ids=[question["options"][1]["id"]])
    assert response.status_code == 409
    stored = await db.scalar(select(ExamAttempt))
    assert stored.status == "expired" and stored.score == 100


async def test_exam_attempt_bound_to_device_and_session(client, db):
    _, exam, session, _ = await setup_exam(client, db, kinds=("single_choice",))
    attempt = await start(client, exam, session)
    other_device = await login_and_bind(client, STUDENT)
    denied = await client.get(f"/exam-attempts/{attempt['id']}", headers=other_device.headers())
    assert denied.status_code == 403 and denied.json()["detail"]["code"] == "exam_attempt_bound"
    newer_session = await login_and_bind(client, STUDENT, session.device_id)
    denied = await client.get(f"/exam-attempts/{attempt['id']}", headers=newer_session.headers())
    assert denied.status_code == 403 and denied.json()["detail"]["code"] == "exam_attempt_bound"
