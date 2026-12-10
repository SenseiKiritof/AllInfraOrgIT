# OWASP review — HAProxy management — 2026-12-10

| | |
|---|---|
| **Date** | 2026-12-10 |
| **Target** | Chiusura dei residui dei report 2026-11-25 e 2026-12-08 su HAProxy |
| **Scope** | `InfraOrgITApi`, `InfraOrgITWeb`, `InfraOrgITDocker` al commit `dev` `d8be4d9` / `7d2bcd6` / `e4b6d43` |
| **Method** | OWASP Top 10 2021: revisione del codice, unit e integration test, `dotnet list package --vulnerable`, `yarn audit`, Trivy sulle immagini, `make security-smoke` |
| **Status** | OW-03 chiuso; un'immagine aggiornata adottata; tre residui upstream documentati; digest MySQL **non** adottato |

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

Stato: il target è pronto (`Makefile`, sezione `security-smoke`). L'esecuzione
richiede i token, che l'utente crea e usa dal proprio terminale.

> **Esito dello smoke**: da incollare dall'utente.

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

## 5. Cosa resta aperto

| Voce | Titolare | Note |
|---|---|---|
| `libc6`/`libc-bin` CVE-2026-136270 sull'immagine API | upstream Microsoft | fix `2.39-0ubuntu8.13` non ancora nell'immagine |
| Caddy CVE-2026-78661 | upstream Caddy | attende release con `x/net ≥ 0.62.0` |
| Keycloak Guava CVE-2026-102554 | upstream Keycloak | 26.8.2 è l'ultima; corretto in Guava 33.7.2 |
| MySQL `certifi` + `gosu` | upstream MySQL | digest candidato non adottato per questo |
| `make security-smoke` | utente | richiede i token |

Nessuna scrittura è stata eseguita sulle VM gestite: tutte le verifiche sono
girate sullo stack Docker locale o sulle immagini.
