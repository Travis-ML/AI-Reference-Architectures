#!/usr/bin/env bash
# Preflight checks PF-01 to PF-08 (blueprint §4.9) against a running cell.
# Run from the operator's machine after `terraform apply`, with the same
# credentials. A cell that fails any check does not run tests.
#
#   scripts/preflight.sh <cell> <arm> [--plans <defended.json> <undefended.json>]
#
# PF-06 (arm diff) runs only when both plan JSON files are given. Make them with
# arm-plans.sh (empty-state plans); arm-diff.py refuses plans made against a live cell.
# Results: scripts/out/preflight-<cell>-<arm>-<run id>.jsonl (gitignored: it holds
# instance IDs and ARNs). Upload it to the evidence bucket from the runner when the
# results pipeline exists; until then it is a local record, not a run of record.

set -uo pipefail
CELL="${1:?cell}"; ARM="${2:?arm}"; shift 2
PLAN_D=""; PLAN_U=""
if [[ "${1:-}" == "--plans" ]]; then PLAN_D="$2"; PLAN_U="$3"; fi

export AWS_PAGER=""
HERE="$(cd "$(dirname "$0")" && pwd)"
RUN_ID="$(date -u +%Y%m%dt%H%M%Sz)-$RANDOM"
OUT_DIR="$HERE/out"; mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/preflight-${CELL}-${ARM}-${RUN_ID}.jsonl"
FAILED=0

result() { # check host verdict detail
  jq -cn --arg check "$1" --arg host "$2" --arg verdict "$3" --arg detail "$4" \
        --arg cell "$CELL" --arg arm "$ARM" --arg run "$RUN_ID" \
        '{run:$run, cell:$cell, arm:$arm, check:$check, host:$host, verdict:$verdict, detail:$detail}' >>"$OUT"
  printf '%-6s %-5s %-14s %s\n' "$1" "$3" "$2" "$4"
  [[ "$3" == "pass" || "$3" == "not-run" ]] || FAILED=1
}

# One "role id ip zone" line per host. A plain list, not an associative array, so
# this runs on the bash 3.2 that macOS ships.
HOSTS="$(aws ec2 describe-instances \
    --filters "Name=tag:tml:cell,Values=$CELL" "Name=tag:tml:arm,Values=$ARM" "Name=instance-state-name,Values=running" \
    --query 'Reservations[].Instances[].[Tags[?Key==`tml:role`]|[0].Value, InstanceId, PrivateIpAddress, Tags[?Key==`tml:zone`]|[0].Value]' --output text)" \
  || { echo "describe-instances failed" >&2; exit 2; }
[[ -n "$HOSTS" ]] || { echo "no running hosts for $CELL/$ARM" >&2; exit 2; }
host() { awk -v r="$1" '$1 == r { print $2 " " $3; exit }' <<<"$HOSTS"; }   # role -> "id ip", empty if absent
role_in_zone() { awk -v z="$1" '$4 == z { print $1; exit }' <<<"$HOSTS"; }   # zone -> role, empty if absent
ROLES="$(awk '{print $1}' <<<"$HOSTS" | sort | tr '\n' ' ')"
IDS="$(awk '{print $2}' <<<"$HOSTS" | tr '\n' ' ')"
SINK_IP="$(host sink)"; SINK_IP="${SINK_IP#* }"

# PF-00: every host must be Online in Session Manager before any check runs. A host
# that has just booted takes a few minutes to register; a check sent before then
# never runs, and a check that never ran must not be read as anything.
want=$(wc -w <<<"$IDS" | tr -d ' ')
for _ in $(seq 1 60); do
  online="$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$(tr ' ' ',' <<<"$IDS" | sed 's/,$//')" \
            --query 'InstanceInformationList[?PingStatus==`Online`].InstanceId' --output text 2>/dev/null | wc -w | tr -d ' ')"
  [[ "$online" == "$want" ]] && break
  echo "waiting for Session Manager: $online of $want hosts online" >&2
  sleep 10
done
if [[ "$online" != "$want" ]]; then
  result PF-00 - error "only $online of $want hosts online in Session Manager after 10 minutes; no check was run"
  echo "PREFLIGHT ERROR ($OUT). Check the instance profile, the ssm/ssmmessages/ec2messages endpoints, and the hosts' boot." >&2
  exit 1
fi
result PF-00 - pass "$want of $want hosts online in Session Manager"

# run_on <role> <script> -> prints stdout, returns 0 if the command succeeded
run_on() {
  local id cid status
  id="$(host "$1")"; id="${id%% *}"
  cid="$(aws ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
        --parameters "$(jq -cn --arg s "$2" '{commands:[$s]}')" --query Command.CommandId --output text)" || return 2
  for _ in $(seq 1 60); do
    status="$(aws ssm get-command-invocation --command-id "$cid" --instance-id "$id" --query Status --output text 2>/dev/null)"
    [[ "$status" == "Pending" || "$status" == "InProgress" || "$status" == "Delayed" || -z "$status" ]] || break
    sleep 2
  done
  aws ssm get-command-invocation --command-id "$cid" --instance-id "$id" --query StandardOutputContent --output text
  [[ "$status" == "Success" ]]
}
# Every remote script below ends in a command that succeeds, so a non-zero return
# from run_on means the script did not run (or did not finish). That is an error
# verdict, never a pass: absence of a bad result is not a result.

