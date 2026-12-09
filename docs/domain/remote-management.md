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
**data**, not code: a `CommandTemplate` (`RequiresSudo=true`) plus a global
`ServerAction`, created from `/commands` or through
`POST /api/command-templates` and `POST /api/server-actions`. There is no seed.
The scripts below are the content to paste into the template; the server names
are generic.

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

### Launcher (ServerAction template)

```sh
set -eu

SESSION=infraorgit-apt-upgrade
LOG=/var/log/infraorgit-apt-upgrade.log
EXIT=/var/log/infraorgit-apt-upgrade.exit
HELPER=/usr/local/sbin/infraorgit-apt-upgrade
RESCUE=/usr/local/sbin/infraorgit-apt-rescue
RESCUE_LOG=/var/log/infraorgit-apt-rescue.log

say() { printf '%s\n' "$*"; }

command -v tmux >/dev/null 2>&1 || { say "tmux non installato: azione annullata."; exit 2; }
if tmux has-session -t "$SESSION" 2>/dev/null; then
  say "Sessione $SESSION già attiva."
  say "Rientro: sudo tmux attach -t $SESSION"
  exit 3
fi

lock_busy() {
  for f in /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/cache/apt/archives/lock; do
    [ -e "$f" ] || continue
    if command -v fuser >/dev/null 2>&1; then
      fuser -s "$f" 2>/dev/null && return 0
    elif command -v lsof >/dev/null 2>&1; then
      lsof "$f" >/dev/null 2>&1 && return 0
    else
      say "Né fuser né lsof disponibili: impossibile verificare il lock dpkg."
      exit 4
    fi
  done
  return 1
}

if lock_busy; then
  say "Lock dpkg occupato: azione annullata."
  exit 4
fi
if [ -n "$(dpkg --audit 2>/dev/null)" ]; then
  say "dpkg --audit non è vuoto: azione annullata. Eseguire dpkg --configure -a."
  exit 5
fi

cat > "$HELPER" <<'HELPER_EOF'
#!/bin/bash
set -u
set -o pipefail

LOG=/var/log/infraorgit-apt-upgrade.log
EXIT=/var/log/infraorgit-apt-upgrade.exit
RESCUE_LOG=/var/log/infraorgit-apt-rescue.log

exec > >(tee -a "$LOG") 2>&1
echo "== $(date -Is) start upgrade"

proxy_env=absent
for v in http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY; do
  if [ -n "${!v:-}" ]; then proxy_env=present; break; fi
done
if apt-config dump 2>/dev/null | grep -qi 'Acquire::.*Proxy'; then
  proxy_apt=configured
else
  proxy_apt=none
fi
echo "proxy_env=$proxy_env proxy_apt=$proxy_apt"

ssh_port() {
  local p
  p=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
  printf '%s' "${p:-22}"
}
ssh_listening() {
  local p="$1"
  ss -ltnH "sport = :$p" 2>/dev/null | grep -q .
}
restart_ssh() {
  if systemctl is-enabled --quiet ssh.socket 2>/dev/null; then
    systemctl restart ssh.socket
  else
    systemctl restart ssh
  fi
}
finish() {
  rc=$?
  port=$(ssh_port)
  if ! ssh_listening "$port"; then
    echo "== $(date -Is) SSH non in ascolto sulla porta $port: dpkg --configure -a"
    DEBIAN_FRONTEND=noninteractive dpkg --force-confold --configure -a || true
    echo "== $(date -Is) restart ssh"
    restart_ssh || true
  fi
  echo "$rc" > "$EXIT"
  echo "== $(date -Is) exit=$rc"
  systemctl stop infraorgit-apt-rescue.timer 2>/dev/null || true
  exit "$rc"
}
trap finish EXIT

DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l apt-get update
rc=$?
if [ "$rc" -eq 0 ]; then
  DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l \
    apt-get -y -o Dpkg::Options::=--force-confdef \
      -o Dpkg::Options::=--force-confold full-upgrade
  rc=$?
fi
exit "$rc"
HELPER_EOF
chmod 755 "$HELPER"

cat > "$RESCUE" <<'RESCUE_EOF'
#!/bin/bash
set -u
set -o pipefail
exec > >(tee -a /var/log/infraorgit-apt-rescue.log) 2>&1
echo "== $(date -Is) rescue check"
ssh_port() {
  local p
  p=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
  printf '%s' "${p:-22}"
}
port=$(ssh_port)
if ss -ltnH "sport = :$port" 2>/dev/null | grep -q .; then
  echo "SSH in ascolto sulla porta $port: niente da fare."
  exit 0
fi
for f in /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/cache/apt/archives/lock; do
  [ -e "$f" ] || continue
  if command -v fuser >/dev/null 2>&1; then
    fuser -s "$f" 2>/dev/null && { echo "Lock dpkg occupato: niente da fare."; exit 0; }
  elif command -v lsof >/dev/null 2>&1; then
    lsof "$f" >/dev/null 2>&1 && { echo "Lock dpkg occupato: niente da fare."; exit 0; }
  fi
done
echo "SSH non in ascolto e lock libero: dpkg --configure -a"
DEBIAN_FRONTEND=noninteractive dpkg --force-confold --configure -a || true
if systemctl is-enabled --quiet ssh.socket 2>/dev/null; then
  systemctl restart ssh.socket || true
else
  systemctl restart ssh || true
fi
echo "== $(date -Is) rescue done"
RESCUE_EOF
chmod 755 "$RESCUE"

: > "$LOG"
rm -f "$EXIT"

if command -v systemd-run >/dev/null 2>&1; then
  systemctl stop infraorgit-apt-rescue.timer 2>/dev/null || true
  systemctl reset-failed infraorgit-apt-rescue.service 2>/dev/null || true
  systemd-run --on-active=30min --on-unit-active=15min \
    --unit=infraorgit-apt-rescue --collect \
    /usr/local/sbin/infraorgit-apt-rescue >>"$RESCUE_LOG" 2>&1 || \
    say "ATTENZIONE: timer rescue non creato."
else
  say "ATTENZIONE: systemd-run non disponibile, timer rescue non creato."
fi

if ! tmux new-session -d -s "$SESSION" "$HELPER"; then
  systemctl stop infraorgit-apt-rescue.timer 2>/dev/null || true
  say "tmux non avviato: azione annullata."
  exit 6
fi
say "Avviato in tmux ($SESSION). Log: $LOG"
say "Rientro dalla console: sudo tmux attach -t $SESSION"
say "La sessione è di root; nessun riavvio automatico."
```

