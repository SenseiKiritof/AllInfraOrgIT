# Remote management and audit

Phase 5, 2026-10-26. Functional reference: the legacy system, read-only. The permission rules are in `docs/security/permissions.md` (D7 = B).

## SSH credentials

- `ServerCredentials` stores a password or private key **encrypted with AES-GCM**; the client only receives `hasSecret`, never ciphertext or plaintext.
- Layout: `v2:` + `base64(nonce|tag|ciphertext)`, 12-byte nonce, 16-byte tag, written by **SSecureUtils 1.1.1**; the AES key is the SHA-256 of the configured string. A 32-byte base64 key per version in `ServerAccess:CredentialKeys:<n>`; `ServerAccess:CurrentKeyVersion` selects the encryption key. The row keeps `KeyVersion`, so a rotation decrypts the old rows.
- Values written before the switch carry no `v2:` prefix and are **not readable** by the new code: run `tools/RewrapCredentials` once per database before deploying (`--apply`, dry-run by default, idempotent).
- In development `scripts/env.sh` generates a key and stores it in `InfraOrgITDocker/.env` (ignored). In production the key comes from a secret manager.
- A private key is validated with SSH.NET before saving; a password is not.
- An optional `SudoPassword` is encrypted the same way in `EncryptedSudoSecret` with its own `SudoKeyVersion`; the DTO exposes only `hasSudoPassword`. A command that requires sudo uses the password via stdin (`sudo -S -p ''`) or `sudo -n` (NOPASSWD) when it is absent.
- On update an empty secret leaves the stored one unchanged; changing `AuthType` requires the secret. An omitted sudo password keeps the stored one; an empty string clears it.
- A credential assigned to a server cannot be deleted (409). SSH assignment and host key reset are `SystemAdmin`.

## SSH

`SshConnector` uses SSH.NET:

- 10 s connection; command with configurable timeout (`ServerAccess:CommandTimeoutMinutes`, 1–60, default 10);
- maximum output 1 MB (`MaxOutputBytes`), the audit keeps the last 64 KB (`MaxAuditOutputBytes`);
- **host key TOFU**: on first connection the SHA256 fingerprint is saved on the server; if it changes, the connection is rejected with 409 `host_key_mismatch` and the audit records the attempt. Reset is `SystemAdmin` only;
- errors do not contain secrets.
- **jump host**: `Servers.JumpServerId` points to another server used as an SSH proxy. `SshConnector` opens the jump session, forwards a local port to the target `host:port`, then connects with the target credential; the tunnel and the jump session are disposed with the target session. Chains are allowed and protected against cycles (422 `jump_cycle`), the API rejects self-reference and cycles on write, and a server used as a jump host cannot be deleted (409).

## File transfer

Full reference: `docs/domain/file-transfer.md`.

- `Servers.FileTransferProtocol` (`Sftp` or `Ftp`), `FileTransferPort` and an optional `FileTransferCredentialId`: the file credential is separate from the SSH one and falls back to it when empty. Configuration is `SystemAdmin` (`PUT /api/servers/{id}/file-transfer`).
- **SFTP** uses SSH.NET on the same jump-host chain as the console, with the file credential and port; the host key is checked like the SSH connection.
- **FTP** uses FluentFTP directly with a password credential (a private key is rejected with 422); there is no jump-host tunnel for FTP.
- Browser API (`ServerAdmin` on the environment, 60 requests/min per user): `GET /api/servers/{id}/files?path=`, `GET .../files/download`, `POST .../files/upload` (multipart, max 200 MB), `POST .../files/directory`, `POST .../files/rename`, `DELETE .../files`. Paths are normalized POSIX paths; `..` cannot escape the root.
- The UI exposes the browser from the console dock and from the server detail header; the file credential can be chosen independently from the SSH one.

## Templating and actions

