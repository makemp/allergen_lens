require "test_helper"

class ScansTest < ActionDispatch::IntegrationTest
  # Nothing listens on port 1, so these also cover running without the model.
  setup do
    @ollama_url = AllergenLens.config.ollama_url
    AllergenLens.config.ollama_url = "http://127.0.0.1:1"
  end

  teardown { AllergenLens.config.ollama_url = @ollama_url }

  test "shows the form" do
    get "/"

    assert_response :success
    assert_select "textarea[name=text]"
    assert_select "input[type=file][name=photo]"
  end

  test "scans a typed recipe" do
    post "/scan", params: { text: "200g butter\ndark chocolate" }

    assert_response :success
    assert_select ".findings.contains li", text: /Milk\s+butter/
    assert_select ".findings.check li", text: /Soya/
    assert_select ".notice.error", text: /model didn’t run/
    assert_select "textarea", text: /200g butter/
  end

  test "escapes what people type" do
    post "/scan", params: { text: "<script>alert(1)</script> egg" }

    assert_response :success
    assert_no_match "<script>alert", response.body
  end

  test "explains unusable input" do
    post "/scan", params: { text: "" }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: "Add a recipe first."

    post "/scan", params: { photo: fixture_file_upload("notes.txt", "image/png") }
    assert_response :unprocessable_content
    assert_select "[role=alert]", text: /JPEG, PNG or WebP/
  end
end
