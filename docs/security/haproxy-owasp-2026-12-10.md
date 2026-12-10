# OWASP review — HAProxy management — 2026-12-10

| | |
|---|---|
| **Date** | 2026-12-10 |
| **Target** | Chiusura dei residui dei report 2026-11-25 e 2026-12-08 su HAProxy |
| **Scope** | `InfraOrgITApi`, `InfraOrgITWeb`, `InfraOrgITDocker` al commit `dev` `d8be4d9` / `7d2bcd6` / `e4b6d43` |
| **Method** | OWASP Top 10 2021: revisione del codice, unit e integration test, `dotnet list package --vulnerable`, `yarn audit`, Trivy sulle immagini, `make security-smoke` |
| **Status** | OW-03 chiuso; un'immagine aggiornata adottata; smoke PASS (15/15, 1 SKIP voluto); tre residui upstream documentati; digest MySQL **non** adottato |

## 1. Esito per punto del piano P14

### OW-03 — DNS rebinding su Direct HTTPS (chiuso)

Il finding riguardava l'assenza del controllo anti-rebinding su `HaproxyStatsClient`.

- `HaproxyStatsClient.cs` applica `HaproxyUrlRules.DirectConnect(server)` al
  trasporto `Direct` HTTPS, lo stesso helper usato da `HaproxyClient`.
- Un solo helper, nessuna duplicazione: `HaproxyUrlRules.DirectConnect` risolve
  l'host al momento della connessione e accetta solo un indirizzo del server
  collegato.
- Coperto da `HaproxyUrlRulesTests`: host/IP/public IP corrispondenti,
  `SshForward` limitato a loopback o al server, indirizzi DNS non corrispondenti
  rifiutati.

Nessuna modifica necessaria: il fix era già in `dev`.

### Pin dei digest delle immagini (chiuso)

`InfraOrgITWeb/Dockerfile` pinna già entrambe le immagini:

```
FROM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54 AS build
FROM caddy:2-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0
```

### Immagine API: runtime .NET aggiornato (adottato)

L'immagine `aspnet:10.0` pinnata conteneva quattro HIGH sul runtime:

| CVE | pacchetto | installato | corretto in |
|---|---|---|---|
| CVE-2026-133298 | Microsoft.AspNetCore.App.Runtime | 10.0.15 | 10.0.16 |
| CVE-2026-136568 | Microsoft.AspNetCore.App.Runtime | 10.0.15 | 10.0.16 |
| CVE-2026-128145 | Microsoft.NETCore.App.Runtime | 10.0.15 | 10.0.16 |
| CVE-2026-133285 | Microsoft.NETCore.App.Runtime | 10.0.15 | 10.0.16 |

Adottato il digest corrente di `aspnet:10.0`:

```
prima  sha256:aac50ceef10391e78a899e3d2ccd00bbafa2dcb56ccf4586cbccf00edb84fc21
dopo   sha256:e4f02c02f087efd118ac2d279306df7ef2c686945dd9e42e53a5666564830cd7
```

Ricostruita e riscansita: i quattro finding sono spariti. Restano due HIGH su
`libc6`/`libc-bin` (CVE-2026-136270, `2.39-0ubuntu8.12` → `2.39-0ubuntu8.13`),
non ancora presenti nell'immagine upstream pubblicata: residuo upstream.

### Digest MySQL 8.4 — **non adottato**

Candidato `sha256:32e5836cf9530d670b55a27114f647c7d6bca27efacb87b47f83b41e7362c378`
(2026-12-08), scansionato prima di qualunque modifica.

Esito: **non pulito**, quindi il digest in `compose.yaml:5,26` resta
`sha256:76f0358884cb92d9a086d24e5671c38048d3fef40f2588703d73eb55392d6b69`.

