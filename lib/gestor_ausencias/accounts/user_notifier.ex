defmodule GestorAusencias.Accounts.UserNotifier do
  import Swoosh.Email

  alias GestorAusencias.Mailer
  alias GestorAusencias.Accounts.User

  # Delivers the email using the application mailer.
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"Gestor de ausencias", "no-reply@example.com"})
      |> subject(subject)
      |> text_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_update_email_instructions(user, url) do
    deliver(user.email, "Confirma tu nuevo correo", """

    ==============================

    Hola, #{user.email}:

    Para cambiar tu correo, abre este enlace:

    #{url}

    Si no has pedido este cambio, ignora este mensaje.

    ==============================
    """)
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
    deliver(user.email, "Tu enlace de acceso", """

    ==============================

    Hola, #{user.email}:

    Para entrar en tu cuenta, abre este enlace:

    #{url}

    Si no has pedido este correo, ignóralo.

    ==============================
    """)
  end

  defp deliver_confirmation_instructions(user, url) do
    deliver(user.email, "Confirma tu cuenta", """

    ==============================

    Hola, #{user.email}:

    Para confirmar tu cuenta, abre este enlace:

    #{url}

    Si no esperabas este correo, ignóralo.

    ==============================
    """)
  end
end
