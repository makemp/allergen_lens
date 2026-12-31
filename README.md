# AllergenLens

A Rails engine that reads a bake recipe, typed or photographed, and drafts its list of the 14 UK food allergens.
It uses a small language model that runs on your own machine. No recipe leaves it.

![A recipe photo turned into a draft allergen list](docs/screenshot.png)

## The model doesn't decide

The obvious design is to ask the model "which allergens are in this?". I tried it, and a 3B model misses more than one
in four. So here the model only does what it is good at, which is reading messy language:

1. **Tesseract** turns a photo into text.
2. **Rules** look for allergens in that text. They live in [config/rulebook.yml](config/rulebook.yml), which anyone can
   read and correct.
3. **The model** (`llama3.2`, through Ollama) lists the ingredients, fixing typos: "flor" becomes "flour".
4. **The same rules** read the model's list and add what they find.
5. **A person** confirms the draft.

A few decisions that follow from this:

- The model can add an allergen but never remove one.
- If the model names something that doesn't resemble any word in the recipe, it is shown as "check the packet", not
  "contains".
- "Gluten-free flour" also becomes "check the packet". A claim in a recipe is not proof.
- Ingredients without a rule are listed, not silently skipped.
- If Ollama is down, the rules still run and the page says so.

## Scores

24 baking recipes with 54 allergens between them, picked at random from
[based.cooking](https://based.cooking) after the rulebook was written. I haven't changed the rules to fix the mistakes
below, because the test would then stop meaning anything.

**As written**

| | Fully right | Allergens found | Missed | Wrongly reported |
|---|---|---|---|---|
| Model alone | 11 of 24 | 39 of 54 | 15 | 5 |
| Rules alone | 23 of 24 | 54 of 54 | 0 | 1 |
| **AllergenLens** | **23 of 24** | **54 of 54** | **0** | **1** |

**With a typo in about one word in four**

| | Fully right | Allergens found | Missed | Wrongly reported |
|---|---|---|---|---|
| Model alone | 7 of 24 | 39 of 54 | 15 | 16 |
| Rules alone | 17 of 24 | 47 of 54 | 7 | 1 |
| **AllergenLens** | **22 of 24** | **53 of 54** | **1** | **1** |

The miss is a misspelled flour the model didn't repair. The false alarm is "cocoa-nut", an old spelling of coconut that
the rules read as a nut.

It is a small test, labelled by hand, with one round of random typos. It covers text, not photos. Run it yourself with
`bin/eval` and `bin/eval --typos`.

## Try it

You need Ruby 3.3 or later, [Tesseract](https://tesseract-ocr.github.io) and [Ollama](https://ollama.com).

```sh
brew install tesseract ollama
ollama serve             # leave running, or start the Ollama app
ollama pull llama3.2     # about 2 GB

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
result.unrecognised                                      # => []
result.model_used?                                       # => true
```

A scan takes seconds, so call it from a background job. It raises `AllergenLens::InputError` when the recipe can't be
used and `AllergenLens::OcrError` when Tesseract fails. Nothing is stored, and the engine has no database.

```ruby
# config/initializers/allergen_lens.rb
AllergenLens.configure do |config|
  config.ollama_url = "http://ollama.internal:11434"
  config.model = "llama3.2"
end
```

You can also mount the demo page with `mount AllergenLens::Engine => "/allergens"`. It has no login or rate limit, so
add your own before making it public.

## Limits

- This is a drafting aid, not a food safety tool. The seller stays responsible for the final list.
- It knows ingredients, not brands or cross-contamination in the kitchen.
- English only. Printed recipes work much better than handwriting.

## Development

```sh
bin/rails test           # doesn't need Ollama
bin/rubocop
bundle exec steep check
```

Released under the [MIT licence](MIT-LICENSE).
