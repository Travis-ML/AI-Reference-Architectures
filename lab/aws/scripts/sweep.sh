#!/usr/bin/env bash
# Leftover sweep after terraform destroy (blueprint §9 step 2). Reports only;
# deletes nothing. Run in the lab region with operator credentials.
#
#   scripts/sweep.sh [cell]
#
# The lab account is shared with infrastructure that is not the lab's. This
# script therefore reports only resources that carry a tml:cell tag (any value,
# or the given cell), and AMIs the bake made. Untagged resources are not listed,
# whatever they are: they are someone else's, and must never be presented as lab
# leftovers to delete. A lab resource created untagged by mistake is what the
# detective rules (foundation) exist to catch.
#
# The tagging API keeps listing a deleted resource for a while after deletion, so
# every resource it returns is checked with a live describe call and reported as
# LIVE (a real leftover), GONE (deleted; the index has not caught up), or
# UNVERIFIED (a type this script cannot check; look by hand).
#
# Expected after a clean destroy: no LIVE row except the foundation (tml:cell =
# foundation) and AMIs named in a build record with published results.
# Portable to the bash 3.2 that macOS ships.

set -o pipefail
export AWS_PAGER=""
CELL="${1:-}"

section() { printf '\n== %s\n' "$1"; }

# exists <arn>: prints LIVE, GONE, or UNVERIFIED
exists() {
  local arn="$1" res type id out
  res="${arn#arn:*:*:*:*:}"            # e.g. instance/i-0abc or hostedzone/Z123
  type="${res%%/*}"; id="${res#*/}"
  case "$arn" in
    arn:*:ec2:*)
      case "$type" in
        instance)
          out="$(aws ec2 describe-instances --instance-ids "$id" --query 'Reservations[0].Instances[0].State.Name' --output text 2>/dev/null)"
          [[ -n "$out" && "$out" != "None" && "$out" != "terminated" ]] && echo "LIVE ($out)" || echo GONE; return ;;
        volume)              aws ec2 describe-volumes --volume-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        security-group)      aws ec2 describe-security-groups --group-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        security-group-rule) aws ec2 describe-security-group-rules --security-group-rule-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        vpc)                 aws ec2 describe-vpcs --vpc-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        subnet)              aws ec2 describe-subnets --subnet-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        route-table)         aws ec2 describe-route-tables --route-table-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        network-interface)   aws ec2 describe-network-interfaces --network-interface-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        internet-gateway)    aws ec2 describe-internet-gateways --internet-gateway-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        image)               aws ec2 describe-images --image-ids "$id" --query 'Images[0].ImageId' --output text 2>/dev/null | grep -q '^ami-' && echo LIVE || echo GONE; return ;;
        snapshot)            aws ec2 describe-snapshots --snapshot-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        vpc-endpoint)
          out="$(aws ec2 describe-vpc-endpoints --vpc-endpoint-ids "$id" --query 'VpcEndpoints[0].State' --output text 2>/dev/null)"
          [[ -n "$out" && "$out" != "None" && "$out" != "deleted" && "$out" != "Deleted" ]] && echo "LIVE ($out)" || echo GONE; return ;;
        vpc-flow-log)
          out="$(aws ec2 describe-flow-logs --flow-log-ids "$id" --query 'FlowLogs[0].FlowLogId' --output text 2>/dev/null)"
          [[ -n "$out" && "$out" != "None" ]] && echo LIVE || echo GONE; return ;;
        natgateway)
          out="$(aws ec2 describe-nat-gateways --nat-gateway-ids "$id" --query 'NatGateways[0].State' --output text 2>/dev/null)"
          [[ -n "$out" && "$out" != "None" && "$out" != "deleted" ]] && echo "LIVE ($out)" || echo GONE; return ;;
        elastic-ip)          aws ec2 describe-addresses --allocation-ids "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
      esac ;;
    arn:*:route53resolver:*)
      case "$type" in
        firewall-rule-group)      aws route53resolver get-firewall-rule-group --firewall-rule-group-id "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        firewall-domain-list)     aws route53resolver get-firewall-domain-list --firewall-domain-list-id "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        firewall-rule-group-association) aws route53resolver get-firewall-rule-group-association --firewall-rule-group-association-id "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
        resolver-query-log-config) aws route53resolver get-resolver-query-log-config --resolver-query-log-config-id "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
      esac ;;
    arn:*:route53:::hostedzone/*)
      aws route53 get-hosted-zone --id "$id" >/dev/null 2>&1 && echo LIVE || echo GONE; return ;;
  esac
  echo UNVERIFIED
}

if [[ -n "$CELL" ]]; then FILTER="Key=tml:cell,Values=$CELL"; LABEL="tml:cell=$CELL"; else FILTER="Key=tml:cell"; LABEL="any tml:cell"; fi

section "resources tagged $LABEL, checked live"
arns="$(aws resourcegroupstaggingapi get-resources --tag-filters "$FILTER" \
          --query 'ResourceTagMappingList[].[ResourceARN, Tags[?Key==`tml:cell`]|[0].Value]' --output text)" \
  || { echo "tagging API call failed; nothing below is complete" >&2; exit 2; }
live=0; gone=0; unverified=0
while read -r arn cell; do
  [[ -z "$arn" ]] && continue
  state="$(exists "$arn")"
  case "$state" in
    LIVE*)      live=$((live + 1)) ;;
    GONE)       gone=$((gone + 1)); continue ;;   # index lag; counted, not listed
    UNVERIFIED) unverified=$((unverified + 1)) ;;
  esac
  printf '%-12s %-12s %s\n' "$state" "$cell" "$arn"
done <<<"$arns"
echo "live $live, unverified $unverified, gone but still indexed $gone"

section "internet paths in lab VPCs (must be empty outside bake and edge)"
labvpcs="$(aws ec2 describe-vpcs --filters Name=tag-key,Values=tml:cell --query 'Vpcs[].VpcId' --output text | tr '\t' ',')"
if [[ -n "$labvpcs" && "$labvpcs" != "None" ]]; then
  aws ec2 describe-internet-gateways --filters "Name=attachment.vpc-id,Values=$labvpcs" --query 'InternetGateways[].[InternetGatewayId, Attachments[0].VpcId]' --output text
  aws ec2 describe-nat-gateways --filter "Name=vpc-id,Values=$labvpcs" Name=state,Values=pending,available --query 'NatGateways[].[NatGatewayId, VpcId]' --output text
else
  echo "(no lab VPCs exist)"
fi

section "AMIs and snapshots made by the bake (compare against build records)"
aws ec2 describe-images --owners self --filters Name=tag-key,Values=tml:build-record \
  --query 'Images[].[ImageId, Name, CreationDate, Tags[?Key==`tml:build-record`]|[0].Value]' --output text
aws ec2 describe-snapshots --owner-ids self --filters Name=tag-key,Values=tml:build-record \
  --query 'Snapshots[].[SnapshotId, VolumeSize, StartTime]' --output text

echo
echo "Sweep done. Only tml-tagged resources are listed. Before deleting anything, confirm"
echo "it is a lab resource; this script never deletes."
