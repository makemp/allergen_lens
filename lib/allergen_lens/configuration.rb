module AllergenLens
  class Configuration
    attr_accessor :ollama_url, :model, :model_timeout,
                  :tesseract_command, :ocr_language, :ocr_timeout,
                  :max_text_length, :max_image_bytes

    def initialize
      @ollama_url = ENV.fetch("OLLAMA_URL", "http://127.0.0.1:11434")
      @model = ENV.fetch("ALLERGEN_LENS_MODEL", "llama3.2")
      @model_timeout = 60
      @tesseract_command = "tesseract"
      @ocr_language = "eng"
      @ocr_timeout = 20
      @max_text_length = 5_000
      @max_image_bytes = 10 * 1024 * 1024
    end
  end
end
