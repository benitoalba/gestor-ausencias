# Demo data: one manager, five employees and a few requests in every state.
#
#     mix run priv/repo/seeds.exs      (also runs as part of `mix ecto.setup`)
#
# The data itself is defined in GestorAusencias.Demo. Dates are relative to
# today, so the demo always has recent and upcoming absences.

alias GestorAusencias.Demo

case Demo.seed() do
  :created ->
    IO.puts("""
    Demo data created. Log in at http://localhost:4000 with password #{Demo.password()}:
      #{Demo.manager().email} (responsable)
      #{Enum.map_join(Demo.employees(), ", ", & &1.email)}
    """)

  :exists ->
    IO.puts("Demo data already exists. Run `mix ecto.reset` to start from scratch.")
end
