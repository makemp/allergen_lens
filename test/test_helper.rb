ENV["RAILS_ENV"] = "test"

require_relative "../test/dummy/config/environment"
require "rails/test_help"

# Stands in for the language model, so tests never call OpenRouter.
FakeModel = Struct.new(:list) do
  def ingredients(_recipe)
    list.is_a?(Exception) ? raise(list) : list
  end
end

class ActiveSupport::TestCase
  self.file_fixture_path = File.expand_path("fixtures/files", __dir__)

  private
    def keys(findings) = findings.map { |finding| finding.allergen.key }

    def with_config(**settings)
      before = settings.to_h { |name, _| [ name, AllergenLens.config.public_send(name) ] }
      settings.each { |name, value| AllergenLens.config.public_send("#{name}=", value) }
      yield
    ensure
      before.each { |name, value| AllergenLens.config.public_send("#{name}=", value) }
    end
end
