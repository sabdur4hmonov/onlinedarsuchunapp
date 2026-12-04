"""Store exam proctoring settings, consent and aggregate events."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "c1d3a7c0e003"
down_revision = "c1d3a7c0e002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("exams", sa.Column("proctoring_enabled", sa.Boolean(), nullable=False, server_default=sa.false()))
    op.add_column("exam_attempts", sa.Column("camera_consent_at", sa.DateTime(timezone=True)))
    op.create_table(
        "exam_proctoring_events",
        sa.Column("attempt_id", sa.Uuid(), sa.ForeignKey("exam_attempts.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("event_type", sa.String(32), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("duration_ms", sa.Integer(), nullable=False),
        sa.Column("details", JSONB(), nullable=False),
    )
    op.create_index("ix_proctoring_attempt_timeline", "exam_proctoring_events", ["attempt_id", "started_at"])


def downgrade() -> None:
    op.drop_table("exam_proctoring_events")
    op.drop_column("exam_attempts", "camera_consent_at")
    op.drop_column("exams", "proctoring_enabled")
