# Backlog

Opened on 2026-10-27. Each item is work not done yet: tick only after its verification passes.

## Frontend — `InfraOrgITWeb`

- [x] **Menu item icons**
  `@heroicons/react` + `path → icon` mapping in `src/lib/icons.ts` (fallback for unknown paths, detail routes mapped to their list). Tests in `src/lib/icons.test.ts`.

- [x] **User and theme icons in the header**
  Theme toggle with `SunIcon`/`MoonIcon`, user in a `details` element with `UserCircleIcon` and logout with `ArrowRightOnRectangleIcon`.

- [x] **Detail header: back + fullscreen**
  In `Shell`: “Back” button to the list when the path is `/<section>/<id>` and fullscreen toggle (`documentElement.requestFullscreen`, state synced on `fullscreenchange`).
  Still to evaluate: use the menu `HideBackButton` instead of path matching, if exceptions are needed later.

- [x] **Servers page UI bugs**
  Sidebar made scrollable (`min-h-0 overflow-y-auto`) and shell `overflow-hidden`; tables already inside `overflow-x-auto`. The residual overlay from the screenshot is not reproducible after refresh: if it comes back, note the route and menu state.

- [x] **Database query console**
  `Query DB` on database deployments: server-side clients over SSH (MySQL/MariaDB, PostgreSQL, MongoDB, Redis, SQL Server, Oracle), no database password stored in InfraOrgIT, read-only transaction for SQL engines, write/escape blocklist and 20 s timeout. MySQL/PostgreSQL/Oracle enforce reads in the database; MongoDB, Redis and SQL Server need a read-only login on the server. No query allowlist: joins, CTEs, pipelines and read commands are allowed. Verification: 16 unit tests on the script builder, integration test with fake SSH, Playwright on the full stack.

- [x] **Automatic OS version and EOL check**
  Hourly background check over SSH (read-only): `/etc/os-release` on Ubuntu, Debian, RHEL/Alma/Rocky/Oracle and SLES; endoflife.date fallback with a 24 h cache for the major target and the EOL date. Last result only on the server row: current version, target, LTS flag, EOL, status and detail. EOL is orange within 60 days and red after expiry. Global enabled/LTS policy plus a per-server override; RHEL, SLES and Debian stay LTS. **Controlla ora** in the server detail starts a manual check in the background, deduplicated per server; the card shows the status and the failure detail. Verification: parser/catalog/checker unit tests, integration policy and manual-check tests, Playwright on the full stack.

## MCP

- [x] **Read tools and audit**
  Remaining read tools (`list_providers`, `get_application`, `get_project`, `list_reachability_tests`, `get_topology`, `list_executions`), `AuditEvents` retention (180 days) and `GET /api/audit-events` + `/audit` page for SystemAdmin.
  Verification: MCP/audit integration tests and API CI green.

## Desktop — `InfraOrgITDesktop`

- [x] **Electron shell and multi-instance manager**
  Electron (ADR-012); one manager window with an isolated Chromium partition per instance, per-user `instances.json`, URL validation, BFF session reuse, device-flow fallback and tunnel projection.
  Verification: `npm --prefix InfraOrgITDesktop/electron run test:unit` green.

- [x] **Tunnel allowlist and audit API**
  `tunnels:operate` token scope; `GET /api/tunnels/targets` (operator environments only, jump host and username from the server, target from the deployment) and `POST /api/tunnels/events` writing `TunnelStart`/`TunnelStop`/`TunnelError`.
  Verification: integration test for scope, RBAC, allowlist and audit rows.

- [x] **Desktop tunnel engine**
  System `ssh -L`/`-D`/`-R` with `SSH_AUTH_SOCK`, multi-hop `-J`, local port allocation, start/stop/status, audit and heartbeats; refresh token in `safeStorage`.
  Verification: local sshd with a test key, negative test on a non-allowlisted target, Electron unit tests for the argument builder and port guard.

- [x] **XPipe-style tunnel services**
  Server services (Local/Dynamic/Remote, Tcp/Http/Https, openPath), `ss -tlnH` port discovery, ServerAdmin CRUD and the allowlist in the desktop. The API still stores `autoStart`, but the Electron client does not auto-start services.
  Verification: API integration tests for CRUD/discovery/jumps/remote visibility, Electron tests for every mode.

