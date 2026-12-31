require "test_helper"
require "socket"

# Runs against a real local HTTP server that answers like OpenRouter.
class OpenRouterTest < ActiveSupport::TestCase
  test "returns each ingredient as written, with clean names" do
    items = [ { written: " Buttr ", names: [ " Butter ", "butter", "", 3 ] }, { written: "???", names: [] }, "eggs" ]

    assert_equal [ AllergenLens::Ingredient.new(written: "Buttr", names: [ "butter" ]) ], ask(answer({ ingredients: items }.to_json))
  end

  test "sends the recipe with the key, a strict schema and no data collection" do
    ask(answer({ ingredients: [] }.to_json))

    assert_equal "Bearer test-key", @headers["authorization"]
    assert_equal AllergenLens.config.model, @request["model"]
    assert_equal "2 eggs", @request["messages"].last["content"]
    assert @request.dig("response_format", "json_schema", "strict")
    assert_equal "deny", @request.dig("provider", "data_collection")
  end

  test "refuses answers it cannot trust" do
    [
      answer("not json"), answer("{}"), answer("[]"), answer("{}", finish_reason: "length"),
      { choices: [] }, { error: { code: 502 } }, { choices: [ { error: { code: 502 } } ] }
    ].each { |reply| assert_raises(AllergenLens::ModelError, reply.inspect) { ask(reply) } }
  end

  test "reports HTTP errors without repeating what the server said" do
    error = assert_raises(AllergenLens::ModelError) { ask({ error: { message: "secret detail" } }, status: "402 Payment Required") }

    assert_equal "OpenRouter answered with error 402.", error.message
  end

  test "reports an unreachable server and a missing key" do
    with_config(api_url: "http://127.0.0.1:1", api_key: "test-key") do
      assert_raises(AllergenLens::ModelError) { AllergenLens::OpenRouter.new.ingredients("2 eggs") }
    end
    with_config(api_key: nil) do
      error = assert_raises(AllergenLens::ModelError) { AllergenLens::OpenRouter.new.ingredients("2 eggs") }
      assert_match "OPEN_ROUTER_API_KEY", error.message
    end
  end

  private
    def answer(content, finish_reason: "stop")
      { choices: [ { finish_reason:, message: { content: } } ] }
    end

    def ask(reply, status: "200 OK")
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new { serve(server.accept, status, reply.to_json) }

      with_config(api_url: "http://127.0.0.1:#{server.addr[1]}", api_key: "test-key") do
        AllergenLens::OpenRouter.new.ingredients("2 eggs")
      end
    ensure
      thread&.join(2)
      server&.close
    end

    def serve(socket, status, body)
      socket.gets
      @headers = {}
      while (line = socket.gets) && line != "\r\n"
        name, value = line.chomp.split(": ", 2)
        @headers[name.downcase] = value
      end
      @request = JSON.parse(socket.read(@headers["content-length"].to_i))
      socket.write "HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
      socket.close
    end
end
