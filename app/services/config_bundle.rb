# Export and import of shareable configuration as a versioned JSON bundle.
#
# Private keys are only written when explicitly asked for. Import is an
# idempotent upsert that never deletes anything and never replaces a stored
# private key with a blank one. Keys: certificate by SHA-256 fingerprint,
# application by slug, user by application and label.
module ConfigBundle
  FORMAT = "saml-tool-bundle".freeze
  VERSION = 1
  MAX_BYTES = 5.megabytes

  APPLICATION_FIELDS = %w[name sp_entity_id acs_url default_relay_state idp_entity_id name_id_format
                          validity_seconds skew_seconds authn_context sign_assertion sign_response
                          signature_algorithm digest_algorithm].freeze

  class Error < StandardError; end

  # What an import did. +errors+ is non-empty only on failure (nothing saved).
  Result = Struct.new(:created, :updated, :unchanged, :warnings, keyword_init: true) do
    def initialize(**) = super(created: Hash.new(0), updated: Hash.new(0), unchanged: Hash.new(0), warnings: [], **)

    def summary
      %i[created updated unchanged].map do |kind|
        "#{kind}: " + (send(kind).map { |type, n| "#{n} #{type}" }.join(", ").presence || "nothing")
      end.join("; ")
    end
  end

  module_function

  def export(include_private_keys: false)
    {
      "format" => FORMAT,
      "version" => VERSION,
      "exported_at" => Time.current.utc.iso8601,
      "includes_private_keys" => include_private_keys,
      "certificates" => Certificate.order(:name).map { |c| certificate_hash(c, include_private_keys) },
      "applications" => Application.order(:slug).includes(:signing_certificate, :certificates, :users).map { |a| application_hash(a) }
    }
  end

  def export_json(**opts) = JSON.pretty_generate(export(**opts))

  def import_json(json)
    raise Error, "bundle is too large" if json.to_s.bytesize > MAX_BYTES

    data = begin
      JSON.parse(json.to_s)
    rescue JSON::ParserError => e
      raise Error, "not valid JSON: #{e.message.truncate(80)}"
    end
    import(data)
  end

  def import(data)
    raise Error, "not a #{FORMAT} file" unless data.is_a?(Hash) && data["format"] == FORMAT
    raise Error, "bundle version #{data['version'].inspect} is not supported (this tool reads version #{VERSION})" unless data["version"] == VERSION

    result = Result.new
    ApplicationRecord.transaction do
      Array(data["certificates"]).each { |h| import_certificate(h, result) }
      Array(data["applications"]).each { |h| import_application(h, result) }
    end
    result
  end

  def certificate_hash(cert, include_private_keys)
    h = { "name" => cert.name, "fingerprint" => cert.fingerprint, "certificate_pem" => cert.certificate_pem, "generated" => cert.generated }
    h["private_key_pem"] = cert.private_key_pem if include_private_keys && cert.signing_capable?
    h
  end

  def application_hash(app)
    app.attributes.slice(*APPLICATION_FIELDS).merge(
      "slug" => app.slug,
      "signing_certificate" => app.signing_certificate&.fingerprint,
      "published_certificates" => app.certificates.map(&:fingerprint).sort,
      "users" => app.users.order(:label).map { |u| u.attributes.slice("label", "name_id", "name_id_format", "attribute_list") }
    )
  end

  def import_certificate(h, result)
    h = expect_hash(h, "certificate")
    imported = Certificate.from_pem(name: h["name"].to_s, certificate_pem: h["certificate_pem"].to_s,
                                    private_key_pem: h["private_key_pem"], generated: h["generated"] == true)
    imported.validate
    problems = imported.errors.reject { |e| e.attribute == :fingerprint && e.type == :taken }
    raise Error, "certificate #{h['name'].inspect}: #{problems.map(&:full_message).to_sentence}" if problems.any?

    existing = Certificate.find_by(fingerprint: imported.fingerprint)
    if existing.nil?
      imported.save!
      result.created["certificate"] += 1
    elsif !existing.signing_capable? && imported.signing_capable?
      existing.update!(private_key_pem: imported.private_key_pem)
      result.updated["certificate"] += 1
    else
      result.unchanged["certificate"] += 1
    end
  end

  def import_application(h, result)
    h = expect_hash(h, "application")
    app = Application.find_or_initialize_by(slug: h["slug"].to_s)
    was_new = app.new_record?
    app.assign_attributes(h.slice(*APPLICATION_FIELDS))
    link_certificates(app, h, result)
    changed = app.changed? || app.published_certificates.any?(&:new_record?)
    raise Error, "application #{h['slug'].inspect}: #{app.errors.full_messages.to_sentence}" unless app.save

    count(result, was_new ? :created : (changed ? :updated : :unchanged), "application")
    Array(h["users"]).each { |u| import_user(app, u, result) }
  end

  def link_certificates(app, h, result)
    Array(h["published_certificates"]).each do |fp|
      cert = Certificate.find_by(fingerprint: fp)
      if cert.nil?
        result.warnings << "#{app.slug}: published certificate #{fp.to_s.first(12)} is not in the bundle"
      elsif app.published_certificates.none? { |p| p.certificate_id == cert.id }
        app.published_certificates.build(certificate: cert)
      end
    end

    fp = h["signing_certificate"]
    return if fp.blank?

    cert = Certificate.find_by(fingerprint: fp)
    if cert&.signing_capable?
      app.signing_certificate = cert
    else
      result.warnings << "#{app.slug}: no signing key for certificate #{fp.first(12)}; generate or import one and select it"
    end
  end

  def import_user(app, h, result)
    h = expect_hash(h, "user")
    user = app.users.find_or_initialize_by(label: h["label"].to_s)
    was_new = user.new_record?
    user.assign_attributes(h.slice("name_id", "name_id_format", "attribute_list"))
    changed = user.changed?
    raise Error, "user #{h['label'].inspect} of #{app.slug}: #{user.errors.full_messages.to_sentence}" unless user.save

    count(result, was_new ? :created : (changed ? :updated : :unchanged), "user")
  end

  def count(result, kind, type) = result.public_send(kind)[type] += 1

  def expect_hash(value, what)
    raise Error, "a #{what} entry is not an object" unless value.is_a?(Hash)

    value
  end
end
