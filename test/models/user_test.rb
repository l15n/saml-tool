require "test_helper"

class UserTest < ActiveSupport::TestCase
  setup do
    @app = Application.create!(slug: "demo", name: "Demo", sp_entity_id: "urn:example:sp",
                               acs_url: "https://sp.example.test/acs", idp_entity_id: "urn:saml-tool:demo")
  end

  test "turns the attribute list into builder attributes" do
    user = @app.users.create!(label: "alice", name_id: "alice@example.test", attribute_list: [
      { "name" => "roles", "values" => %w[a b], "xsi_type" => "xs:string" }, { "name" => "n", "values" => [ "1" ] }
    ])
    attrs = user.saml_attributes
    assert_equal %w[roles n], attrs.map(&:name)
    assert_equal %w[a b], attrs.first.values
  end

  test "label is unique per application" do
    @app.users.create!(label: "alice", name_id: "a@example.test")
    assert_not @app.users.build(label: "alice", name_id: "b@example.test").valid?
  end

  test "rejects malformed attributes" do
    assert_not @app.users.build(label: "x", name_id: "x", attribute_list: [ { "values" => [] } ]).valid?
    assert_not @app.users.build(label: "x", name_id: "x", attribute_list: [ { "name" => "n", "values" => "str" } ]).valid?
  end
end
