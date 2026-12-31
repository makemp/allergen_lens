require "yaml"
require "allergen_lens"

# Scores three ways of finding allergens on recipes that were not used to write
# the rulebook: the model alone, the rules alone, and AllergenLens (both).
class Evaluation
  RECIPES = File.expand_path("recipes.yml", __dir__)
  APPROACHES = [ "Model alone", "Rules alone", "AllergenLens" ].freeze

  # found:   expected allergens reported as contained
  # flagged: expected allergens only reported as "check the packet"
  # missed:  expected allergens not mentioned at all, the dangerous kind
  # wrong:   allergens reported as contained that aren't there
  Score = Data.define(:found, :flagged, :missed, :wrong) do
    def self.of(expected, contains, check = [])
      absent = expected - contains
      new(found: expected & contains, flagged: absent & check, missed: absent - check, wrong: contains - expected)
    end
  end

  NoModel = Class.new { def ingredients(_recipe) = [] }

  def initialize(typos: false, model: AllergenLens::Ollama.new)
    @typos = typos
    @model = model
  end

  # { "Model alone" => { "damper" => Score, ... }, ... }
  def run
    scores = APPROACHES.to_h { |approach| [ approach, {} ] }

    YAML.safe_load_file(RECIPES).each_with_index do |recipe, index|
      text = @typos ? add_typos(recipe["text"], Random.new(index)) : recipe["text"]
      expected = recipe["expected"].map(&:to_sym)

      APPROACHES.zip([ ask_model(text), scan(text, NoModel.new), scan(text, @model) ]) do |approach, answer|
        scores[approach][recipe["name"]] = Score.of(expected, *answer)
      end
      yield recipe["name"] if block_given?
    end
    scores
  end

  # Damages about one word in four, the way hurried typing and OCR do.
  def add_typos(text, random)
    text.gsub(/[[:alpha:]]{4,}/) do |word|
      next word if random.rand >= 0.25

      at = random.rand(1..word.length - 2)
      case random.rand(3)
      when 0 then word[0...at] + word[at + 1..]
      when 1 then word[0...at] + word[at + 1] + word[at] + word[at + 2..]
      else word[0...at] + random.rand(97..122).chr + word[at + 1..]
      end
    end
  end

  private
    def scan(text, model)
      result = AllergenLens::Scanner.new(model:).scan_text(text)
      raise "The model failed: #{result.model_error}" unless result.model_used?

      [ result.contains, result.check ].map { |findings| findings.map { |finding| finding.allergen.key } }
    end

    def ask_model(text)
      keys = AllergenLens::Allergen.all.map { |allergen| allergen.key.to_s }
      schema = {
        type: "object", required: [ "allergens" ],
        properties: { allergens: { type: "array", maxItems: keys.size, items: { type: "string", enum: keys } } }
      }
      instructions = "List which of these food allergens the user's recipe contains: #{keys.join(", ")}. " \
                     "Only include allergens that are really in it."

      [ @model.chat(instructions, text, schema).fetch("allergens").map(&:to_sym).uniq, [] ]
    end
end
