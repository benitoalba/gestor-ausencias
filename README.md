<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.png">
  <img src="docs/logo.png" alt="Logotipo: un calendario, una persona y un fénix" width="120">
</picture>

# Gestor de ausencias

[![CI](https://github.com/benitoalba/gestor-ausencias/actions/workflows/ci.yml/badge.svg)](https://github.com/benitoalba/gestor-ausencias/actions/workflows/ci.yml)

Aplicación web para pedir y aprobar vacaciones y ausencias en un equipo pequeño.
Hecha con Elixir, Phoenix LiveView y PostgreSQL.

**Demo en vivo: <https://gestor-ausencias.fly.dev>.** Entra con un clic con
cualquiera de las cuentas de demostración. Todos los visitantes comparten esas
cuentas y los datos vuelven al estado inicial cada día. Si nadie la ha usado en un
rato, la primera carga tarda unos segundos mientras arranca el servidor.

*[English version below](#english)*

![Cuadrante del equipo](docs/screenshots/cuadrante.png)

## Qué hace

- **Mis ausencias.** Cada persona ve los días que le quedan en el año (de 23 de
  vacaciones y 2 de asuntos propios) y cuánto falta para su próxima ausencia. Al pedir
  una, ve cuántos días laborables ocupa antes de enviarla. Puede cancelar las que
  siguen pendientes.
- **Días laborables.** No cuentan los fines de semana ni los festivos nacionales de
  España. Los festivos y los tipos de ausencia se configuran en `config/config.exs`.
- **Validaciones.** La fecha de fin no puede ser anterior a la de inicio, no se piden
  días pasados, una solicitud no puede solaparse con otra pendiente o aprobada, no
  se puede pedir más saldo del que queda y cada tipo tiene un máximo de días seguidos
  (15 para vacaciones). Los mensajes de error están en español.
- **Aprobaciones.** La persona responsable del equipo aprueba o rechaza cada solicitud.
  Para rechazar tiene que escribir el motivo. Ve el saldo que le quedaría al empleado
  y, si otras personas del equipo faltan esos días, un aviso con un calendario pequeño
  de esas semanas. Desde *Últimas decisiones* puede deshacer una decisión mientras la
  ausencia no haya empezado: la solicitud vuelve a estar pendiente.
- **Cuadrante del equipo.** Calendario mensual con las ausencias de todo el equipo,
  filtrable por persona y por tipo. Se actualiza en directo (Phoenix PubSub): cuando
  alguien pide o se aprueba una ausencia, cambia en todas las pantallas abiertas sin
  recargar. Debajo, quién está fuera hoy y en las próximas dos semanas.
- **Exportar a CSV.** El botón *Exportar* del cuadrante descarga las ausencias del
  mes, con los filtros aplicados, en un CSV que Excel en español abre bien
  (separador `;`, UTF-8 con BOM y fechas dd/mm/aaaa). Incluye los días laborables de
  cada ausencia y los que caen dentro de ese mes.
- **API JSON.** `GET /api/time_off_requests` con token de tipo *Bearer* que cada
  persona crea en Ajustes. Un empleado ve sus solicitudes; un responsable, las de
  su equipo.
- **Acceso.** Inicio de sesión con contraseña o con enlace mágico por correo
  (`phx.gen.auth`). No hay registro público: las cuentas las crea Recursos Humanos.
- **Tema claro y oscuro.** Sigue el ajuste del sistema; el botón de la cabecera lo
  cambia y lo recuerda. En los dos temas, textos y controles cumplen el contraste
  AA de WCAG.
- **En el móvil.** La navegación pasa a una barra en la parte de abajo y el cuadrante
  se abre en el día de hoy.

| Mis ausencias | Aprobaciones |
| --- | --- |
| ![Mis ausencias](docs/screenshots/mis-ausencias.png) | ![Aprobaciones](docs/screenshots/aprobaciones.png) |
| **Tema oscuro** | **Inicio de sesión** |
| ![Cuadrante en tema oscuro](docs/screenshots/cuadrante-oscuro.png) | ![Inicio de sesión con las cuentas de demostración](docs/screenshots/login.png) |

## Por qué

Es un proyecto de portfolio para aprender Elixir y Phoenix con un problema real
de recursos humanos: reglas de negocio con fechas, permisos por rol, datos que
tienen que ser coherentes aunque dos personas actúen a la vez, y una interfaz que
se actualiza sola.

## Cómo ejecutarlo

Necesitas Elixir 1.17 o posterior (probado con Elixir 1.20 y Erlang/OTP 29) y
PostgreSQL 14 o posterior.

```bash
git clone https://github.com/benitoalba/gestor-ausencias.git
cd gestor-ausencias
mix setup        # dependencias, base de datos, migraciones y datos de demostración
mix phx.server
```

Abre <http://localhost:4000>. La contraseña de la base de datos se lee de la
variable de entorno `PGPASSWORD` (por defecto, `postgres`).

### Cuentas de demostración

Todas usan la contraseña `vacaciones2027`. En desarrollo y en la demo, la página de
inicio de sesión las muestra con un botón para entrar con un clic.

| Cuenta | Rol |
| --- | --- |
| `laura@example.com` | Responsable del equipo |
| `ana@example.com`, `carlos@example.com`, `lucia@example.com`, `javier@example.com`, `marta@example.com` | Empleados |

Los datos de demostración se crean con fechas relativas a hoy, así que siempre hay
ausencias recientes, próximas y pendientes. Para empezar de cero: `mix ecto.reset`.

Para ver las actualizaciones en directo, abre el cuadrante en una ventana como
Laura y aprueba una solicitud desde otra.

### API

Crea un token en **Ajustes → Acceso a la API** y úsalo así:

```bash
curl -H "Authorization: Bearer TU_TOKEN" \
  "http://localhost:4000/api/time_off_requests?status=approved&year=2027"
```

```json
{
  "data": [
    {
      "id": 4,
      "type": "vacaciones",
      "type_label": "Vacaciones",
      "start_date": "2027-02-01",
      "end_date": "2027-02-05",
      "working_days": 5,
      "status": "approved",
      "employee": { "id": 2, "name": "Ana Ruiz" },
      "employee_comment": null,
      "manager_comment": "¡Que lo disfrutes!",
      "reviewed_at": "2026-12-17T17:01:09Z",
      "requested_at": "2026-11-02T10:12:44Z"
    }
  ]
}
```

Filtros opcionales: `status` (`pending`, `approved`, `rejected`, `cancelled`) y
`year`. `GET /api/time_off_requests/:id` devuelve una sola solicitud, o 404 si no
existe o no tienes acceso. Sin token válido, la respuesta es 401.

## Tests

```bash
mix test         # 279 tests: 1 doctest y 278 tests
mix precommit    # compila sin avisos, formatea el código y pasa los tests
```

GitHub Actions hace las mismas comprobaciones en cada push y en cada pull request
([`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

Cubren el cálculo de días laborables y saldos, todas las validaciones, los permisos
(un responsable solo revisa a su equipo), las tres pantallas en LiveView, incluidas
las actualizaciones en directo, la API, la exportación a CSV y el modo demo.

## Despliegue

La demo corre en [Fly.io](https://fly.io), en una máquina pequeña en Frankfurt que
se para cuando nadie la usa, con la base de datos en [Neon](https://neon.com). Las
dos están en sus planes gratuitos. La configuración está en [`fly.toml`](fly.toml) y
el [`Dockerfile`](Dockerfile) sale de `mix phx.gen.release --docker`.

Con la variable `DEMO_MODE=true`, la aplicación funciona como demo pública:

- La página de inicio de sesión muestra las cuentas con un botón para entrar con un
  clic.
- No se envían correos, así que no hay enlace mágico.
- Nadie puede cambiar el correo ni la contraseña de las cuentas.
- Los datos se reinician una vez al día (`GestorAusencias.Demo.DailyReset`).
- Una pestaña que lleva 5 minutos en segundo plano se desconecta, para que el
  servidor y la base de datos puedan pararse.

Para desplegar tu propia copia, cambia `app` y `PHX_HOST` en `fly.toml` y ejecuta:

```bash
fly apps create NOMBRE_DE_TU_APP
fly secrets set SECRET_KEY_BASE=$(mix phx.gen.secret)
fly secrets set DATABASE_URL="postgresql://...?sslmode=require"
fly deploy --ha=false
```

Las migraciones se ejecutan solas en cada despliegue (`release_command` en
`fly.toml`). Si la dirección de la base de datos lleva `sslmode=require`, la conexión
usa SSL.

## Decisiones de diseño

- **Dos capas contra solapes.** El changeset da un mensaje claro ("se solapa con tu
  solicitud del 01/02/2027 al 05/02/2027"). Además, una restricción de exclusión de
  PostgreSQL (`EXCLUDE USING gist ... daterange WITH &&`) impide guardar dos
  ausencias solapadas aunque lleguen a la vez.
- **Una sola decisión.** Aprobar, rechazar y cancelar bloquean la solicitud
  (`SELECT ... FOR UPDATE`) mientras la cambian: si llegan dos a la vez, solo cuenta
  la primera. Pedir bloquea al usuario, para que dos solicitudes simultáneas no
  superen el saldo. Hay pruebas con conexiones reales a la base de datos.
- **Deshacer no es solo cambiar el estado.** Una solicitud rechazada devuelve sus días,
  y el empleado puede haber pedido otros después. Por eso, al deshacer un rechazo se
  bloquea al empleado y se comprueban otra vez los solapes y el saldo.
- **Los días se guardan al pedir.** Cada solicitud guarda sus días laborables. Si
  cambia la lista de festivos, las solicitudes antiguas no cambian.
- **Permisos en el contexto.** Todas las funciones de `GestorAusencias.TimeOff`
  reciben el `Scope` del usuario. Las consultas filtran por él, así que una pantalla
  o la API no pueden ver datos de otro equipo por error. La API responde 404, no 403,
  para no revelar qué solicitudes existen.
- **Tiempo inyectable.** Las validaciones reciben `today:` como opción, así los tests
  usan una fecha fija y no fallan según el día en que se ejecutan.
- **Lógica pura aparte.** `WorkingDays` y `Balance` son funciones puras sin base de
  datos, fáciles de probar y de reutilizar.

## Estructura

```
lib/gestor_ausencias/time_off.ex              contexto: solicitudes, revisiones, PubSub
lib/gestor_ausencias/time_off/request.ex      esquema y validaciones
lib/gestor_ausencias/time_off/working_days.ex días laborables y festivos
lib/gestor_ausencias/time_off/balance.ex      saldo por tipo y año
lib/gestor_ausencias_web/live/                pantallas LiveView
lib/gestor_ausencias_web/controllers/api/     API JSON
lib/gestor_ausencias_web/calendar_csv.ex      exportación del cuadrante a CSV
lib/gestor_ausencias/demo.ex                  cuentas y datos de demostración
```

## Límites y siguientes pasos

- Solo festivos nacionales, y solo de 2026 y 2027: hay que añadir cada año en la
  configuración, y hasta entonces no se pueden pedir ausencias para ese año. Faltan
  los autonómicos y locales.
- Las cuentas se crean con los datos de demostración o desde IEx; falta una pantalla
  de administración para Recursos Humanos.
- No hay medios días, ni días que pasen al año siguiente, ni días extra por
  antigüedad.
- Ideas: avisos por correo al aprobar o rechazar.

---

<a id="english"></a>

# Time-off manager (English)

A web app for a small team to request and approve vacation and other absences.
Built with Elixir, Phoenix LiveView and PostgreSQL. The interface is in Spanish.

**Live demo: <https://gestor-ausencias.fly.dev>.** Sign in with one click as any
of the demo accounts. Every visitor shares those accounts, and the data goes back
to its starting state every day. If nobody has used it for a while, the first page
takes a few seconds while the server starts.

## Features

- **My absences** (*Mis ausencias*): the days left this year (of 23 vacation days and
  2 personal days), how long until your next absence, a request form that shows how many working days the request uses before
  you send it, and a list of your requests. Pending requests can be cancelled.
- **Working days** skip weekends and Spanish national holidays. Holidays and absence
  types are set in `config/config.exs`.
- **Validation**: end date not before start date, no past dates, no overlap with
  another pending or approved request, enough balance left, and a maximum number of
  consecutive days per type. Error messages are in Spanish.
- **Approvals** (*Aprobaciones*): the team manager approves or rejects each request.
  A rejection needs a reason. The manager sees the balance left after the request and,
  when teammates are away on those days, a warning with a small calendar of those weeks.
  A decision can be undone until the absence starts: the request is pending again.
- **Team calendar** (*Cuadrante*): a monthly view of the whole team, filterable by
  person and type. It updates live over Phoenix PubSub when someone requests or
  gets an approval. Below it, who is away today and in the next two weeks.
- **CSV export**: the *Exportar* button on the calendar downloads the month's
  absences, with the current filters, as a CSV that Excel in Spanish opens correctly
  (`;` separator, UTF-8 with a BOM, dd/mm/yyyy dates). It lists each absence's
  working days and how many of them fall in that month.
- **JSON API**: `GET /api/time_off_requests` with a bearer token each user creates
  in Settings. Employees see their own requests; managers see their team's.
- **Sign-in** with a password or an emailed magic link (`phx.gen.auth`). There is no
  public sign-up: HR creates the accounts.
- **Light and dark themes**: follows the system setting; the header button switches
  and remembers it. Text and controls meet WCAG AA contrast in both themes.
- **On phones** the navigation moves to a bottom tab bar, and the calendar opens on
  today.

## Running it

You need Elixir 1.17 or later (tested with Elixir 1.20 and Erlang/OTP 29) and
PostgreSQL 14 or later.

```bash
git clone https://github.com/benitoalba/gestor-ausencias.git
cd gestor-ausencias
mix setup        # deps, database, migrations and demo data
mix phx.server
```

Open <http://localhost:4000>. The database password comes from the `PGPASSWORD`
environment variable (default `postgres`). Demo accounts all use the password
`vacaciones2027`: `laura@example.com` is the manager; `ana@`, `carlos@`, `lucia@`,
`javier@` and `marta@example.com` are employees. In development and in the live
demo the login page lists them with a one-click sign-in button. Demo dates are
relative to today; `mix ecto.reset` starts over.

## Tests

`mix test` runs 279 tests (1 doctest and 278 tests): working days and balances,
every validation rule, permissions, the three LiveView screens including live
updates, the API, the CSV export and the demo mode. `mix precommit` also checks for
compiler warnings and formatting. GitHub Actions runs the same checks on every push
and pull request.

## Deployment

The demo runs on [Fly.io](https://fly.io), on one small machine in Frankfurt that
stops when nobody is using it, with the database on [Neon](https://neon.com). Both
are on their free plans. The settings are in [`fly.toml`](fly.toml), and the
[`Dockerfile`](Dockerfile) comes from `mix phx.gen.release --docker`.

With `DEMO_MODE=true` the app runs as a public demo: the login page lists the
accounts with one-click sign-in, no email is sent (so there is no magic link), the
accounts' email and password cannot be changed, and the data is reset once a day
(`GestorAusencias.Demo.DailyReset`). A browser tab left in the background for
5 minutes disconnects so the server and the database can stop.

To deploy your own copy, change `app` and `PHX_HOST` in `fly.toml`, then run:

```bash
fly apps create YOUR_APP_NAME
fly secrets set SECRET_KEY_BASE=$(mix phx.gen.secret)
fly secrets set DATABASE_URL="postgresql://...?sslmode=require"
fly deploy --ha=false
```

Migrations run on every deploy (`release_command` in `fly.toml`). When the database
URL has `sslmode=require`, the connection uses SSL.

## Design notes

- **Two guards against overlaps**: the changeset gives a clear message, and a
  PostgreSQL exclusion constraint on a `daterange` rejects overlapping rows even
  when two requests arrive at the same time.
- **One decision per request**: approving, rejecting and cancelling lock the request
  (`SELECT ... FOR UPDATE`) while they change it, so of two at the same moment only
  the first counts. Creating a request locks the user, so two sent at once can't
  exceed the balance. Both are tested on real database connections.
- **Undoing is more than changing the status**: a rejected request gave its days back,
  and the employee may have asked for others since. So undoing a rejection locks the
  employee and checks overlaps and balance again.
- **Working days are stored** with each request, so changing the holiday list
  later does not rewrite history.
- **Authorization lives in the context**: every `TimeOff` function takes the
  user's `Scope` and filters by it. The API answers 404 rather than 403 so it does
  not reveal which requests exist.
- **Injectable time**: validations take a `today:` option, so tests use a fixed
  date.
- **Pure modules**: `WorkingDays` and `Balance` have no database access and are
  easy to test.

Limits: national holidays only, configured for 2026 and 2027 (absences can't be
requested for a year until its holidays are added); no HR admin screen; no half days,
carry-over or seniority days.
