module AllergenLens
  # Recipe in, draft allergen list out.
  #
  # The rules read the original text first. The model then quotes each ingredient
  # and says what it is called, and the rules read those names too. That catches
  # words the rules could not match on their own, such as "flor" or "chocklate".
  #
  # The model can add a finding, or turn "contains" into "check the packet". It
  # can never remove one.
  class Scanner
    def initialize(config: AllergenLens.config, rulebook: Rulebook.default,
                   reader: Tesseract.new(config), model: OpenRouter.new(config))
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
      hits = text_hits(text, ingredients) + model_hits(text, ingredients)
      contains = findings(hits.select { |hit| hit.level == :contains })
      check = findings(hits.select { |hit| hit.level == :check })
      certain = contains.map(&:allergen)

      Result.new(
        text:, contains:, model_error:,
        ingredients: ingredients.map(&:name),
        check: check.reject { |finding| certain.include?(finding.allergen) },
        unrecognised: ingredients.reject { |ingredient| recognised?(ingredient) }.map(&:written)
      )
    end

    private
      def ask_model(text)
        [ @model.ingredients(text), nil ]
      rescue ModelError => error
        [ [], error.message ]
      end

      # What the rules find in the recipe itself. When the model reads those
      # words as something else, such as "cocoa-nut" as coconut, the finding
      # drops to "check the packet".
      def text_hits(text, ingredients)
        @rulebook.hits(text).map do |hit|
          sources = ingredients.select { |ingredient| mentions?(flat(ingredient.written), hit.phrase) }
          doubtful = sources.any? && sources.all? { |ingredient| cleared?(ingredient, hit.allergen) }
          doubtful ? hit.with(level: :check) : hit
        end
      end

      # What the rules find in the names the model gave.
      def model_hits(text, ingredients)
        recipe = flat(text)

        ingredients.flat_map do |ingredient|
          written = flat(ingredient.written)
          quoted = !written.empty? && recipe.include?(written)
          claimed_absent = @rulebook.claimed_absent(ingredient.written)

          name_hits(ingredient).filter_map do |hit|
            # The rules already judged this phrase where it stands in the recipe.
            next if mentions?(recipe, hit.phrase)

            # Made-up ingredients and "vegan butter" are only worth a check.
            sure = quoted && !claimed_absent.include?(hit.allergen.key)
            sure ? hit : hit.with(level: :check)
          end
        end
      end

      # Synonyms can be too specific, such as "milk chocolate" for chocolate, so
      # only the corrected name can say "contains".
      def name_hits(ingredient)
        synonyms = ingredient.names.drop(1).flat_map { |name| @rulebook.hits(name) }
        (@rulebook.hits(ingredient.name) + synonyms.map { |hit| hit.with(level: :check) }).uniq
      end

      # Only the corrected name counts here too: "coco nut" is a synonym for
      # coconut, and the rules would read it as a nut.
      def cleared?(ingredient, allergen)
        @rulebook.recognises?(ingredient.name) && @rulebook.hits(ingredient.name).none? { |hit| hit.allergen == allergen }
      end

      def recognised?(ingredient)
        ingredient.names.any? { |name| @rulebook.recognises?(name) }
      end

      def mentions?(text, phrase)
        text.match?(/\b#{Regexp.escape(phrase)}/)
      end

      def flat(text)
        Rulebook.normalize(text).split.join(" ")
      end

      def findings(hits)
        Allergen.all.filter_map do |allergen|
          evidence = hits.select { |hit| hit.allergen == allergen }.map(&:phrase).uniq
          Finding.new(allergen:, evidence:) if evidence.any?
        end
      end
  end
end
