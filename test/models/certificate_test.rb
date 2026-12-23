require "test_helper"

class CertificateTest < ActiveSupport::TestCase
  setup { @pair = TestCertificates.generate }

  def build(**attrs)
    Certificate.from_pem(name: "test", certificate_pem: @pair.cert.to_pem, private_key_pem: @pair.key.to_pem, **attrs)
  end

  test "derives fingerprint and validity from the PEM" do
    cert = build
    assert cert.save, cert.errors.full_messages.inspect
    assert_equal @pair.fingerprint, cert.fingerprint
    assert_equal @pair.cert.not_after.to_i, cert.not_after.to_i
    assert cert.signing_capable?
  end

  test "a certificate without a key can be saved but cannot sign" do
    cert = Certificate.from_pem(name: "public", certificate_pem: @pair.cert.to_pem)
    assert cert.save
    assert_not cert.signing_capable?
  end

  test "rejects garbage PEM" do
    cert = Certificate.from_pem(name: "bad", certificate_pem: "nope")
    assert_not cert.valid?
    assert_includes cert.errors[:certificate_pem], "is not a valid PEM certificate"
  end

  test "rejects a key that does not match the certificate" do
    other = TestCertificates.generate
    cert = Certificate.from_pem(name: "mismatch", certificate_pem: @pair.cert.to_pem, private_key_pem: other.key.to_pem)
    assert_not cert.valid?
    assert_includes cert.errors[:private_key_pem], "does not match the certificate"
  end

  test "fingerprint is unique" do
    build.save!
    assert_not build.valid?
  end

  test "expiry helpers" do
    expired = TestCertificates.generate(not_before: Time.now - 7200, not_after: Time.now - 3600)
    cert = Certificate.from_pem(name: "old", certificate_pem: expired.cert.to_pem)
    assert cert.expired?
    future = TestCertificates.generate(not_before: Time.now + 3600, not_after: Time.now + 7200)
    assert Certificate.from_pem(name: "new", certificate_pem: future.cert.to_pem).tap(&:valid?).not_yet_valid?
  end

  test "generate makes a signing-capable self-signed certificate" do
    cert = Certificate.generate(name: "gen", common_name: "idp.example.test")
    assert cert.save, cert.errors.full_messages.inspect
    assert cert.generated?
    assert cert.signing_capable?
    assert_equal "/CN=idp.example.test", cert.subject
    assert cert.x509.verify(cert.x509.public_key)
    assert_equal 2048, cert.private_key.n.num_bits
  end

  test "generate can make expired and not-yet-valid certificates" do
    expired = Certificate.generate(name: "old", not_before: 3.days.ago, not_after: 1.day.ago)
    assert expired.save
    assert expired.expired?
    future = Certificate.generate(name: "new", not_before: 1.day.from_now, not_after: 3.days.from_now)
    assert future.save
    assert future.not_yet_valid?
  end

  test "generate rejects an end date before the start date" do
    cert = Certificate.generate(name: "bad", not_before: 1.day.from_now, not_after: 1.day.ago)
    assert_not cert.valid?
    assert cert.errors[:not_after].any?
  end
end
