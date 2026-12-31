require "did_you_mean"

module AllergenLens
  # Recipe in, draft allergen list out.
  #
  # The rules read the original text first. The model then lists the ingredients
  # and the rules read that list too, which catches words the rules could not
  # match on their own, such as "flor" or "buttr". The model can add findings
  # but can never remove one.
  class Scanner
    # How alike two words must be (Jaro-Winkler, 0..1) to count as the same one.
    SIMILAR = 0.85

    def initialize(config: AllergenLens.config, rulebook: Rulebook.default,
                   reader: Tesseract.new(config), model: Ollama.new(config))
      @config = config
      @rulebook = rulebook
      @reader = reader
      @model = model
    end

    def scan_image(path)
      text = @reader.read(path)
      raise InputError, "No text was found in that photo. Try a sharper, straighter one." if text.strip.empty?

      scan_text(text)
    end

    def scan_text(text)
      text = text.to_s.scrub(" ").strip
      raise InputError, "Add a recipe first." if text.empty?
      if text.length > @config.max_text_length
        raise InputError, "That recipe is too long. The limit is #{@config.max_text_length} characters."
      end

      ingredients, model_error = ask_model(text)
      hits = @rulebook.hits(text) + model_hits(ingredients, text)
      contains = findings(hits.select { |hit| hit.level == :contains })
      check = findings(hits.select { |hit| hit.level == :check })
      certain = contains.map(&:allergen)

      Result.new(
        text:, ingredients:, contains:, model_error:,
        check: check.reject { |finding| certain.include?(finding.allergen) },
        unrecognised: ingredients.reject { |ingredient| @rulebook.recognises?(ingredient) }
      )
    end

    private
      def ask_model(text)
        [ @model.ingredients(text), nil ]
      rescue ModelError => error
        [ [], error.message ]
      end

      def model_hits(ingredients, text)
        recipe = Rulebook.normalize(text)
        words = recipe.split(/[^[:alpha:]]+/).uniq

        ingredients.flat_map { |ingredient| @rulebook.hits(ingredient) }.uniq.filter_map do |hit|
          # The rules already judged this phrase in context. The model may have
          # dropped the "gluten-free" or "coconut" that came before it.
          next if recipe.match?(/\b#{Regexp.escape(hit.phrase)}/)

          written_down?(hit.phrase, words) ? hit : hit.with(level: :check)
        end
      end

      # Guards against made-up ingredients: each word must resemble one that is
      # really in the recipe.
      def written_down?(phrase, words)
        phrase.split.all? do |word|
          words.any? { |candidate| alike?(word, candidate) }
        end
      end

      # Jaro-Winkler is harsh on short words, so "egs" needs the one-letter rule.
      def alike?(word, candidate)
        DidYouMean::Levenshtein.distance(word, candidate) <= 1 ||
          DidYouMean::JaroWinkler.distance(word, candidate) >= SIMILAR
      end

      def findings(hits)
        Allergen.all.filter_map do |allergen|
          evidence = hits.select { |hit| hit.allergen == allergen }.map(&:phrase).uniq
          Finding.new(allergen:, evidence:) if evidence.any?
        end
      end
  end
end
