# Join: a certificate listed in an application's IdP metadata.
class PublishedCertificate < ApplicationRecord
  belongs_to :application
  belongs_to :certificate
  validates :certificate_id, uniqueness: { scope: :application_id }
end
