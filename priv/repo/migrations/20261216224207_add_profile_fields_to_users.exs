defmodule GestorAusencias.Repo.Migrations.AddProfileFieldsToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :name, :string
      add :role, :string, null: false, default: "employee"
      add :manager_id, references(:users, on_delete: :nilify_all)
    end

    create index(:users, [:manager_id])
  end
end
