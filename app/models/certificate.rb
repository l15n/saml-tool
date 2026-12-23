# An X.509 certificate used for signing, optionally with its private key.
# Keys are test keys only and stored in plaintext in the local SQLite DB.
class Certificate < ApplicationRecord
  has_many :published_certificates, dependent: :destroy
  has_many :applications, through: :published_certificates
  has_many :signing_applications, class_name: "Application", foreign_key: :signing_certificate_id,
                                  inverse_of: :signing_certificate, dependent: :nullify

  validates :name, :certificate_pem, :fingerprint, :not_before, :not_after, presence: true
  validates :fingerprint, uniqueness: true
  validate :pem_is_valid
  validate :key_matches_certificate
  validate :validity_is_ordered


  # Builds an unsaved Certificate from PEM text.
  def self.from_pem(name:, certificate_pem:, private_key_pem: nil, generated: false)
    new(name: name, certificate_pem: certificate_pem.to_s.strip,
        private_key_pem: private_key_pem.presence&.strip, generated: generated)
  end

  # Generates a self-signed RSA certificate and key. Dates are explicit so that
  # already-expired and not-yet-valid certificates can be made for negative tests.
  def self.generate(name:, common_name: nil, not_before: Time.current - 1.day, not_after: Time.current + 1.year, bits: 2048)
    common_name = common_name.presence || name
    key = OpenSSL::PKey::RSA.new(bits)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = SecureRandom.random_number(2**63)
    cert.subject = cert.issuer = OpenSSL::X509::Name.new([ [ "CN", common_name.to_s ] ])
    cert.public_key = key.public_key
    cert.not_before = not_before
    cert.not_after = not_after
    cert.sign(key, OpenSSL::Digest::SHA256.new)
    from_pem(name: name, certificate_pem: cert.to_pem, private_key_pem: key.to_pem, generated: true)
  end

  # Derives fingerprint and validity as soon as the PEM is assigned.
  def certificate_pem=(value)
    super(value.to_s.strip.presence)
    derive_from_pem
  end

  def x509 = @x509 ||= OpenSSL::X509::Certificate.new(certificate_pem)

  def private_key = private_key_pem.present? ? OpenSSL::PKey.read(private_key_pem) : nil

  def signing_capable? = private_key_pem.present?

  def expired?(at = Time.current) = not_after < at

  def not_yet_valid?(at = Time.current) = not_before > at

  def subject = x509.subject.to_s

  def self.fingerprint_for(x509) = OpenSSL::Digest::SHA256.hexdigest(x509.to_der)

  private

  def derive_from_pem
    @x509 = nil
    @pem_error = false
    return if certificate_pem.blank?

    cert = x509
    self.fingerprint = self.class.fingerprint_for(cert)
    self.not_before = cert.not_before
    self.not_after = cert.not_after
  rescue OpenSSL::X509::CertificateError
    @pem_error = true
  end

  def pem_is_valid
    errors.add(:certificate_pem, "is not a valid PEM certificate") if @pem_error
    return if private_key_pem.blank?

    key = OpenSSL::PKey.read(private_key_pem)
    errors.add(:private_key_pem, "must be a private key") unless key.private?
  rescue OpenSSL::PKey::PKeyError
    errors.add(:private_key_pem, "is not a valid PEM private key")
  end

  def validity_is_ordered
    errors.add(:not_after, "must be after the start date") if not_before && not_after && not_after <= not_before
  end

  def key_matches_certificate
    return if @pem_error || private_key_pem.blank? || errors.include?(:private_key_pem)

    errors.add(:private_key_pem, "does not match the certificate") unless x509.check_private_key(OpenSSL::PKey.read(private_key_pem))
  end
end