- [x] **Desktop release flow**
  Desktop in `REPOS`, `make desktop-ci` gate (npm unit tests), five-repo `versions.lock`, release docs and push list; `publish.yml` builds the Electron packages and checks the tag is on `main`; `Version tags` ruleset immutable.
  Verification: `make desktop-ci`, `make -n release`, shellcheck and workflow checks.

- [x] **Desktop device login**
  RFC 8628 + PKCE with the `infraorgit-mcp-desktop` client, issuer discovery, user code opened in the browser, tunnel targets loaded with the resulting token and the refresh token encrypted with `safeStorage`.
  Verification: full flow against the local realm (device request, consent, access token with `mcp:read tunnels:operate`, refresh token) and Electron unit tests.

- [x] **Central tunnel visibility**
  `TunnelSessions` projection with 30s heartbeats, two-minute staleness cleanup, `GET /api/tunnels/sessions` filtered to operator environments and `/tunnels` page with 15s refresh.
  Verification: API integration tests and desktop heartbeat tests green.

- [x] **Rate limits**
  Dedicated `mcp` and `tunnels` fixed windows (120/min per user or token), with a burst test returning 429.

- [x] **Security smoke**
  `scripts/security-smoke.py` + `make security-smoke`: 401 matrix, metadata/challenge RFC 9728, scope split, grant/RBAC denial, tunnel allowlist, audit denial, headers, CORS and optional 429 burst.
  Verification: 16/16 PASS locally; the missing `resource_metadata` finding was fixed in the API and covered by a test.

- [x] **Connection policy and server relay**
  `ConnectionPolicies` singleton in MySQL (`Server`/`Client`/`Auto`, default `Auto`), `/api/connection-policy` read/write with SystemAdmin, `/settings` admin page, desktop transport selection with first-hop reachability, API WebSocket relay for Local services and deployments, `TunnelSessions.Transport` projection. Shared by every API node in a cluster; Dynamic/Remote stay client-only.
  Verification: API integration tests for policy RBAC/token/default and relay validation, Web 215 tests, desktop 50 unit tests and `tunnel-test`, OpenAPI regenerated.

- [x] **Client-side console, files and actions**
  Desktop `ssh2`/SFTP client with agent + jump chain and host-key pinning; `Client`/reachable `Auto` run console/files/actions directly, `Server`/unreachable `Auto` keep the API path. Target metadata, console/action `CommandExecutions` and `FileTransfer` audit rows stay in the API. Direct uploads cap at 8 MB.
  Verification: API target/intent/host-key tests, desktop `ssh2` unit tests, Web console/file/action bridge tests, `make ci` and `make desktop-ci`.

- [x] **Offline mode MVP**
  SafeStorage-encrypted inventory cache (targets, policy, counts, no TTL), offline badge and retry, Client-only tunnels with key-based local SSH, and local TCP/TLS/HTTP checks from the Mac or through the first jump host. Cache is removed on logout or instance removal; password credentials stay server-side.
  Verification: offline-cache and local-checks unit tests, Electron shell test for the check modal/IPC, `make desktop-ci`.

- [x] **Offline sync and audit**
  SafeStorage-encrypted outbox with a local SHA-256 chain; local checks and failed offline tunnel start/stop/error events are queued and retried every five minutes. `POST /api/client-events` deduplicates by `(username, eventId)` in `ClientEvents`, records `ClientCheck`/tunnel audit rows with `source=Desktop` and the client timestamp in the detail, and keeps tunnel RBAC per server. The audit page labels `ClientCheck`.
  Verification: API integration test for idempotency/audit, outbox unit tests (chain, tamper, reload), desktop shell test and API/Web CI.

- [x] **Credential distribution foundation (shared and per user)**
  `ServerCredential.OwnerUserId` (null = installation-wide, set = personal) and `AllowOffline`; desktop RSA device enrollment (`DesktopDevices`), device-encrypted hybrid download (AES-GCM + RSA-OAEP), credential vault, revoke device, audit `CredentialDownload`, admin owner/offline fields and device revocation UI. Shared credentials are downloadable only by operators of an environment where they are assigned; personal credentials only by their owner. Cached offline secrets are invalidated when the credential version changes; device revocation clears them on the next enrollment attempt.
  Verification: API integration test for enrollment, ownership, encryption, denial and revocation; desktop unit tests for device identity/vault; Web build/CI.

