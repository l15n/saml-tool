require "test_helper"

class ApplicationTest < ActiveSupport::TestCase
  def valid_attrs(**o)
    { slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp", acs_url: "https://sp.example.test/acs",
      idp_entity_id: "urn:saml-tool:demo" }.merge(o)
  end

  test "valid with defaults" do
    app = Application.new(valid_attrs)
    assert app.valid?, app.errors.full_messages.inspect
    assert_equal "unspecified", app.name_id_format
    assert_equal "rsa-sha256", app.signature_algorithm
  end

  test "ACS URL must be http or https" do
    [ "javascript:alert(1)", "data:text/html,x", "ftp://x.test/a", "not a url", "https:///nohost" ].each do |bad|
      assert_not Application.new(valid_attrs(acs_url: bad)).valid?, bad
    end
    assert Application.new(valid_attrs(acs_url: "http://localhost:3000/saml/acs")).valid?
  end

  test "slug format and uniqueness" do
    assert_not Application.new(valid_attrs(slug: "Bad Slug")).valid?
    Application.create!(valid_attrs)
    assert_not Application.new(valid_attrs).valid?
  end

  test "signing certificate needs a private key" do
    pair = TestCertificates.generate
    public_only = Certificate.from_pem(name: "pub", certificate_pem: pair.cert.to_pem).tap(&:save!)
    app = Application.new(valid_attrs(signing_certificate: public_only))
    assert_not app.valid?
    assert_includes app.errors[:signing_certificate], "has no private key and cannot sign"
  end

  test "the signing certificate does not have to be published" do
    pair = TestCertificates.generate
    cert = Certificate.from_pem(name: "k", certificate_pem: pair.cert.to_pem, private_key_pem: pair.key.to_pem).tap(&:save!)
    app = Application.create!(valid_attrs(signing_certificate: cert))
    assert_empty app.certificates
  end
end
