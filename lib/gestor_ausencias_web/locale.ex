defmodule GestorAusenciasWeb.Locale do
  @moduledoc """
  Chooses the language of each visitor: the one they picked with the header's
  button or, until they pick one, the one their browser asks for. English if the
  app doesn't have it.

  The choice is kept in a cookie of its own, because the session is emptied on
  every log in and log out. The session only carries the language from the page's
  request to its LiveView, which can't read cookies or headers.
  """
  import Plug.Conn

  @backend GestorAusencias.Gettext
  @locales Gettext.known_locales(@backend)
  @default "en"

  @cookie "_gestor_ausencias_web_locale"
  @cookie_options [max_age: 365 * 24 * 60 * 60, same_site: "Lax"]

  @doc "The languages the app has, as `en` and `es`."
  def locales, do: @locales

  @doc "The language of the page being drawn."
  def current, do: Gettext.get_locale(@backend)

  @doc "Plug for the pages: uses the visitor's choice or their browser's language."
  def fetch_locale(conn, _opts) do
    conn = fetch_cookies(conn)
    locale = known(conn.cookies[@cookie]) || accepted_locale(conn)
    Gettext.put_locale(@backend, locale)

    # Writing the session sends its cookie again, so only when it changes.
    if get_session(conn, :locale) == locale, do: conn, else: put_session(conn, :locale, locale)
  end

  @doc "Plug for the JSON API, which has no cookies: uses the `Accept-Language` header."
  def fetch_api_locale(conn, _opts) do
    Gettext.put_locale(@backend, accepted_locale(conn))
    conn
  end

  @doc "Remembers the language a visitor picked, for a year."
  def save(conn, locale) when locale in @locales do
    put_resp_cookie(conn, @cookie, locale, @cookie_options)
  end

  @doc "Gives a LiveView the language of the page it belongs to."
  def on_mount(:default, _params, session, socket) do
    Gettext.put_locale(@backend, known(session["locale"]) || @default)
    {:cont, socket}
  end

  defp known(locale), do: if(locale in @locales, do: locale)

  # "ca,es-ES;q=0.9,en;q=0.8" lists the reader's languages, each with how much
  # they prefer it (1 if it doesn't say). The first one the app has wins.
  defp accepted_locale(conn) do
    conn
    |> get_req_header("accept-language")
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&parse_language/1)
    |> Enum.filter(fn {_language, preference} -> preference > 0 end)
    |> Enum.sort_by(fn {_language, preference} -> preference end, :desc)
    |> Enum.find_value(@default, fn {language, _preference} -> known(language) end)
  end

  # "es-ES;q=0.9" is {"es", 0.9}: the app doesn't tell Spain's Spanish from Mexico's.
  defp parse_language(value) do
    [tag | params] = value |> String.downcase() |> String.split(";") |> Enum.map(&String.trim/1)
    {tag |> String.split("-") |> hd(), preference(params)}
  end

  defp preference(["q=" <> value | _]) do
    case Float.parse(value) do
      {number, _rest} -> number
      :error -> 0
    end
  end

  defp preference(_params), do: 1
end
