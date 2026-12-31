module AllergenLens
  # One allergen and the words in the recipe that point to it.
  Finding = Data.define(:allergen, :evidence)

  # A draft for a person to confirm, never a finished allergen label.
  class Result
    attr_reader :text, :ingredients, :contains, :check, :unrecognised, :model_error

    # contains:     allergens the recipe has
    # check:        allergens that depend on the brand, so read the packet
    # unrecognised: ingredients the rulebook knows nothing about
    # model_error:  why the model was skipped, or nil when it ran
    def initialize(text:, ingredients:, contains:, check:, unrecognised:, model_error: nil)
      @text = text
      @ingredients = ingredients
      @contains = contains
      @check = check
      @unrecognised = unrecognised
      @model_error = model_error
    end

    def model_used? = model_error.nil?

    def to_h
      {
        contains: evidence_by_allergen(contains), check: evidence_by_allergen(check),
        unrecognised:, ingredients:, text:, model_used: model_used?
      }
    end

    private
      def evidence_by_allergen(findings)
        findings.map { |finding| finding.allergen.key }.zip(findings.map(&:evidence)).to_h
      end
  end
end
