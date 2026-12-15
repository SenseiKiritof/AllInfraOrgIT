#!/usr/bin/env bash
# Registra in versions.lock i digest GHCR delle immagini API/Web per un tag
# pubblicato (vX.Y.Z). Il lock nasce in make release prima del push: quando le
# immagini di quel tag non esistono ancora, questo script completa il lock
# dopo che i workflow docker hanno pubblicato il tag.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
META_ROOT="$(cd "$HERE/.." && pwd)"
LOCK="$META_ROOT/versions.lock"

OPTIONAL=0
VERSION=""
for arg in "$@"; do
  case "$arg" in
    --optional) OPTIONAL=1 ;;
    *) VERSION="$arg" ;;
  esac
done

if [[ ! "$VERSION" =~ ^0\.[0-9]+\.[0-9]+$ ]]; then
  echo "VERSION mancante o non valida (atteso 0.MINOR.PATCH)." >&2
  exit 2
fi
if [ ! -f "$LOCK" ]; then
  echo "versions.lock non trovato in $META_ROOT." >&2
  exit 1
fi

python3 - "$VERSION" "$LOCK" "$OPTIONAL" <<'PY'
import json
import subprocess
import sys

version, lock_path, optional = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
images = {
    "api": "ghcr.io/senseikiritof/infraorgit-api",
    "web": "ghcr.io/senseikiritof/infraorgit-web",
}
resolved = {}
missing = []
for key, repository in images.items():
    ref = f"{repository}:{version}"
    try:
        output = subprocess.check_output(
            [
                "docker", "buildx", "imagetools", "inspect", ref,
                "--format", "{{json .Manifest}}",
            ],
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=60,
        )
        digest = json.loads(output).get("digest", "")
        if not digest.startswith("sha256:") or len(digest) != 71:
            raise ValueError("digest mancante o non valido")
        resolved[key] = f"{repository}@{digest}"
    except Exception:  # noqa: BLE001 - CLI assente, rete o tag non pubblicato
        missing.append(f"{ref}: tag non pubblicato o registry non raggiungibile")

if missing:
    message = "Digest immagini non disponibili per v" + version + ":\n  " + "\n  ".join(missing)
    if optional:
        print(message, file=sys.stderr)
        sys.exit(0)
    print(message, file=sys.stderr)
    sys.exit(1)

with open(lock_path, encoding="utf-8") as handle:
    lock = json.load(handle)
lock["images"] = resolved
with open(lock_path, "w", encoding="utf-8") as handle:
    json.dump(lock, handle, indent=2)
    handle.write("\n")
for key, reference in resolved.items():
    print(f"{key}={reference}")
PY
