module AllergenLens
  # One ingredient as the model read it.
  #
  # written: the exact words from the recipe, mistakes included: "chocklate"
  # names:   the corrected name, then synonyms: [ "chocolate", ... ]
  class Ingredient < Data.define(:written, :names)
    def name = names.first
  end
end
