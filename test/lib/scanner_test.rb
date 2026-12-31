require "test_helper"

class ScannerTest < ActiveSupport::TestCase
  test "the model catches misspelled ingredients" do
    result = scan("100g buttr, 200g flor", model: %w[butter flour])

    assert_equal %i[gluten milk], keys(result.contains)
  end

  test "short misspelled words count too" do
    assert_equal %i[egg], keys(scan("2 egs", model: [ "eggs" ]).contains)
  end

  test "an ingredient the model made up is not reported as contained" do
    result = scan("200g sugar, 3 bananas", model: [ "sugar", "banana", "walnuts" ])

    assert_empty result.contains
    assert_equal %i[nuts], keys(result.check)
  end

  test "the model cannot remove a finding" do
    assert_equal %i[egg], keys(scan("2 eggs", model: []).contains)
  end

  test "the model dropping a word does not change the meaning" do
    result = scan("200ml coconut milk, gluten-free flour", model: %w[milk flour])

    assert_empty result.contains
    assert_equal %i[gluten], keys(result.check)
  end

  test "an allergen is listed once, under contains when both apply" do
    result = scan("butter, dark chocolate", model: [])

    assert_equal %i[milk], keys(result.contains)
    assert_equal %i[soya], keys(result.check)
  end

  test "reports the words behind each finding" do
    assert_equal %w[butter cream], scan("butter, double cream", model: []).contains.sole.evidence
  end

  test "lists ingredients without a rule" do
    assert_equal [ "dragon fruit" ], scan("sugar, dragon fruit", model: [ "sugar", "dragon fruit" ]).unrecognised
  end

  test "falls back to the rules when the model fails" do
    result = scan("2 eggs", model: AllergenLens::ModelError.new("offline"))

    assert_equal %i[egg], keys(result.contains)
    assert_not result.model_used?
    assert_equal "offline", result.model_error
  end

  test "rejects empty and oversized recipes" do
    assert_raises(AllergenLens::InputError) { scan("  ", model: []) }
    assert_raises(AllergenLens::InputError) { scan("a" * 5_001, model: []) }
  end

  test "rejects a photo without text" do
    reader = Struct.new(:text) { def read(_path) = text }.new("")
    scanner = AllergenLens::Scanner.new(reader:, model: FakeModel.new([]))

    assert_raises(AllergenLens::InputError) { scanner.scan_image("blank.png") }
  end

  test "converts to a plain hash" do
    assert_equal(
      { contains: { egg: [ "egg" ] }, check: {}, unrecognised: [], ingredients: [ "egg" ], text: "2 eggs", model_used: true },
      scan("2 eggs", model: [ "egg" ]).to_h
    )
  end

  test "scan needs exactly one source" do
    assert_raises(ArgumentError) { AllergenLens.scan }
    assert_raises(ArgumentError) { AllergenLens.scan(text: "a", image: "b") }
  end

  private
    def scan(text, model:)
      AllergenLens::Scanner.new(model: FakeModel.new(model)).scan_text(text)
    end
end
