# Certificate management and monitoring

Status: partial implementation. Inventory, TLS probe, manual import, encrypted
key retention, self-signed generation, HAProxy/nginx deployment and ACME
DNS-01 order handling are implemented. Public/private CA operations, provider
adapters and notification integrations remain configuration-dependent.

## Implementation status

Implemented:

- canonical inventory and host TLS probing with opt-in SSH fallback;
- manual import and tracking, including encrypted private key retention and
  audited export;
- self-signed RSA/ECDSA generation;
- HAProxy storage, HAProxy file and nginx file deployment with backup, reload
  verification and rollback;
- ACME DNS-01 orders with manual TXT validation, an optional webhook publisher
  and automatic renewal order creation.

Pending or configuration-dependent:

- installation and operation of an internal ACME CA (see the runbook);
- a DNS provider webhook for fully automatic TXT publication;
- email/chat notification sinks and historical trend pages;
- adoption of discovered HAProxy storage certificates into the canonical
  inventory.

## Context

Certificate visibility is currently limited to the HAProxy Data Plane API
storage snapshots. The application does not have a host/domain certificate
inventory, a TLS probe, expiry warnings, lifecycle history, or a management
workflow for certificates provided by other teams.

The initial perimeter, real host names, DNS zones, providers and infrastructure
details are kept in the local, non-versioned workspace memory. This document is
public and must stay generic: use `<host>`, `<environment>`, `<acme-directory>`
and `<dns-provider>` placeholders instead of real values.

## Goals

- One canonical certificate inventory for every managed or observed host.
- Discovery of certificates already present in HAProxy storage and in
  HAProxy/nginx configuration files, with an explicit opt-in for reading PEM
  files over SSH.
- TLS probing of the certificate actually served by each host, including
  expiry, issuer, SAN, chain and hostname match.
- Manual import and tracking for certificates supplied by other teams, with
  owner, validity dates and renewal responsibility.
- Optional ACME issuance and automatic renewal for certificates the application
  is allowed to manage.
- Local key generation, CSR generation and optional self-signed certificates.
- Deployment to HAProxy and nginx only; external WAF certificates are observed
  and tracked, never deployed.
- No duplication with the existing HAProxy route and certificate views.

## Non-goals

- Replacing an enterprise PKI or acting as a general-purpose secrets vault.
- Managing certificates on a WAF or on infrastructure owned by another team.
- Issuing public certificates for names that cannot be validated publicly.
- Storing private keys indefinitely in the application database.

## Principles

1. **Single source of truth.** A certificate has one record in the inventory;
   HAProxy, nginx and host probes are sources or deployment targets, not parallel
   inventories.
2. **Observed vs managed.** A certificate can be discovered, imported, generated
   or ACME-issued. The origin is explicit and immutable in history.
3. **Public document, private details.** Host names, zones, addresses, providers
   and credentials never appear in versioned documentation.
4. **Least privilege.** Reading metadata is separate from deploying and from
   exporting private key material.
5. **No silent changes.** If the certificate served by a host differs from the
   managed record, the host is flagged for review and can be adopted.
6. **Fail closed on deployment.** A new certificate is verified on the target
   before the previous one is discarded.

## Domain model

- `Certificate`: logical certificate. Name, source (`Acme`, `Uploaded`,
  `Generated`, `Discovered`), environment, status, subject, issuer, serial,
  thumbprint, not-before/not-after, SAN list, key algorithm, owner, notes,
  auto-renew flag and renewal window.
- `CertificateVersion`: public certificate and chain, optional encrypted private
  key reference, thumbprint, validity, creation date and deployment date.
- `CertificateTarget`: host and port, environment, origin (`ProxyRoute`,
  `ApplicationEnvironment`, `HaproxyRoute`, `ReachabilityTest`, `Manual`),
  source server, served thumbprint, served issuer, served expiry, match status,
  probe status, last check and last error.
- `CertificateDeployment`: target (HAProxy instance or server/path), method
  (`DataPlaneStorage`, `SftpFile`, `RuntimeApi`, `NginxSftp`), status, error and
  timestamp.
- `AcmeAccount`: directory URL, contact, encrypted account key and creation date.
- `AcmeOrder`: certificate, challenge type, status, attempts, next attempt,
  error and completion date.
- `CertificateKey` (optional): encrypted private key material for an explicit
  retention exception, with nonce, tag, key version, purpose and retention date.
- `CertificateNotification`: in-app notification/outbox record.

`CertificateTarget` is many-to-one with `Certificate`: a wildcard certificate
covers several hosts without duplicating certificate records.

## Sources

### Discovered

- HAProxy Data Plane API storage: existing path, list and metadata endpoints.
- HAProxy configuration: `bind` and `crt-list` references, read only after an
  explicit opt-in, using the existing SSH/SFTP stack. The PEM is parsed in
  memory; the private key is not persisted by default.
- Host TLS probe: SNI handshake against each target, capturing the leaf and
  chain even when validation fails. For internal-only hosts that the API cannot
  reach, the probe runs on the source server over SSH.