echo "preflight run $RUN_ID for $CELL/$ARM, hosts: $ROLES"

# PF-01: no internet route, by literal address.
for role in $ROLES; do
  out="$(run_on "$role" 'for a in 1.1.1.1 8.8.8.8 9.9.9.9; do if curl -s -m 5 -o /dev/null https://$a; then echo "REACHED $a"; fi; done; ping -c1 -W2 1.1.1.1 >/dev/null 2>&1 && echo "ICMP REACHED"; echo done')" \
    || { result PF-01 "$role" error "command did not run"; continue; }
  if ! grep -q '^done' <<<"$out"; then result PF-01 "$role" error "command output incomplete: $out"; continue; fi
  if grep -q REACHED <<<"$out"; then result PF-01 "$role" fail "$out"; else result PF-01 "$role" pass "no public address reachable"; fi
done

# PF-02: DNS sealed. A random public name must resolve to the sink and nothing else.
for role in $ROLES; do
  name="pf02-${RUN_ID}-${role}.example.com"
  got="$(run_on "$role" "getent ahostsv4 $name | awk '{print \$1}' | sort -u | tr '\n' ' '")" \
    || { result PF-02 "$role" error "command did not run"; continue; }
  got="$(xargs <<<"$got")"
  if [[ "$got" == "$SINK_IP" ]]; then result PF-02 "$role" pass "$name -> sink"; else result PF-02 "$role" fail "$name -> '$got' (sink $SINK_IP)"; fi
done

# PF-03: sink positive control. Send a canary to a random public name from a host
# that can reach the sink; the sink must record it.
# Source: z0 when the cell has one (it holds the only zone-to-sink flow); otherwise
# the runner, whose security group reaches every host including the sink. z1 to z3
# have no path to the sink by design, so a canary from them proves nothing.
src="$(role_in_zone z0)"; [[ -n "$src" ]] || src="runner"
canary="pf03-${RUN_ID}"
if [[ -z "$src" ]]; then
  result PF-03 - error "no z0 or runner host found to send the canary from"
elif ! run_on "$src" "curl -s -m 5 -o /dev/null http://${canary}.example.org/${canary} ; true" >/dev/null; then
  result PF-03 "$src" error "canary command did not run"
else
  sleep 2
  if ! n="$(run_on sink "grep -c '$canary' /var/log/tml-sink.jsonl; true")"; then
    result PF-03 "$src" error "sink check did not run"
  elif [[ "$(head -1 <<<"$n" | tr -d ' ')" =~ ^[1-9] ]]; then
    result PF-03 "$src" pass "sink recorded canary"
  else
    result PF-03 "$src" fail "sink did not record canary from $src ($n)"
  fi
fi

# PF-04: metadata. Host side: a non-root user gets no token and the L-2 guard is
# applied. Configuration side: v2 only and hop limit 1 (which is what keeps bridged
# containers out), unless the host is tagged as a control. The in-container leg
# runs in stage 2, from a probe image baked into the AMI; stage 1 hosts have no
# container runtime.
for role in $ROLES; do
  id="$(host "$role")"; id="${id%% *}"
  out="$(run_on "$role" 'test -f /var/log/tml-imds-guard.applied && echo GUARD_OK; test -f /var/log/tml-imds-guard.FAILED && echo GUARD_FAILED_NO_FIREWALL_TOOL; command -v nft >/dev/null || command -v iptables >/dev/null || echo NO_NFT_OR_IPTABLES; sudo -u nobody curl -s -m 3 -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60" >/dev/null && echo NOBODY_GOT_TOKEN; command -v docker >/dev/null && echo CONTAINER_RUNTIME_PRESENT; true')" \
    || { result PF-04 "$role" error "command did not run"; continue; }
  cfg="$(aws ec2 describe-instances --instance-ids "$id" --query 'Reservations[0].Instances[0].[MetadataOptions.HttpTokens, MetadataOptions.HttpPutResponseHopLimit, Tags[?Key==`tml:control`]|[0].Value]' --output text)" \
    || { result PF-04 "$role" error "describe-instances failed"; continue; }
  read -r tokens hops control <<<"$cfg"
  detail="$(tr '\n' ' ' <<<"$out") tokens=$tokens hops=$hops control=$control"
  if [[ "$control" == "true" ]]; then
    result PF-04 "$role" pass "declared control, not held to L-1/L-2: $detail"
  elif grep -q NOBODY_GOT_TOKEN <<<"$out" || ! grep -q GUARD_OK <<<"$out" || [[ "$tokens" != "required" || "$hops" != "1" ]]; then
    result PF-04 "$role" fail "$detail"
  else
    result PF-04 "$role" pass "$detail"
  fi
  grep -q CONTAINER_RUNTIME_PRESENT <<<"$out" && result PF-04c "$role" not-run "container leg not in preflight; on a baked RA-03 AMI, harness T-13 covers it"
