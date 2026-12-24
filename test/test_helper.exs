if Code.ensure_loaded?(Dotenvy) do
  cwd = File.cwd!()

  [".env", ".env.test"]
  |> Enum.map(&Path.absname(&1, cwd))
  |> Enum.filter(&File.exists?/1)
  |> Enum.flat_map(&Dotenvy.source!/1)
  |> Enum.each(fn {key, value} ->
    if System.get_env(key) in [nil, ""] do
      System.put_env(key, value)
    end
  end)
end

# Plumbline requires Elixir 1.20. On older versions, skip the API contracts.
unless Code.ensure_loaded?(Plumbline.APICase) do
  defmodule Plumbline.APICase do
    @moduledoc false
    defmacro __using__(opts) do
      quote do
        use ExUnit.Case, unquote(opts)
        import Plumbline.APICase
        @moduletag skip: "Plumbline requires Elixir 1.20"
        test "public API contract", do: :ok
      end
    end

    defmacro public_api(_module, _contract), do: nil
    defmacro internal(_module), do: nil
  end
end

ExUnit.configure(exclude: [live: true])
ExUnit.start()
