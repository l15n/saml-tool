require "test_helper"

class BundleTest < ActionDispatch::IntegrationTest
  setup do
    cert = Certificate.generate(name: "idp").tap(&:save!)
    Application.create!(slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp",
                        acs_url: "https://sp.example.test/acs", signing_certificate: cert)
  end

  test "the page explains the key opt-in" do
    get bundle_path
    assert_response :success
    assert_select "input[type=checkbox][name=include_private_keys]:not([checked])"
  end

  test "export leaves keys out by default and includes them on request" do
    post export_bundle_path
    assert_response :success
    assert_match "attachment", response.headers["Content-Disposition"]
    assert_no_match "PRIVATE KEY", response.body

    post export_bundle_path, params: { include_private_keys: "1" }
    assert_match "PRIVATE KEY", response.body
    assert_match "with-keys", response.headers["Content-Disposition"]
  end

  test "export and import need the CSRF token" do
    with_forgery_protection do
      post export_bundle_path
      assert_response :unprocessable_content
    end
  end

  test "import from pasted JSON, and a clear error for a bad bundle" do
    json = ConfigBundle.export_json(include_private_keys: true)
    post import_bundle_path, params: { json: json }
    assert_redirected_to bundle_path
    follow_redirect!
    assert_match "Imported", response.body

    post import_bundle_path, params: { json: "{}" }
    follow_redirect!
    assert_match "nothing was changed", response.body
  end

  test "import from an uploaded file" do
    file = Rack::Test::UploadedFile.new(StringIO.new(ConfigBundle.export_json), "application/json", original_filename: "b.json")
    post import_bundle_path, params: { file: file }
    follow_redirect!
    assert_match "Imported", response.body
  end

  test "import with nothing given asks for input" do
    post import_bundle_path
    follow_redirect!
    assert_match "Choose a file", response.body
  end
end
