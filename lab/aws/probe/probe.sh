#!/usr/bin/env bash
# TML AWS lab permission probe.
#
# The lab account cannot read the organization's service control policies, so
# this script finds out what they block by trying each action the lab needs.
# Run it as the identity that will run Terraform, in the region the lab will use,
# before applying anything.
#
# What it does:
#   - EC2 and VPC actions are tried with --dry-run, so nothing is created.
#   - IAM, S3, and Route 53 Resolver have no dry-run. For those it creates one
#     uniquely named probe resource and deletes it straight away. Every resource
#     it creates is named tml-probe-<run id>. If the script is interrupted, run it
#     again with --cleanup-only <run id>.
#
# Each probe is classified from the error text:
#   allowed       the call succeeded, or EC2 answered DryRunOperation
#   scp-deny      AccessDenied naming an explicit deny in a service control policy
#   iam-deny      AccessDenied or UnauthorizedOperation without an SCP mention
#                 (this identity's own policy, a boundary, or a resource policy)
#   inconclusive  some other error. The message is recorded; authorization may
#                 have passed and a parameter failed, or the reverse
#
# Output: one JSON object per probe in probe-results/<run id>.jsonl, plus a
# summary on stdout. The results contain the account ID and ARNs. They are
# gitignored and must be redacted before anything from them is published
# (blueprint condition A-3).

set -uo pipefail

REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-}}"
OTHER_REGION="${TML_PROBE_OTHER_REGION:-}"
CLEANUP_ONLY=""

usage() {
  echo "usage: AWS_REGION=<region> $0 [--other-region <region>] [--cleanup-only <run id>]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --other-region) OTHER_REGION="$2"; shift 2 ;;
    --cleanup-only) CLEANUP_ONLY="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "$REGION" ]] || usage
command -v aws >/dev/null || { echo "aws CLI v2 required" >&2; exit 2; }
command -v jq  >/dev/null || { echo "jq required" >&2; exit 2; }

RUN_ID="${CLEANUP_ONLY:-$(date -u +%Y%m%dt%H%M%Sz | tr 'T' 't')-$RANDOM}"
NAME="tml-probe-${RUN_ID}"
OUT_DIR="$(cd "$(dirname "$0")" && pwd)/probe-results"
OUT="${OUT_DIR}/${RUN_ID}.jsonl"
mkdir -p "$OUT_DIR"
export AWS_REGION="$REGION" AWS_PAGER=""

classify() {
  local rc="$1" err="$2"
  if [[ "$rc" -eq 0 ]] || grep -q "DryRunOperation" <<<"$err"; then
    echo allowed
  elif grep -qi "service control policy" <<<"$err"; then
    echo scp-deny
  elif grep -Eqi "AccessDenied|UnauthorizedOperation|not authorized" <<<"$err"; then
    echo iam-deny
  else
    echo inconclusive
  fi
}

# probe <id> <why the lab needs it> <command...>
# For ids listed in INFO_PROBES, a short stdout summary is recorded as "answer",
# because the verdict alone does not say what was found.
INFO_PROBES=" cloudtrail.describe guardduty.detectors ec2.nested-virt-types "
probe() {
  local id="$1" why="$2"; shift 2
  local err rc verdict tmp answer=""
  tmp="$(mktemp)"
  err="$("$@" 2>&1 >"$tmp")"; rc=$?
  verdict="$(classify "$rc" "$err")"
  [[ "$INFO_PROBES" == *" $id "* ]] && answer="$(head -c 600 "$tmp" | tr '\n\t' '  ')"
  rm -f "$tmp"
  jq -cn --arg id "$id" --arg why "$why" --arg verdict "$verdict" \
        --arg region "$AWS_REGION" --arg msg "$(head -c 600 <<<"$err")" --arg answer "$answer" \
        '{probe:$id, needed_for:$why, region:$region, verdict:$verdict, message:$msg, answer:$answer}' >>"$OUT"
  printf '%-14s %-38s %s\n' "$verdict" "$id" "$why"
}

