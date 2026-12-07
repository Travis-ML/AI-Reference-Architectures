#!/usr/bin/env bash
# Arm diff, L-12 / PF-06 (blueprint §4.7). Run from a cell directory:
#
#   cd cells/ra03
#   ../../scripts/arm-plans.sh                       # stock AMI shape
#   ../../scripts/arm-plans.sh -var ami_id=ami-...   # baked shape (stage 7)
#
# Plans both arms from an EMPTY state, in a throwaway workspace, then diffs them
# with arm-diff.py. Both plans must be pure creates. Planning against a live cell
# compares a no-op with a replacement, and every computed value then shows up as
# a difference, which says nothing about the arms. Needs no running cell, and
# creates nothing in AWS except an empty workspace state object, deleted on exit.
# Leaves defended.plan.json and undefended.plan.json here (gitignored).
# Portable to the bash 3.2 that macOS ships.

set -eo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WS="armdiff-$(date -u +%Y%m%d%H%M%S)"
PREV="$(terraform workspace show)"

cleanup() {
  terraform workspace select "$PREV" >/dev/null 2>&1 || true
  terraform workspace delete "$WS" >/dev/null 2>&1 || echo "note: could not delete workspace $WS; delete it by hand" >&2
  rm -f defended.tfplan undefended.tfplan
}
trap cleanup EXIT

terraform workspace new "$WS" >/dev/null
for arm in defended undefended; do
  echo "planning $arm from empty state" >&2
  terraform plan -refresh=false -input=false -lock=false -var "arm=$arm" ${1+"$@"} -out "$arm.tfplan" >/dev/null
  terraform show -json "$arm.tfplan" > "$arm.plan.json"
done
python3 "$HERE/arm-diff.py" defended.plan.json undefended.plan.json
