require "test_helper"

class TesseractTest < ActiveSupport::TestCase
  test "reads a recipe photo" do
    skip "tesseract is not installed" unless system("tesseract", "--version", out: File::NULL, err: File::NULL)

    text = AllergenLens::Tesseract.new.read(file_fixture("recipe.png"))

    assert_match(/butter/i, text)
    assert_match(/marzipan/i, text)
  end

  test "refuses a text file dressed up as a photo" do
    Tempfile.create([ "paths", ".png" ]) do |file|
      file.write("/etc/hosts")
      file.flush

      assert_raises(AllergenLens::InputError) { AllergenLens::Tesseract.new.read(file.path) }
    end
  end

  test "refuses an oversized photo" do
    with_config(max_image_bytes: 10) do
      assert_raises(AllergenLens::InputError) { AllergenLens::Tesseract.new.read(file_fixture("recipe.png")) }
    end
  end

  test "explains a missing, failing or stuck tesseract" do
    { "no-such-command" => /not installed/, "false" => /could not be read/, script("sleep 5") => /too long/ }.each do |command, message|
      with_config(tesseract_command: command, ocr_timeout: 0.5) do
        error = assert_raises(AllergenLens::OcrError) { AllergenLens::Tesseract.new.read(file_fixture("recipe.png")) }
        assert_match message, error.message
      end
    end
  end

  private
    def script(body)
      path = File.join(Dir.mktmpdir, "tesseract")
      File.write(path, "#!/bin/sh\nexec #{body}\n")
      File.chmod(0o755, path)
      path
    end
end
