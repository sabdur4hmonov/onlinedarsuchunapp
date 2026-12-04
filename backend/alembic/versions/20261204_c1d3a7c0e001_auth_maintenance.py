"""Add authentication maintenance and audit journal indexes."""

from alembic import op
import sqlalchemy as sa

revision = "c1d3a7c0e001"
down_revision = "316ac21fdd44"
branch_labels = None
depends_on = None

AUDIT_FIELDS = ("course_id", "lesson_id", "live_session_id", "student_id")


def upgrade() -> None:
    op.create_table(
        "used_binding_tokens",
        sa.Column("token_id", sa.String(32), primary_key=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_used_binding_tokens_expires_at", "used_binding_tokens", ["expires_at"])
    op.add_column("live_sessions", sa.Column("automatic_egress_retry", sa.Boolean(), nullable=False,
                                            server_default=sa.false()))
    # The journal compares text extracted with ->>.
    # https://www.postgresql.org/docs/current/indexes-expressional.html
    for field in AUDIT_FIELDS:
        op.create_index(f"ix_audit_details_{field}", "audit_logs", [sa.text(f"(details ->> '{field}')")])


def downgrade() -> None:
    for field in reversed(AUDIT_FIELDS):
        op.drop_index(f"ix_audit_details_{field}", table_name="audit_logs")
    op.drop_column("live_sessions", "automatic_egress_retry")
    op.drop_index("ix_used_binding_tokens_expires_at", table_name="used_binding_tokens")
    op.drop_table("used_binding_tokens")
