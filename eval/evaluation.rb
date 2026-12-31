require "yaml"
require "allergen_lens"

# Scores three ways of finding allergens on recipes that were not used to write
# the rulebook: the model alone, the rules alone, and AllergenLens (both).
class Evaluation
  RECIPES = File.expand_path("recipes.yml", __dir__)
  AT_ONCE = 8
  ROUNDS = 3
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

  # typos: the share of longer words to damage. Each round damages other words.
  def initialize(typos: 0, model: AllergenLens::OpenRouter.new)
    @typos = typos
    @model = model
  end

  # { "Model alone" => { [ "damper", 0 ] => Score, ... }, ... }
  def run
    rounds = (0...(@typos.zero? ? 1 : ROUNDS)).to_a
    jobs = YAML.safe_load_file(RECIPES).product(rounds)
    results = in_parallel(jobs) { |(recipe, _round), index| answers(recipe, index) }

    APPROACHES.each_with_index.to_h do |approach, column|
      scores = jobs.zip(results).to_h do |(recipe, round), result|
        [ [ recipe["name"], round ], Score.of(recipe["expected"].map(&:to_sym), *result[column]) ]
      end
      [ approach, scores ]
    end
  end

  # Drops, swaps or replaces a letter, the way hurried typing and OCR do.
  def add_typos(text, random)
    text.gsub(/[[:alpha:]]{4,}/) do |word|
      next word if random.rand >= @typos

      at = random.rand(1..word.length - 2)
      case random.rand(3)
      when 0 then word[0...at] + word[at + 1..]
      when 1 then word[0...at] + word[at + 1] + word[at] + word[at + 2..]
      else word[0...at] + random.rand(97..122).chr + word[at + 1..]
      end
    end
  end

  private
    # Yields each job with its index, AT_ONCE at a time, and keeps the order.
    def in_parallel(jobs)
      queue = Queue.new(jobs.each_with_index.to_a).close
      results = Array.new(jobs.size)
      workers = Array.new(AT_ONCE) do
        Thread.new do
          Thread.current.report_on_exception = false # join raises it anyway
          while (job, index = queue.pop)
            results[index] = yield(job, index)
          end
        end
      end
      workers.each(&:join)
      results
    end

    def answers(recipe, index)
      text = add_typos(recipe["text"], Random.new(index))
      [ patiently { ask_model(text) }, scan(text, NoModel.new), patiently { scan(text, @model) } ]
    end

    # OpenRouter turns requests away when too many are in progress.
    def patiently(waits = [ 2, 4, 8, 16 ])
      yield
    rescue AllergenLens::ModelError
      raise if waits.empty?

      sleep waits.first
      waits = waits.drop(1)
      retry
    end

    def scan(text, model)
      result = AllergenLens::Scanner.new(model:).scan_text(text)
      raise AllergenLens::ModelError, result.model_error unless result.model_used?

      [ result.contains, result.check ].map { |findings| findings.map { |finding| finding.allergen.key } }
    end

    def ask_model(text)
      keys = AllergenLens::Allergen.all.map { |allergen| allergen.key.to_s }
      schema = {
        type: "object", required: [ "allergens" ], additionalProperties: false,
        properties: { allergens: { type: "array", items: { type: "string", enum: keys } } }
      }
      instructions = "List which of these food allergens the user's recipe contains: #{keys.join(", ")}. " \
                     "Only include allergens that are really in it."

      [ @model.chat(instructions, text, schema).fetch("allergens").map(&:to_sym).uniq, [] ]
    end
end