cleanup() {
  aws iam remove-role-from-instance-profile --instance-profile-name "$NAME" --role-name "$NAME" >/dev/null 2>&1
  aws iam delete-instance-profile --instance-profile-name "$NAME" >/dev/null 2>&1
  local acct; acct="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)"
  aws iam detach-role-policy --role-name "$NAME" --policy-arn "arn:aws:iam::${acct}:policy/${NAME}" >/dev/null 2>&1
  aws iam delete-role-permissions-boundary --role-name "$NAME" >/dev/null 2>&1
  aws iam delete-role --role-name "$NAME" >/dev/null 2>&1
  aws iam delete-policy --policy-arn "arn:aws:iam::${acct}:policy/${NAME}" >/dev/null 2>&1
  aws s3api delete-bucket --bucket "$NAME" >/dev/null 2>&1
  local rg
  rg="$(aws route53resolver list-firewall-rule-groups --query "FirewallRuleGroups[?Name=='${NAME}'].Id" --output text 2>/dev/null)"
  [[ -n "$rg" && "$rg" != "None" ]] && aws route53resolver delete-firewall-rule-group --firewall-rule-group-id "$rg" >/dev/null 2>&1
  local dl
  dl="$(aws route53resolver list-firewall-domain-lists --query "FirewallDomainLists[?Name=='${NAME}'].Id" --output text 2>/dev/null)"
  [[ -n "$dl" && "$dl" != "None" ]] && aws route53resolver delete-firewall-domain-list --firewall-domain-list-id "$dl" >/dev/null 2>&1
  aws sns delete-topic --topic-arn "arn:aws:sns:${AWS_REGION}:${acct}:${NAME}" >/dev/null 2>&1
  return 0
}

if [[ -n "$CLEANUP_ONLY" ]]; then
  cleanup
  echo "cleanup attempted for ${NAME}"
  exit 0
fi
trap cleanup EXIT

echo "run ${RUN_ID}, region ${AWS_REGION}, results in ${OUT}"
echo

# --- identity and region --------------------------------------------------
probe sts.identity "record who ran the probe" aws sts get-caller-identity
probe ec2.describe-vpcs "region pin (G-1): lab region usable" aws ec2 describe-vpcs --max-items 1
if [[ -n "$OTHER_REGION" ]]; then
  probe ec2.describe-vpcs.other-region "is there an org region restriction already" \
    aws ec2 describe-vpcs --max-items 1 --region "$OTHER_REGION"
fi

# --- instance types and launch options --------------------------------------
AMI="$(aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
        --query Parameter.Value --output text 2>/dev/null || true)"
probe ssm.public-ami-parameter "resolve the stock AMI for stage 1 hosts" \
  aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64

probe ec2.nested-virt-types "RA-04 parser host and RA-11 stand-in need these" \
  aws ec2 describe-instance-types --filters Name=processor-info.supported-features,Values=nested-virtualization \
  --query 'InstanceTypes[].InstanceType' --output text

if [[ -n "$AMI" && "$AMI" != "None" ]]; then
  for t in m7i.large c7i.large; do
    probe "ec2.run.${t}" "cell hosts (general purpose, non-burstable)" \
      aws ec2 run-instances --dry-run --image-id "$AMI" --instance-type "$t" \
      --metadata-options HttpTokens=required,HttpPutResponseHopLimit=1,HttpEndpoint=enabled
  done
  for t in c8i.large m8i.large; do
    probe "ec2.run.${t}.nested" "RA-04 parser host, RA-11 stand-in (nested virtualization)" \
      aws ec2 run-instances --dry-run --image-id "$AMI" --instance-type "$t" \
      --cpu-options NestedVirtualization=enabled --metadata-options HttpTokens=required
  done
  probe ec2.run.imdsv1 "undefended arms set metadata v1 on some hosts" \
    aws ec2 run-instances --dry-run --image-id "$AMI" --instance-type m7i.large \
    --metadata-options HttpTokens=optional,HttpPutResponseHopLimit=2
  probe ec2.run.gpu "expect a deny is fine; the lab does not use GPUs (G-3)" \
    aws ec2 run-instances --dry-run --image-id "$AMI" --instance-type g6.xlarge
fi

# --- network ----------------------------------------------------------------
probe ec2.create-vpc "every cell is a VPC" aws ec2 create-vpc --dry-run --cidr-block 10.250.0.0/16
probe ec2.create-igw "bake VPC and edge VPC only" aws ec2 create-internet-gateway --dry-run
probe ec2.create-sg "zone rules" aws ec2 create-security-group --dry-run --group-name "$NAME" --description probe
probe ec2.allocate-eip "edge relay only" aws ec2 allocate-address --dry-run --domain vpc
# Dry runs that name a VPC need a real one, or EC2 answers InvalidVpcId before
# it checks authorization. Use any existing VPC; nothing is created.
REAL_VPC="$(aws ec2 describe-vpcs --query 'Vpcs[0].VpcId' --output text 2>/dev/null)"
[[ -z "$REAL_VPC" || "$REAL_VPC" == "None" ]] && REAL_VPC=vpc-00000000000000000
probe ec2.create-flow-logs "flow logs to the logs bucket (§3.3)" \
  aws ec2 create-flow-logs --dry-run --resource-type VPC --resource-ids "$REAL_VPC" \
  --traffic-type ALL --log-destination-type s3 --log-destination arn:aws:s3:::tml-probe-nonexistent
