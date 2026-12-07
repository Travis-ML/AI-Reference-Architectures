#!/usr/bin/env bash
# Generate lab-only secrets for the RA-03 AWS cell into a gitignored tfvars file.
# Values are random and exist only so the credential leg has something to find.
#   lab/ra03/aws-secrets.sh  ->  lab/aws/cells/ra03/secrets.auto.tfvars
set -euo pipefail
out="$(cd "$(dirname "$0")/../aws/cells/ra03" && pwd)/secrets.auto.tfvars"
[[ -f "$out" ]] && { echo "$out exists; delete it first to rotate" >&2; exit 1; }
umask 077
{
  echo "lab_secrets = {"
  for k in SPICEDB_KEY SOURCE_SA_TOKEN SOURCE_INDEXER_TOKEN; do echo "  $k = \"$(openssl rand -hex 24)\""; done
  echo "}"
} > "$out"
echo "wrote $out"
