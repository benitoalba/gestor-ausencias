defmodule GestorAusenciasWeb.LocaleController do
  @moduledoc "The header's language button: saves the choice and goes back to the same page."
  use GestorAusenciasWeb, :controller

  alias GestorAusenciasWeb.Locale

  @locales Locale.locales()

  def update(conn, %{"locale" => locale}) when locale in @locales do
    conn |> Locale.save(locale) |> redirect(to: return_path(conn))
  end

  # The page the button was on, with its filters. The browser says which in the
  # `referer` header; anything that isn't a page of this app is ignored.
  defp return_path(conn) do
    with [referer] <- get_req_header(conn, "referer"),
         %URI{host: host, path: "/" <> rest = path, query: query} when host == conn.host <-
           URI.parse(referer),
         false <- String.starts_with?(rest, ["/", "\\"]) do
      if query, do: path <> "?" <> query, else: path
    else
      _ -> ~p"/"
    end
  end
end
