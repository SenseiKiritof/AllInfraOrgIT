COMPOSE ?= docker compose -f ../InfraOrgITDocker/compose.yaml
DOCKER_DIR ?= ../InfraOrgITDocker

.PHONY: dev infra full down config reset api web migrate seed test e2e e2e-full ci desktop-ci openapi backup restore load-test loadtest-mcp security-smoke security-scan legacy-dry-run release lock-images up-images check-env haproxy-test-up haproxy-test-down haproxy-test-verify haproxy-test-live

dev:
	./scripts/dev.sh

openapi:
	../InfraOrgITApi/scripts/openapi.sh

haproxy-test-up:
	docker compose -f tools/haproxy-test/compose.yaml up -d --build

haproxy-test-down:
	docker compose -f tools/haproxy-test/compose.yaml down

haproxy-test-verify:
	./tools/haproxy-test/verify.sh

haproxy-test-live: haproxy-test-up
	HAPROXY_TEST_URL=http://localhost:15555 HAPROXY_TEST_AUTH=admin:local-test \
		dotnet test ../InfraOrgITApi/InfraOrgIt.slnx \
			--filter "FullyQualifiedName~HaproxyDataPlaneTests"

backup:
	./scripts/backup.sh

load-test:
	REQUESTS=$${REQUESTS:-30} CONCURRENCY=$${CONCURRENCY:-5} ./scripts/loadtest.py

loadtest-mcp:
	@test -n "$$MCP_TOKEN" || { echo "MCP_TOKEN richiesto: token personale con mcp:read dal menu /tokens."; exit 2; }
	MCP_BASE_URL="$${MCP_BASE_URL:-https://localhost:8443}" \
		MCP_REQUESTS="$${MCP_REQUESTS:-$${REQUESTS:-30}}" \
		MCP_CONCURRENCY="$${MCP_CONCURRENCY:-$${CONCURRENCY:-5}}" \
		./scripts/loadtest-mcp.py

# Penetration-lite negative checks. Not in CI: it needs real tokens and the
# rate-limit burst writes audit rows and consumes the token budget.
security-smoke:
	@test -n "$$MCP_TOKEN" || { echo "MCP_TOKEN richiesto: token personale con mcp:read dal menu /tokens."; exit 2; }
	@test -n "$$MCP_OPERATE_TOKEN" || { echo "MCP_OPERATE_TOKEN richiesto: token con mcp:operate e tunnels:operate."; exit 2; }
	SECURITY_SMOKE_BASE_URL="$${SECURITY_SMOKE_BASE_URL:-https://localhost:8443}" \
	SECURITY_SMOKE_INSECURE_TLS="$${SECURITY_SMOKE_INSECURE_TLS:-1}" \
		./scripts/security-smoke.py

# Scanner delle vulnerabilita'. Non gira in CI: pull delle immagini e download
# del database Trivy richiedono rete, e i risultati vanno letti a mano.
#   make security-scan          solo l'elenco HIGH/CRITICAL
#   make security-scan SEVERITY=CRITICAL
#   make security-scan IMAGES=0 salta Trivy e fa solo le dipendenze
SEVERITY ?= HIGH,CRITICAL
SCAN_IMAGES ?= ghcr.io/senseikiritof/infraorgit-api:0.15.0 ghcr.io/senseikiritof/infraorgit-web:0.15.0
security-scan:
	@command -v trivy >/dev/null || { echo "trivy non installato: brew install trivy"; exit 2; }
	@echo "== dipendenze .NET =="
	dotnet list ../InfraOrgITApi/InfraOrgIt.slnx package --vulnerable --include-transitive
	@echo "== dipendenze Web =="
	yarn --cwd ../InfraOrgITWeb audit --level $${SCAN_AUDIT_LEVEL:-high}
ifeq ($(IMAGES),0)
	@echo "== immagini: saltate (IMAGES=0) =="
else
	@for image in $(SCAN_IMAGES); do \
		echo "== $$image =="; \
		trivy image --scanners vuln --severity $(SEVERITY) --ignore-unfixed --quiet "$$image" || exit 1; \
	done
endif

restore:
	./scripts/restore.sh $(BACKUP_DIR)

full:
	$(COMPOSE) up -d --build --wait

up-images:
	@test -f deploy/.env || { echo "Copia deploy/.env.example in deploy/.env"; exit 2; }
	./deploy/scripts/check-env.sh deploy/.env
	docker compose --env-file deploy/.env -f deploy/compose.yaml up -d --wait

