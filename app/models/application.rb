# One SP the tool signs responses for.
class Application < ApplicationRecord
  NAME_ID_FORMATS = Saml::ResponseBuilder::NAME_ID_FORMATS.keys.freeze

  belongs_to :signing_certificate, class_name: "Certificate", optional: true
  has_many :published_certificates, dependent: :destroy
  has_many :certificates, through: :published_certificates
  has_many :users, dependent: :destroy

  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9][a-z0-9_-]*\z/, message: "may only contain a-z, 0-9, _ and -" }
  before_validation { self.idp_entity_id = "urn:saml-tool:#{slug}" if idp_entity_id.blank? && slug.present? }

  validates :name, :sp_entity_id, :idp_entity_id, presence: true
  validates :acs_url, presence: true
  validate :acs_url_is_http
  validates :name_id_format, inclusion: { in: NAME_ID_FORMATS }
  validates :signature_algorithm, inclusion: { in: Saml::ResponseBuilder::SIGNATURE_METHODS.keys }
  validates :digest_algorithm, inclusion: { in: Saml::ResponseBuilder::DIGEST_METHODS.keys }
  validates :validity_seconds, :skew_seconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :signing_certificate_has_key

  def to_param = slug

  private

  # The ACS URL becomes a form action, so only http and https are acceptable
  # (no javascript: or data: URLs).
  def acs_url_is_http
    return if acs_url.blank?

    uri = URI.parse(acs_url)
    errors.add(:acs_url, "must be an http or https URL") unless uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    errors.add(:acs_url, "is not a valid URL")
  end

  def signing_certificate_has_key
    return if signing_certificate.nil? || signing_certificate.signing_capable?

    errors.add(:signing_certificate, "has no private key and cannot sign")
  end
end
