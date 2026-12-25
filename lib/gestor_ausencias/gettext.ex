defmodule GestorAusencias.Gettext do
  @moduledoc """
  The app's texts, in English and Spanish.

  The code has the English text and `priv/gettext/es` has the Spanish one, in three
  files:

    * `default.po` - pages, messages and emails.
    * `errors.po` - validation errors, Ecto's and the app's.
    * `config.po` - the absence types and holidays named in `config/config.exs`.

  After adding or changing a text, run `mix gettext.extract --merge` and write its
  translation in `priv/gettext/es`. A test fails if one is missing.

  The backend is here and not in the web part because emails, validation errors
  and the configured names need it too. `GestorAusenciasWeb.Locale` chooses the
  language of each visitor.
  """
  use Gettext.Backend, otp_app: :gestor_ausencias
end
