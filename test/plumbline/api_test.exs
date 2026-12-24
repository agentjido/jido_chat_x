defmodule Jido.Chat.X.PublicAPITest do
  use Plumbline.APICase, async: true

  public_api Jido.Chat.X do
    @spec adapter() :: module()
    @spec event_definitions() :: [module()]
    @spec operations() :: [{module(), module()}]
  end

  public_api Jido.Chat.X.Adapter do
  end

  public_api Jido.Chat.X.Transport do
    @callback delete_dm_event(String.t(), keyword()) :: :ok | {:error, term()}
    @callback fetch_conversation_messages(String.t(), keyword()) ::
                {:ok, [map()] | map()} | {:error, term()}
    @callback fetch_dm_event(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
    @callback fetch_participant_messages(String.t(), keyword()) ::
                {:ok, [map()] | map()} | {:error, term()}
    @callback send_conversation_message(String.t(), String.t(), keyword()) ::
                {:ok, map()} | {:error, term()}
    @callback send_dm(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  end

  public_api Jido.Chat.X.Transport.XdkClient do
  end

  internal(Jido.Chat.X.Fields)
  internal(Jido.Chat.X.Normalizer)
  internal(Jido.Chat.X.Operations)
end
