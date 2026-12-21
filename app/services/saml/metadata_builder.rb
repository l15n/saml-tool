module Saml
  # IdP metadata: one signing KeyDescriptor per published certificate.
  class MetadataBuilder
    NS_MD = "urn:oasis:names:tc:SAML:2.0:metadata".freeze

    def initialize(application:, sso_url:)
      @app = application
      @sso_url = sso_url
    end

    def build
      keys = @app.certificates.order(:id).map do |c|
        b64 = c.x509.to_der.then { |der| Base64.strict_encode64(der) }
        %(<md:KeyDescriptor use="signing"><ds:KeyInfo xmlns:ds="#{ResponseBuilder::NS_DSIG}"><ds:X509Data><ds:X509Certificate>#{b64}</ds:X509Certificate></ds:X509Data></ds:KeyInfo></md:KeyDescriptor>)
      end.join
      formats = ResponseBuilder::NAME_ID_FORMATS.values.map { |f| "<md:NameIDFormat>#{f}</md:NameIDFormat>" }.join
      sso = %w[HTTP-Redirect HTTP-POST].map do |b|
        %(<md:SingleSignOnService Binding="urn:oasis:names:tc:SAML:2.0:bindings:#{b}" Location="#{CGI.escapeHTML(@sso_url)}"/>)
      end.join

      <<~XML.delete("\n")
        <?xml version="1.0" encoding="UTF-8"?>
        <md:EntityDescriptor xmlns:md="#{NS_MD}" entityID="#{CGI.escapeHTML(@app.idp_entity_id)}">
        <md:IDPSSODescriptor protocolSupportEnumeration="urn:oasis:names:tc:SAML:2.0:protocol" WantAuthnRequestsSigned="false">
        #{keys}#{formats}#{sso}
        </md:IDPSSODescriptor>
        </md:EntityDescriptor>
      XML
    end
  end
end
