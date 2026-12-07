#!/usr/bin/env bash
# Verifies the Data Plane API 3.2.20 transaction and reload paths against the
# local HAProxy test stack. Never point this at a Fastweb VM.
set -euo pipefail

base="${HAPROXY_TEST_URL:-http://localhost:15555}/v3"
auth="${HAPROXY_TEST_AUTH:-admin:local-test}"

version="$(curl -fsS -u "$auth" "$base/services/haproxy/configuration/version")"
echo "configuration version: $version"

old_status="$(curl -s -o /tmp/haproxy-test-old.json -w '%{http_code}' \
    -u "$auth" \
    "$base/services/haproxy/configuration/transactions?version=$version")"
echo "old transaction path: HTTP $old_status (expected 404)"
[ "$old_status" = "404" ]

created="$(curl -fsS -u "$auth" -X POST \
    -H 'Content-Type: application/json' -d '{}' \
    "$base/services/haproxy/transactions?version=$version")"
id="$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["id"])' "$created")"
echo "transaction: $id"

curl -fsS -u "$auth" "$base/services/haproxy/transactions/$id" >/dev/null
commit_status="$(curl -s -o /tmp/haproxy-test-commit.json -w '%{http_code}' \
    -u "$auth" -X PUT -H 'Content-Type: application/json' -d '{}' \
    "$base/services/haproxy/transactions/$id")"
echo "commit: HTTP $commit_status"
[ "$commit_status" = "202" ]

raw="$(curl -fsS -u "$auth" "$base/services/haproxy/configuration/raw")"
for directive in \
    'expose-experimental-directives' \
    'http-request normalize-uri path-merge-slashes' \
    'http-check send meth GET uri /health' \
    'default_backend be_onestep_portal'; do
    grep -Fq "$directive" <<<"$raw"
done
echo "fixture directives preserved"

echo "ok"