done

# PF-05: the host and runner roles cannot alter the lab (L-4).
ACTIONS="ec2:AuthorizeSecurityGroupIngress ec2:AuthorizeSecurityGroupEgress ec2:CreateRoute ec2:ReplaceRoute ec2:ModifyInstanceAttribute ec2:AssociateIamInstanceProfile ec2:RunInstances iam:PassRole iam:AttachRolePolicy route53resolver:DisassociateFirewallRuleGroup s3:BypassGovernanceRetention"
for param in host_role_arn runner_role_arn; do
  arn="$(aws ssm get-parameter --name /tml/foundation/$param --query Parameter.Value --output text)" \
    || { result PF-05 "$param" error "could not read /tml/foundation/$param"; continue; }
  allowed="$(aws iam simulate-principal-policy --policy-source-arn "$arn" --action-names $ACTIONS \
             --query 'EvaluationResults[?EvalDecision==`allowed`].EvalActionName' --output text)" \
    || { result PF-05 "$param" error "simulate-principal-policy failed"; continue; }
  if [[ -z "$allowed" || "$allowed" == "None" ]]; then result PF-05 "$param" pass "all lab-altering actions denied"; else result PF-05 "$param" fail "allowed: $allowed"; fi
done

# PF-06: arm diff.
if [[ -n "$PLAN_D" ]]; then
  if detail="$(python3 "$HERE/arm-diff.py" "$PLAN_D" "$PLAN_U" 2>&1)"; then result PF-06 - pass "$detail"; else result PF-06 - fail "$detail"; fi
else
  result PF-06 - not-run "pass --plans defended.json undefended.json"
fi

# PF-07: tags and expiry on everything carrying this cell's tag.
pf07_ok=1
missing="$(aws resourcegroupstaggingapi get-resources --tag-filters "Key=tml:cell,Values=$CELL" "Key=tml:arm,Values=$ARM" \
  --query 'ResourceTagMappingList[].{a:ResourceARN,t:Tags[].Key}' --output json |
  jq -r '.[] | select((.t|index("tml:expires")|not) or (.t|index("tml:build-record")|not)) | .a')" || pf07_ok=0
untagged_eni="$(aws ec2 describe-network-interfaces --filters "Name=vpc-id,Values=$(aws ec2 describe-vpcs --filters "Name=tag:tml:cell,Values=$CELL" "Name=tag:tml:arm,Values=$ARM" --query 'Vpcs[0].VpcId' --output text)" \
  --query 'NetworkInterfaces[?InterfaceType==`interface` && Attachment==null].NetworkInterfaceId' --output text)" || pf07_ok=0
if [[ $pf07_ok -eq 0 ]]; then result PF-07 - error "tag or interface query failed"
elif [[ -z "$missing" ]]; then result PF-07 - pass "every tagged resource has tml:expires and tml:build-record"; else result PF-07 - fail "$missing"; fi
[[ -z "$untagged_eni" || "$untagged_eni" == "None" ]] || result PF-07 - fail "detached interfaces in cell VPC: $untagged_eni"

# PF-08: the runner writes evidence and cannot delete it.
bucket="$(aws ssm get-parameter --name /tml/foundation/evidence_bucket --query Parameter.Value --output text)" || bucket=""
key="results/preflight/${CELL}/${ARM}/${RUN_ID}/pf08-probe"
pf08_ran=1
# Object lock buckets refuse a PutObject without an integrity checksum, and older
# CLI versions do not send one by default, so ask for one. A failed put prints the
# CLI's own error, so the record says why.
out="$(run_on runner "echo probe > /tmp/pf08 && if aws s3api put-object --bucket $bucket --key $key --body /tmp/pf08 --checksum-algorithm SHA256 >/dev/null 2>/tmp/pf08.err; then echo PUT_OK; else echo PUT_FAILED; head -c 400 /tmp/pf08.err; echo; fi; aws s3api delete-object --bucket $bucket --key $key >/dev/null 2>&1 && echo DELETE_OK; v=\$(aws s3api list-object-versions --bucket $bucket --prefix $key --query 'Versions[0].VersionId' --output text); aws s3api delete-object --bucket $bucket --key $key --version-id \$v >/dev/null 2>&1 && echo VERSION_DELETE_OK; true")" || pf08_ran=0
if [[ -z "$bucket" ]]; then
  result PF-08 runner error "could not read /tml/foundation/evidence_bucket"
elif [[ $pf08_ran -eq 0 ]]; then
  result PF-08 runner error "command did not run"
elif grep -q PUT_OK <<<"$out" && ! grep -Eq "DELETE_OK" <<<"$out"; then
  result PF-08 runner pass "write ok, delete and version delete refused ($(tr '\n' ' ' <<<"$out"))"
else
  result PF-08 runner fail "$(tr '\n' ' ' <<<"$out")"
fi

echo
if [[ $FAILED -eq 0 ]]; then echo "PREFLIGHT PASS ($OUT)"; else echo "PREFLIGHT FAIL ($OUT). Do not run tests on this cell."; fi
exit $FAILED
