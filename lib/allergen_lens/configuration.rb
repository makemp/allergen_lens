module AllergenLens
  class Configuration
    attr_accessor :api_key, :api_url, :model, :reasoning_effort, :model_timeout,
                  :tesseract_command, :ocr_language, :ocr_timeout,
                  :max_text_length, :max_image_bytes

    def initialize
      @api_key = ENV["OPEN_ROUTER_API_KEY"]
      @api_url = "https://openrouter.ai/api/v1"
      @model = ENV.fetch("ALLERGEN_LENS_MODEL", "qwen/qwen4-35b-a3b")
      @reasoning_effort = "none"
      @model_timeout = 20
      @tesseract_command = "tesseract"
      @ocr_language = "eng"
      @ocr_timeout = 20
      @max_text_length = 5_000
      @max_image_bytes = 10 * 1024 * 1024
    end
  end
end
