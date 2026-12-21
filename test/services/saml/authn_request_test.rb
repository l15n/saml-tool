require "test_helper"

module Saml
  class AuthnRequestTest < ActiveSupport::TestCase
    XML = <<~XML.delete("\n").freeze
      <samlp:AuthnRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion" ID="_abc" Version="2.0" IssueInstant="2026-12-21T00:00:00Z" Destination="https://idp.example.test/sso" AssertionConsumerServiceURL="https://sp.example.test/acs">
      <saml:Issuer>urn:example:sp</saml:Issuer>
      <samlp:NameIDPolicy Format="urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress"/>
      </samlp:AuthnRequest>
    XML

    def redirect_encode(xml)
      deflater = Zlib::Deflate.new(Zlib::DEFAULT_COMPRESSION, -Zlib::MAX_WBITS)
      Base64.strict_encode64(deflater.deflate(xml, Zlib::FINISH))
    end

    test "parses a Redirect-binding request" do
      r = AuthnRequest.parse(redirect_encode(XML))
      assert r.valid?, r.error
      assert_equal "_abc", r.id
      assert_equal "urn:example:sp", r.issuer
      assert_equal "https://sp.example.test/acs", r.acs_url
      assert_equal "https://idp.example.test/sso", r.destination
      assert_equal "urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress", r.name_id_policy_format
    end

    test "parses a POST-binding request" do
      r = AuthnRequest.parse(Base64.strict_encode64(XML), binding: :post)
      assert r.valid?, r.error
      assert_equal "_abc", r.id
    end

    test "reports garbage instead of raising" do
      r = AuthnRequest.parse("%%%not-base64-deflate")
      assert_not r.valid?
      assert r.error.present?
      assert_equal "%%%not-base64-deflate", r.raw
    end

    test "rejects a DOCTYPE" do
      xml = %(<!DOCTYPE x [<!ENTITY e "boom">]>) + XML
      r = AuthnRequest.parse(Base64.strict_encode64(xml), binding: :post)
      assert_not r.valid?
      assert_match(/DOCTYPE/, r.error)
    end

    test "rejects an oversized inflated request" do
      big = "<samlp:AuthnRequest xmlns:samlp=\"urn:oasis:names:tc:SAML:2.0:protocol\">#{" " * 2.megabytes}</samlp:AuthnRequest>"
      r = AuthnRequest.parse(redirect_encode(big))
      assert_not r.valid?
      assert_match(/too large/, r.error)
    end

    test "recognises a LogoutRequest" do
      xml = %(<samlp:LogoutRequest xmlns:samlp="urn:oasis:names:tc:SAML:2.0:protocol" xmlns:saml="urn:oasis:names:tc:SAML:2.0:assertion" ID="_l"><saml:Issuer>x</saml:Issuer><saml:NameID>a</saml:NameID></samlp:LogoutRequest>)
      r = AuthnRequest.parse(Base64.strict_encode64(xml), binding: :post)
      assert r.logout_request?
      assert_not r.valid?
    end

    test "blank input is not present" do
      assert_not AuthnRequest.parse("").present?
    end
  end
end
