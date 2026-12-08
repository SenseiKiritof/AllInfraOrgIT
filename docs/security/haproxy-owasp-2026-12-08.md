# OWASP review — HAProxy management — 2026-12-08

| | |
|---|---|
| **Date** | 2026-12-08 |
| **Target** | HAProxy configuration read, bind/frontend/backend/server/health-check write paths and raw editor |
| **Scope** | `InfraOrgITApi` HAProxy feature, `InfraOrgITWeb` HAProxy configuration page, local HAProxy 3.2.25 + Data Plane API 3.2.20 |
| **Method** | OWASP Top 10 2021 checklist, source review, unit and integration tests, dependency audit, Trivy image scans |
| **Status** | 6 findings fixed in this pass; residuals documented |

## 1. Findings fixed

### OW-01 — Medium (A01/A02) — raw configuration exposed to operators

`GET /api/haproxy/instances/{id}/configuration` and
`GET /api/haproxy/instances/{id}/raw` returned the full HAProxy file, including
userlist hashes and other local secrets, to `ServerOperator`.

- `/raw` now requires `ServerAdmin`.
- `/configuration` only fetches and returns `raw` to `ServerAdmin`; operators
  get an empty `raw`.
- Reload `response` text is redacted for operators.
- Both responses set `Cache-Control: no-store`; the UI hides the raw section
  and the raw editor from non-admin users.

### OW-02 — Medium (A10) — SshForward targets could reach other hosts

`ApiHost`, `BaseUrl` and `StatsBaseUrl` were forwarded from the managed server
without a host restriction, so a `ServerAdmin` could use the SSH tunnel to reach
other hosts on that network.

SshForward now accepts only loopback or the linked server (IP, hostname or
public IP) for all three targets. Direct keeps the existing server match and the
`SystemAdmin` override.

### OW-03 — Low (A10) — DNS rebinding on Direct HTTPS

The server match was performed on the URL hostname before DNS resolution.

For Direct HTTPS, the HTTP handler now resolves the host at connection time and
accepts only an address that matches the linked server IP or public IP. A
rebinding answer is rejected before the request is sent.

### OW-04 — High (A06) — `ws` denial of service in the Web toolchain

`jsdom` pulled `ws@8.22.0` (GHSA/DoS, patched in 8.23.0).

Added a Yarn resolution to `ws@8.23.0`; `yarn audit --level high` is now clean.
This is a development/test dependency, not shipped in the Web runtime image.

### OW-05 — Low (A05) — sensitive responses cacheable

Raw and full configuration responses now carry `Cache-Control: no-store`.

### OW-06 — Low (A06) — runtime image packages

The Web runtime now runs `apk upgrade --no-cache` (7 HIGH to 1 HIGH, the
remaining Caddy `golang.org/x/net` upstream finding). Keycloak was moved from
26.8.1 to 26.8.2 (8 HIGH/1 CRITICAL to 1 HIGH). MySQL remains on the latest
`8.4` digest with its upstream `certifi` CRITICAL.

## 2. Residual risks

- **Upstream image CVEs:** the current `caddy:2-alpine`,
  `quay.io/keycloak/keycloak:26.8.2` and `mysql:8.4` images still report one or
  more HIGH/CRITICAL findings in their upstream packages (Caddy
  `golang.org/x/net`, Keycloak Guava, MySQL `certifi`). No fixed image was
  available at the review date; track upstream digests and rebuild when fixed.
  The API image reports no HIGH/CRITICAL.
- **Certificate private key in transit:** the combined PEM is sent to the Data
  Plane API over its TLS connection and is never stored or returned by
  InfraOrgIT. Accepted.
- **Direct hostnames that resolve to a VIP or NAT address different from the
  inventory IP are now rejected** by the connect-time check. This is the
  intended security behaviour; use the server IP or public IP in the inventory.
- **D7 inventory reads** and operational MFA/key management are unchanged from
  the platform review.

## 3. Verification

- API: unit tests for raw redaction, URL/host rules and DNS address matching;
  integration tests against the local HAProxy 3.2.25 + Data Plane API 3.2.20
  stack for route, bind, server/health check and raw validate/apply.
- Web: 355 Vitest tests, `tsc --noEmit`, Biome and production build.
- `yarn audit --level high`: 0 vulnerabilities.
- `dotnet list package --vulnerable --include-transitive`: no vulnerable
  packages.
- Trivy, `--scanners vuln --severity HIGH,CRITICAL --ignore-unfixed`:
  - `infraorgit-api`: 0
  - `infraorgit-web`: 1 HIGH (Caddy upstream)
  - `keycloak:26.8.2`: 1 HIGH (upstream)
  - `mysql:8.4`: 1 CRITICAL (upstream `certifi`)
- Local raw editor: valid configuration accepted; `normalize-uri
  bogus-normalizer` rejected with `unknown normalizer` and the source line;
  `normalize-uri`/`http-check` directives remain after apply.

No write was performed against the managed production/test VMs; all checks ran
on the disposable local Docker stack.
