defmodule GestorAusencias.Accounts.UserNotifier do
  @moduledoc "The emails about a user's account, in the language of the page that sends them."
  use Gettext, backend: GestorAusencias.Gettext

  import Swoosh.Email

  alias GestorAusencias.Mailer
  alias GestorAusencias.Accounts.User

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver_link(user, url,
      subject: gettext("Confirm your new email"),
      intro: gettext("To change your email, open this link:"),
      note: gettext("If you didn't ask for this change, ignore this message.")
    )
  end

  @doc """
  Deliver instructions to log in with a magic link.
  """
  def deliver_login_instructions(user, url) do
    case user do
      %User{confirmed_at: nil} -> deliver_confirmation_instructions(user, url)
      _ -> deliver_magic_link_instructions(user, url)
    end
  end

  defp deliver_magic_link_instructions(user, url) do
    deliver_link(user, url,
      subject: gettext("Your log-in link"),
      intro: gettext("To log in to your account, open this link:"),
      note: gettext("If you didn't ask for this email, ignore it.")
    )
  end

  defp deliver_confirmation_instructions(user, url) do
    deliver_link(user, url,
      subject: gettext("Confirm your account"),
      intro: gettext("To confirm your account, open this link:"),
      note: gettext("If you weren't expecting this email, ignore it.")
    )
  end

  defp deliver_link(user, url, subject: subject, intro: intro, note: note) do
    deliver(user.email, subject, """

    ==============================

    #{gettext("Hello, %{email}:", email: user.email)}

    #{intro}

    #{url}

    #{note}

    ==============================
    """)
  end

  # Delivers the email using the application mailer.
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"Leavebird", "no-reply@example.com"})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end
end
