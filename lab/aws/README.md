# TML AWS lab: code and runbook

The design and its reasons are in [TML-lab-aws-blueprint.md](TML-lab-aws-blueprint.md). This file is the procedure for the code in this directory. Nothing here has been applied to any account yet.

The lab account cannot read the organization's service control policies, so this code is applied in stages, each small enough that a denial is easy to read, and the first stage only asks questions.

## What exists

| Path | What it is | Status |
|---|---|---|
| `probe/probe.sh` | Tries every action the lab needs and classifies each as allowed, denied by an SCP, denied by IAM, or inconclusive | Written, not run |
| `bootstrap/` | Terraform state bucket (local state) | Validates |
| `foundation/` | Evidence and logs buckets, permissions boundary, host and runner roles, alerts, nightly stop, reaper, budget brake, detective rules | Validates |
| `modules/host/` | One zone host with L-1 to L-3 applied | Validates, 5 offline tests pass |
| `modules/cell/` | One sealed cell VPC with sink and runner | Validates, 6 offline tests pass |
| `cells/ra03/` | RA-03 cell, both arms, stage 1 (stock AMI, provisional ports) | Validates, 2 offline tests pass |
| `scripts/preflight.sh` | PF-01 to PF-08 against a running cell | Written, not run |
| `scripts/arm-diff.py` | L-12 arm diff on two plan JSON files | Tested on synthetic plans |
| `scripts/sweep.sh` | Leftover report after destroy | Written, not run |
| `bake/`, `modules/edge/`, other cells | | Not written |

The offline tests use a mocked AWS provider (`terraform test`). They prove the configuration expresses the arms, the refusals, and the lab rules as intended. They prove nothing about AWS; the preflight checks do that.

## Requirements on the operator's machine

Terraform 1.11 or later (or OpenTofu at a matching version), AWS CLI v2 with the Session Manager plugin, `jq`, Python 3. Credentials for the lab account in the environment, region set with `AWS_REGION`.

## Stage 0: probe (creates nothing that survives)

```
AWS_REGION=<region> lab/aws/probe/probe.sh --other-region <a second region>
```

It runs EC2 and VPC actions as dry runs, and for IAM, S3, Route 53 Resolver, and SNS creates one resource named `tml-probe-<run id>` and deletes it on exit. If it is interrupted, run it again with `--cleanup-only <run id>`.

Read the summary. Before going further, every `scp-deny` or `iam-deny` on these lines needs an answer:

| Probe | If denied |
|---|---|
| `ec2.create-vpc`, `ec2.create-sg`, `ec2.run.m7i.large` | Nothing in this lab can be built. Ask the cloud team |
| `ec2.create-vpc-endpoint` | No Session Manager in a sealed VPC, so no host access. Ask |
| `r53r.create-rule-group`, `r53r.create-domain-list` | No DNS firewall, so no cell is sealed (L-5). Do not build cells without it |
| `iam.create-role-with-boundary`, `iam.create-instance-profile` | Foundation cannot create the lab roles. Ask the cloud team to create them from `foundation/main.tf` |
| `s3.create-bucket-object-lock` | No evidence bucket with object lock (G-6). Ask |
| `ec2.run.c8i.large.nested` | RA-04 parser host and RA-11 stand-in blocked; RA-03, RA-02, RA-05 unaffected |
| `budgets.describe`, `ce.anomaly-monitors` | Leave `budget_monthly_usd` and `anomaly_alert_usd` unset and ask the cloud team to set a budget on the account. The nightly stop and reaper still run |
| `ec2.run.imdsv1` | Undefended arms that call for metadata v1 cannot be built. RA-03 does not need it |
| `ec2.create-igw`, `ec2.allocate-eip` | Only the bake and edge VPCs need these. Cells do not |
| `ec2.run.gpu` | Expected and welcome |

Also read `cloudtrail.describe` and `guardduty.detectors`. For the current account (2026-12-04): an organization trail records it but the lab cannot read that trail, so `enable_cloudtrail` defaults to true and the lab keeps its own write-only trail as evidence; GuardDuty is off.

Probe output contains the account ID. It is gitignored. Redact before pasting it anywhere (A-3).

