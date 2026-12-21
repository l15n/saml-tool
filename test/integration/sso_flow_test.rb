require "test_helper"
require "onelogin/ruby-saml"

class SsoFlowTest < ActionDispatch::IntegrationTest
  ACS = "https://sp.example.test/acs".freeze

  setup do
    @pair = TestCertificates.generate
    @cert = Certificate.from_pem(name: "idp", certificate_pem: @pair.cert.to_pem, private_key_pem: @pair.key.to_pem).tap(&:save!)
    @application = Application.create!(slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp", acs_url: ACS,
                               idp_entity_id: "urn:saml-tool:demo", signing_certificate: @cert)
    @application.certificates << @cert
  end

  def redirect_request(xml)
    deflater = Zlib::Deflate.new(Zlib::DEFAULT_COMPRESSION, -Zlib::MAX_WBITS)
    Base64.strict_encode64(deflater.deflate(xml, Zlib::FINISH))
  end

  def authn_request(acs: ACS)
    %(<samlp:AuthnRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion" ID="_req1" Version="2.0" AssertionConsumerServiceURL="#{acs}"><saml:Issuer>urn:example:sp</saml:Issuer></samlp:AuthnRequest>)
  end

  def sso_response_params(**o)
    { name_id: "alice@example.test", name_id_format: "emailAddress", relay_state: "rs-1", in_response_to: "_req1",
      attributes: { "0" => { name: "app_name", values: "安藤 太郎" }, "1" => { name: "roles", values: "a\nb" }, "2" => { name: "" } } }.merge(o)
  end

  def posted_response
    form = css_select("form#acs-form").first
    assert form, "expected the ACS form"
    [ form["action"], css_select("form#acs-form input[name=SAMLResponse]").first["value"], css_select("form#acs-form input[name=RelayState]").first&.[]("value") ]
  end

  def ruby_saml_response(encoded)
    s = OneLogin::RubySaml::Settings.new
    s.sp_entity_id = "urn:example:sp"
    s.assertion_consumer_service_url = ACS
    s.idp_entity_id = "urn:saml-tool:demo"
    s.idp_cert = @pair.cert.to_pem
    s.security[:want_assertions_signed] = true
    OneLogin::RubySaml::Response.new(encoded, settings: s, matches_request_id: "_req1")
  end

  test "SP-initiated: shows the parsed request" do
    get sso_path(slug: "demo", SAMLRequest: redirect_request(authn_request), RelayState: "rs-1")
    assert_response :success
    assert_select "dt", text: "ID"
    assert_match "_req1", response.body
    assert_select "input[name=in_response_to][value=_req1]"
    assert_select "input[name=relay_state][value=rs-1]"
  end

  test "POST binding is accepted without a CSRF token" do
    with_forgery_protection do
      post sso_path(slug: "demo"), params: { SAMLRequest: Base64.strict_encode64(authn_request), RelayState: "x" }
      assert_response :success
      assert_select "input[name=in_response_to][value=_req1]"
    end
  end

  test "works with no SAMLRequest and with an unparseable one" do
    get idp_init_path(slug: "demo")
    assert_response :success
    get sso_path(slug: "demo", SAMLRequest: "%%garbage")
    assert_response :success
    assert_match "Could not parse", response.body
  end

  test "request-derived values are escaped" do
    evil = %(<script>alert(1)</script>)
    get sso_path(slug: "demo", SAMLRequest: evil, RelayState: evil)
    assert_response :success
    assert_no_match(/<script>alert\(1\)<\/script>/, response.body)
    assert_match "&lt;script&gt;", response.body
  end

  test "a LogoutRequest gets a clear message" do
    xml = %(<samlp:LogoutRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion" ID="_l"><saml:Issuer>x</saml:Issuer></samlp:LogoutRequest>)
    get sso_path(slug: "demo", SAMLRequest: redirect_request(xml))
    assert_match "single logout is not supported", response.body
  end

  test "builds a signed response, posts to the configured ACS, echoes RelayState" do
    with_forgery_protection do
      post sso_response_path(slug: "demo"), params: sso_response_params, headers: csrf_headers
    end
    assert_response :success
    action, encoded, relay = posted_response
    assert_equal ACS, action
    assert_equal "rs-1", relay
    saml = ruby_saml_response(encoded)
    assert saml.is_valid?, saml.errors.inspect
    assert_equal "alice@example.test", saml.name_id
    assert_equal "安藤 太郎", saml.attributes["app_name"]
    assert_equal %w[a b], saml.attributes.multi("roles")
  end

  test "preview shows the XML and does not auto-submit" do
    post sso_response_path(slug: "demo"), params: sso_response_params(preview: "1")
    assert_response :success
    assert_select "pre.xml"
    assert_no_match(/getElementById\("acs-form"\)\.submit/, response.body)
  end

  test "the requested ACS URL is only used when explicitly chosen, and only if http(s)" do
    post sso_response_path(slug: "demo"), params: sso_response_params(requested_acs_url: "https://other.example.test/acs")
    assert_equal ACS, posted_response.first

    post sso_response_path(slug: "demo"), params: sso_response_params(use_requested_acs: "1", requested_acs_url: "https://other.example.test/acs")
    assert_equal "https://other.example.test/acs", posted_response.first

    post sso_response_path(slug: "demo"), params: sso_response_params(use_requested_acs: "1", requested_acs_url: "javascript:alert(1)")
    assert_redirected_to sso_path(slug: "demo")
  end

  test "no signing certificate means no response" do
    @application.update!(signing_certificate: nil)
    post sso_response_path(slug: "demo"), params: sso_response_params
    assert_redirected_to sso_path(slug: "demo")
  end

  test "the response endpoint is protected against CSRF" do
    with_forgery_protection do
      post sso_response_path(slug: "demo"), params: sso_response_params
      assert_response :unprocessable_content
    end
  end

  test "metadata lists the published certificate" do
    get metadata_path(slug: "demo")
    assert_response :success
    parsed = OneLogin::RubySaml::IdpMetadataParser.new.parse_to_hash(response.body)
    assert_equal "urn:saml-tool:demo", parsed[:idp_entity_id]
    assert_equal sso_url(slug: "demo"), parsed[:idp_sso_service_url]
  end

  test "certificate download never exposes the private key" do
    get certificate_path(@cert, format: :pem)
    assert_response :success
    assert_match "BEGIN CERTIFICATE", response.body
    assert_no_match(/PRIVATE KEY/, response.body)
    get certificate_path(@cert)
    assert_no_match(/PRIVATE KEY/, response.body)
  end

  private

  def with_forgery_protection
    old = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = old
  end

  # Fetches a real token from a page with a form, as a browser would.
  def csrf_headers
    get idp_init_path(slug: "demo")
    { "X-CSRF-Token" => css_select("meta[name=csrf-token]").first["content"] }
  end
end
