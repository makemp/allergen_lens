module AllergenLens
  # The 14 allergens that UK food law requires businesses to declare.
  class Allergen < Data.define(:key, :name)
    ALL = {
      celery: "Celery",
      gluten: "Cereals containing gluten",
      crustaceans: "Crustaceans",
      egg: "Eggs",
      fish: "Fish",
      lupin: "Lupin",
      milk: "Milk",
      molluscs: "Molluscs",
      mustard: "Mustard",
      nuts: "Tree nuts",
      peanuts: "Peanuts",
      sesame: "Sesame",
      soya: "Soya",
      sulphites: "Sulphur dioxide and sulphites"
    }.map { |key, name| new(key:, name:) }.freeze

    def self.all = ALL

    def self.find(key)
      ALL.find { |allergen| allergen.key == key.to_sym } || raise(KeyError, "unknown allergen: #{key}")
    end
  end
end
