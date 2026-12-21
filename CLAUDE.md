# CLAUDE.md

saml-tool is a local SAML 2.0 IdP for testing SP integrations. It does no
authentication; its purpose is signing responses with arbitrary custom claims.
It is a developer tool for **test keys only** and must stay independent of any
employer or product: no company names in code, docs, sample data, default
entity IDs or default hosts. Use `example.test`-style values.

## Stack

Ruby 4.0.10 (`.ruby-version`), Rails 8.1, SQLite, Minitest, rubocop-rails-omakase.
Server-rendered ERB with Hotwire and vendored Pico.css; no Node, no bundler.
Signing: `xmldsig` over hand-built XML (Nokogiri); `ruby-saml` is test-only and
acts as an independent SP.

## Commands

- `bin/setup --skip-server` install gems and prepare the DB
- `bin/dev` run on 127.0.0.1:19190 (`PORT` overrides)
- `bin/rails test` must pass before every push
- `bin/rubocop`

## Rules

- Bind to 127.0.0.1 only; `config.hosts` is enforced in every environment.
  Extra hosts only through `SAML_TOOL_HOSTS`.
- Never commit certificates, private keys, the SQLite DB or exported bundles
  (see `.gitignore`). Tests generate keys at run time.
- The string returned by `Saml::ResponseBuilder#build` is exactly what gets
  posted: never re-parse or pretty-print it after signing.
- Everything derived from an incoming request is untrusted: escape it in views
  (no `raw`/`html_safe`), parse AuthnRequests without DTDs or network access,
  accept only http/https ACS URLs.
- Tests are offline. Verify generated responses with `ruby-saml`, not with our
  own parser.
- Commits: split by logical unit in dependency order; code and its tests in
  the same commit. Short imperative subject, no prefix, no ticket number.
- Never push without the owner's explicit OK.
