class MetadataController < ApplicationController
  def show
    app = Application.find_by!(slug: params[:slug])
    xml = Saml::MetadataBuilder.new(application: app, sso_url: sso_url(slug: app.slug)).build
    render xml: xml, content_type: "application/samlmetadata+xml"
  end
end
