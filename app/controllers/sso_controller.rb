# The endpoints an SP talks to. There is no IdP login session: the request
# ID, ACS URL and RelayState travel in hidden fields of the login form.
class SsoController < ApplicationController
  # The SP posts SAMLRequest cross-site; this action only renders a form.
  skip_forgery_protection only: :show

  before_action :set_application

  def show
    @idp_initiated = params[:idp_initiated].present?
    unless @idp_initiated
      binding_type = request.post? ? :post : :redirect
      @saml_request = Saml::AuthnRequest.parse(params[:SAMLRequest], binding: binding_type)
    end
    @relay_state = params[:RelayState].presence || @application.default_relay_state
    @user = @application.users.find_by(id: params[:user_id])
    @certificates = signing_choices
  end

  def create
    cert = signing_certificate
    return render_error("No signing certificate with a private key is selected.") unless cert&.signing_capable?

    acs_url = chosen_acs_url
    return render_error("The ACS URL must be an http or https URL.") unless acs_url

    name_id = params[:name_id].to_s
    return render_error("NameID is required.") if name_id.blank?

    builder = Saml::ResponseBuilder.new(
      idp_entity_id: @application.idp_entity_id, audience: @application.sp_entity_id, acs_url: acs_url,
      in_response_to: params[:in_response_to].presence, name_id: name_id,
      name_id_format: params[:name_id_format].presence || @application.name_id_format,
      attributes: attributes_from_form, validity_seconds: @application.validity_seconds,
      skew_seconds: @application.skew_seconds, authn_context: @application.authn_context,
      certificate: cert.x509, private_key: cert.private_key,
      sign_assertion: @application.sign_assertion, sign_response: @application.sign_response,
      signature_algorithm: @application.signature_algorithm, digest_algorithm: @application.digest_algorithm
    )
    @response_xml = builder.build
    @saml_response = Base64.strict_encode64(@response_xml)
    @acs_url = acs_url
    @relay_state = params[:relay_state].presence
    @preview = params[:preview] == "1"
    @signed_with = cert
  end

  private

  def set_application
    @application = Application.find_by!(slug: params[:slug])
  end

  def signing_choices
    ([ @application.signing_certificate ] + Certificate.where.not(private_key_pem: [ nil, "" ]).order(:name).to_a).compact.uniq
  end

  def signing_certificate
    override = params[:signing_certificate_id].presence
    override ? Certificate.find_by(id: override) : @application.signing_certificate
  end

  # The configured ACS URL wins unless the login screen explicitly opts into
  # the one from the request. The URL becomes a form action: http(s) only.
  def chosen_acs_url
    url = params[:use_requested_acs] == "1" ? params[:requested_acs_url].to_s : @application.acs_url
    uri = URI.parse(url)
    url if uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    nil
  end

  def attributes_from_form
    AttributeRows.from_params(params[:attributes]).map do |a|
      opts = { name: a["name"], values: a["values"] }
      opts[:name_format] = a["name_format"] if a["name_format"]
      opts[:xsi_type] = a["xsi_type"] if a["xsi_type"]
      Saml::ResponseBuilder::Attribute.new(**opts)
    end
  end

  def render_error(message)
    redirect_to sso_path(slug: @application.slug), alert: message
  end
end
