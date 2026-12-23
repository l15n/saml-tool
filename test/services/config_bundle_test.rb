require "test_helper"

class ConfigBundleTest < ActiveSupport::TestCase
  setup do
    @cert = Certificate.generate(name: "idp").tap(&:save!)
    @public_cert = Certificate.from_pem(name: "other", certificate_pem: TestCertificates.generate.cert.to_pem).tap(&:save!)
    @application = Application.create!(slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp",
                                       acs_url: "https://sp.example.test/acs", signing_certificate: @cert)
    @application.certificates << @cert << @public_cert
    @application.users.create!(label: "alice", name_id: "alice@example.test",
                               attribute_list: [ { "name" => "app_name", "values" => [ "Alice" ] } ])
  end

  def wipe
    [ User, PublishedCertificate, Application, Certificate ].each(&:delete_all)
  end

  test "the default export has no private keys" do
    json = ConfigBundle.export_json
    assert_no_match "PRIVATE KEY", json
    data = JSON.parse(json)
    assert_equal false, data["includes_private_keys"]
    assert_equal 1, data["version"]
    assert_equal @cert.fingerprint, data["applications"].first["signing_certificate"]
  end

  test "an export with keys includes them only for certificates that have one" do
    data = JSON.parse(ConfigBundle.export_json(include_private_keys: true))
    keys = data["certificates"].to_h { |c| [ c["name"], c.key?("private_key_pem") ] }
    assert_equal({ "idp" => true, "other" => false }, keys)
  end

  test "round trip with keys restores everything" do
    json = ConfigBundle.export_json(include_private_keys: true)
    wipe
    result = ConfigBundle.import_json(json)
    assert_equal({ "certificate" => 2, "application" => 1, "user" => 1 }, result.created)
    app = Application.find_by!(slug: "demo")
    assert_equal @cert.fingerprint, app.signing_certificate.fingerprint
    assert app.signing_certificate.signing_capable?
    assert_equal [ @cert.fingerprint, @public_cert.fingerprint ].sort, app.certificates.map(&:fingerprint).sort
    assert_equal [ { "name" => "app_name", "values" => [ "Alice" ] } ], app.users.first.attribute_list
  end

  test "importing twice changes nothing" do
    json = ConfigBundle.export_json(include_private_keys: true)
    result = ConfigBundle.import_json(json)
    assert_empty result.created
    assert_empty result.updated
    assert_equal({ "certificate" => 2, "application" => 1, "user" => 1 }, result.unchanged)
    assert_equal 2, Certificate.count
  end

  test "without keys the signing certificate is left unset, with a warning" do
    json = ConfigBundle.export_json
    wipe
    result = ConfigBundle.import_json(json)
    app = Application.find_by!(slug: "demo")
    assert_nil app.signing_certificate
    assert_equal 2, app.certificates.count
    assert_match "no signing key", result.warnings.to_sentence
  end

  test "importing without keys never removes a stored key or signing certificate" do
    ConfigBundle.import_json(ConfigBundle.export_json)
    assert @cert.reload.signing_capable?
    assert_equal @cert, @application.reload.signing_certificate
  end

  test "a later import with keys adds the key to a public-only certificate" do
    json_with_keys = ConfigBundle.export_json(include_private_keys: true)
    public_json = ConfigBundle.export_json
    wipe
    ConfigBundle.import_json(public_json)
    assert_not Certificate.find_by!(fingerprint: @cert.fingerprint).signing_capable?
    result = ConfigBundle.import_json(json_with_keys)
    assert_equal 1, result.updated["certificate"]
    assert Certificate.find_by!(fingerprint: @cert.fingerprint).signing_capable?
    assert_equal @cert.fingerprint, Application.find_by!(slug: "demo").signing_certificate.fingerprint
  end

  test "import updates changed fields but does not delete" do
    data = JSON.parse(ConfigBundle.export_json)
    data["applications"].first["name"] = "Renamed"
    data["applications"].first["users"] = []
    result = ConfigBundle.import(data)
    assert_equal 1, result.updated["application"]
    assert_equal "Renamed", @application.reload.name
    assert_equal 1, @application.users.count
  end

  test "a bad entry fails the whole import and saves nothing" do
    data = JSON.parse(ConfigBundle.export_json)
    data["applications"] << { "slug" => "broken", "name" => "Broken", "sp_entity_id" => "x", "acs_url" => "javascript:alert(1)" }
    data["applications"].first["name"] = "Should not stick"
    error = assert_raises(ConfigBundle::Error) { ConfigBundle.import(data) }
    assert_match "http or https", error.message
    assert_equal "Demo", @application.reload.name
    assert_nil Application.find_by(slug: "broken")
  end

  test "rejects other formats, newer versions, bad JSON and oversized input" do
    assert_raises(ConfigBundle::Error) { ConfigBundle.import_json("not json") }
    assert_raises(ConfigBundle::Error) { ConfigBundle.import_json("[]") }
    assert_raises(ConfigBundle::Error) { ConfigBundle.import("format" => "other", "version" => 1) }
    assert_match "version", assert_raises(ConfigBundle::Error) { ConfigBundle.import("format" => "saml-tool-bundle", "version" => 99) }.message
    assert_raises(ConfigBundle::Error) { ConfigBundle.import_json("x" * (ConfigBundle::MAX_BYTES + 1)) }
  end

  test "ignores unknown fields instead of assigning them" do
    data = JSON.parse(ConfigBundle.export_json)
    data["applications"].first["id"] = 999
    data["applications"].first["created_at"] = "2000-01-01"
    ConfigBundle.import(data)
    assert_not_equal 999, @application.reload.id
  end
end