- [x] **Credential use in local tunnels and sessions**
  Downloaded credentials are attached to the server target in memory and used by ssh2 for console, file and action sessions; Client-mode Local tunnels run through an ssh2 forwarding server with the jump chain and host key fingerprint. Dynamic and Remote tunnels require the SSH agent and return a clear error with a downloaded credential. Secrets stay out of command lines and tunnel rows; restart resolves the credential again.
  Verification: desktop unit tests for the forwarding path, credential-only target hop and Dynamic/Remote rejection; API integration tests for the target fields; API/desktop CI.

- [x] **Credential rotation notification and local cleanup**
  Notify the desktop when a downloaded credential version changes and add a "clear local credentials" action.
  Verification: `reconcileCredentialVersions` removes stale vault entries and flags them; the credentials modal shows the "Versione cambiata" hint plus a toast and offers "Cancella credenziali locali" (confirmed); desktop unit tests 115/115, shell harness shows the notice and the clear action toast.

- [ ] **Standalone desktop with a local instance**
  Find a viable way to run InfraOrgIT Desktop without Keycloak, Docker, MySQL or the server stack: local storage and migrations, local authentication (OS keychain or local users), backup/restore, versioned inventory export/import, embedded or local API, upgrade path and packaging. Keep the current remote-instance mode. Decide the single-user/local-only scope, the security model and what is explicitly out of scope before implementation.
  Study: [`docs/architecture/standalone-desktop.md`](architecture/standalone-desktop.md) recommends a self-contained .NET sidecar + SQLite + local session bootstrap, with a 3–5 day spike before the 27–42 day implementation. Import/export is part of v1: checksummed JSON, dry-run, `replace` into an empty local DB, credential metadata without secrets.
  Released in `v0.3.17`/`v0.3.18`/`v0.4.0` after full gates: SQLite migration, local session/static Web, export/import with backup and three SQLite integration tests, Settings toggle, sidecar with one restart, local SSH exec/shell/tunnel smoke, `make ci`/`make desktop-ci`/`make e2e` green, and Settings → Dati e backup UI tested against SQLite and the full stack. Publish workflows built all four artifacts with sidecar + Web resources; the osx-arm64 artifact launched with fresh `userData`. Remaining: signed/notarized clean-machine package (signing is wired, see Signing and notarization; blocked on the Apple/Windows certificates).

- [x] **Electron packaging release**
  Run the Electron publish workflow and verify the four packages on clean machines: osx-arm64, osx-x64, win-x64 and linux-x64, with artifacts and GitHub Release assets present.
  Verification: `v0.19.0` publish workflow green; all four archives and `.sha256` files on the GitHub Release; `checksums.txt` verifies against `update-public.pem` and all archive digests match; archives contain the Web resources and standalone API sidecar. The `verify-desktop-release` workflow (`workflow_dispatch`, tag input) downloads the published assets, re-verifies the signed manifest and digests, extracts and launches the app with a fresh `userData` for 10s on clean `ubuntu-latest`, `macos-latest` (arm64), `macos-15-intel` (x64) and `windows-latest` runners (run green on 2026-12-16). Signed/notarized packages remain tracked under Signing and notarization.

- [ ] **Signing and notarization**
  Add an Electron signing/notarization setup (macOS Developer ID, Windows Authenticode) and verify Gatekeeper, stapled ticket and Authenticode on a clean machine; packages stay unsigned until then.
  Setup wired in the desktop `publish.yml`: macOS imports `MACOS_CERTIFICATE_P12`/`MACOS_CERTIFICATE_PASSWORD`/`MACOS_KEYCHAIN_PASSWORD` into a temporary keychain, signs with Developer ID (`sign-mac.js`), notarizes with `APPLE_ID`/`APPLE_APP_PASSWORD`/`APPLE_TEAM_ID`, staples and runs `spctl`; Windows signs and verifies every executable with `signtool` (`WINDOWS_CERTIFICATE_PFX`/`WINDOWS_CERTIFICATE_PASSWORD`). Without the secrets every step skips and the packages stay unsigned, as before.
  Verification: unsigned path green on `publish.yml` run `49752463663` (`version=0.19.0-unsigned-check`, four artifacts uploaded); signed path blocked on the missing Apple/Windows certificates and the clean-machine Gatekeeper/Authenticode check.

