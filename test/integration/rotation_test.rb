require "test_helper"
require "onelogin/ruby-saml"

class RotationTest < ActionDispatch::IntegrationTest
  setup do
    @old = Certificate.generate(name: "old").tap(&:save!)
    @new = Certificate.generate(name: "new").tap(&:save!)
    @public_only = Certificate.from_pem(name: "public", certificate_pem: TestCertificates.generate.cert.to_pem).tap(&:save!)
    @application = Application.create!(name: "Demo", slug: "demo", sp_entity_id: "urn:example:sp",
                                       acs_url: "https://sp.example.test/acs", signing_certificate: @old)
    @application.certificates << @old
  end

  def published_fingerprints
    doc = Nokogiri::XML(@response.body)
    doc.xpath("//ds:X509Certificate", "ds" => "http://www.w3.org/2000/09/xmldsig#").map do |n|
      OpenSSL::Digest::SHA256.hexdigest(Base64.decode64(n.text))
    end
  end

  test "rotate: publish the new certificate, switch signing, unpublish the old one" do
    post publish_application_certificate_path("demo", @new)
    get metadata_path(slug: "demo")
    assert_equal [ @old.fingerprint, @new.fingerprint ].sort, published_fingerprints.sort

    post sign_application_certificate_path("demo", @new)
    assert_equal @new, @application.reload.signing_certificate

    delete unpublish_application_certificate_path("demo", @old)
    get metadata_path(slug: "demo")
    assert_equal [ @new.fingerprint ], published_fingerprints
  end

  test "publishing twice does not duplicate" do
    2.times { post publish_application_certificate_path("demo", @new) }
    assert_equal 1, @application.published_certificates.where(certificate: @new).count
  end

  test "a certificate without a key cannot be the signing certificate" do
    post sign_application_certificate_path("demo", @public_only)
    assert_redirected_to application_path("demo")
    assert_equal @old, @application.reload.signing_certificate
    follow_redirect!
    assert_match "cannot sign", response.body
  end

  test "the application page lists fingerprints and the controls" do
    get application_path("demo")
    assert_response :success
    assert_match @old.fingerprint.first(16), response.body
    assert_select "form[action=?]", sign_application_certificate_path("demo", @new)
    assert_select "form[action=?]", publish_application_certificate_path("demo", @new)
  end

  test "an unpublished signing certificate is allowed and flagged" do
    delete unpublish_application_certificate_path("demo", @old)
    assert_equal @old, @application.reload.signing_certificate
    get application_path("demo")
    assert_match "not published", response.body
  end

  # Logs in through the SSO screens and validates the posted response against
  # one certificate, as an SP that trusts only that certificate would.
  def login_valid_against?(certificate)
    post sso_response_path(slug: "demo"), params: { name_id: "alice@example.test", name_id_format: "emailAddress" }
    encoded = css_select("form#acs-form input[name=SAMLResponse]").first["value"]
    s = OneLogin::RubySaml::Settings.new
    s.sp_entity_id = "urn:example:sp"
    s.assertion_consumer_service_url = "https://sp.example.test/acs"
    s.idp_entity_id = @application.idp_entity_id
    s.idp_cert = certificate.certificate_pem
    OneLogin::RubySaml::Response.new(encoded, settings: s).is_valid?
  end

  test "after the switch, an SP holding only the old certificate rejects the login" do
    assert login_valid_against?(@old)
    assert_not login_valid_against?(@new)

    post sign_application_certificate_path("demo", @new)
    assert login_valid_against?(@new)
    assert_not login_valid_against?(@old)
  end
end
