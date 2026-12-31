require "json"
require "net/http"

module AllergenLens
  # Asks a small model, through OpenRouter, what a recipe's ingredients are.
  #
  # The model only cleans up language: typos, shorthand, OCR mistakes. It is
  # never asked about allergens.
  class OpenRouter
    # No food is named here. Small models repeat examples from the prompt as if
    # they had read them in the recipe.
    INSTRUCTIONS = <<~PROMPT.freeze
      You read baking recipes. List every ingredient in the recipe the user sends.
      For each ingredient give:
      - written: the exact words from the recipe, copied letter for letter, mistakes included
      - names: the correct English name first, working out what a misspelled or badly scanned word was meant to be,
        then up to four other spellings and synonyms of the same food
      A synonym must mean exactly the same food. Never give a broader category or a similar food.
      Only list what is written in the recipe. Leave out quantities, equipment and method steps.
    PROMPT

    SCHEMA = {
      type: "object", required: [ "ingredients" ], additionalProperties: false,
      properties: {
        ingredients: {
          type: "array",
          items: {
            type: "object", required: [ "written", "names" ], additionalProperties: false,
            properties: { written: { type: "string" }, names: { type: "array", items: { type: "string" } } }
          }
        }
      }
    }.freeze

    # Only use providers that follow the schema and don't keep the recipe.
    PROVIDER = { require_parameters: true, data_collection: "deny" }.freeze

    NETWORK_ERRORS = [ SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError ].freeze

    def initialize(config = AllergenLens.config)
      @config = config
    end

    def ingredients(recipe)
      list = chat(INSTRUCTIONS, recipe, SCHEMA)["ingredients"]
      raise ModelError, "The model did not return a list." unless list.is_a?(Array)

      list.filter_map { |item| ingredient(item) if item.is_a?(Hash) }.uniq
    end

    # Returns the model's JSON answer, which must follow the schema.
    def chat(instructions, message, schema)
      reply = post(
        model: @config.model,
        messages: [ { role: "system", content: instructions }, { role: "user", content: message } ],
        response_format: { type: "json_schema", json_schema: { name: "answer", strict: true, schema: } },
        reasoning: { effort: @config.reasoning_effort },
        max_tokens: 4_000,
        provider: PROVIDER
      )
      choice = reply.dig("choices", 0) || {}
      # A failure halfway through arrives inside a successful response.
      error = reply["error"] || choice["error"]
      raise ModelError, "OpenRouter answered with error #{error["code"]}." if error
      raise ModelError, "The model's answer was cut off." if choice["finish_reason"] == "length"

      answer = JSON.parse(choice.dig("message", "content").to_s)
      answer.is_a?(Hash) ? answer : raise(ModelError, "The model's answer had the wrong shape.")
    rescue JSON::ParserError
      raise ModelError, "The model's answer was not valid JSON."
    end

    private
      def ingredient(item)
        return unless item["names"].is_a?(Array)

        names = item["names"].grep(String).map { |name| name.strip.downcase }.reject(&:empty?).uniq
        Ingredient.new(written: item["written"].to_s.strip, names:) if names.any?
      end

      def post(payload)
        raise ModelError, "OPEN_ROUTER_API_KEY is not set." if @config.api_key.to_s.empty?

        uri = URI("#{@config.api_url}/chat/completions")
        headers = { "Content-Type" => "application/json", "Authorization" => "Bearer #{@config.api_key}" }
        response = Net::HTTP.start(uri.hostname.to_s, uri.port, use_ssl: uri.scheme == "https",
                                   open_timeout: 5, read_timeout: @config.model_timeout) do |http|
          http.post(uri.path.to_s, JSON.generate(payload), headers)
        end
        raise ModelError, "OpenRouter answered with error #{response.code}." unless response.is_a?(Net::HTTPSuccess)

        JSON.parse(response.body)
      rescue *NETWORK_ERRORS => error
        raise ModelError, "OpenRouter could not be reached (#{error.class})."
      end
  end
end
