defmodule Jido.Chat.X.AdapterTest do
  use ExUnit.Case, async: true

  alias Jido.Chat
  alias Jido.Chat.Adapter, as: ChatAdapter
  alias Jido.Chat.{EventEnvelope, PostPayload, WebhookRequest, WebhookResponse}
  alias Jido.Chat.X.Adapter

  defmodule FakeTransport do
    @behaviour Jido.Chat.X.Transport

    def send_dm("123", text, _opts) do
      send(self(), {:x_send_dm, "123", text})

      {:ok,
       %{
         "data" => %{
           "dm_conversation_id" => "123-999",
           "dm_event_id" => "evt1",
           "text" => text
         }
       }}
    end

    def send_conversation_message("123-999", text, _opts) do
      send(self(), {:x_send_conversation_message, "123-999", text})

      {:ok,
       %{
         "data" => %{
           "dm_conversation_id" => "123-999",
           "dm_event_id" => "evt2",
           "text" => text
         }
       }}
    end

    def delete_dm_event(_event_id, _opts), do: :ok

    def fetch_dm_event("evt1", _opts),
      do:
        {:ok,
         %{
           "data" => %{
             "id" => "evt1",
             "text" => "hello",
             "sender_id" => "123",
             "dm_conversation_id" => "123-999"
           }
         }}

    def fetch_conversation_messages(_conversation_id, _opts),
      do:
        {:ok,
         %{
           "data" => [
             %{
               "id" => "evt1",
               "text" => "hello",
               "sender_id" => "123",
               "dm_conversation_id" => "123-999"
             }
           ]
         }}
  end

  defmodule HistoryTransport do
    @behaviour Jido.Chat.X.Transport

    def send_dm(_participant_id, _text, _opts), do: {:error, :unused}
    def send_conversation_message(_conversation_id, _text, _opts), do: {:error, :unused}
    def delete_dm_event(_event_id, _opts), do: {:error, :unused}
    def fetch_dm_event(_event_id, _opts), do: {:error, :unused}

    def fetch_conversation_messages(conversation_id, opts) do
      send(self(), {:x_fetch_conversation_messages, conversation_id})
      {:ok, Keyword.fetch!(opts, :page)}
    end

    def fetch_participant_messages(participant_id, opts) do
      send(self(), {:x_fetch_participant_messages, participant_id})
      {:ok, Keyword.fetch!(opts, :page)}
    end
  end

  test "declares a valid capability matrix" do
    assert :ok = ChatAdapter.validate_capabilities(Adapter)
  end

  test "sends a one-to-one DM and a conversation DM" do
    assert {:ok, response} = Adapter.send_message("123", "hello", transport: FakeTransport)
    assert response.external_message_id == "evt1"
    assert response.external_room_id == "conversation:123-999"
    assert_received {:x_send_dm, "123", "hello"}

    assert {:ok, response} =
             Adapter.send_message("conversation:123-999", "hello", transport: FakeTransport)

    assert response.external_message_id == "evt2"
    assert response.external_room_id == "conversation:123-999"
    assert_received {:x_send_conversation_message, "123-999", "hello"}
  end

  test "posts rich payloads and remote file links as text" do
    payload =
      PostPayload.new(%{
        kind: :markdown,
        markdown: "**hello**",
        files: [
          %{kind: :image, url: "https://example.test/image.png", filename: "image.png"},
          %{kind: :file, url: "https://example.test/report.pdf", filename: "report.pdf"}
        ]
      })

    assert {:ok, response} =
             Adapter.post_message("conversation:123-999", payload,
               transport: FakeTransport,
               reply_to_id: "evt0"
             )

    assert response.external_message_id == "evt2"
    assert %{attachments: [_image, _file]} = response.metadata

    assert_received {:x_send_conversation_message, "123-999", body}
    assert body =~ "Replying to evt0:"
    assert body =~ "**hello**"
    assert body =~ "image.png: https://example.test/image.png"
    assert body =~ "report.pdf: https://example.test/report.pdf"

    assert {:ok, _response} =
             Adapter.send_file(
               "conversation:123-999",
               %{url: "https://example.test/report.pdf", filename: "report.pdf"},
               transport: FakeTransport,
               caption: "See report"
             )

    assert_received {:x_send_conversation_message, "123-999", file_body}
    assert file_body =~ "See report"
    assert file_body =~ "report.pdf: https://example.test/report.pdf"

    assert {:error, {:unsupported_file_upload, :x_requires_media_upload_or_remote_url}} =
             Adapter.send_file("conversation:123-999", %{path: "/tmp/report.pdf"},
               transport: FakeTransport
             )
  end

  test "fetches direct message history and individual messages" do
    assert {:ok, page} = Adapter.fetch_messages("conversation:123-999", transport: FakeTransport)
    assert [message] = page.messages
    assert message.external_message_id == "evt1"
    assert message.text == "hello"

    assert {:ok, fetched} =
             Adapter.fetch_message("conversation:123-999", "evt1", transport: FakeTransport)

    assert fetched.external_message_id == "evt1"
    assert fetched.text == "hello"
  end

  test "reads user-id room history from the participant endpoint" do
    page = %{"data" => [dm_event("evt1", "hello")], "meta" => %{"result_count" => 1}}
    {:ok, room_id} = Adapter.open_dm(123)

    assert {:ok, history} =
             Adapter.fetch_messages(room_id, transport: HistoryTransport, page: page)

    assert [%{external_message_id: "evt1", text: "hello"}] = history.messages
    assert_received {:x_fetch_participant_messages, "123"}
    refute_received {:x_fetch_conversation_messages, _}

    assert {:ok, _} =
             Adapter.fetch_messages("conversation:123-999",
               transport: HistoryTransport,
               page: page
             )

    assert_received {:x_fetch_conversation_messages, "123-999"}
  end

  test "keeps the conversation endpoint for transports without participant history" do
    assert {:ok, history} = Adapter.fetch_messages("123", transport: FakeTransport)
    assert [%{external_message_id: "evt1"}] = history.messages
  end

  test "returns an empty page when X omits the data field" do
    page = %{"meta" => %{"result_count" => 0}}

    assert {:ok, history} =
             Adapter.fetch_messages("conversation:123-999",
               transport: HistoryTransport,
               page: page
             )

    assert history.messages == []
  end

  test "skips participant join and leave events in history" do
    page = %{
      "data" => [
        %{"id" => "j1", "event_type" => "ParticipantsJoin", "dm_conversation_id" => "123-999"},
        Map.put(dm_event("evt1", "hello"), "event_type", "MessageCreate"),
        %{"id" => "l1", "event_type" => "ParticipantsLeave", "dm_conversation_id" => "123-999"}
      ]
    }

    assert {:ok, history} =
             Adapter.fetch_messages("conversation:123-999",
               transport: HistoryTransport,
               page: page
             )

    assert [%{external_message_id: "evt1", text: "hello"}] = history.messages
  end

  test "opens a user id as a DM room" do
    assert {:ok, "123"} = Adapter.open_dm(123)
  end

  test "normalizes account activity DM webhook events with media" do
    event = account_activity_event()

    assert {:ok, incoming} = Adapter.transform_incoming(%{"dm_event" => event})
    assert incoming.external_room_id == "conversation:123"
    assert incoming.external_user_id == "123"
    assert incoming.text == "hello"
    assert [media] = incoming.media
    assert media.kind == :image
    assert media.url == "https://example.test/photo.jpg"
    assert media.media_type == "image/jpeg"

    explicit =
      put_in(
        event,
        ["message_create", "message_data", "attachment", "media", "mime_type"],
        "image/png"
      )

    assert {:ok, explicit_incoming} = Adapter.transform_incoming(%{"dm_event" => explicit})
    assert [%{media_type: "image/png"}] = explicit_incoming.media

    invalid_explicit =
      event
      |> put_in(
        ["message_create", "message_data", "attachment", "media", "mime_type"],
        "not-a-mime"
      )
      |> put_in(
        ["message_create", "message_data", "attachment", "media", "url"],
        " "
      )
      |> put_in(
        ["message_create", "message_data", "attachment", "media", "media_url_https"],
        "https://example.test/photo.PNG?token=signed"
      )

    assert {:ok, invalid_incoming} =
             Adapter.transform_incoming(%{"dm_event" => invalid_explicit})

    assert [%{kind: :image, media_type: "image/png"}] = invalid_incoming.media

    misleading =
      put_in(
        event,
        ["message_create", "message_data", "attachment", "media", "media_url_https"],
        "https://example.test/report.pdf"
      )

    assert {:ok, misleading_incoming} = Adapter.transform_incoming(%{"dm_event" => misleading})
    assert [%{kind: :image, media_type: nil}] = misleading_incoming.media
  end

  test "normalizes X API v2 DM events with included media" do
    payload = v2_payload()

    assert {:ok, %EventEnvelope{} = envelope} =
             Adapter.parse_event(WebhookRequest.new(%{payload: payload}))

    assert envelope.event_type == :message
    assert envelope.payload.external_room_id == "conversation:abc"
    assert envelope.payload.text == "hello with media"

    assert [%{kind: :image, url: "https://example.test/preview.jpg", media_type: nil}] =
             envelope.payload.media
  end

  test "verifies POST webhook signatures against the raw body" do
    secret = "x-secret"
    payload = %{"direct_message_events" => [account_activity_event()]}
    raw = Jason.encode!(payload)

    request =
      WebhookRequest.new(%{
        method: "POST",
        headers: %{"x-twitter-webhooks-signature" => x_signature(secret, raw)},
        payload: payload,
        raw: raw
      })

    assert :ok = Adapter.verify_webhook(request, consumer_secret: secret)
    assert {:error, :invalid_signature} = Adapter.verify_webhook(request, consumer_secret: "bad")
  end

  test "formats CRC webhook responses" do
    request =
      WebhookRequest.new(%{
        method: "GET",
        query: %{"crc_token" => "challenge"},
        payload: %{}
      })

    assert :ok = Adapter.verify_webhook(request, consumer_secret: "x-secret")

    assert %WebhookResponse{status: 200, body: %{"response_token" => response_token}} =
             Adapter.format_webhook_response(request, consumer_secret: "x-secret")

    assert response_token == "sha256=" <> x_hmac("x-secret", "challenge")
  end

  test "routes signed X webhooks through handle_webhook/3" do
    payload = %{"direct_message_events" => [account_activity_event()]}
    raw = Jason.encode!(payload)
    secret = "x-secret"

    chat =
      Chat.new(user_name: "jido", adapters: %{x: Adapter})
      |> Chat.on_new_message(~r/hello/, fn _thread, incoming ->
        send(self(), {:x_message, incoming})
      end)

    assert {:ok, _updated_chat, incoming} =
             Adapter.handle_webhook(chat, payload,
               headers: %{"x-twitter-webhooks-signature" => x_signature(secret, raw)},
               raw_body: raw,
               consumer_secret: secret
             )

    assert incoming.external_room_id == "conversation:123"
    assert incoming.external_message_id == "evt1"
    assert_received {:x_message, ^incoming}
  end

  test "marks echoes of the account's own DMs and does not route them" do
    echo =
      account_activity_event()
      |> Map.put("id", "evt-echo")
      |> put_in(["message_create", "target"], %{"recipient_id" => "456"})

    reply =
      account_activity_event()
      |> Map.put("id", "evt-reply")
      |> put_in(["message_create", "sender_id"], "456")

    assert {:ok, incoming} =
             Adapter.transform_incoming(%{"dm_event" => echo, "for_user_id" => "123"})

    assert incoming.author.is_me
    assert incoming.external_room_id == "conversation:456"

    assert {:ok, other} =
             Adapter.transform_incoming(%{"dm_event" => reply, "for_user_id" => "123"})

    refute other.author.is_me
    assert other.external_room_id == "conversation:456"

    secret = "x-secret"

    chat =
      Chat.new(user_name: "jido", adapters: %{x: Adapter})
      |> Chat.on_new_message(~r/hello/, fn _thread, incoming ->
        send(self(), {:x_message, incoming.external_message_id})
      end)

    echo_only = %{"for_user_id" => "123", "direct_message_events" => [echo]}
    raw = Jason.encode!(echo_only)

    assert {:ok, _chat, %{external_message_id: nil, metadata: %{event_type: :noop}}} =
             Adapter.handle_webhook(chat, echo_only,
               headers: %{"x-twitter-webhooks-signature" => x_signature(secret, raw)},
               raw_body: raw,
               consumer_secret: secret
             )

    refute_received {:x_message, _}

    mixed = %{"for_user_id" => "123", "direct_message_events" => [echo, reply]}
    raw = Jason.encode!(mixed)

    assert {:ok, _chat, %{external_message_id: "evt-reply"}} =
             Adapter.handle_webhook(chat, mixed,
               headers: %{"x-twitter-webhooks-signature" => x_signature(secret, raw)},
               raw_body: raw,
               consumer_secret: secret
             )

    assert_received {:x_message, "evt-reply"}
    refute_received {:x_message, "evt-echo"}
  end

  defp account_activity_event do
    %{
      "type" => "message_create",
      "id" => "evt1",
      "created_timestamp" => "1777237605160",
      "message_create" => %{
        "sender_id" => "123",
        "message_data" => %{
          "text" => "hello",
          "attachment" => %{
            "type" => "media",
            "media" => %{
              "id" => "m1",
              "type" => "photo",
              "media_url_https" => "https://example.test/photo.jpg"
            }
          }
        }
      }
    }
  end

  defp dm_event(id, text) do
    %{"id" => id, "text" => text, "sender_id" => "123", "dm_conversation_id" => "123-999"}
  end

  defp v2_payload do
    %{
      "data" => [
        %{
          "id" => "evt2",
          "dm_conversation_id" => "abc",
          "sender_id" => "123",
          "text" => "hello with media",
          "attachments" => %{"media_keys" => ["3_1"]}
        }
      ],
      "includes" => %{
        "media" => [
          %{
            "media_key" => "3_1",
            "type" => "photo",
            "preview_image_url" => "https://example.test/preview.jpg"
          }
        ]
      }
    }
  end

  defp x_signature(secret, raw), do: "sha256=" <> x_hmac(secret, raw)
  defp x_hmac(secret, raw), do: :crypto.mac(:hmac, :sha256, secret, raw) |> Base.encode64()
end
