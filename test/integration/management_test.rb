require "test_helper"

class ManagementTest < ActionDispatch::IntegrationTest
  setup do
    @pair = TestCertificates.generate
  end

  def import_certificate(name: "idp", key: true)
    post certificates_path, params: { certificate: { name: name, certificate_pem: @pair.cert.to_pem, private_key_pem: (key ? @pair.key.to_pem : "") } }
  end

  test "layout carries the test-keys banner" do
    get root_path
    assert_response :success
    assert_select ".test-banner", /Test keys only/
  end

  test "import a certificate, never show its key" do
    import_certificate
    assert_redirected_to certificate_path(Certificate.last)
    follow_redirect!
    assert_no_match(/PRIVATE KEY/, response.body)
    assert_match Certificate.last.fingerprint, response.body
    get certificates_path
    assert_response :success
  end

  test "generate a certificate with chosen dates" do
    get new_generated_certificates_path
    assert_response :success
    post generate_certificates_path, params: { certificate: { name: "gen", common_name: "", not_before: "2020-01-01", not_after: "2020-06-01" } }
    cert = Certificate.find_by!(name: "gen")
    assert_redirected_to certificate_path(cert)
    assert cert.expired?
    assert cert.signing_capable?
    follow_redirect!
    assert_no_match "PRIVATE KEY", response.body
  end

  test "generate with a bad range re-renders the form" do
    post generate_certificates_path, params: { certificate: { name: "gen", not_before: "2030-01-01", not_after: "2020-01-01" } }
    assert_response :unprocessable_content
    assert_equal 0, Certificate.count
  end

  test "invalid certificate re-renders the form" do
    post certificates_path, params: { certificate: { name: "bad", certificate_pem: "nope", private_key_pem: "" } }
    assert_response :unprocessable_content
    assert_match "not a valid PEM certificate", response.body
  end

  test "create an application, publish a certificate, add a user" do
    import_certificate
    cert = Certificate.last
    post applications_path, params: { application: { name: "Demo", slug: "demo", sp_entity_id: "urn:example:sp",
      acs_url: "https://sp.example.test/acs", name_id_format: "unspecified", validity_seconds: 300, skew_seconds: 60,
      authn_context: "urn:oasis:names:tc:SAML:2.0:ac:classes:unspecified", signature_algorithm: "rsa-sha256",
      digest_algorithm: "sha256", sign_assertion: "1", sign_response: "1", signing_certificate_id: cert.id, certificate_ids: [ "", cert.id.to_s ] } }
    assert_redirected_to application_path("demo")
    app = Application.find_by!(slug: "demo")
    assert_equal "urn:saml-tool:demo", app.idp_entity_id
    assert_equal [ cert ], app.certificates.to_a

    post application_users_path("demo"), params: { user: { label: "alice", name_id: "alice@example.test", name_id_format: "" },
      attributes: { "0" => { name: "app_name", values: "Alice" }, "1" => { name: "" } } }
    assert_redirected_to application_path("demo")
    assert_equal [ { "name" => "app_name", "values" => [ "Alice" ] } ], app.users.first.attribute_list

    get application_path("demo")
    assert_response :success
    assert_match sso_url(slug: "demo"), response.body
    assert_match "alice@example.test", response.body
    get edit_application_path("demo")
    assert_response :success
    get edit_application_user_path("demo", app.users.first)
    assert_response :success
  end

  test "an application with a javascript: ACS URL is rejected" do
    post applications_path, params: { application: { name: "Bad", slug: "bad", sp_entity_id: "x", acs_url: "javascript:alert(1)" } }
    assert_response :unprocessable_content
    assert_nil Application.find_by(slug: "bad")
  end

  test "deleting works" do
    import_certificate
    delete certificate_path(Certificate.last)
    assert_redirected_to certificates_path
    assert_equal 0, Certificate.count
  end
end