- `{{Name}}` placeholders; built-ins: `ServerName`, `Hostname`, `IpAddress`, `ApplicationName`, `BasePath`, `Version`, `ExposedPort`.
- Built-ins take precedence over custom values and are checked both at save time and at execution time.
- Values are wrapped in single quotes with `'` escaped; shell metacharacters (`$`, backtick, `\`, `"`, CR/LF) are rejected in the values of the placeholders used, custom ones included.
- An action has a template **or** a custom script (`SystemAdmin` only), with JSON `ParameterValues`.
- `CommandTemplates.RequiresSudo` and `ApplicationActions.RequiresSudo` mark commands that need root; an action inherits the flag from its template. Sudo actions run only server-side: the desktop intent is rejected and the web uses the API path, because the sudo password never leaves the API. The execution row records `RequiresSudo` and the password goes to the command stdin, never to the script or the audit.
- Action configuration: `SystemAdmin`; button list and run: `ServerOperator` on the deploy's environment.
- The run reserves the audit row with `Idempotency-Key` **before** executing: a duplicate submission receives 409 and does not execute. If the command or the connection fails, the audit is still completed with the error.
- The audit stores the unrendered template and replaces custom values with `***` in the output.

## Package update in tmux

The two "Aggiornamento pacchetti" and "Stato aggiornamento" global actions are
seeded in `InfraOrgITDocker/init/mysql/2-BaseData.sql` (block
`InfraOrgIT package action seed`): a `CommandTemplate` (`RequiresSudo=true`)
plus a global `ServerAction`. That block is the only source of the scripts: the
template and the action are inserted only when the name/label is missing and are
never overwritten, and the deploy stack applies the same block through
`deploy/init/base-data.sql` after `migrate`.

A populated database created before the seed needs the block applied by hand.
Ask for confirmation before each application:

- local deploy `https://localhost:8443`: the `base-data` job reapplies
  `deploy/init/base-data.sql` on the next `make up-images`, or apply the block
  manually;
- `make dev` database, only when it is used for the action tests;
- SQLite/standalone instances: create the two templates and actions from the UI
  or the API (`/commands`); the MySQL init files do not run there.

Session and files:

- root tmux session `infraorgit-apt-upgrade`;
- log `/var/log/infraorgit-apt-upgrade.log`, exit code
  `/var/log/infraorgit-apt-upgrade.exit`;
- helper `/usr/local/sbin/infraorgit-apt-upgrade`;
- rescue helper `/usr/local/sbin/infraorgit-apt-rescue`, log
  `/var/log/infraorgit-apt-rescue.log`;
- transient timer `infraorgit-apt-rescue`: first run after 30 minutes, then
  every 15 minutes, stopped by the helper at the end.

Prerequisites: `tmux`, `fuser` or `lsof`, `systemd-run`, root sudo. The action
stops before writing anything if `tmux` is missing, the session already exists,
the dpkg lock is busy, or `dpkg --audit` is not empty. It never runs
`do-release-upgrade` and never reboots.

### Behaviour and limits

- The helper ends with the SSH check: if the port is not listening, it runs
  `dpkg --force-confold --configure -a` and restarts `ssh.socket` when enabled,
  otherwise `ssh`; this is the main rescue path because tmux keeps the helper
  alive.
- The repeated timer covers a killed helper or tmux. It exits when SSH is
  listening or the dpkg lock is busy; the helper stops it at the end.
- `NEEDRESTART_MODE=l` lists services instead of restarting them; the list is
  in the log and in the status action. Package maintainer scripts can still
  restart services: this action does not prevent that.
- The proxy is never unset. The log records only `proxy_env` and `proxy_apt`
  (`configured`/`none`), never URLs or credentials. If the proxy exists only in
  the SSH user's environment and `sudo` resets it, apt will not see it: use
  `/etc/apt/apt.conf.d` or preserve it with sudoers; the status action shows
  which source is present.
- The SSH port is read with `sshd -T`, not hard-coded to 22.
- Attach from the console: `sudo tmux attach -t infraorgit-apt-upgrade` (root
  session). `tmux kill-session -t infraorgit-apt-upgrade` terminates it.
- For a rescue test, run the installed rescue helper manually:
  `sudo /usr/local/sbin/infraorgit-apt-rescue`. Delete the timer if a test left
  it: `sudo systemctl stop infraorgit-apt-rescue.timer`.

## Reachability

- Global tests: `SystemAdmin` CRUD, run on every server. Per-server tests: `ServerAdmin` CRUD, read and run `ServerOperator`.
- Hostname validated (`[A-Za-z0-9.:-]`), port 1–65535; the command uses `timeout 5 bash -c '</dev/tcp/host/port>'` on the server, with a 10 s SSH timeout.
- Each server produces a `Reachability` audit row with the aggregated outcome.

## Executions and console

- `GET /api/command-executions` (`SystemAdmin`): paginated, filterable by server, kind and text; script and output are redacted.
- WebSocket console `/api/socket/servers/{id}/console`: session cookie, **Origin** required and allowed, `ServerAdmin` role on the environment. The session stays open while the browser socket is connected, regardless of input and without a maximum duration; a closed socket leaves it resumable for `ConsoleResumeMinutes`, then it is terminated. Dead sockets are detected by the WebSocket keepalive. The audit records opening/closing and any error, never the keystrokes.
- When `tmux` is installed, the console shell allocates a session named `infraorgit-console-<utente>-N`: it attaches the lowest-numbered session with no attached client and, when every session is busy, creates the first free `N`. Web and desktop share the same prefix, so every new console gets its own numbered session instead of mirroring another one. Closing the browser, losing the network or letting `ConsoleResumeMinutes` expire kills only the SSH client, not the tmux session. A `hit` marker lets the API close the SSH shell immediately when the socket drops, because tmux keeps the state; when `tmux attach` returns (detach or error) the wrapper prints `miss` and the shell falls back to the normal resume window. `Terminate` closes the console, not the tmux session: use `tmux kill-session -t =infraorgit-console-<utente>-N` (exact name; without `=` tmux matches by prefix). The username is sanitized (`[a-z0-9_-]`, max 48); the remote target exposes `consoleSessionPrefix` and the desktop falls back to the SSH username for older APIs.
- The tmux bootstrap sets `mouse on` so the wheel scrolls; tmux captures the drag, so the local selection needs **Shift**+drag on Windows/Linux and **Option**+drag on macOS (xterm.js forces it with `macOptionClickForcesSelection`). `Ctrl-b [` enters copy-mode; Space starts the selection, Enter copies it to the tmux buffer (`Ctrl-b ]` pastes it). If `tmux` is missing, the console is a normal shell and prints a warning: the session does not survive the socket.
- The console dock at the bottom also has **+** to open a console by choosing a server (only environments where the user is `ServerAdmin`) and **File** to open the SFTP/FTP browser for the same servers.

## Frontend

- `/credentials`: credential CRUD, write-only secret and optional sudo password, "set" indicators.
- `/commands`: template CRUD and placeholder count.
- `/reachability`: global tests.
- `/executions`: log with expandable output.
- Server detail: SSH credential/port, host key reset, file access (SFTP/FTP protocol, port, optional separate credential), reachability test with run, deploy actions, console and file browser.
- Application detail: action configuration (template or custom script, JSON parameters, confirmation, sudo).
- `/commands`: "Esegui con sudo" on the template; `/executions` shows a `sudo` badge.

## Configuration

```text
ServerAccess__CurrentKeyVersion=1
ServerAccess__CredentialKeys__1=<32-byte base64>
ServerAccess__CommandTimeoutMinutes=10
ServerAccess__MaxOutputBytes=1048576
ServerAccess__MaxAuditOutputBytes=65536
ServerAccess__ConsoleResumeMinutes=10
```

The keys are mandatory at startup: without `CredentialKeys` the API does not start.

## Tests

- 34 unit: encryption (round-trip, tamper, missing version), renderer (quotes, missing placeholders, metacharacters), remote path normalization, error handler.
- 53 integration: encrypted credentials never returned, SSH assignment, host key, actions with redacted audit and idempotency, reachability, console with a foreign Origin, file-transfer RBAC and API, **real SSH/SFTP against a disposable OpenSSH container** with TOFU and mismatch, **real FTP against a disposable vsftpd container** (list, upload, download, create/rename/delete).
- 5 Playwright E2E, including credentials, commands, reachability, log.
- Console tmux: unit tests for prefix validation and bootstrap allocation (first
  unattached session, first free number, exact `-t =` match); the integration
  console tests cover marker `hit` (shell closed), `miss` (resume), last marker
  wins and literal `\033` text (resume). Desktop unit tests cover the same
  allocation and the prefix fallback.
- Package action seed: `scripts/test-package-action-seed.sh` applies
  `1-InfrastructureApps.sql` and `2-BaseData.sql` with the `mysql` client twice
  and checks idempotency, byte-exact scripts (SHA-256) and that a pre-existing
  template/action is not overwritten. Validate the action itself on a test VM
  with console access (close the browser during an upgrade, let the resume
  window expire, reattach; run the rescue helper manually).

## Known limits

- The console can show only the terminal emulation supported by xterm.js; ANSI sequences are handled by the client, but complex TUIs are not guaranteed. With tmux installed the work survives the socket and the 10-minute resume window; without tmux the old behavior applies. `Terminate` closes the console only; the tmux session `infraorgit-console-<utente>-N` remains until `tmux kill-session -t =<name>`.
- The package update action needs `tmux`, `fuser` or `lsof`, `systemd-run` and sudo. It never reboots and never runs `do-release-upgrade`. `NEEDRESTART_MODE=l` prevents needrestart from restarting services, but package maintainer scripts can still restart them. If the proxy exists only in the SSH environment and sudo resets it, apt cannot use it; configure `/etc/apt/apt.conf.d` or sudoers.
- The rescue timer is fixed at 30 minutes and repeats every 15; it only covers a killed helper/tmux. Test the rescue helper manually, not by shortening the production action.
- Key rotation is done from configuration, not from the UI.
- Reachability runs servers sequentially; a very large environment needs a queue.
- Importing legacy credentials with the old key remains in Phase 7; without a key, `NeedsReauth` is used.
