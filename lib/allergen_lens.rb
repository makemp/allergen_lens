require "allergen_lens/version"
require "allergen_lens/errors"
require "allergen_lens/allergen"
require "allergen_lens/configuration"
require "allergen_lens/rulebook"
require "allergen_lens/result"
require "allergen_lens/ingredient"
require "allergen_lens/tesseract"
require "allergen_lens/open_router"
require "allergen_lens/scanner"
require "allergen_lens/engine"

module AllergenLens
  def self.config
    @config ||= Configuration.new
  end

  def self.configure
    yield config
  end

  # The whole public API. Give it one of the two:
  #
  #   AllergenLens.scan(text: "200g butter, 2 eggs, 180g plain flour")
  #   AllergenLens.scan(image: "/path/to/recipe.jpg")
  def self.scan(text: nil, image: nil)
    raise ArgumentError, "pass either text: or image:" unless text.nil? ^ image.nil?

    scanner = Scanner.new
    image ? scanner.scan_image(image) : scanner.scan_text(text.to_s)
  end
end
