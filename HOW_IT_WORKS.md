# How it works

AllergenLens turns a recipe into a draft list of allergens. **The model reads, the rules decide, and a person
confirms.**

```mermaid
flowchart TD
  photo[Photo] -->|Tesseract| text[Recipe text]
  typed[Typed recipe] --> text
  text --> rules1[Rules read the original text]
  text --> model[Model names each ingredient]
  model --> rules2[Same rules read those names]
  model -->|may soften a finding| rules1
  rules1 --> draft[Draft list]
  rules2 --> draft
  draft --> person[A person confirms it]
```

## The answer has three parts

| | Meaning |
|---|---|
| **Contains** | The recipe has this allergen. |
| **Check the packet** | It might. It depends on the brand, or the recipe isn't clear. |
| **Not recognised** | There is no rule for this ingredient, so a person has to look it up. |

## One recipe, step by step

This is a real run. The model's wording can change a little from one run to the next.

```
100g chocklate
50g cocoa-nut
2 eggs
200g gluten-free flour
1 tsp mahleb
```

### 1. Get the text

Typed text is used as it is. Tesseract reads the text out of a photo, on the same server.

### 2. The rules read the original text

The rules are a list of about 450 phrases in [config/rulebook.yml](config/rulebook.yml). Each one says which allergens
an ingredient contains, which ones to check, or that it has none.

| In the recipe | Rule | Finding |
|---|---|---|
| 2 **egg**s | egg contains eggs | contains eggs |
| 50g cocoa-**nut** | nut contains tree nuts | contains tree nuts |
| 200g gluten-free **flour** | flour contains gluten, but the recipe says gluten-free | check gluten |
| 100g chocklate | no match, because of the typo | nothing |
| 1 tsp mahleb | no match | nothing |

- **The longest phrase wins.** "Coconut milk" has its own rule, so it doesn't count as milk.
- **Case, accents, hyphens and simple plurals don't matter.**
- **A claim never clears an allergen.** "Gluten-free", "dairy-free" or "vegan" only turns "contains" into "check the
  packet", and only for that ingredient. "Lactose-free" changes nothing, because lactose-free milk is still milk.

### 3. The model names each ingredient

One request asks a small language model for every ingredient's exact words, its correct name, and up to four synonyms.
The model is never asked about allergens.

| Exact words | Correct name | Synonyms |
|---|---|---|
| chocklate | chocolate | |
| cocoa-nut | coconut | cocoanut, coco-nut, coconut flesh, copra |
| eggs | egg | hen's egg, chicken egg, hen egg |
| gluten-free flour | gluten free flour | |
| mahleb | mahlab | mahleb spice |

### 4. The same rules read those names

This can **add** a finding. "Chocklate" is now "chocolate", which means: check milk and soya.

It can also **soften** one. The rules saw a nut in "cocoa-nut", but the model says it is coconut, and the rulebook knows
coconut isn't one of the 14 allergens. So "contains tree nuts" becomes "check tree nuts". It isn't removed, because the
model could be wrong.

### 5. Put it together

If an allergen is under both "contains" and "check the packet", "contains" wins.

| | |
|---|---|
| **Contains** | Eggs |
| **Check the packet** | Gluten, milk, tree nuts, soya |
| **Not recognised** | mahleb |

### 6. A person confirms it

The result is a draft. The engine has no way to mark it as final.

## Exactly when is it "contains"?

An allergen is listed under "contains" in two cases:

1. **The original text matches a "contains" rule**, there is no "free from" claim on that ingredient, and the model
   doesn't read the words as a known ingredient without that allergen.
2. **The model's correct name matches a "contains" rule**, the words it quoted really are in the recipe, and there is no
   "free from" claim on them.

Every other match goes under "check the packet". That includes all matches on synonyms, and ingredients the model may
have made up.

## What keeps the model in check

| If the model… | …then |
|---|---|
| skips an ingredient | the rules still read the original text |
| makes up an ingredient | its words aren't in the recipe, so it only counts as "check the packet" |
| reads a word wrongly | it can soften a finding, but never remove one |
| gives a synonym that is too specific, such as "milk chocolate" for chocolate | synonyms only count as "check the packet" |
| is down or gives a broken answer | the rules run alone, and the result says so |

## Where it still goes wrong

- **A typo the model can't read either.** The rules don't match it, so the allergen can be missed.
- **A food word that isn't an ingredient.** In "to have a more stick bread", the rules see bread.
- **An ingredient missing from the rulebook.** It is listed as not recognised, but only if the model noticed it.
- **Anything the recipe doesn't say**, such as traces from a shared kitchen.

The [README](README.md#scores) shows how often this happens.

## In the code

| Step | File |
|---|---|
| Reading a photo | [tesseract.rb](lib/allergen_lens/tesseract.rb) |
| Rules and "free from" claims | [rulebook.rb](lib/allergen_lens/rulebook.rb), [rulebook.yml](config/rulebook.yml) |
| Asking the model | [open_router.rb](lib/allergen_lens/open_router.rb) |
| Combining both | [scanner.rb](lib/allergen_lens/scanner.rb) |
| Measuring it | [evaluation.rb](eval/evaluation.rb) |
