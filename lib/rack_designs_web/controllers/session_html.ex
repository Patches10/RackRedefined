defmodule RackDesignsWeb.SessionHTML do
  use RackDesignsWeb, :html

  def new(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="max-w-sm mx-auto mt-16 card bg-base-200 p-6">
        <h1 class="text-xl font-semibold mb-1">Who's designing?</h1>
        <p class="text-sm opacity-70 mb-4">
          Your name is shown to teammates working on the same project.
        </p>
        <.form for={@form} action={~p"/login"} class="space-y-3">
          <.input field={@form[:name]} label="Your name" autofocus required />
          <.input
            :if={@password_required}
            field={@form[:password]}
            type="password"
            label="Demo password"
            required
          />
          <.button variant="primary" class="w-full">Continue</.button>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
