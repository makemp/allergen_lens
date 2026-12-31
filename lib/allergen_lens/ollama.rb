require "json"
require "net/http"

module AllergenLens
  # Asks a small local model, served by Ollama, to list a recipe's ingredients.
  #
  # The model only cleans up language: typos, shorthand, OCR mistakes. It is
  # never asked about allergens.
  class Ollama
    # No food is named here. Small models repeat examples from the prompt as if
    # they had read them in the recipe.
    INSTRUCTIONS = <<~PROMPT.freeze
      You read baking recipes. List every ingredient in the recipe the user sends.
      Use plain lowercase English names. Fix spelling mistakes and expand abbreviations.
      Leave out quantities, equipment and method steps.
      Only list what is written in the recipe. Never add an ingredient that is not there.
    PROMPT

    SCHEMA = {
      type: "object",
      properties: { ingredients: { type: "array", maxItems: 60, items: { type: "string" } } },
      required: [ "ingredients" ]
    }.freeze

    NETWORK_ERRORS = [ SystemCallError, SocketError, IOError, Timeout::Error, Net::ProtocolError ].freeze

    def initialize(config = AllergenLens.config)
      @config = config
    end

    def ingredients(recipe)
      list = chat(INSTRUCTIONS, recipe, SCHEMA)["ingredients"]
      raise ModelError, "The model did not return a list." unless list.is_a?(Array)

      list.grep(String).map { |name| name.strip.downcase }.reject(&:empty?).uniq
    end

    # Returns the model's JSON answer, which Ollama constrains to the schema.
    def chat(instructions, message, schema)
      reply = post(
        model: @config.model,
        stream: false,
        format: schema,
        options: { temperature: 0, seed: 1, num_ctx: 4096, num_predict: 800 },
        messages: [ { role: "system", content: instructions }, { role: "user", content: message } ]
      )
      raise ModelError, "The model's answer was cut off." if reply["done_reason"] == "length"

      JSON.parse(reply.dig("message", "content").to_s)
    rescue JSON::ParserError
      raise ModelError, "The model's answer was not valid JSON."
    end

    private
      def post(payload)
        uri = URI(@config.ollama_url)
        response = Net::HTTP.start(uri.hostname.to_s, uri.port, use_ssl: uri.scheme == "https",
                                   open_timeout: 3, read_timeout: @config.model_timeout) do |http|
          http.post("/api/chat", JSON.generate(payload), "Content-Type" => "application/json")
        end
        raise ModelError, "Ollama answered with HTTP #{response.code}." unless response.is_a?(Net::HTTPSuccess)

        JSON.parse(response.body)
      rescue *NETWORK_ERRORS => error
        raise ModelError, "Ollama could not be reached (#{error.class})."
      end
  end
end
