defmodule GestorAusencias.Repo.Migrations.CreateTimeOffRequests do
  use Ecto.Migration

  def change do
    # btree_gist lets an exclusion constraint compare user_id (=) and date
    # ranges (&&) in the same index. It ships with PostgreSQL.
    execute "CREATE EXTENSION IF NOT EXISTS btree_gist", ""

    create table(:time_off_requests) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :type, :string, null: false
      add :start_date, :date, null: false
      add :end_date, :date, null: false
      add :working_days, :integer, null: false
      add :status, :string, null: false, default: "pending"
      add :employee_comment, :text
      add :manager_comment, :text
      add :reviewed_by_id, references(:users, on_delete: :nilify_all)
      add :reviewed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:time_off_requests, [:user_id, :start_date])
    create index(:time_off_requests, [:status])

    create constraint(:time_off_requests, :end_date_not_before_start_date,
             check: "end_date >= start_date"
           )

    create constraint(:time_off_requests, :working_days_positive, check: "working_days > 0")

    # The database itself refuses two active (pending or approved) requests
    # of the same user whose dates overlap, even if they arrive at the same
    # moment and both pass the changeset check.
    execute(
      """
      ALTER TABLE time_off_requests
        ADD CONSTRAINT time_off_requests_no_overlap
        EXCLUDE USING gist (
          user_id WITH =,
          daterange(start_date, end_date, '[]') WITH &&
        ) WHERE (status IN ('pending', 'approved'))
      """,
      "ALTER TABLE time_off_requests DROP CONSTRAINT time_off_requests_no_overlap"
    )
  end
end
