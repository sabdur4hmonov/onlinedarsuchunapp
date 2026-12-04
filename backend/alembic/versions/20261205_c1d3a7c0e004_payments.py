"""Add web checkout orders and provider transactions."""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects.postgresql import JSONB

revision = "c1d3a7c0e004"
down_revision = "c1d3a7c0e003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("courses", sa.Column("price_uzs", sa.Integer()))
    op.add_column("courses", sa.Column("fiscal_settings", JSONB()))
    op.create_table(
        "orders",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("student_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("course_id", sa.Uuid(), sa.ForeignKey("courses.id"), nullable=False),
        sa.Column("amount_tiyin", sa.BigInteger(), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("provider", sa.String(8), nullable=False),
        sa.Column("provider_transaction_id", sa.String(128)),
        sa.Column("fiscal_detail", JSONB()),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.func.now(), nullable=False),
        sa.Column("paid_at", sa.DateTime(timezone=True)),
    )
    op.create_index("ix_orders_student_id", "orders", ["student_id"])
    op.create_index("ix_orders_course_id", "orders", ["course_id"])
    op.create_index("uq_order_open_enrollment", "orders", ["student_id", "course_id"], unique=True,
                    postgresql_where=sa.text("status in ('created', 'pending')"))
    op.add_column("enrollments", sa.Column("paid_order_id", sa.Uuid()))
    op.create_foreign_key("fk_enrollments_paid_order", "enrollments", "orders", ["paid_order_id"], ["id"],
                          ondelete="SET NULL")
    op.create_table(
        "payment_transactions",
        sa.Column("id", sa.BigInteger(), sa.Identity(), primary_key=True),
        sa.Column("order_id", sa.Uuid(), sa.ForeignKey("orders.id"), nullable=False),
        sa.Column("provider", sa.String(8), nullable=False),
        sa.Column("external_id", sa.String(128), nullable=False),
        sa.Column("amount_tiyin", sa.BigInteger(), nullable=False),
        sa.Column("state", sa.Integer(), nullable=False),
        sa.Column("reason", sa.Integer()),
        sa.Column("provider_time_ms", sa.BigInteger(), nullable=False),
        sa.Column("create_time_ms", sa.BigInteger(), nullable=False),
        sa.Column("perform_time_ms", sa.BigInteger(), nullable=False),
        sa.Column("cancel_time_ms", sa.BigInteger(), nullable=False),
        sa.UniqueConstraint("provider", "external_id", name="uq_payment_provider_external"),
    )
    op.create_index("ix_payment_transactions_order_id", "payment_transactions", ["order_id"])
    op.create_index("ix_payment_provider_time", "payment_transactions", ["provider", "provider_time_ms"])


def downgrade() -> None:
    op.drop_table("payment_transactions")
    op.drop_constraint("fk_enrollments_paid_order", "enrollments", type_="foreignkey")
    op.drop_column("enrollments", "paid_order_id")
    op.drop_table("orders")
    op.drop_column("courses", "fiscal_settings")
    op.drop_column("courses", "price_uzs")