| | digest attuale `76f03588` | candidato `32e5836c` |
|---|---|---|
| HIGH | 102 | 35 |
| CRITICAL | 2 | 2 |
| `certifi` CVE-2026-144304 | 2026.2.25 → serve 2026.10.18 | **2026.2.25 → serve 2026.10.18** |
| `gosu` CVE-2025-68121 | CRITICAL, stdlib v1.24.6 | **CRITICAL, stdlib v1.24.6** |

Il candidato riduce molto il numero di HIGH, ma le due condizioni poste erano:
`certifi` corretto e nessun CRITICAL. Nessuna delle due è soddisfatta:
`certifi` è alla stessa versione e `gosu` trascina ancora la CVE critica. Il
bump non porta a zero i critici e non chiude il finding che motivava il cambio.

Per completezza, il candidato aggiunge finding non presenti nell'attuale:

- `cryptography` 46.0.5: CVE-2026-69247, CVE-2026-69249, GHSA-537c-gmf6-5ccf;
- `pyOpenSSL` 25.3.0: CVE-2026-27459;
- `urllib3` 2.6.3: CVE-2026-44431, CVE-2026-44432, CVE-2026-97687, CVE-2026-97689;
- `libzstd`/`zstd` 1.5.5-1.el9: CVE-2026-124851.

Quando MySQL pubblicherà un digest con `certifi` ≥ 2026.10.18 e `gosu`
ricostruito con Go ≥ 1.24.13, il bump si potrà fare. Richiede comunque il backup
del volume prima, come da piano.

### Caddy — CVE-2026-78661 (residuo upstream)

`caddy:2-alpine` corrisponde a 2.11.9, l'ultima release, che usa ancora
`golang.org/x/net v0.60.0`. Il finding (GHSA-75pg-wvh3-34jr) si chiude con una
release upstream o con una build `xcaddy` con `x/net ≥ 0.62.0`. La build non
ufficiale è stata esclusa: si aspetta l'upstream. Unico finding rimasto
sull'immagine Web.

### Keycloak — Guava (residuo upstream)

`quay.io/keycloak/keycloak:26.8.2@sha256:b12c63c2…` è l'ultima release; il
finding è CVE-2026-102554 su `com.google.guava:guava 33.6.0-jre`, corretto in
Guava 33.7.2. Il candidato indicato nel piano è quindi confermato dall'output di
Trivy. Nessuna azione possibile lato nostro.

## 2. Dipendenze applicative

- `dotnet list package --vulnerable --include-transitive` su `InfraOrgIt.slnx`:
  nessun pacchetto vulnerabile in `InfraOrgIt.Api`, `InfraOrgIt.UnitTests`,
  `InfraOrgIt.IntegrationTests`, `LegacyImport`, `RewrapCredentials`.
- `yarn audit --level high` in `InfraOrgITWeb`: 0 vulnerabilità su 240 pacchetti.

## 3. `make security-smoke`

Test negativo, non uno scanner: verifica che i controlli rispondano come
previsto (401/403, rate-limit, token con scope insufficiente, ecc.). Va lanciato
dopo P13 con due token usa e getta (`MCP_TOKEN` con `mcp:read`,
`MCP_OPERATE_TOKEN` con `mcp:operate` e `tunnels:operate`) contro lo stack su
`https://localhost:8443`.

Eseguito dall'utente il 2026-12-10 contro lo stack `infraorgit-deploy` su
`https://localhost:8443` con le immagini `p14-smoke` costruite da questo branch.
Due token usa e getta, revocati a fine prova.

