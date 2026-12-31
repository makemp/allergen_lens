require "test_helper"

class RulebookTest < ActiveSupport::TestCase
  test "finds the allergens in an ordinary recipe" do
    assert_equal %i[egg gluten milk], contained("200g butter, 2 large eggs, 180g plain flour")
  end

  test "the longest phrase wins" do
    {
      "coconut milk" => [], "cocoa butter" => [], "cream of tartar" => [], "rice flour" => [], "chestnuts" => [],
      "almond flour" => %i[nuts], "peanut butter" => %i[peanuts], "oat milk" => %i[gluten], "soya milk" => %i[soya],
      "white chocolate" => %i[milk], "fish slice" => []
    }.each { |ingredient, allergens| assert_equal allergens, contained(ingredient), ingredient }
  end

  test "does not match inside longer words" do
    assert_empty contained("doughnut sugar, nutmeg, butternut squash, eggplant, brandy")
  end

  test "cream is a verb too" do
    assert_empty contained("Cream the margarine and sugar")
  end

  test "ignores case, accents, hyphens and plurals" do
    assert_equal %i[milk], contained("CRÈME FRAÎCHE")
    assert_equal %i[gluten], contained("Self-raising FLOUR")
    assert_equal %i[nuts], contained("pecans")
  end

  test "a free-from claim turns contains into check, and never clears it" do
    assert_empty contained("gluten-free flour")
    assert_equal %i[gluten], checked("gluten-free flour")
    assert_empty contained("vegan butter")
    assert_includes checked("vegan butter"), :milk
    assert_empty contained("non-dairy butter")
  end

  test "a free-from claim only covers its own ingredient" do
    assert_equal %i[milk], contained("dairy-free chocolate, butter")
  end

  test "lactose-free is still milk and wheat-free is still a gluten risk" do
    assert_equal %i[milk], contained("lactose-free milk")
    assert_equal %i[gluten], contained("wheat-free flour")
  end

  test "brand-dependent ingredients are for checking" do
    assert_empty contained("dark chocolate")
    assert_equal %i[milk soya], checked("dark chocolate")
  end

  test "recognises ingredients without allergens" do
    assert rulebook.recognises?("caster sugar")
    assert_not rulebook.recognises?("dragon fruit")
  end

  test "copes with broken encoding" do
    assert_equal %i[milk], contained("butter \xFF".dup.force_encoding("UTF-8"))
  end

  test "covers all 14 allergens" do
    text = "celery, flour, prawns, eggs, anchovies, lupin, milk, squid, mustard, almonds, peanuts, tahini, tofu, e220"
    assert_equal AllergenLens::Allergen.all.map(&:key).sort, contained(text)
  end

  private
    def rulebook = AllergenLens::Rulebook.default
    def contained(text) = at_level(text, :contains)
    def checked(text) = at_level(text, :check)

    def at_level(text, level)
      rulebook.hits(text).select { |hit| hit.level == level }.map { |hit| hit.allergen.key }.uniq.sort
    end
end
