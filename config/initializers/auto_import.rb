# Optional: SAML_TOOL_IMPORT=/path/bundle.json imports a shared bundle at boot.
# The import is idempotent, so this is safe on every start. A problem is logged,
# never fatal.
Rails.application.config.after_initialize do
  path = ENV["SAML_TOOL_IMPORT"].presence
  next unless path && !Rails.env.test?

  begin
    next unless ActiveRecord::Base.connection.table_exists?("applications")

    result = ConfigBundle.import_json(File.read(File.expand_path(path)))
    Rails.logger.info "saml-tool: imported #{path} (#{result.summary})"
    result.warnings.each { |w| Rails.logger.warn "saml-tool: #{w}" }
  rescue ConfigBundle::Error, SystemCallError, ActiveRecord::ActiveRecordError => e
    Rails.logger.warn "saml-tool: could not import #{path}: #{e.message}"
  end
end
