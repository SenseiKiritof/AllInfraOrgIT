#!/usr/bin/env bash
# Applies 1-InfrastructureApps.sql + 2-BaseData.sql with the mysql client,
# exactly like the Docker entrypoint, and checks the package-action seed.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOCKER_DIR="$(cd "$HERE/../../InfraOrgITDocker" && pwd)"
CONTAINER="infraorgit-seed-test-$$"
ROOT_PASSWORD="seed-test-root"

UPGRADE_HASH="${UPGRADE_HASH:-5be0c47ded5ebc7a7c4c180f6227dc38883c8c5f8dddfb7b908285ad47ad58fc}"
STATUS_HASH="${STATUS_HASH:-4f124c0eeca3a4a0d08c08ce909d993429c9d52fc49584b73ab59e54e330c89c}"

cleanup() {
  docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

mysql_exec() {
  docker exec -i "$CONTAINER" mysql -uroot -p"$ROOT_PASSWORD" "$@"
}

query() {
  mysql_exec -N -B infraorgit -e "$1"
}

echo "== start disposable MySQL"
docker run --rm -d --name "$CONTAINER" \
  -e MYSQL_ROOT_PASSWORD="$ROOT_PASSWORD" mysql:8.4 >/dev/null
for _ in $(seq 1 60); do
  if docker exec "$CONTAINER" mysqladmin ping \
      -uroot -p"$ROOT_PASSWORD" --silent >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
docker exec "$CONTAINER" mysqladmin ping \
  -uroot -p"$ROOT_PASSWORD" --silent >/dev/null

echo "== apply schema and base data (mysql client)"
mysql_exec < "$DOCKER_DIR/init/mysql/1-InfrastructureApps.sql"
mysql_exec < "$DOCKER_DIR/init/mysql/2-BaseData.sql"

count_templates() {
  query "SELECT COUNT(*) FROM CommandTemplates
         WHERE Name IN ('Aggiornamento pacchetti','Stato aggiornamento');"
}
count_actions() {
  query "SELECT COUNT(*) FROM ServerActions
         WHERE Label IN ('Aggiornamento pacchetti','Stato aggiornamento');"
}

test "$(count_templates)" = "2"
test "$(count_actions)" = "2"

echo "== apply 2-BaseData.sql a second time"
mysql_exec < "$DOCKER_DIR/init/mysql/2-BaseData.sql"
test "$(count_templates)" = "2"
test "$(count_actions)" = "2"

script_hash() {
  query "SELECT SHA2(Script, 256) FROM CommandTemplates WHERE Name = '$1'"
}
test "$(script_hash 'Aggiornamento pacchetti')" = "$UPGRADE_HASH"
test "$(script_hash 'Stato aggiornamento')" = "$STATUS_HASH"

echo "== pre-existing template/action are not overwritten"
mysql_exec infraorgit -e "
  DELETE FROM ServerActions
   WHERE Label IN ('Aggiornamento pacchetti','Stato aggiornamento');
  DELETE FROM CommandTemplates
   WHERE Name IN ('Aggiornamento pacchetti','Stato aggiornamento');
  INSERT INTO CommandTemplates
    (Name, Description, Script, RequiresSudo, CreatedAt, UpdatedAt, Version)
  VALUES
    ('Aggiornamento pacchetti','custom','custom-script',0,
     UTC_TIMESTAMP(6), UTC_TIMESTAMP(6), 0);
  INSERT INTO ServerActions
    (Label, \`Order\`, CommandTemplateId, CustomScript, ParameterValuesJson,
     RequiresConfirmation, RequiresSudo, CreatedAt, UpdatedAt, Version)
  SELECT 'Aggiornamento pacchetti',10,Id,NULL,'{}',0,0,
         UTC_TIMESTAMP(6), UTC_TIMESTAMP(6), 0
    FROM CommandTemplates WHERE Name='Aggiornamento pacchetti' LIMIT 1;
"
mysql_exec < "$DOCKER_DIR/init/mysql/2-BaseData.sql"

test "$(query "SELECT Script FROM CommandTemplates WHERE Name='Aggiornamento pacchetti'")" = "custom-script"
test "$(query "SELECT COUNT(*) FROM CommandTemplates WHERE Name='Aggiornamento pacchetti'")" = "1"
test "$(query "SELECT COUNT(*) FROM ServerActions WHERE Label='Aggiornamento pacchetti'")" = "1"
test "$(query "SELECT RequiresConfirmation FROM ServerActions WHERE Label='Aggiornamento pacchetti'")" = "0"

echo "seed test ok"
