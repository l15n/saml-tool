# Puma config for saml-tool. Local developer tool: always bound to 127.0.0.1.
threads_count = ENV.fetch("RAILS_MAX_THREADS", 3)
threads threads_count, threads_count

port = Integer(ENV.fetch("PORT", 19190))

# Optional TLS (e.g. for a hostname that has a certificate). Paths only; the
# cert and key are never stored in this repo.
if ENV["TLS_CERT"] && ENV["TLS_KEY"]
  ssl_bind "127.0.0.1", port, { cert: ENV.fetch("TLS_CERT"), key: ENV.fetch("TLS_KEY") }
else
  bind "tcp://127.0.0.1:#{port}"
end

plugin :tmp_restart
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]
