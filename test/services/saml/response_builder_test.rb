require "test_helper"
require "onelogin/ruby-saml"

module Saml
  class ResponseBuilderTest < ActiveSupport::TestCase
    AUDIENCE = "urn:example:sp".freeze
    ACS = "https://sp.example.test/acs".freeze
    ISSUER = "urn:example:idp".freeze

    setup do
      @now = Time.utc(2026, 12, 21, 3, 0, 0)
      @pair = TestCertificates.generate
      travel_to @now
    end

    teardown { travel_back }

    def attributes
      [
        ResponseBuilder::Attribute.new(name: "app_name", values: "安藤 太郎 <test> & co"),
        ResponseBuilder::Attribute.new(name: "roles", values: %w[admin viewer]),
        ResponseBuilder::Attribute.new(name: "age", values: "42", xsi_type: "xs:integer")
      ]
    end

    def build(**overrides)
      ResponseBuilder.new(
        idp_entity_id: ISSUER, audience: AUDIENCE, acs_url: ACS,
        name_id: "alice@example.test", attributes: attributes,
        certificate: @pair.cert, private_key: @pair.key, now: @now, **overrides
      )
    end

    def settings(cert: @pair.cert, **security)
      s = OneLogin::RubySaml::Settings.new
      s.sp_entity_id = AUDIENCE
      s.assertion_consumer_service_url = ACS
      s.idp_entity_id = ISSUER
      s.idp_cert = cert.to_pem
      s.security[:want_assertions_signed] = false
      security.each { |k, v| s.security[k] = v }
      s
    end

    # Verifies the exact string we would post: base64-decoded from the form field.
    def verify(builder, cert: @pair.cert, **security)
      posted = builder.build_base64
      response = OneLogin::RubySaml::Response.new(posted, settings: settings(cert: cert, **security))
      [ response, response.is_valid? ]
    end

    test "response and assertion signed: valid, claims intact" do
      response, valid = verify(build, want_assertions_signed: true, want_messages_signed: true)
      assert valid, response.errors.inspect
      assert_equal "alice@example.test", response.name_id
      assert_equal "安藤 太郎 <test> & co", response.attributes["app_name"]
      assert_equal %w[admin viewer], response.attributes.multi("roles")
      assert_equal "42", response.attributes["age"]
      assert_equal [ AUDIENCE ], response.audiences
    end

    test "assertion-only signature is valid" do
      response, valid = verify(build(sign_response: false), want_assertions_signed: true)
      assert valid, response.errors.inspect
    end

    test "response-only signature is valid" do
      response, valid = verify(build(sign_assertion: false))
      assert valid, response.errors.inspect
    end

    test "SHA-1 algorithms are selectable" do
      response, valid = verify(build(signature_algorithm: "rsa-sha1", digest_algorithm: "sha1"))
      assert valid, response.errors.inspect
    end

    test "a changed byte after signing is rejected" do
      posted = Base64.decode64(build.build_base64).sub("alice@example.test", "mallory@example.test")
      response = OneLogin::RubySaml::Response.new(Base64.strict_encode64(posted), settings: settings)
      assert_not response.is_valid?
    end

    test "a different certificate is rejected" do
      other = TestCertificates.generate(cn: "someone-else")
      _response, valid = verify(build, cert: other.cert)
      assert_not valid
    end

    test "unsigned response is not accepted when signatures are wanted" do
      _response, valid = verify(build(sign_assertion: false, sign_response: false), want_assertions_signed: true)
      assert_not valid
    end

    test "InResponseTo appears on response and subject confirmation only when given" do
      xml = Base64.decode64(build(in_response_to: "_req123").build_base64)
      assert_equal 2, xml.scan('InResponseTo="_req123"').size
      assert_no_match(/InResponseTo/, Base64.decode64(build.build_base64))
    end

    test "destination, recipient and conditions are set" do
      xml = Nokogiri::XML(Base64.decode64(build.build_base64))
      ns = { "samlp" => ResponseBuilder::NS_PROTOCOL, "saml" => ResponseBuilder::NS_ASSERTION }
      assert_equal ACS, xml.at_xpath("/samlp:Response", ns)["Destination"]
      assert_equal ACS, xml.at_xpath("//saml:SubjectConfirmationData", ns)["Recipient"]
      conditions = xml.at_xpath("//saml:Conditions", ns)
      assert_equal "2026-12-21T02:59:00Z", conditions["NotBefore"]
      assert_equal "2026-12-21T03:05:00Z", conditions["NotOnOrAfter"]
    end

    test "the signature sits directly after the issuer in both elements" do
      xml = Nokogiri::XML(Base64.decode64(build.build_base64))
      ns = { "samlp" => ResponseBuilder::NS_PROTOCOL, "saml" => ResponseBuilder::NS_ASSERTION, "ds" => ResponseBuilder::NS_DSIG }
      assert xml.at_xpath("/samlp:Response/saml:Issuer/following-sibling::*[1][self::ds:Signature]", ns)
      assert xml.at_xpath("//saml:Assertion/saml:Issuer/following-sibling::*[1][self::ds:Signature]", ns)
    end

    test "no attributes means no AttributeStatement" do
      xml = Base64.decode64(build(attributes: []).build_base64)
      assert_no_match(/AttributeStatement/, xml)
    end
  end
end
