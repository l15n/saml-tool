require "base64"
require "zlib"

module Saml
  # Parses an incoming AuthnRequest (or LogoutRequest) from an untrusted SP.
  # Never raises: problems are reported through #error so a broken SP
  # configuration can still be debugged. No DTD, no entities, no network.
  class AuthnRequest
    MAX_ENCODED = 1.megabyte
    MAX_INFLATED = 1.megabyte

    NS = {
      "samlp" => "urn:oasis:names:tc:SAML:2.0:protocol",
      "saml" => "urn:oasis:names:tc:SAML:2.0:assertion"
    }.freeze

    attr_reader :raw, :xml, :error, :id, :issuer, :acs_url, :destination, :name_id_policy_format, :subject_name_id, :kind

    # binding: :redirect (raw DEFLATE) or :post (plain base64)
    def self.parse(encoded, binding: :redirect)
      new(encoded, binding: binding)
    end

    def initialize(encoded, binding: :redirect)
      @raw = encoded.to_s
      @binding = binding
      return if @raw.empty?

      parse!
    rescue StandardError => e
      @error = "#{e.class.name.demodulize}: #{e.message}".truncate(300)
    end

    def present? = @raw.present?

    def valid? = present? && error.nil? && kind == :authn_request

    def logout_request? = kind == :logout_request

    private

    def parse!
      raise "request too large" if @raw.bytesize > MAX_ENCODED

      decoded = Base64.decode64(@raw)
      @xml = @binding == :redirect ? inflate(decoded) : decoded
      raise "request too large" if @xml.bytesize > MAX_INFLATED
      raise "DOCTYPE is not allowed" if @xml.match?(/<!DOCTYPE/i)

      doc = Nokogiri::XML(@xml) { |c| c.strict.nonet }
      root = doc.root or raise "empty document"
      @kind = case root.name
      when "AuthnRequest" then :authn_request
      when "LogoutRequest" then :logout_request
      else raise "unexpected root element #{root.name}"
      end
      @id = root["ID"]
      @destination = root["Destination"]
      @acs_url = root["AssertionConsumerServiceURL"]
      @issuer = root.at_xpath("./saml:Issuer", NS)&.text&.strip
      @name_id_policy_format = root.at_xpath("./samlp:NameIDPolicy", NS)&.[]("Format")
      @subject_name_id = root.at_xpath("./saml:Subject/saml:NameID", NS)&.text&.strip
    end

    def inflate(data)
      zstream = Zlib::Inflate.new(-Zlib::MAX_WBITS)
      out = +""
      zstream.inflate(data) { |chunk| out << chunk; raise "request too large" if out.bytesize > MAX_INFLATED }
      out
    ensure
      zstream&.close
    end
  end
end
