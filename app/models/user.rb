# A known user (a preset with an identity) for an application.
class User < ApplicationRecord
  belongs_to :application

  validates :label, presence: true, uniqueness: { scope: :application_id }
  validates :name_id, presence: true
  validates :name_id_format, inclusion: { in: Application::NAME_ID_FORMATS }, allow_blank: true
  validate :attribute_list_is_valid

  # attribute_list is a JSON array of
  # { "name", "values" => [..], "name_format"?, "xsi_type"? }.
  def saml_attributes
    attribute_list.map do |a|
      opts = { name: a["name"], values: a["values"] }
      opts[:name_format] = a["name_format"] if a["name_format"].present?
      opts[:xsi_type] = a["xsi_type"] if a["xsi_type"].present?
      Saml::ResponseBuilder::Attribute.new(**opts)
    end
  end

  private

  def attribute_list_is_valid
    unless attribute_list.is_a?(Array) && attribute_list.all? { |a| a.is_a?(Hash) }
      errors.add(:attribute_list, "must be a list of attributes")
      return
    end
    attribute_list.each do |a|
      errors.add(:attribute_list, "every attribute needs a name") if a["name"].blank?
      errors.add(:attribute_list, "values must be a list") unless a["values"].is_a?(Array)
    end
  end
end
