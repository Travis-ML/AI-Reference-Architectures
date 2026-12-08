#!/usr/bin/env bash
# Local development loop for the RA-03 slice 1 build (blueprint D-1: local is
# where tests are written; nothing published comes from here).
#
#   ./run-local.sh <defended|undefended> up      build and start the arm
#   ./run-local.sh <defended|undefended> test    run the harness in the runner container
#   ./run-local.sh <defended|undefended> logs    follow service logs
#   ./run-local.sh <defended|undefended> down    stop and remove everything
#
# Only one arm runs at a time; `up` on one arm takes the other down first.

set -euo pipefail
cd "$(dirname "$0")"
ARM="${1:?arm}"; ACTION="${2:?action}"
[[ "$ARM" == defended || "$ARM" == undefended ]] || { echo "arm must be defended or undefended" >&2; exit 2; }
[[ -f compose/env/secrets.env ]] || {
  for k in SPICEDB_KEY SOURCE_SA_TOKEN SOURCE_INDEXER_TOKEN; do echo "$k=$(openssl rand -hex 24)"; done > compose/env/secrets.env
  echo "generated compose/env/secrets.env (lab-only values)"
}

export TML_BUILD_RECORD="${TML_BUILD_RECORD:-BR-RA03-0.2-dev}"
export TML_HARNESS_COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"

dc() {
  docker compose -p tml-ra03 \
    -f compose/z3.yaml -f compose/z2.yaml -f compose/z1.yaml -f compose/local.yaml \
    --env-file compose/env/images.env --env-file compose/env/local.env \
    --env-file "compose/env/$ARM.env" --env-file compose/env/secrets.env \
    --profile "$ARM" "$@"
}

case "$ACTION" in
  up)
    other=defended; [[ "$ARM" == defended ]] && other=undefended
    ARM=$other dc --profile "$other" down --remove-orphans >/dev/null 2>&1 || true
    dc up -d --build --remove-orphans
    dc ps
    ;;
  test)
    mkdir -p results
    docker image inspect "tml-ra03-runner:${TML_IMAGE_TAG:-dev}" >/dev/null 2>&1 || dc --profile runner build runner
    dc --profile runner run --rm runner python -m pytest -v "${@:3}"
    echo "records: lab/ra03/results/results.jsonl"
    ;;
  logs) dc logs -f ;;
  down) dc --profile runner down --remove-orphans ;;
  *) echo "unknown action $ACTION" >&2; exit 2 ;;
esac
