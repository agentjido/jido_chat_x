# Jido Chat X

> [!IMPORTANT]
> **The standalone X adapter is planned for deprecation.** The adapter is included in the [Jido Chat v3 source](https://github.com/agentjido/jido_chat/tree/release/v3).
>
> Check the X setup and supported operations in Jido Chat before changing dependencies.

[![Hex.pm](https://img.shields.io/hexpm/v/jido_chat_x.svg)](https://hex.pm/packages/jido_chat_x)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/jido_chat_x/)
[![CI](https://github.com/agentjido/jido_chat_x/actions/workflows/ci.yml/badge.svg)](https://github.com/agentjido/jido_chat_x/actions/workflows/ci.yml)
[![License](https://img.shields.io/hexpm/l/jido_chat_x.svg)](https://github.com/agentjido/jido_chat_x/blob/main/LICENSE)
[![Website](https://img.shields.io/badge/website-jido.run-0f172a.svg)](https://jido.run)

`jido_chat_x` provides a stateless X Direct Messages adapter for Jido Chat V3.
It uses [`xdk-elixir`](https://github.com/mikehostetler/xdk-elixir) for provider
I/O.

## Local V3 setup

The V3 release is not published. Jido Chat core now ships its own X adapter,
so this package pins the last core commit before that move. Use the same
core commit in your application so Mix resolves one Jido Chat source:

```elixir
def deps do
  [
    {:jido_chat,
     github: "agentjido/jido_chat", ref: "c0e1cf36e3ae3ca205427f8aa992951458915425"},
    {:jido_chat_x, github: "agentjido/jido_chat_x"}
  ]
end
```

`xdk_elixir` comes with this package. Replace the Git sources with released
Hex constraints only after the V3 packages are published.

## Client setup

Provider resources stay in the local immutable Client value. They do not enter
request, result, or inbound Signals.

The host owns X authentication and the `Xdk` client lifecycle. Start a Finch
pool in your supervision tree, for example `{Finch, name: MyApp.XFinch}`, then
build an OAuth 1.0 user-context client:

```elixir
credentials =
  OAuther.credentials(
    consumer_key: System.fetch_env!("X_CONSUMER_KEY"),
    consumer_secret: System.fetch_env!("X_CONSUMER_SECRET"),
    token: System.fetch_env!("X_ACCESS_TOKEN"),
    token_secret: System.fetch_env!("X_ACCESS_TOKEN_SECRET")
  )

my_xdk_client = Xdk.new(finch: MyApp.XFinch, auth: {:oauth1, credentials})

client =
  Jido.Chat.Client.new!(Jido.Chat.X.Adapter,
    id: "support-x",
    config: [xdk_client: my_xdk_client]
  )
```

The adapter starts no process. To replace the XDK transport, for example in
tests, implement the `Jido.Chat.X.Transport` behaviour and pass it as
`transport: MyTransport` to `Jido.Chat.Client.new!/2`.

## Rooms

X has two room forms:

- a numeric X user id, such as `"12345"`, for a one-to-one DM with that user;
- `"conversation:<dm_conversation_id>"` for an existing DM conversation.

Sending and history requests use the participant endpoints for a user id and
the conversation endpoints for a `conversation:` room. Inbound messages use the
conversation form when X includes a conversation id and the sender's user id
otherwise.

## Custom transports

A custom `Jido.Chat.X.Transport` must implement every callback. Version 3
adds `fetch_participant_messages/2`, which reads the history of a user-id room
(X `GET /2/dm_conversations/with/:participant_id/dm_events`). It takes the
participant id and the same options as `fetch_conversation_messages/2`,
including `:cursor` and `:limit`, and returns `{:ok, page}` or
`{:error, reason}`.

## Typed operations

Use Jido Chat operations with the configured Client:

```elixir
{:ok, sent} = Jido.Chat.send_text(client, x_user_id, "Hello")

{:ok, page} =
  Jido.Chat.Signal.Policy.new!(Jido.Chat.Signal.FetchMessages, %{
    "client_id" => client.id,
    "request_id" => "history-1",
    "room_id" => "conversation:12345",
    "limit" => 50
  })
  |> then(&Jido.Chat.execute(client, &1))
```

The page result has `messages`, `next_cursor` and `complete`. To read the next
page, pass the previous `next_cursor` as the request `cursor`. History lists
only message events; X participant join and leave events are skipped.

The adapter supports these native operations:

- `send_message`
- `delete_message`
- `fetch_message`
- `fetch_messages`
- `open_dm`, which returns the user id as the room without a provider call,
  because X creates the conversation on the first message

All other core operations return a typed `not_attempted` result without
provider I/O.

## Inbound delivery

The host answers the X CRC challenge, verifies the
`x-twitter-webhooks-signature` header and acknowledges the webhook; the
adapter does neither. Then the host normalizes one complete verified provider
input unit. The input can be an Account Activity payload with
`direct_message_events`, an X API v2 page with `data` or `dm_events`, a map
with one `dm_event`, a single event, or a list of these:

```elixir
{:ok, delivery} = Jido.Chat.normalize(client, verified_x_payload)

Enum.each(delivery.signals, fn signal ->
  # Apply the fact through the host-owned Jido Chat runtime or application flow.
end)
```

Normalization is deterministic. It keeps provider item order, gives each item
a stable identity, and turns each unsupported or malformed provider item into
an explicit normalization-failure fact without dropping the other items.

## Runtime ownership

Jido Chat core owns the optional managed Room and provider runtime. This
adapter owns only X request mapping, response mapping, and input normalization.
It does not start a listener, room process, persistence process, or second
messaging tree.

## Offline checks

```bash
mix test
mix test.contracts
mix quality
mix docs -f html -f markdown
```

Normal tests use fixed transports and make no X request. Live tests are tagged
and excluded by default.

## Live checks

Set `RUN_LIVE_X_TESTS=true` with the OAuth 1.0 credentials in
`X_CONSUMER_KEY`, `X_CONSUMER_SECRET`, `X_ACCESS_TOKEN` and
`X_ACCESS_TOKEN_SECRET` to run the read-only credential check. The test helper
also reads them from `.env`; see `.env.example`. Set `RUN_LIVE_X_SEND_TESTS=true` and
`X_TEST_RECIPIENT_ID` only when you also intend to create a real direct
message.

```bash
mix test --include live
```

## Documentation

Run `mix docs -f html -f markdown`. The command creates HTML documentation and
`doc/llms.txt`.