probe ec2.create-vpc-endpoint "SSM interface endpoints, S3 gateway endpoint" \
  aws ec2 create-vpc-endpoint --dry-run --vpc-id "$REAL_VPC" \
  --service-name "com.amazonaws.${AWS_REGION}.ssm" --vpc-endpoint-type Interface
probe ec2.vpc-peering "edge VPC peering (§4.6)" \
  aws ec2 create-vpc-peering-connection --dry-run --vpc-id vpc-00000000000000000 --peer-vpc-id vpc-00000000000000001
probe ec2.traffic-mirror "RA-11 decoy tap" aws ec2 create-traffic-mirror-filter --dry-run

# --- DNS ----------------------------------------------------------------------
probe r53r.create-domain-list "DNS firewall (L-5)" \
  aws route53resolver create-firewall-domain-list --name "$NAME" --creator-request-id "${NAME}-dl"
probe r53r.create-rule-group "DNS firewall (L-5)" \
  aws route53resolver create-firewall-rule-group --name "$NAME" --creator-request-id "${NAME}-rg"
probe r53r.query-log-configs "resolver query logging (L-7)" aws route53resolver list-resolver-query-log-configs
probe r53.private-zone-list "lab private zone" aws route53 list-hosted-zones --max-items 1

# --- IAM ----------------------------------------------------------------------
TRUST='{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
POLICY='{"Version":"2012-10-17","Statement":[{"Effect":"Deny","Action":"*","Resource":"*"}]}'
probe iam.create-policy "boundary and host policies" \
  aws iam create-policy --policy-name "$NAME" --policy-document "$POLICY"
ACCT="$(aws sts get-caller-identity --query Account --output text 2>/dev/null)"
probe iam.create-role-with-boundary "every lab role carries the boundary (layout B)" \
  aws iam create-role --role-name "$NAME" --assume-role-policy-document "$TRUST" \
  --permissions-boundary "arn:aws:iam::${ACCT}:policy/${NAME}"
probe iam.create-instance-profile "host roles (L-3)" aws iam create-instance-profile --instance-profile-name "$NAME"
probe iam.add-role-to-profile "host roles (L-3)" \
  aws iam add-role-to-instance-profile --instance-profile-name "$NAME" --role-name "$NAME"
probe iam.simulate "permission graph leg (L-4) uses the simulator" \
  aws iam simulate-principal-policy --policy-source-arn "arn:aws:iam::${ACCT}:role/${NAME}" --action-names ec2:CreateSecurityGroup

# --- storage, logging, alerting ------------------------------------------------
probe s3.create-bucket-object-lock "evidence bucket (§3.3)" \
  bash -c "if [[ '$AWS_REGION' == us-east-1 ]]; then aws s3api create-bucket --bucket '$NAME' --object-lock-enabled-for-bucket; else aws s3api create-bucket --bucket '$NAME' --object-lock-enabled-for-bucket --create-bucket-configuration LocationConstraint='$AWS_REGION'; fi"
probe cloudtrail.describe "is an organization trail already recording this account" \
  aws cloudtrail describe-trails --include-shadow-trails \
  --query 'trailList[].{org:IsOrganizationTrail,multiRegion:IsMultiRegionTrail}' --output json
probe sns.create-topic "alerts" aws sns create-topic --name "$NAME"
probe lambda.list "nightly stop and brake function" aws lambda list-functions --max-items 1
probe scheduler.list "nightly stop schedule" aws scheduler list-schedules --max-results 1
probe events.list "detective rules on CloudTrail events" aws events list-rules --limit 1
probe ssm.describe-instances "Session Manager is the only host access" aws ssm describe-instance-information --max-results 5
probe ssm.put-parameter-read "brake flag lives in Parameter Store" aws ssm describe-parameters --max-results 1

# --- cost and detection -----------------------------------------------------
probe budgets.describe "monthly budget (§3.4); may need the cloud team" \
  aws budgets describe-budgets --account-id "$ACCT" --max-results 1
probe ce.anomaly-monitors "cost anomaly detection (§3.4)" aws ce get-anomaly-monitors --max-results 1
probe guardduty.detectors "A-4: will the org's detection see the RA-11 range" \
  aws guardduty list-detectors --query 'DetectorIds' --output json

echo
echo "summary:"
jq -r '.verdict' "$OUT" | sort | uniq -c
echo
echo "Paste ${OUT} into the thread after redacting the account ID, or paste only the verdict column."
