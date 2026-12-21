require "test_helper"

# The tool has no authentication, so the Host allowlist is its only guard
# against DNS rebinding. It must be enforced in every environment.
class HostAuthorizationTest < ActionDispatch::IntegrationTest
  test "allowed host is served" do
    host! "localhost"
    get "/up"
    assert_response :success
  end

  test "127.0.0.1 is served" do
    host! "127.0.0.1"
    get "/up"
    assert_response :success
  end

  test "unknown host is rejected" do
    host! "evil.test"
    get "/up"
    assert_response :forbidden
  end
end
