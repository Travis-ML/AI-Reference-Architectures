#!/usr/bin/env bash
# Leftover sweep after terraform destroy (blueprint §9 step 2). Reports only;
# deletes nothing. Run in the lab region with operator credentials.
#
#   scripts/sweep.sh [cell]
#
# With a cell, lists everything still tagged with it. Always lists the untagged
# or orphaned resources that bill while idle, and AMIs for comparison against
# build records. Anything listed that is not the foundation, the state bucket, or
# an AMI named in a build record with published results is a defect.

set -uo pipefail
export AWS_PAGER=""
CELL="${1:-}"

section() { printf '\n== %s\n' "$1"; }

if [[ -n "$CELL" ]]; then
  section "resources still tagged tml:cell=$CELL"
  aws resourcegroupstaggingapi get-resources --tag-filters "Key=tml:cell,Values=$CELL" \
    --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'
fi

section "instances tagged tml:cell (any state but terminated)"
aws ec2 describe-instances --filters Name=tag-key,Values=tml:cell \
  "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].[InstanceId, State.Name, Tags[?Key==`tml:cell`]|[0].Value, Tags[?Key==`tml:expires`]|[0].Value]' --output text

section "unattached volumes"
aws ec2 describe-volumes --filters Name=status,Values=available \
  --query 'Volumes[].[VolumeId, Size, Tags[?Key==`tml:cell`]|[0].Value]' --output text

section "detached network interfaces"
aws ec2 describe-network-interfaces --filters Name=status,Values=available \
  --query 'NetworkInterfaces[].[NetworkInterfaceId, VpcId, InterfaceType]' --output text

section "Elastic IPs (only the edge relay should ever hold one)"
aws ec2 describe-addresses --query 'Addresses[].[AllocationId, PublicIp, AssociationId, Tags[?Key==`tml:cell`]|[0].Value]' --output text

section "NAT gateways and internet gateways (none should exist outside bake and edge)"
aws ec2 describe-nat-gateways --filter Name=state,Values=pending,available --query 'NatGateways[].[NatGatewayId, VpcId]' --output text
aws ec2 describe-internet-gateways --query 'InternetGateways[].[InternetGatewayId, Attachments[0].VpcId, Tags[?Key==`tml:cell`]|[0].Value]' --output text

section "interface VPC endpoints (bill hourly while they exist)"
aws ec2 describe-vpc-endpoints --filters Name=vpc-endpoint-type,Values=Interface \
  --query 'VpcEndpoints[].[VpcEndpointId, ServiceName, VpcId, Tags[?Key==`tml:cell`]|[0].Value]' --output text

section "VPCs tagged tml:cell"
aws ec2 describe-vpcs --filters Name=tag-key,Values=tml:cell \
  --query 'Vpcs[].[VpcId, Tags[?Key==`tml:cell`]|[0].Value, Tags[?Key==`tml:arm`]|[0].Value]' --output text

section "resolver firewall rule groups and query log configs"
aws route53resolver list-firewall-rule-groups --query 'FirewallRuleGroups[].[Id, Name]' --output text
aws route53resolver list-resolver-query-log-configs --query 'ResolverQueryLogConfigs[].[Id, Name, AssociationCount]' --output text

section "private hosted zones"
aws route53 list-hosted-zones --query 'HostedZones[?Config.PrivateZone==`true`].[Id, Name]' --output text

section "AMIs and snapshots owned by this account (compare against build records)"
aws ec2 describe-images --owners self --query 'Images[].[ImageId, Name, CreationDate]' --output text
aws ec2 describe-snapshots --owner-ids self --query 'Snapshots[].[SnapshotId, VolumeSize, StartTime, Description]' --output text

echo
echo "Sweep done. Delete leftovers deliberately; this script never deletes."
