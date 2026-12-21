require "test_helper"
require "onelogin/ruby-saml"

module Saml
  class MetadataBuilderTest < ActiveSupport::TestCase
    test "lists every published certificate and both bindings" do
      app = Application.create!(slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp",
                                acs_url: "https://sp.example.test/acs", idp_entity_id: "urn:saml-tool:demo")
      pairs = Array.new(2) { TestCertificates.generate }
      pairs.each_with_index do |p, i|
        c = Certificate.from_pem(name: "c#{i}", certificate_pem: p.cert.to_pem, private_key_pem: p.key.to_pem).tap(&:save!)
        app.published_certificates.create!(certificate: c)
      end

      xml = MetadataBuilder.new(application: app, sso_url: "https://localhost:19190/apps/demo/sso").build
      parsed = OneLogin::RubySaml::IdpMetadataParser.new.parse_to_hash(xml)
      assert_equal "urn:saml-tool:demo", parsed[:idp_entity_id]
      assert_equal "https://localhost:19190/apps/demo/sso", parsed[:idp_sso_service_url]
      doc = Nokogiri::XML(xml)
      assert_equal 2, doc.xpath("//md:KeyDescriptor[@use='signing']", md: MetadataBuilder::NS_MD).size
      assert_equal 2, doc.xpath("//md:SingleSignOnService", md: MetadataBuilder::NS_MD).size
    end
  end
end