check-env:
	./deploy/scripts/check-env.sh deploy/.env

infra:
	KC_MODE=dev $(COMPOSE) up -d --wait mysql mysql-keycloak keycloak

down:
	$(COMPOSE) down

reset:
	$(COMPOSE) down -v
	rm -rf $(DOCKER_DIR)/data
	@echo "Dati rimossi: al prossimo make dev mysql reinizializza infraorgit e Keycloak reimporta il realm."

config:
	@if [ -f ../InfraOrgITDocker/.env ]; then \
		$(COMPOSE) --env-file ../InfraOrgITDocker/.env config -q; \
	else \
		$(COMPOSE) --env-file ../InfraOrgITDocker/.env.example config -q; \
	fi
	@docker compose --env-file deploy/.env.example -f deploy/compose.yaml config -q

api:
	@bash -c 'source ./scripts/env.sh && dotnet run --project ../InfraOrgITApi/src/InfraOrgIt.Api --no-launch-profile'

web:
	yarn --cwd ../InfraOrgITWeb dev

migrate:
	@bash -c 'source ./scripts/env.sh && \
		dotnet tool restore >/dev/null && \
		dotnet restore ../InfraOrgITApi/InfraOrgIt.slnx >/dev/null && \
		dotnet tool run dotnet-ef database update \
			--context InfraOrgItDbContext \
			--project ../InfraOrgITApi/src/InfraOrgIt.Api \
			--startup-project ../InfraOrgITApi/src/InfraOrgIt.Api'

seed: migrate
	@echo "Seed ruoli/menu applicato dalle migration EF."

test:
	dotnet test ../InfraOrgITApi/InfraOrgIt.slnx
	yarn --cwd ../InfraOrgITWeb test

e2e:
	yarn --cwd ../InfraOrgITWeb playwright test

# Completa versions.lock con i digest GHCR di un tag vX.Y.Z giá pubblicato.
lock-images:
	@test -n "$(VERSION)" || { echo "VERSION richiesta: make lock-images VERSION=0.19.0"; exit 2; }
	./scripts/lock-images.sh "$(VERSION)"

e2e-full:
	@$(COMPOSE) exec -T mysql sh -c 'mysql -u root -p"$$MYSQL_ROOT_PASSWORD" infraorgit -e "INSERT IGNORE INTO Users (Name,Surname,Username,CreatedAt,UpdatedAt,Version) VALUES (\"Dev\",\"Admin\",\"admin\",UTC_TIMESTAMP(6),UTC_TIMESTAMP(6),0); INSERT IGNORE INTO RoleUser (RolesId,UsersId) SELECT 3,Id FROM Users WHERE Username=\"admin\";"'
	E2E_BASE_URL=https://localhost:8443 E2E_IGNORE_HTTPS=1 yarn --cwd ../InfraOrgITWeb playwright test

legacy-dry-run:
	dotnet run --project ../InfraOrgITApi/tools/LegacyImport -- \
		--input ../InfraOrgITApi/tools/LegacyImport/fixtures/rehearsal.json \
		--report /tmp/legacy-dry-run.json

ci: config
	dotnet build ../InfraOrgITApi/InfraOrgIt.slnx -warnaserror
	dotnet test ../InfraOrgITApi/InfraOrgIt.slnx --no-build
	dotnet run --project ../InfraOrgITApi/tools/RewrapCredentials -- --self-check
	yarn --cwd ../InfraOrgITWeb install --frozen-lockfile
	yarn --cwd ../InfraOrgITWeb biome ci .
	yarn --cwd ../InfraOrgITWeb tsc --noEmit
	yarn --cwd ../InfraOrgITWeb vitest run
	yarn --cwd ../InfraOrgITWeb build
	jq empty versions.lock
	../InfraOrgITApi/scripts/openapi.sh
	@test -z "$$(git -C ../InfraOrgITApi status --porcelain -- openapi/InfraOrgIt.Api.json)" || \
		{ echo "OpenAPI drift: rigenerare e committare openapi/InfraOrgIt.Api.json" >&2; exit 1; }
	npx --yes @redocly/cli lint docs/api/openapi.yaml

desktop-ci:
	npm --prefix ../InfraOrgITDesktop/electron ci
	npm --prefix ../InfraOrgITDesktop/electron run test:unit

release:
	@test -n "$(VERSION)" || { echo "Uso: make release VERSION=0.8.0" >&2; exit 2; }
	VERSION=$(VERSION) ./scripts/release.sh
