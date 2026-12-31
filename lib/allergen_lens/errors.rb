module AllergenLens
  class Error < StandardError; end

  # The recipe itself can't be used: empty, too long, not a photo. The message
  # is written for the person who submitted it.
  class InputError < Error; end

  # Tesseract is missing, crashed or took too long.
  class OcrError < Error; end

  # The language model is unreachable or gave an unusable answer. The scanner
  # recovers from this one by falling back to the rules.
  class ModelError < Error; end
end