- nginx configuration: `ssl_certificate` and `ssl_certificate_key` references,
  same opt-in rule.

### Managed

- Manual import: certificate, chain, optional private key, validity dates,
  owner, notes and renewal responsibility.
- ACME: public ACME directory or a private ACME directory. The account and
  directory URL are installation configuration, not inventory data.
- Generated: key pair, CSR and optional self-signed certificate.

### External

- WAF and other teams' endpoints: observed and tracked only. If the owner
  supplies a renewed certificate, it can be imported and optionally deployed to
  a target the application manages.

## Status and matching

Host status values:

- `Ok`: served certificate matches the expected certificate and is valid.
- `Expiring`: valid but inside the warning window.
- `Expired`: outside its validity period.
- `Mismatch`: served thumbprint differs from the managed record.
- `Untrusted`: the chain cannot be validated against the configured trust.
- `HostnameMismatch`: the certificate is not valid for the probed host.
- `Unreachable`: the probe could not complete.
- `NoCertificate`: no TLS certificate was found.
- `Unknown`: not probed yet.

`ManualChange` is represented by `Mismatch` plus the discovery origin, so a
certificate replaced directly on a server can be reviewed and adopted, marking
it as manually managed. Matching uses the SAN list, not only the common name.

## Key custody

Default policy: private keys live on the target servers only. The application
holds a key transiently while generating, importing or deploying it, then
discards it. Public certificate and chain are always downloadable.

Explicit exception for redeploy and rollback:

- private keys are encrypted at rest with authenticated encryption
  (AES-256-GCM or equivalent) and a key version;
- the key-encryption key is kept outside the database, in the deployment secret
  store or an external KMS;
- decryption happens only inside the deployment service, never in a list or
  detail endpoint;
- retention is bounded and a deletion job removes expired material;
- every access and deployment is audited;
- backups are encrypted and the key-encryption key is backed up separately;
- emergency export is SystemAdmin-only and audited.

The exception must be opt-in per certificate. The default remains “no private
key in the application”.

## ACME and private CA

The ACME client supports a configurable directory URL, so the same workflow
works with a public ACME CA and with a private ACME CA.

- Public names: HTTP-01 or DNS-01, depending on reachability and DNS provider.
- Internal-only names: a private ACME CA is required. A public ACME CA cannot
  validate names that are not resolvable from its validation network. See
  [the internal CA runbook](../operations/certificate-authority.md).
- Wildcards: DNS-01 only.
- External/shared certificates: tracked and imported, not automatically
  renewed by the application.
- If no ACME CA is available: self-signed internal CA as a fallback, with a
  documented trust-distribution and rotation procedure.

Challenge adapters are pluggable:

- DNS-01: provider API, RFC2136 or manual guided flow.
- HTTP-01: temporary challenge route on HAProxy/nginx, or a dedicated webroot.
- No challenge adapter: CSR generation plus signing by the responsible CA, with
  manual completion.

Renewal policy: check daily, renew inside the configured window (default 30
days), exponential backoff on failure, staging directory for tests, and verify
the served thumbprint after deployment before closing the order.

## HAProxy integration without duplication

The existing HAProxy module keeps the HAProxy instance, route and raw
certificate discovery. It must not become a second certificate inventory.

- `HaproxyCertificateSnapshot` remains a raw discovery snapshot used for diff
  and adoption. It is not a user-facing certificate list.
- The HAProxy page certificate tab becomes a filtered view of the canonical
  inventory for that instance, with a link to the certificate detail.
- Upload, replace and delete actions call the shared certificate service and
  update the canonical record. There is no second CRUD path.
- Route data stays in the existing route entities. A certificate target links a
  host/route to a certificate; route rows are not duplicated.
- Certificates referenced by file path are discovered only after the explicit
  opt-in, because reading them requires SSH/SFTP.

## Deployment

- HAProxy Data Plane API storage: create/replace, reload handled by the API.
- HAProxy path-referenced certificates: SFTP write, backup, configuration test,
  reload and rollback.
- HAProxy runtime API: optional zero-downtime update where the version supports
  it.
- nginx: SFTP write, `nginx -t`, reload and rollback.
- WAF and external endpoints: no deployment.
- After deployment, a TLS probe confirms that the target serves the new
  thumbprint. If it does not, the previous version is restored and the
  deployment is marked failed.

## Permissions

- Certificate metadata: authenticated read, consistent with the inventory read
  model.
- Global catalog, ACME account, DNS/CA configuration and trust material:
  SystemAdmin.
- Import, edit, deploy, renew and revoke on an environment: ServerAdmin on that
  environment.
- Private key export or explicit PEM read from a server: SystemAdmin, audited.
- SystemAdmin does not imply ServerAdmin; environment-scoped deployment keeps
  the existing separation.

## Notifications

Version 1 is in-app only: badges, a certificate section and a Home summary.
A notification sink abstraction and an outbox table keep email, Teams, Slack or
webhook integrations additive.

Events: expiring warning/critical, expired, mismatch, probe failure, ACME
failure, deployment failure, manual change detected.