```
result: PASS (15 passed, 0 failed, 1 skipped)

PASS unauthenticated POST /mcp -> 401
PASS unauthenticated GET /api/servers -> 401
PASS unauthenticated GET /api/tunnels/targets -> 401
PASS unauthenticated GET /api/audit-events -> 401
PASS oauth protected-resource is public: 200, public JSON
PASS oauth metadata advertises resource, server and scopes: scopes=mcp:read,mcp:operate
PASS mcp 401 challenge points to metadata
PASS read token can call tools/list: 24 tools
PASS read token cannot call an action tool: Serve lo scope mcp:operate
PASS operate token without grant is denied the action: agent_approval_required
PASS tunnels targets with tunnel token: 200, allowlisted fields, 26 targets
PASS tunnels targets with read-only token -> 403
PASS audit-events with non-admin token -> denied: 401 (bearer rifiutato prima del controllo admin)
PASS security headers present: nosniff, no-referrer
PASS CORS does not allow an arbitrary origin
SKIP mcp rate limit burst -> 429: disattivato di default (SECURITY_SMOKE_RATE_REQUESTS non impostato)
```

Letture:

- i controlli di autenticazione tengono su tutti gli endpoint sensibili, incluso
  l'audit (`401` prima ancora del controllo di ruolo);
- la catena MCP è coerente con ADR-014: `mcp:read` basta per `tools/list`, non
  per un'azione; un token `mcp:operate` senza agente approvato viene fermato con
  `agent_approval_required`, quindi lo scope da solo non autorizza;
- i tunnel espongono solo i campi in allowlist con un token abilitato e
  rispondono `403` con un token di sola lettura;
- header di sicurezza e CORS come attesi.

Un primo giro ha prodotto tre `401` sul token di lettura: era un token non
valido inserito a mano, non un difetto del codice. Ripetuto con un token nuovo,
tutti i controlli sono passati.

Lo `SKIP` è voluto: il burst di rate-limit richiede
`SECURITY_SMOKE_RATE_REQUESTS` e consuma budget del token, quindi resta fuori
dall'esecuzione standard.

## 4. Target `make security-scan`

Aggiunto perché gli scanner giravano solo a mano. Non è in CI.

```
make security-scan                      # HIGH,CRITICAL sulle immagini di default
make security-scan SEVERITY=CRITICAL    # solo critici
make security-scan IMAGES=0             # salta Trivy, solo dipendenze
make security-scan SCAN_IMAGES="img1 img2"
```

Esegue `dotnet list package --vulnerable --include-transitive`,
`yarn audit --level high` e Trivy `--scanners vuln --severity … --ignore-unfixed`
sulle immagini indicate. Esce con errore se Trivy non è installato.

## 5. Effetto previsto al primo refresh: binding auto-confermati

Il primo refresh di un'istanza HAProxy dopo il deploy di questa versione esegue
il reconciler del binding (P8) e **crea le righe `HaproxyRouteBindings`**: un
match univoco per virtual host e porta viene confermato automaticamente
(`Status=Confirmed`, `DecidedBy=auto`), gli ambigui restano `Suggested` in attesa
di una decisione, e un accoppiamento già ignorato non viene riproposto.

È il comportamento previsto, non un errore e non una scrittura sull'inventario:
il reconciler non crea né modifica `ProxyRoute`, `ProxyConnection` o deployment.
Su un'installazione con molte istanze il primo refresh dopo il deploy popola
quindi la tabella dei binding in blocco; le righe `Suggested` sono quelle da
esaminare nel dettaglio server.

## 6. Cosa resta aperto

| Voce | Titolare | Note |
|---|---|---|
| `libc6`/`libc-bin` CVE-2026-136270 sull'immagine API | upstream Microsoft | fix `2.39-0ubuntu8.13` non ancora nell'immagine |
| Caddy CVE-2026-78661 | upstream Caddy | attende release con `x/net ≥ 0.62.0` |
| Keycloak Guava CVE-2026-102554 | upstream Keycloak | 26.8.2 è l'ultima; corretto in Guava 33.7.2 |
| MySQL `certifi` + `gosu` | upstream MySQL | digest candidato non adottato per questo |
| `make security-smoke` | utente | eseguito il 2026-12-10: 15 PASS, 1 SKIP voluto |

Nessuna scrittura è stata eseguita sulle VM gestite: tutte le verifiche sono
girate sullo stack Docker locale o sulle immagini.