- [ ] **Penetration test**
  Full external pentest of the MCP surface, tunnel abuse and the web app; the security smoke only covers the automated baseline.

## Security

- [x] **Pentest 2026-11 high findings**
  Deploy secrets/network/templating (PT-01), API-key history redaction + scrub (PT-02), deploy MCP scope/secret (PT-03), cross-environment jump host and proxy route guards (PT-04/PT-06).
  Verification: API integration tests, deploy preflight/compose config, local full stack healthy; report section 10.

- [x] **Pentest 2026-11 medium fixes**
  RBAC metadata reads restricted to SystemAdmin (PT-05); session revocation on role/group changes (PT-07); SSH/SFTP host-key pinning (PT-09); audit rows for file transfer/inventory/tunnel services (PT-10); signed checksum manifest for desktop installs (PT-11); HTTP/SPA action confirmation (PT-13); tunnel-session target validation (PT-14); SameSite/transport/MCP prompt-injection docs (PT-15/16/18); deploy password policy, optional/configurable TOTP (`KEYCLOAK_MFA`) and plain FTP off (PT-08/16/17).
  Verification: API integration tests, Web 101 tests, desktop 153 tests, deploy preflight/compose config, disposable Keycloak 26.8.1 logins with `KEYCLOAK_MFA` false and true, publish manifest signature `Verified OK`.

- [ ] **Pentest 2026-11 accepted/operational residual**
  Inventory/environment reads stay open to authenticated users by design (D7); per-environment filtering is a product decision. The audit chain anchor is implemented (HMAC webhook) but needs a real append-only SIEM/WORM sink. Existing Keycloak realms need the MFA flow recreated and enabled explicitly (`KEYCLOAK_MFA=true`; `--import-realm` does not update them); master realm/brokered IdPs remain operational. Plain FTP is off in deploy and only a dev/legacy opt-in. Images are signed with cosign, SBOM/provenance are published on non-PR builds.

- [ ] **OWASP 2026-11-19 remediation**
  OW-01 signed update manifest: done and exercised by `v0.4.0` (`checksums.txt` + signature verified against `update-public.pem`); signed/notarized packages still need Developer ID and Authenticode certificates. OW-02 export warning and confirmation: done. OW-03 explicit fallback-key consent: done. OW-04 checksum wording: done; signed export manifest remains an option for cross-boundary files. Report: [`docs/security/owasp-2026-11-19.md`](security/owasp-2026-11-19.md).

## Workspace

- [x] **Rename workspace and subrepositories**
  `AllInfraOrgIT`, `InfraOrgITApi`, `InfraOrgITWeb`, `InfraOrgITDocker` (no legacy prefix, no dots). Updated `Makefile`, `scripts/`, workflows, `versions.lock`, docs, README and GitHub remotes. Legacy copies were archived outside the workspace.
  Compose project `infraorgit`, images `infraorgit-api`/`infraorgit-web` (Docker names must be lowercase).

- [x] **Validate the versioned Docker images**
  `v0.19.0` is the first version tag after the signing change: API/Web images
  are multi-arch and signed keyless with cosign, with SBOM and `gh attestation`
  provenance. `make lock-images VERSION=0.19.0` records the full image
  references under `images` in `versions.lock` (`release.sh` does the same
  automatically when the tag images already exist). The deploy compose was run
  pinned to the manifest digest (`API_TAG`/`WEB_TAG` + `API_DIGEST`/`WEB_DIGEST`,
  rendered as `<repo>:<tag>@sha256:...`) and `/health/ready` returned 200.
  Verification: `docker manifest inspect`, `cosign verify` (v2.5.2, the version
  installed by the workflow), `gh attestation verify oci://...` and `gh run
  list` green (tag, docker API/Web).
