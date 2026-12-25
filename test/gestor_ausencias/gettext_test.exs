defmodule GestorAusencias.GettextTest do
  use ExUnit.Case, async: true

  alias Expo.Message.{Plural, Singular}

  @domains ~w(default errors config)

  # Every text of a domain, from the list that `mix gettext.extract` writes, with its
  # Spanish translations: one, or one for each plural form.
  defp texts(domain) do
    spanish =
      for message <- messages("priv/gettext/es/LC_MESSAGES/#{domain}.po"), into: %{} do
        {key(message), message}
      end

    for message <- messages("priv/gettext/#{domain}.pot") do
      {message, translations(spanish[key(message)])}
    end
  end

  defp messages(path), do: Expo.PO.parse_file!(path).messages

  defp key(message), do: {message.msgctxt, message.msgid}

  defp translations(nil), do: []

  defp translations(message) do
    # A fuzzy translation is a guess by `mix gettext.merge`: nobody has checked it.
    case {Expo.Message.has_flag?(message, "fuzzy"), message} do
      {true, _message} -> []
      {false, %Singular{msgstr: text}} -> [IO.iodata_to_binary(text)]
      {false, %Plural{msgstr: forms}} -> for {_n, text} <- forms, do: IO.iodata_to_binary(text)
    end
  end

  defp placeholders(text),
    do: ~r/%{\w+}/ |> Regex.scan(text) |> List.flatten() |> Enum.uniq() |> Enum.sort()

  for domain <- @domains do
    test "every text in #{domain} has a Spanish translation" do
      missing =
        for {message, translations} <- texts(unquote(domain)),
            translations == [] or "" in translations,
            do: IO.iodata_to_binary(message.msgid)

      assert missing == []
    end

    test "the Spanish texts in #{domain} fill the same gaps as the English ones" do
      wrong =
        for {message, translations} <- texts(unquote(domain)),
            english = IO.iodata_to_binary(Map.get(message, :msgid_plural) || message.msgid),
            # The form for several has them all; the one for a single day says "1".
            translation = List.last(translations),
            placeholders(translation) != placeholders(english),
            do: {english, translation}

      assert wrong == []
    end
  end

  test "the names in the configuration are in the list of texts to translate" do
    config = Application.fetch_env!(:gestor_ausencias, GestorAusencias.TimeOff)
    types = for {_type, rules} <- config[:absence_types], do: rules[:label]
    holidays = for {_date, name} <- config[:holidays], do: name

    listed = for message <- messages("priv/gettext/config.pot"), do: to_string(message.msgid)

    assert Enum.uniq(types ++ holidays) -- listed == []
  end
end
