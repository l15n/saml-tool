# The database holds private keys in plaintext (test keys only). Keep it
# readable by the current user only: new files get 0600, existing ones are
# tightened.
File.umask(0o077)
Dir[Rails.root.join("storage/*.sqlite3*")].each { |f| File.chmod(0o600, f) }