## Stage 1: state bucket

```
cd lab/aws/bootstrap
terraform init && terraform apply -var region=<region>
terraform output -raw backend_hcl
```

On the first `terraform init` in each root (bootstrap, foundation, each cell), pin provider hashes for every platform that will run it, then commit the lock file, since it is part of the build record:

```
terraform providers lock -platform=darwin_arm64 -platform=linux_amd64
```

Write the output to `backend.hcl` in `foundation/` and in each cell directory, changing `key` to `foundation/terraform.tfstate`, `cells/ra03/terraform.tfstate`, and so on. Keep `bootstrap/terraform.tfstate` safe; it is the only local state.

## Stage 2: foundation

```
cd lab/aws/foundation
cp terraform.tfvars.example terraform.tfvars   # fill in; every value is Travis's choice
terraform init -backend-config=backend.hcl
terraform plan -out f.tfplan
terraform apply f.tfplan
```

Confirm the SNS subscription email. Then confirm the detective rules actually fire, because they depend on EventBridge receiving CloudTrail events for the account, which has not been verified:

```
igw=$(aws ec2 create-internet-gateway --query InternetGateway.InternetGatewayId --output text)
aws ec2 delete-internet-gateway --internet-gateway-id "$igw"
```

An alert email for `CreateInternetGateway` should arrive within a few minutes. The gateway is never attached and is deleted at once. If no email arrives, the detective layer is not working, and that is recorded in the blueprint's open items before going further.

The guardrail checks that need a running host (the stopper actually stopping something, the evidence bucket refusing a delete from the runner role) happen in stage 3.

If an apply fails with an explicit SCP deny, the error names the action. Comment out or disable that resource, apply the rest, and record the denied action in the blueprint's open items.

## Stage 3: RA-03 cell, defended arm, stock AMI

```
cd lab/aws/cells/ra03
cp terraform.tfvars.example terraform.tfvars   # region, AZ, arm=defended, build_record, expires
terraform init -backend-config=backend.hcl
terraform test                                  # offline, mocked provider
terraform plan -out c.tfplan
terraform apply c.tfplan
../../scripts/preflight.sh ra03 defended
```

Every check must pass, or the cell is fixed before anything else happens. On the stock AMI no services run, which is the point: this stage proves the cell is sealed (PF-01, PF-02), the sink records (PF-03), metadata is closed (PF-04), lab roles cannot alter the lab (PF-05), tags are complete (PF-07), and evidence cannot be deleted (PF-08) before any system under test exists to confuse the picture.

Once, while the cell is up, invoke the stopper by hand (`aws lambda invoke --function-name tml-lab-stopper --payload '{"mode":"nightly"}' --cli-binary-format raw-in-base64-out /dev/stdout`) and confirm the cell's instances stop and the alert email arrives. Start them again with `aws ec2 start-instances`.

Then the arm diff:

```
terraform plan -refresh=false -var arm=defended   -out d.tfplan && terraform show -json d.tfplan > d.plan.json
terraform plan -refresh=false -var arm=undefended -out u.tfplan && terraform show -json u.tfplan > u.plan.json
python3 ../../scripts/arm-diff.py d.plan.json u.plan.json
```

Then destroy and sweep:

```
terraform destroy
../../scripts/sweep.sh ra03
```

## Stage 4 onward

Not written yet, in this order: `bake/` for the RA-03 AMI with service images pinned by digest; narrowing the provisional port ranges in `cells/ra03/main.tf` to the compose files' real ports; the in-container leg of PF-04 using a probe image baked into the AMI; then the RA-03 structural bar per validation plan §4.1, both arms. The RA-02, RA-04, RA-05, RA-01 cells, the edge VPC, and the RA-11 range cell follow, one at a time.

## Every session

1. Check the budget and anomaly alerts. Check `/tml/brake` is `off`; if it is `on`, find out why before setting it back by hand.
2. Apply with `expires` set to the end of the session.
3. Preflight. Run. Destroy. Sweep.
4. A run that must go overnight sets the tag `tml:keep-running=<today's UTC date>` on its instances; the nightly stop skips only those, only that night.