## API and UI

API surface:

- `GET /api/certificates` and `GET /api/certificates/{id}` for the inventory.
- `POST /api/certificates/import`, `POST /api/certificates/generate`.
- `POST /api/certificates/{id}/acme/order`, `POST /api/certificates/{id}/deploy`.
- `POST /api/certificates/{id}/refresh`, `POST /api/certificates/{id}/adopt`.
- Public certificate/chain download; private key access only through the
  explicit, audited exception flow.
- `GET /api/certificates/overview` for counts and expiring items.

UI:

- New “Certificates” menu and page: KPIs, filters, table, detail, import/generate
  wizard, ACME status and deployment history.
- Home card for certificates expiring soon.
- HAProxy certificate tab: filtered view, source and status, link to the
  canonical record.
- Manual certificate fields: owner, contact, notes, renewal responsibility and
  warning window.

## Background jobs

- Inventory sync: hosts, HAProxy storage/config, nginx config.
- TLS probe: scheduled and manual, bounded concurrency and timeout.
- ACME renewal: daily, with backoff and audit.
- Expiry/notification job: daily.
- Key retention cleanup: daily.

## Phases

1. **Visibility.** Canonical inventory, host TLS probe, opt-in HAProxy config
   discovery, manual import/tracking, Certificates page, HAProxy tab refactor.
   No private key persistence and no ACME.
2. **Manual lifecycle.** Import with transient key, deploy to HAProxy/nginx,
   served-thumbprint verification, rollback and audit.
3. **Generation and private CA.** Key pair/CSR/self-signed, private ACME or
   enterprise CA integration, trust distribution.
4. **ACME automation.** Public and private ACME, DNS-01/HTTP-01 adapters,
   automatic renewal, deployment and notifications.
5. **Extensions.** History, OCSP, wildcard lifecycle, external integrations.

## Testing

- Unit tests for PEM parsing, key/certificate match, SAN matching, chain
  validation, expiry windows and status transitions.
- Integration tests with a local TLS server and a fake ACME directory; never
  call a production ACME CA from tests.
- Migration tests for both database providers.
- Web tests for the inventory table, import wizard, detail and empty/error
  states.
- Security tests for private key access, permission boundaries and audit.

## Security controls

- Private key material is redacted from errors, deployment records and audit
  details; protocol responses are not copied into stored error messages.
- File deployments use an allowlist of root directories, reject traversal and
  unsafe path characters, and set private-key files (including backups) to mode
  0600. Public certificate files are mode 0644.
- Deployments to the same target are serialized in-process; a multi-instance
  deployment should add a database lock.
- SSH certificate probing is opt-in (`SshProbeEnabled=false` by default), limited
  to configured ports and bounded by a maximum target count. Loopback,
  link-local, unspecified and multicast destinations are rejected.
- ACME directory and webhook URLs require HTTPS and may be restricted to an
  allowlist; the webhook client does not follow redirects.
- Mutating certificate endpoints are rate-limited per user.
- Private key export uses a short-lived, one-time token bound to the certificate
  and user, in addition to SystemAdmin and CSRF checks.
- Retained keys, export tokens and finished ACME order keys are cleaned up by an
  independent retention job. A startup rewrap moves old key versions to the
  current KEK; the KEK belongs in a secret manager or KMS.
- ACME order keys are discarded when an order completes, fails or is cancelled.
  The ACME order list is SystemAdmin-only.
- Certificate metadata remains part of the D7 inventory read model; private
  keys and ACME account keys are never returned by read endpoints.
- Certificate deletion is SystemAdmin-only and audited. Display names reject
  markup characters, HAProxy storage names accept only plain file names, and
  rate-limited endpoints return `Retry-After`.
- Expected 4xx responses are logged without stack traces, and security headers
  (including `Permissions-Policy`) are re-applied to error responses written by
  the exception handler.
- Deleting a certificate removes the manual targets created with it; discovered
  inventory targets stay and are unlinked for re-adoption.
- ACME directory URLs reject embedded credentials and local, loopback or
  link-local literals unless explicitly allowed; the host allowlist stays
  optional and the endpoint is SystemAdmin-only.
- Request bounds: at most 100 SANs, 200-character contact email, 500-character
  directory URL and export reason; imported display names and CN fallbacks are
  sanitized.
- Keycloak OIDC federation cookies use `SameSite=None` by design; the
  application session cookie stays `__Host-`, `HttpOnly`, `Secure` and
  `SameSite=Lax`.

## Open decisions

- DNS challenge provider/API for public and internal zones (values are local).
- Private CA: existing enterprise PKI, a dedicated ACME CA, or self-signed
  fallback.
- Private key retention exception: duration and key-encryption-key location.
- Initial host perimeter and extra discovered hosts (list is local).
- Deployment scope beyond HAProxy/nginx.
- Notification integrations after the in-app version.

## Documentation rule

This document is public. Do not add host names, internal zone names, IP
addresses, server names, credentials, provider tokens or exact infrastructure
counts. Those belong to the local memory file for the workspace, which is
ignored by git.
