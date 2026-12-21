require "openssl"

# Keys are generated at test run time: *.pem is gitignored and a fixture file
# would silently go missing.
module TestCertificates
  Pair = Struct.new(:key, :cert) do
    def fingerprint = OpenSSL::Digest::SHA256.hexdigest(cert.to_der)
  end

  def self.generate(cn: "saml-tool-test", not_before: Time.now - 3600, not_after: Time.now + 86_400)
    key = OpenSSL::PKey::RSA.new(2048)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = SecureRandom.random_number(2**64)
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=#{cn}")
    cert.public_key = key.public_key
    cert.not_before = not_before
    cert.not_after = not_after
    cert.sign(key, OpenSSL::Digest::SHA256.new)
    Pair.new(key, cert)
  end
end
