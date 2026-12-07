#!/usr/bin/env bash
# Run the RA-03 harness on the cell's runner host and upload the records.
# Start a Session Manager session to the runner, then:
#   sudo -i
#   /opt/tml/lab/ra03/run-aws.sh [pytest args]
# Needs TML_FI01_BOUND_S exported for FI-01 (pre-registered in BR-RA03 §5).
set -euo pipefail
set -a; . /opt/tml/runner.env; set +a
export TML_HARNESS_COMMIT="${TML_HARNESS_COMMIT:-$(cat /opt/tml/lab-files.sha256 | sha256sum | cut -c1-12)}"
export TML_RESULTS_DIR="/opt/tml/results/$(date -u +%Y%m%dT%H%M%SZ)-$TML_ARM"
export PYTHONPATH=/opt/tml/lab/ra03/services
mkdir -p "$TML_RESULTS_DIR"
cd /opt/tml/lab/ra03/harness
python3 -m pytest -v "$@" || true
bucket="$(aws ssm get-parameter --name /tml/foundation/evidence_bucket --query Parameter.Value --output text 2>/dev/null || true)"
if [[ -n "$bucket" ]]; then
  aws s3 cp --recursive --checksum-algorithm SHA256 "$TML_RESULTS_DIR" "s3://$bucket/results/ra03/$TML_BUILD_RECORD/$TML_HARNESS_COMMIT/$(basename "$TML_RESULTS_DIR")/"
else
  echo "evidence bucket name not readable from this host; copy $TML_RESULTS_DIR off by hand" >&2
fi
cat "$TML_RESULTS_DIR/results.jsonl"
