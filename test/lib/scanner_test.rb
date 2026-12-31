require "test_helper"

class ScannerTest < ActiveSupport::TestCase
  test "the model catches misspelled ingredients" do
    result = scan("100g chocklate, 200g flor", model: { "chocklate" => [ "chocolate" ], "flor" => [ "flour" ] })

    assert_equal %i[gluten], keys(result.contains)
    assert_equal %i[milk soya], keys(result.check)
  end

  test "a synonym is only worth a check" do
    result = scan("chocklate, monkeynuts",
                  model: { "chocklate" => [ "chocolate", "milk chocolate" ], "monkeynuts" => [ "goober", "groundnut" ] })

    assert_empty result.contains
    assert_equal %i[milk peanuts soya], keys(result.check)
  end

  test "an ingredient the model made up is not reported as contained" do
    result = scan("200g sugar, 3 bananas", model: { "sugar" => [ "sugar" ], "walnuts" => [ "walnut" ] })

    assert_empty result.contains
    assert_equal %i[nuts], keys(result.check)
  end

  test "the model can soften a finding it reads as something else" do
    result = scan("grated cocoa-nut", model: { "cocoa-nut" => [ "coconut", "coco nut" ] })

    assert_empty result.contains
    assert_equal %i[nuts], keys(result.check)
  end

  test "a name without a rule does not soften anything" do
    assert_equal %i[nuts], keys(scan("mixed nuts", model: { "mixed nuts" => [ "trail blend" ] }).contains)
  end

  test "one softened mention does not hide a real one" do
    result = scan("cocoa-nut, chopped nuts", model: { "cocoa-nut" => [ "coconut" ], "chopped nuts" => [ "mixed nuts" ] })

    assert_equal %i[nuts], keys(result.contains)
  end

  test "the model leaving an ingredient out changes nothing" do
    assert_equal %i[egg], keys(scan("2 eggs", model: {}).contains)
  end

  test "a synonym does not override what the recipe says" do
    result = scan("coconut milk, gluten-free flor, vegan buttr",
                  model: { "coconut milk" => [ "milk" ], "gluten-free flor" => [ "flour" ], "vegan buttr" => [ "butter" ] })

    assert_empty result.contains
    assert_equal %i[gluten milk], keys(result.check)
  end

  test "an allergen is listed once, under contains when both apply" do
    result = scan("butter, dark chocolate", model: {})

    assert_equal %i[milk], keys(result.contains)
    assert_equal %i[soya], keys(result.check)
  end

  test "reports the words behind each finding" do
    assert_equal %w[butter cream], scan("butter, double cream", model: {}).contains.sole.evidence
  end

  test "lists ingredients without a rule, as they were written" do
    result = scan("sugar, draggon fruit", model: { "sugar" => [ "sugar" ], "draggon fruit" => [ "dragon fruit", "pitaya" ] })

    assert_equal [ "draggon fruit" ], result.unrecognised
  end

  test "falls back to the rules when the model fails" do
    result = scan("2 eggs", model: AllergenLens::ModelError.new("offline"))

    assert_equal %i[egg], keys(result.contains)
    assert_not result.model_used?
    assert_equal "offline", result.model_error
  end

  test "rejects empty and oversized recipes" do
    assert_raises(AllergenLens::InputError) { scan("  ", model: {}) }
    assert_raises(AllergenLens::InputError) { scan("a" * 5_001, model: {}) }
  end

  test "rejects a photo without text" do
    reader = Struct.new(:text) { def read(_path) = text }.new("")
    scanner = AllergenLens::Scanner.new(reader:, model: FakeModel.new([]))

    assert_raises(AllergenLens::InputError) { scanner.scan_image("blank.png") }
  end

  test "converts to a plain hash" do
    assert_equal(
      { contains: { egg: [ "egg" ] }, check: {}, unrecognised: [], ingredients: [ "egg" ], text: "2 eggs", model_used: true },
      scan("2 eggs", model: { "eggs" => [ "egg" ] }).to_h
    )
  end

  test "scan needs exactly one source" do
    assert_raises(ArgumentError) { AllergenLens.scan }
    assert_raises(ArgumentError) { AllergenLens.scan(text: "a", image: "b") }
  end

  private
    # model: what it answers, as { written => names }, or the error it raises
    def scan(text, model:)
      if model.is_a?(Hash)
        model = model.map { |written, names| AllergenLens::Ingredient.new(written:, names:) }
      end
      AllergenLens::Scanner.new(model: FakeModel.new(model)).scan_text(text)
    end
end
