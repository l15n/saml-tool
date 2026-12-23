namespace :config do
  desc "Import a saml-tool bundle: bin/rails 'config:import[FILE]'"
  task :import, [ :file ] => :environment do |_t, args|
    file = args[:file] || ENV["FILE"] || abort("usage: bin/rails 'config:import[FILE]' (or FILE=path)")
    puts ConfigBundle.import_json(File.read(file)).summary
  rescue ConfigBundle::Error, Errno::ENOENT => e
    abort "import failed: #{e.message}"
  end

  desc "Export a bundle to stdout (public certificates only; INCLUDE_KEYS=1 adds private keys)"
  task export: :environment do
    puts ConfigBundle.export_json(include_private_keys: ENV["INCLUDE_KEYS"] == "1")
  end
end
