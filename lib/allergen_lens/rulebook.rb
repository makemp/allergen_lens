require "yaml"

module AllergenLens
  # Maps ingredient phrases to allergens using config/rulebook.yml.
  #
  # The longest phrase wins, so "coconut milk" is not milk and "almond flour"
  # is a nut, not gluten.
  class Rulebook
    PATH = File.expand_path("../../config/rulebook.yml", __dir__.to_s)

    # :check means it depends on the brand.
    LEVELS = %i[contains check].freeze

    Hit = Data.define(:allergen, :level, :phrase)

    # "Lactose-free" and "wheat-free" are missing on purpose: lactose-free milk
    # is still milk, and wheat-free flour can still be rye or barley.
    FREE_FROM = {
      "gluten" => %i[gluten], "dairy" => %i[milk], "milk" => %i[milk], "egg" => %i[egg],
      "nut" => %i[nuts peanuts], "peanut" => %i[peanuts], "soy" => %i[soya], "soya" => %i[soya],
      "sesame" => %i[sesame]
    }.freeze
    FREE_FROM_PATTERN = /\b(#{FREE_FROM.keys.join("|")}) free\b|\b(?:free from|non) (#{FREE_FROM.keys.join("|")})\b/
    VEGAN_PATTERN = /\b(?:vegan|plant based)\b/
    VEGAN = %i[milk egg fish crustaceans molluscs].freeze

    def self.default
      @default ||= new(YAML.safe_load_file(PATH))
    end

    def self.normalize(text)
      text.to_s.scrub(" ").unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").downcase
          .gsub(/['’]/, "").gsub(/[-–—_]/, " ").gsub(/[^\S\n]+/, " ").strip
    end

    def initialize(rules)
      @phrases = Hash.new { |hash, phrase| hash[phrase] = [] }

      LEVELS.each do |level|
        rules.fetch(level.to_s).each do |key, phrases|
          allergen = Allergen.find(key)
          phrases.each { |phrase| @phrases[self.class.normalize(phrase)] << [ allergen, level ] }
        end
      end
      rules.fetch("none").each { |phrase| @phrases[self.class.normalize(phrase)] }

      longest_first = @phrases.keys.sort_by { |phrase| -phrase.length }
      @pattern = /\b(#{Regexp.union(longest_first).source})(?:e?s)?\b/
    end

    # Every allergen the text points to, with the phrase that gave it away.
    def hits(text)
      segments(text).flat_map do |segment|
        absent = claimed_absent(segment)

        segment.scan(@pattern).flatten.flat_map do |phrase|
          @phrases.fetch(phrase).map do |allergen, level|
            # A "gluten-free" claim never clears an allergen. It only turns
            # "contains" into "check the packet".
            Hit.new(allergen:, phrase:, level: absent.include?(allergen.key) ? :check : level)
          end
        end
      end.uniq
    end

    # True when the rulebook has an opinion, including "no allergens".
    def recognises?(ingredient)
      self.class.normalize(ingredient).match?(@pattern)
    end

    # Allergens the words claim to be without, such as milk in "vegan butter".
    def claimed_absent(words)
      words = self.class.normalize(words)
      claims = words.scan(FREE_FROM_PATTERN).flatten.compact.flat_map { |word| FREE_FROM.fetch(word) }
      words.match?(VEGAN_PATTERN) ? claims + VEGAN : claims
    end

    private
      def segments(text)
        self.class.normalize(text).split(/[\n,;()•*\[\]]+/)
      end
  end
end
