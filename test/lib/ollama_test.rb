require "test_helper"
require "socket"

# Runs against a real local HTTP server that answers like Ollama.
class OllamaTest < ActiveSupport::TestCase
  test "returns clean, unique ingredient names" do
    answer = { ingredients: [ " Butter ", "butter", "", 3, "Eggs" ] }

    assert_equal %w[butter eggs], ask(message: { content: answer.to_json })
  end

  test "sends the recipe to the configured model with a schema" do
    ask(message: { content: { ingredients: [] }.to_json })

    assert_equal "llama3.2", @request["model"]
    assert_equal "2 eggs", @request["messages"].last["content"]
    assert_equal [ "ingredients" ], @request.dig("format", "required")
  end

  test "refuses answers it cannot trust" do
    assert_raises(AllergenLens::ModelError) { ask(message: { content: "not json" }) }
    assert_raises(AllergenLens::ModelError) { ask(message: { content: "{}" }) }
    assert_raises(AllergenLens::ModelError) { ask(done_reason: "length", message: { content: "{}" }) }
  end

  test "reports HTTP errors and an unreachable server" do
    assert_raises(AllergenLens::ModelError) { ask({ error: "model not found" }, status: "404 Not Found") }
    with_config(ollama_url: "http://127.0.0.1:1") do
      assert_raises(AllergenLens::ModelError) { AllergenLens::Ollama.new.ingredients("2 eggs") }
    end
  end

  private
    def ask(reply = nil, status: "200 OK", **fields)
      body = (reply || fields).to_json
      server = TCPServer.new("127.0.0.1", 0)
      thread = Thread.new { answer(server.accept, status, body) }

      with_config(ollama_url: "http://127.0.0.1:#{server.addr[1]}") { AllergenLens::Ollama.new.ingredients("2 eggs") }
    ensure
      thread&.join(2)
      server&.close
    end

    def answer(socket, status, body)
      length = 0
      while (line = socket.gets) && line != "\r\n"
        length = line.split(":").last.to_i if line.downcase.start_with?("content-length")
      end
      @request = JSON.parse(socket.read(length))
      socket.write "HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
      socket.close
    end
end
