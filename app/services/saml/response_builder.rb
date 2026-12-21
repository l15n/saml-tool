require "base64"
require "securerandom"
require "xmldsig"

module Saml
  # Builds and signs a SAML 2.0 Response. The XML is built by hand so that
  # every field stays under our control (including deliberately wrong ones
  # later). The string returned by #build is exactly what must be posted:
  # nothing may re-parse or re-serialise it after signing.
  class ResponseBuilder
    NS_PROTOCOL  = "urn:oasis:names:tc:SAML:2.0:protocol".freeze
    NS_ASSERTION = "urn:oasis:names:tc:SAML:2.0:assertion".freeze
    NS_DSIG      = "http://www.w3.org/2000/09/xmldsig#".freeze
    NS_XSI       = "http://www.w3.org/2001/XMLSchema-instance".freeze
    NS_XS        = "http://www.w3.org/2001/XMLSchema".freeze
    C14N_EXC     = "http://www.w3.org/2001/10/xml-exc-c14n#".freeze

    SIGNATURE_METHODS = {
      "rsa-sha256" => "http://www.w3.org/2001/04/xmldsig-more#rsa-sha256",
      "rsa-sha1"   => "http://www.w3.org/2000/09/xmldsig#rsa-sha1"
    }.freeze
    DIGEST_METHODS = {
      "sha256" => "http://www.w3.org/2001/04/xmlenc#sha256",
      "sha1"   => "http://www.w3.org/2000/09/xmldsig#sha1"
    }.freeze

    NAME_ID_FORMATS = {
      "unspecified"  => "urn:oasis:names:tc:SAML:1.1:nameid-format:unspecified",
      "emailAddress" => "urn:oasis:names:tc:SAML:1.1:nameid-format:emailAddress",
      "persistent"   => "urn:oasis:names:tc:SAML:2.0:nameid-format:persistent",
      "transient"    => "urn:oasis:names:tc:SAML:2.0:nameid-format:transient"
    }.freeze

    Attribute = Struct.new(:name, :values, :name_format, :xsi_type, keyword_init: true) do
      def initialize(name:, values:, name_format: "urn:oasis:names:tc:SAML:2.0:attrname-format:basic", xsi_type: "xs:string")
        super(name: name, values: Array(values), name_format: name_format, xsi_type: xsi_type)
      end
    end

    Params = Struct.new(
      :idp_entity_id, :audience, :acs_url, :in_response_to, :name_id, :name_id_format,
      :attributes, :validity_seconds, :skew_seconds, :session_index, :authn_context,
      :certificate, :private_key, :sign_assertion, :sign_response,
      :signature_algorithm, :digest_algorithm, :now,
      keyword_init: true
    )

    def initialize(**params)
      @p = Params.new(**defaults.merge(params))
    end

    # Returns the signed Response XML as a String.
    def build
      doc = Nokogiri::XML(skeleton_xml) { |c| c.strict.nonet }
      assertion_id = doc.at_xpath("//saml:Assertion", saml: NS_ASSERTION)["ID"]
      response_id = doc.root["ID"]

      insert_signature(doc, "//saml:Assertion", assertion_id) if @p.sign_assertion
      insert_signature(doc, "/samlp:Response", response_id) if @p.sign_response
      return doc.root.to_xml(save_with: 0) unless @p.sign_assertion || @p.sign_response

      # xmldsig signs inner signatures first, so the response digest covers
      # the signed assertion.
      Xmldsig::SignedDocument.new(doc).sign(@p.private_key)
    end

    def build_base64
      Base64.strict_encode64(build)
    end

    private

    def defaults
      {
        name_id_format: "unspecified", attributes: [], validity_seconds: 300, skew_seconds: 60,
        session_index: nil, authn_context: "urn:oasis:names:tc:SAML:2.0:ac:classes:unspecified",
        sign_assertion: true, sign_response: true, signature_algorithm: "rsa-sha256",
        digest_algorithm: "sha256", now: Time.now.utc
      }
    end

    def time(t) = t.utc.strftime("%Y-%m-%dT%H:%M:%SZ")

    def new_id = "_#{SecureRandom.hex(16)}"

    def skeleton_xml
      now = @p.now
      issue = time(now)
      not_before = time(now - @p.skew_seconds)
      not_after = time(now + @p.validity_seconds)
      format = NAME_ID_FORMATS.fetch(@p.name_id_format.to_s) { @p.name_id_format.to_s }
      session_index = @p.session_index || new_id
      irt = @p.in_response_to ? %( InResponseTo="#{esc(@p.in_response_to)}") : ""

      <<~XML.delete("\n")
        <samlp:Response xmlns:samlp="#{NS_PROTOCOL}" xmlns:saml="#{NS_ASSERTION}" ID="#{new_id}" Version="2.0" IssueInstant="#{issue}" Destination="#{esc(@p.acs_url)}"#{irt}>
        <saml:Issuer>#{esc(@p.idp_entity_id)}</saml:Issuer>
        <samlp:Status><samlp:StatusCode Value="urn:oasis:names:tc:SAML:2.0:status:Success"/></samlp:Status>
        <saml:Assertion ID="#{new_id}" Version="2.0" IssueInstant="#{issue}">
        <saml:Issuer>#{esc(@p.idp_entity_id)}</saml:Issuer>
        <saml:Subject>
        <saml:NameID Format="#{esc(format)}">#{esc(@p.name_id)}</saml:NameID>
        <saml:SubjectConfirmation Method="urn:oasis:names:tc:SAML:2.0:cm:bearer">
        <saml:SubjectConfirmationData NotOnOrAfter="#{not_after}" Recipient="#{esc(@p.acs_url)}"#{irt}/>
        </saml:SubjectConfirmation>
        </saml:Subject>
        <saml:Conditions NotBefore="#{not_before}" NotOnOrAfter="#{not_after}">
        <saml:AudienceRestriction><saml:Audience>#{esc(@p.audience)}</saml:Audience></saml:AudienceRestriction>
        </saml:Conditions>
        <saml:AuthnStatement AuthnInstant="#{issue}" SessionIndex="#{esc(session_index)}">
        <saml:AuthnContext><saml:AuthnContextClassRef>#{esc(@p.authn_context)}</saml:AuthnContextClassRef></saml:AuthnContext>
        </saml:AuthnStatement>
        #{attribute_statement}
        </saml:Assertion>
        </samlp:Response>
      XML
    end

    def attribute_statement
      return "" if @p.attributes.empty?

      attrs = @p.attributes.map do |a|
        values = a.values.map do |v|
          %(<saml:AttributeValue xmlns:xs="#{NS_XS}" xmlns:xsi="#{NS_XSI}" xsi:type="#{esc(a.xsi_type)}">#{esc(v)}</saml:AttributeValue>)
        end.join
        %(<saml:Attribute Name="#{esc(a.name)}" NameFormat="#{esc(a.name_format)}">#{values}</saml:Attribute>)
      end.join
      "<saml:AttributeStatement>#{attrs}</saml:AttributeStatement>"
    end

    # Inserts an empty-valued Signature template directly after the Issuer,
    # which is where the SAML schema puts it. xmldsig fills in the values.
    def insert_signature(doc, xpath, id)
      parent = doc.at_xpath(xpath, saml: NS_ASSERTION, samlp: NS_PROTOCOL)
      issuer = parent.at_xpath("./saml:Issuer", saml: NS_ASSERTION)
      issuer.add_next_sibling(signature_template(id))
    end

    def signature_template(id)
      cert = Base64.strict_encode64(@p.certificate.to_der)
      <<~XML.delete("\n")
        <ds:Signature xmlns:ds="#{NS_DSIG}">
        <ds:SignedInfo>
        <ds:CanonicalizationMethod Algorithm="#{C14N_EXC}"/>
        <ds:SignatureMethod Algorithm="#{SIGNATURE_METHODS.fetch(@p.signature_algorithm)}"/>
        <ds:Reference URI="##{id}">
        <ds:Transforms>
        <ds:Transform Algorithm="#{NS_DSIG}enveloped-signature"/>
        <ds:Transform Algorithm="#{C14N_EXC}"/>
        </ds:Transforms>
        <ds:DigestMethod Algorithm="#{DIGEST_METHODS.fetch(@p.digest_algorithm)}"/>
        <ds:DigestValue></ds:DigestValue>
        </ds:Reference>
        </ds:SignedInfo>
        <ds:SignatureValue></ds:SignatureValue>
        <ds:KeyInfo><ds:X509Data><ds:X509Certificate>#{cert}</ds:X509Certificate></ds:X509Data></ds:KeyInfo>
        </ds:Signature>
      XML
    end

    def esc(value) = CGI.escapeHTML(value.to_s)
  end
end