The helper is bash so `exec > >(tee -a "$LOG")` keeps the output visible in the
tmux attach and in the log at the same time. If the helper is killed, the
repeated rescue timer remains; the helper stops it on any normal exit.

### Status action template

```sh
set -u

SESSION=infraorgit-apt-upgrade
LOG=/var/log/infraorgit-apt-upgrade.log
EXIT=/var/log/infraorgit-apt-upgrade.exit

say() { printf '%s\n' "$*"; }

if command -v tmux >/dev/null 2>&1; then
  if tmux has-session -t "$SESSION" 2>/dev/null; then
    say "tmux=active"
  else
    say "tmux=inactive"
  fi
else
  say "tmux=missing"
fi

say "== log"
if [ -f "$LOG" ]; then tail -n 40 "$LOG"; else say "log assente"; fi

say "== exit"
if [ -f "$EXIT" ]; then say "exit=$(cat "$EXIT")"; else say "exit=in corso/assente"; fi

say "== dpkg --audit"
dpkg --audit 2>&1 || true

say "== ssh"
port=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}')
port=${port:-22}
if ss -ltnH "sport = :$port" 2>/dev/null | grep -q .; then
  say "ssh=listen:$port"
else
  say "ssh=down:$port"
fi

say "== reboot"
if [ -f /var/run/reboot-required ]; then
  say "reboot=required"
  [ -f /var/run/reboot-required.pkgs ] && cat /var/run/reboot-required.pkgs
else
  say "reboot=no"
fi

say "== needrestart"
if command -v needrestart >/dev/null 2>&1; then
  NEEDRESTART_MODE=l needrestart -b 2>&1 || true
else
  say "needrestart=missing"
fi

say "== proxy"
proxy_env=absent
for v in http_proxy https_proxy HTTP_PROXY HTTPS_PROXY all_proxy ALL_PROXY; do
  if [ -n "${!v:-}" ]; then proxy_env=present; break; fi
done
if apt-config dump 2>/dev/null | grep -qi 'Acquire::.*Proxy'; then
  say "proxy_env=$proxy_env proxy_apt=configured"
else
  say "proxy_env=$proxy_env proxy_apt=none"
fi
```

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
- When `tmux` is installed, the console shell enters `tmux new-session -A -s infraorgit-console-<utente>`: closing the browser, losing the network or letting `ConsoleResumeMinutes` expire kills only the SSH client, not the tmux session. Reopening the console attaches to the same session. `Terminate` closes the console, not the tmux session: use `tmux kill-session -t infraorgit-console-<utente>` to terminate the work. The session name is sanitized (`[a-z0-9_-]`, max 48) and, on the desktop, comes from `consoleSession` in the remote target (fallback to the SSH username for older APIs).
- The tmux bootstrap sets `mouse on` so the wheel scrolls; selecting text requires **Shift**. `Ctrl-b [` enters copy-mode. If `tmux` is missing, the console is a normal shell and prints a warning: the session does not survive the socket.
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
- Console tmux: unit tests for session naming and bootstrap; the integration
  console test verifies that the bootstrap is written to the shell input and
  that resuming still returns the same console session. Desktop unit tests
  cover the same command and the fallback session name.
- Package update scripts are data, not code: validate them on a test VM with
  console access (close the browser during an upgrade, let the resume window
  expire, reattach; run the rescue helper manually).

## Known limits

- The console can show only the terminal emulation supported by xterm.js; ANSI sequences are handled by the client, but complex TUIs are not guaranteed. With tmux installed the work survives the socket and the 10-minute resume window; without tmux the old behavior applies. `Terminate` closes the console only; the tmux session remains until `tmux kill-session`.
- The package update action needs `tmux`, `fuser` or `lsof`, `systemd-run` and sudo. It never reboots and never runs `do-release-upgrade`. `NEEDRESTART_MODE=l` prevents needrestart from restarting services, but package maintainer scripts can still restart them. If the proxy exists only in the SSH environment and sudo resets it, apt cannot use it; configure `/etc/apt/apt.conf.d` or sudoers.
- The rescue timer is fixed at 30 minutes and repeats every 15; it only covers a killed helper/tmux. Test the rescue helper manually, not by shortening the production action.
- Key rotation is done from configuration, not from the UI.
- Reachability runs servers sequentially; a very large environment needs a queue.
- Importing legacy credentials with the old key remains in Phase 7; without a key, `NeedsReauth` is used.
