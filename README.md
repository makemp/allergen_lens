# AllergenLens

A Rails engine that reads a bake recipe, typed or photographed, and drafts its list of the 14 UK food allergens.
It uses a small, cheap language model through [OpenRouter](https://openrouter.ai), and plain rules to check its work.

![A recipe photo turned into a draft allergen list](docs/screenshot.png)

## The model doesn't decide

The obvious design is to ask the model "which allergens are in this?". I measured that, and every model I tried
missed allergens or invented some. The default one also gave different answers from one run to the next. So here the
model only does what it is good at, which is reading messy language:

1. **Tesseract** turns a photo into text.
2. **Rules** look for allergens in that text. They live in [config/rulebook.yml](config/rulebook.yml), which anyone can
   read and correct.
3. **The model** (`qwen/qwen4-35b-a3b` by default) quotes each ingredient exactly as written, then gives its correct
   name and a few synonyms: "chocklate" is "chocolate".
4. **The same rules** read those names and add what they find.
5. **A person** confirms the draft.

[HOW_IT_WORKS.md](HOW_IT_WORKS.md) follows one recipe through every step. A few decisions that follow from this:

- The model can add an allergen but never remove one. If it reads a word as something else, such as "cocoa-nut" as
  coconut, "contains nuts" becomes "check the packet".
- Only the corrected name can say "contains". Synonyms can be too specific, such as "milk chocolate" for chocolate, so
  they only count as "check the packet".
- If the words it quotes aren't in the recipe, the ingredient may be made up, so that is "check the packet" too.
- "Gluten-free flour" also becomes "check the packet". A claim in a recipe is not proof.
- Ingredients without a rule are listed, not silently skipped.
- If OpenRouter is down, the rules still run and the page says so.

## Scores

48 baking recipes with 107 allergens between them, picked at random from [based.cooking](https://based.cooking) after
the rulebook was written. The typo rows damage a share of the longer words and add up three rounds of different typos.

| | Rules alone | Model alone | **AllergenLens** |
|---|---|---|---|
| **As written** (107 allergens) | 107 found, 2 wrong | 105 found, 8 wrong | **107 found, 1 wrong** |
| **Typo in 1 word of 4** (321) | 281 found, 5 wrong | 311 found, 31 wrong | **319 found, 2 wrong** |
| **Typo in 3 words of 5** (321) | 187 found, 6 wrong | 311 found, 43 wrong | **314 found, 3 wrong** |

"Found" means listed under "contains", and "wrong" means listed there but not in the recipe. Of the nine allergens
AllergenLens didn't find, eight were under "check the packet" and one was missed completely. That varies with the typos:
other rounds missed up to three of 321, even at the lighter level. This is why a person has to confirm the list.

All six wrong answers come from one coconut flour loaf: its xanthan gum is there "to have a more stick bread", and the
rules take "bread" for an ingredient. I haven't changed the rulebook to fix failures here, because the test would then
stop meaning anything. I did use these recipes to choose between versions of the model step, so expect slightly worse
results on new ones.

An earlier version scored the same with models from four different makers, so I picked Qwen for speed and price: about a
second a recipe, and a small fraction of a cent.

It is a small test, labelled by hand, and it covers text, not photos. Run it yourself with `bin/eval`, `bin/eval 0.25`
and `bin/eval 0.6`.

## Try it

You need Ruby 3.3 or later, [Tesseract](https://tesseract-ocr.github.io) and an
[OpenRouter key](https://openrouter.ai/keys).

```sh
brew install tesseract
export OPEN_ROUTER_API_KEY=...

bundle install
bin/rails server         # http://localhost:3000
```

## Use it in a Rails app

```ruby
# Gemfile
gem "allergen_lens", git: "https://github.com/makemp/allergen_lens.git", branch: "main"
```

```ruby
result = AllergenLens.scan(text: "200g butter, 2 eggs, 100g dark chocolate")
# or AllergenLens.scan(image: "/path/to/recipe.jpg")

result.contains.map { |finding| finding.allergen.name }  # => ["Eggs", "Milk"]
result.check.map { |finding| finding.allergen.name }     # => ["Soya"]
result.unrecognised                                      # => [], or words as written
result.model_used?                                       # => true
```

A scan waits on a network call, so run it in a background job. It raises `AllergenLens::InputError` when the recipe can't be
used and `AllergenLens::OcrError` when Tesseract fails. Nothing is stored, and the engine has no database.

```ruby
# config/initializers/allergen_lens.rb
AllergenLens.configure do |config|
  config.api_key = Rails.application.credentials.open_router_api_key  # default: ENV["OPEN_ROUTER_API_KEY"]
  config.model = "google/gemma-4-31b-it"
end
```

You can also mount the demo page with `mount AllergenLens::Engine => "/allergens"`. It has no login or rate limit, so
add your own before making it public: every scan spends your OpenRouter credit.

Any OpenRouter model with structured outputs should work. Some can't switch reasoning off, so set
`config.reasoning_effort = "low"` for those.

## Privacy

The recipe's text goes to OpenRouter and the company running the model. Each request only allows providers that don't
collect data. Photos stay on your server, because Tesseract reads them there.

## Limits

- This is a drafting aid, not a food safety tool. The seller stays responsible for the final list.
- It knows ingredients, not brands or cross-contamination in the kitchen.
- English only. Printed recipes work much better than handwriting.

## Development

```sh
bin/rails test           # doesn't call OpenRouter
bin/rubocop
bundle exec steep check
```

Released under the [MIT licence](MIT-LICENSE).
