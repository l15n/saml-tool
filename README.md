# saml-tool

A local SAML 2.0 identity provider for testing SP integrations. It does **no
authentication**: you pick (or invent) a user, edit the claims freely, and the
tool signs a SAML response and posts it to the SP. Arbitrary custom claims are
the point.

> **Test keys only.** Anyone who can reach this tool can mint an assertion for
> any user. It binds to 127.0.0.1, enforces a Host allowlist, and stores
> private keys in plaintext in a local SQLite file. Never use real keys, never
> point it at production, never expose it on a network.

Status: phase 1. You can register applications, import certificates, define
known users with arbitrary claims, and sign in (SP-initiated or IdP-initiated).
Certificate generation, export/import and fault injection are not built yet.

How to test against a real SP: [docs/e2e.md](docs/e2e.md).

## Run

Requires Ruby 4.0.10 (`.ruby-version`).

```sh
bin/setup --skip-server   # install gems, create the database
bin/dev                   # http://localhost:19190
bin/rails test            # tests; no network needed
bin/rubocop
```

- Port: 19190 by default, `PORT=... bin/dev` to change. Always bound to 127.0.0.1.
- Allowed hosts: `localhost`, `127.0.0.1`. Add more with
  `SAML_TOOL_HOSTS=host1,host2 bin/dev` (for example a hostname that resolves
  to 127.0.0.1 and has a certificate).
- HTTPS (optional): `TLS_CERT=/path/cert.pem TLS_KEY=/path/key.pem bin/dev`.
  Paths only; certificates and keys are never stored in this repo.
- Put these settings once in a gitignored `.env.local` (see
  `.env.local.example`) and `bin/dev` picks them up. Real environment
  variables win over the file.
- The SQLite database holds private keys in plaintext (test keys only), so it
  is created readable by you only (0600).

## Making a test certificate

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -subj "/CN=saml-tool-test" -keyout idp-key.pem -out idp-cert.pem
```

(`*.pem` is gitignored.) The app can also generate certificates (Certificates → Generate).

## Sharing presets

Applications, users and certificates are meant to be shared as a versioned
JSON bundle. A bundle that includes private keys must **not** be posted to
Slack, GitHub or anywhere shared. Exporting private keys is an explicit opt-in.

## Sharing a setup

Import / export (nav bar) writes a versioned JSON bundle of applications,
users and certificates. Private keys are left out unless you tick the box, and
such a file must only travel through a private channel. Import is an
idempotent upsert: it adds and updates, never deletes, and never blanks a
stored key. Also available as `bin/rails 'config:import[FILE]'`,
`bin/rails config:export` (`INCLUDE_KEYS=1` adds keys), and
`SAML_TOOL_IMPORT=FILE` to import at every start.
