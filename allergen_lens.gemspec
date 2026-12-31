require_relative "lib/allergen_lens/version"

Gem::Specification.new do |spec|
  spec.name        = "allergen_lens"
  spec.version     = AllergenLens::VERSION
  spec.authors     = [ "Maciej Kempin" ]
  spec.homepage    = "https://github.com/makemp/allergen_lens"
  spec.summary     = "Reads a bake recipe and drafts its allergen list, using a small LLM and plain rules."
  spec.description = "A Rails engine that turns a photo or text of a recipe into a draft list of the 14 UK food " \
                     "allergens. A small model, through OpenRouter, reads the language; a readable rulebook makes every decision."
  spec.license     = "MIT"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage

  spec.required_ruby_version = ">= 3.3"

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    Dir["{app,config,lib,sig}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]
  end

  spec.add_dependency "rails", ">= 8.1"
end
