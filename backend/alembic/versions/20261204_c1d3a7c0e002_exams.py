"""Add exams, attempts and autosaved answers."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "c1d3a7c0e002"
down_revision = "c1d3a7c0e001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "exams",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("course_id", sa.Uuid(), sa.ForeignKey("courses.id", ondelete="CASCADE"), nullable=False),
        sa.Column("title", sa.String(255), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("opens_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("closes_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("duration_minutes", sa.Integer(), nullable=False),
        sa.Column("max_attempts", sa.Integer(), nullable=False),
        sa.Column("pass_score_percent", sa.Integer(), nullable=False),
        sa.Column("shuffle_questions", sa.Boolean(), nullable=False),
        sa.Column("shuffle_options", sa.Boolean(), nullable=False),
        sa.Column("show_results", sa.String(16), nullable=False),
    )
    op.create_table(
        "exam_questions",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("exam_id", sa.Uuid(), sa.ForeignKey("exams.id", ondelete="CASCADE"), nullable=False),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column("prompt", sa.Text(), nullable=False),
        sa.Column("kind", sa.String(16), nullable=False),
        sa.Column("points", sa.Integer(), nullable=False),
    )
    op.create_table(
        "exam_options",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("question_id", sa.Uuid(), sa.ForeignKey("exam_questions.id", ondelete="CASCADE"), nullable=False),
        sa.Column("position", sa.Integer(), nullable=False),
        sa.Column("text", sa.Text(), nullable=False),
        sa.Column("is_correct", sa.Boolean(), nullable=False),
    )
    op.create_table(
        "exam_attempts",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("exam_id", sa.Uuid(), sa.ForeignKey("exams.id", ondelete="CASCADE"), nullable=False),
        sa.Column("student_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("session_id", sa.Uuid(), nullable=False),
        sa.Column("device_id", sa.String(128), nullable=False),
        sa.Column("number", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("deadline_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("submitted_at", sa.DateTime(timezone=True)),
        sa.Column("score", sa.Float()),
        sa.Column("question_order", JSONB(), nullable=False),
        sa.UniqueConstraint("exam_id", "student_id", "number", name="uq_exam_attempt_number"),
    )
    op.create_index("uq_exam_attempt_active_student", "exam_attempts", ["student_id"], unique=True,
                    postgresql_where=sa.text("status = 'in_progress'"))
    op.create_table(
        "exam_answers",
        sa.Column("attempt_id", sa.Uuid(), sa.ForeignKey("exam_attempts.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("question_id", sa.Uuid(), sa.ForeignKey("exam_questions.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("revision", sa.Integer(), nullable=False),
        sa.Column("option_ids", JSONB(), nullable=False),
        sa.Column("text", sa.Text()),
        sa.Column("points", sa.Integer()),
    )
    for table, field in (("exams", "course_id"), ("exam_questions", "exam_id"), ("exam_options", "question_id"),
                         ("exam_attempts", "exam_id"), ("exam_attempts", "student_id"), ("exam_answers", "question_id")):
        op.create_index(f"ix_{table}_{field}", table, [field])


def downgrade() -> None:
    for table in ("exam_answers", "exam_attempts", "exam_options", "exam_questions", "exams"):
        op.drop_table(table)
