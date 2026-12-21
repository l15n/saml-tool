# Testing against a real SP

Generic procedure for testing an SP end to end with saml-tool as its IdP.
Use test accounts and test keys only. Keep SP-specific setup notes outside
this repository.

## 1. Register the SP in saml-tool

1. Make a signing certificate: `openssl req -x509 -newkey rsa:2048 -nodes
   -days 365 -subj "/CN=saml-tool-test" -keyout idp-key.pem -out idp-cert.pem`,
   then **Certificates > Import certificate** (paste both).
2. **Applications > New application**:
   - *SP entity ID (audience)* and *ACS URL*: the values your SP shows for its
     SAML connection.
   - *Signing certificate*: the one you imported. Tick it under *Published in
     metadata*.
3. Add one or more **users** with the claims your SP needs. Users are optional:
   the login screen also offers a new, generated NameID for provisioning tests.

## 2. Register saml-tool in the SP

The application page lists what to give the SP:

- Sign-in (SSO) URL, e.g. `http://localhost:19190/apps/<slug>/sso`
- IdP entity ID
- The signing certificate (download as PEM), or the metadata URL if the SP can
  fetch it (the SP must be able to reach saml-tool for that)

If the SP insists on HTTPS, run saml-tool with TLS and an extra allowed host:

```sh
SAML_TOOL_HOSTS=my.local.host TLS_CERT=/path/cert.pem TLS_KEY=/path/key.pem bin/dev
```

Browser-driven login does not need the SP to reach saml-tool: browser, SP,
redirect to saml-tool, browser POSTs the response to the SP's ACS.

## 3. Login test

- SP-initiated: start login at the SP. saml-tool shows the parsed AuthnRequest;
  pick or edit the user and claims, then *Sign in*.
- IdP-initiated: open `/apps/<slug>/idp-init` (the SP must accept it).
- Use *Preview the signed XML* to inspect what is sent.
- Differences between the request and the application (Issuer, ACS URL) are
  flagged but do not block the login.

## 4. Certificate rotation test

An SP that trusts several certificates (generic): publish the new certificate,
switch the signing certificate, then unpublish the old one.

An SP that holds one certificate (hard cutover):

1. Make a second certificate and set it as the application's signing certificate.
2. Log in: expect the SP to reject the response.
3. Upload the new certificate to the SP and log in again: expect success.
4. Optionally use the per-login *signing certificate* override to try the old
   one again: expect rejection.

## Findings to record here

Behaviour the SP's docs do not settle, once observed: whether it accepts more
than one signing certificate, which of response/assertion must be signed, how
strict it is about Destination, Recipient, InResponseTo and clock skew, and
whether the sign-in URL must be HTTPS.
