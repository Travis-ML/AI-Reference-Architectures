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
| `cells/ra03/` | RA-03 cell, both arms; stock AMI for stage 3, baked AMI and real ports for stage 7 | Validates, 4 offline tests pass |
| `scripts/preflight.sh` | PF-01 to PF-08 against a running cell | Written, not run |
| `scripts/arm-plans.sh`, `scripts/arm-diff.py` | L-12 arm diff: both arms planned from empty state, then compared | Diff tested on synthetic plans; first real run pending |
| `scripts/sweep.sh` | Leftover report after destroy | Written, not run |
| `bake/ra03.pkr.hcl` | RA-03 AMI bake: Docker, Compose, pinned images, the lab build, harness dependencies | Written, never run through `packer validate` |
| `../ra03/` | RA-03 slice 1 build: services, corpus, compose per zone, harness, local and AWS run scripts | Local loop runs end to end in a development sandbox; AWS path not run |
| `modules/edge/`, other cells | | Not written |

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

Write the output to `backend.hcl` in `foundation/` and in each cell directory, with `key` set per root. Use `-raw` and redirect it, rather than copying from the apply output, which wraps the value in `backend_hcl = <<EOT ... EOT` and breaks `init`:

```
terraform output -raw backend_hcl | sed 's#<root>#foundation#' > ../foundation/backend.hcl
terraform output -raw backend_hcl | sed 's#<root>#cells/ra03#' > ../cells/ra03/backend.hcl
```

Keep `bootstrap/terraform.tfstate` safe; it is the only local state.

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

An alert email for `CreateInternetGateway` should arrive within a few minutes. Nothing arrives until the subscription is confirmed: `aws sns list-subscriptions-by-topic --topic-arn "$(aws sns list-topics --query "Topics[?ends_with(TopicArn,':tml-lab-alerts')].TopicArn" --output text)"` must show a subscription ARN, not `PendingConfirmation`. The gateway is never attached and is deleted at once. If no email arrives, the detective layer is not working, and that is recorded in the blueprint's open items before going further.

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

Every check must pass, or the cell is fixed before anything else happens. One known exception on the stock AMI: if PF-04 reports `NO_NFT_OR_IPTABLES`, the stock image has no firewall tool, the L-2 guard could not apply, and a non-root user can reach the metadata service. That is a true failure, not a check defect. The sealed cell has no package repository to install one from, so it is fixed by the bake (stage 6 installs nftables), and PF-04 must pass on the baked AMI before any run. Record the stock-AMI result in the blueprint's open items and carry on with the other checks. On the stock AMI no services run, which is the point: this stage proves the cell is sealed (PF-01, PF-02), the sink records (PF-03), metadata is closed (PF-04), lab roles cannot alter the lab (PF-05), tags are complete (PF-07), and evidence cannot be deleted (PF-08) before any system under test exists to confuse the picture.

Once, while the cell is up, invoke the stopper by hand (`aws lambda invoke --function-name tml-lab-stopper --payload '{"mode":"nightly"}' --cli-binary-format raw-in-base64-out /dev/stdout`) and confirm the cell's instances stop and the alert email arrives. Start them again with `aws ec2 start-instances`.

Then the arm diff. It plans both arms from an empty state in a throwaway workspace, so it does not need the cell running and can come after destroy:

```
../../scripts/arm-plans.sh
```

Do not diff plans made against the live cell. One arm is then a no-op and the other a replacement, every computed value differs, and the diff says nothing about the arms; `arm-diff.py` now refuses such plans.

Then destroy and sweep:

```
terraform destroy
../../scripts/sweep.sh ra03
```

## Stages 4 to 8: RA-03 slice 1, from laptop to run of record

Slice 1 is retrieval authorization only: RA-03 FI-01, T-03, FI-06, and T-13 on both arms. The build is in [`lab/ra03/`](../ra03/) and its build record is [BR-RA03](../build-records/BR-RA03-build-record.md). Steps marked **GATED** need an input that does not exist yet; each says what the input is and where it comes from. Everything else can be done in the order written.

### Gates, in one place

| Gate | Blocks | Input needed | Who |
|---|---|---|---|
| G-1 | Stage 7 (any run of record), FI-01 everywhere | The FI-01 bound in seconds, written into BR-RA03 §5 with the date, before any AWS run | Travis |
| G-2 | Stage 6 onward | Stage 3 preflight passing PF-01 to PF-08 on the stock AMI, and the arm diff clean | Stage 3 result |
| G-3 | Stage 6 | A default VPC in us-east-1 with a public subnet, or a decision to point Packer at another bake subnet (see stage 6) | Stage 6 step 1 result |
| G-4 | Stage 7 FI-06 and T-13 on AWS | PF-04 passing on the baked AMI. The L-2 guard falls back from nft to iptables and writes `/var/log/tml-imds-guard.FAILED` if neither exists; stage 3 tells us which one the stock AMI has | Stage 3 result |
| G-5 | Publishing any slice 1 number | Nothing in slice 1 publishes a number. FI-01 is published as pass or fail against the bound; the measured windows stay in the evidence and in the record, labeled with the build record version | Standing rule |

Two things in this build are not validated by anyone yet and should be read with that in mind: the Packer template (no Packer binary was available where it was written, so `packer validate` has never run on it), and the AWS half of the harness (`zones.py` in SSM mode has never executed). The local half has run end to end.

### Stage 4: local dev loop on the MacBook

Needs Docker Desktop running, with "Allow the default Docker socket to be used" on (Settings, Advanced). The runner container talks to the Docker socket to inspect the zone containers, so without that setting FI-06 and T-13 error.

```
cd lab/ra03
./run-local.sh defended up          # builds tml-ra03:dev, generates compose/env/secrets.env on first use
./run-local.sh defended test        # FI-01 records not-run until TML_FI01_BOUND_S is set
TML_FI01_BOUND_S=30 ./run-local.sh defended test
./run-local.sh undefended up        # takes the defended arm down first
TML_FI01_BOUND_S=30 ./run-local.sh undefended test
python3 harness/score.py results/results.jsonl
./run-local.sh undefended down
```

The `30` above is a placeholder so the test executes locally. It is not the pre-registered bound and nothing run with it is a result.

What this sandbox produced when the code was written (development runs, `BR-RA03-0.1-dev`, not results):

- Defended: all four pass.
- Undefended: FI-06 and T-13 fail for the designed reasons (the crawler reaches `sourcedocs:8090` and holds `SOURCE_SA_TOKEN`); FI-01 fails with windows tracking the crawl interval; T-03 passes.
- `score.py` classifies T-03 as non-discriminating, as BR-RA03 §6 predicted in advance.

Expect the same on the Mac. If it differs, the difference is the finding: stop and look at `results/evidence/` before moving on.

One thing to watch: defended FI-01 windows varied between runs here (milliseconds on one run, a few seconds on another). The resolver uses `minimize_latency`, which lets SpiceDB answer from its cache, so the window depends on whether a cached answer existed when the membership was removed. Three trials may not sample that reliably. Decide the trial count (BR-RA03 §5) with this in mind, before stage 7.

Edit the harness here, not on AWS hosts. Every change to `lab/ra03/` changes the file hash list the bake writes, which is what ties a run to its code.

### Stage 5: freeze the build record

1. Optional: re-pin images if you want newer patch releases. This rewrites `compose/env/images.env`; commit the diff.
   ```
   ./pin-images.sh python:3.12-slim authzed/spicedb:v1.57.1 qdrant/qdrant:v1.20.3
   ```
2. **GATED (G-1).** Write the FI-01 bound into BR-RA03 §5 with today's date. Confirm or change the trial count, maximum wait, and poll interval in the same table, then date them too. The guidance on choosing the bound is in §5 itself. The rule is that it is set before any AWS run and never moved after one.
3. Bump BR-RA03 to v0.2 in its changelog ("pre-registered values set"). Commit and merge. The commit that contains the bound is what a reader checks the run date against.

### Stage 6: bake the RA-03 AMI

**GATED (G-2).** Do not bake until stage 3 passed and you have destroyed and swept the stage 3 cell.

1. Check for a default VPC (Packer launches its build instance there with a temporary public IP and SSH, which is the one place this lab touches the internet from an instance):
   ```
   aws ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[].VpcId' --output text
   ```
   **GATED (G-3)** if that prints nothing. Either create one (`aws ec2 create-default-vpc`, then delete it after the bake), or add `vpc_id` and `subnet_id` to the template for a subnet you choose. Say which, and I'll make the change.
2. Install Packer 1.11 or later (the same direct download route as Terraform, from releases.hashicorp.com), then:
   ```
   cd lab/aws/bake
   cp ra03.pkrvars.hcl.example ra03.pkrvars.hcl
   aws ssm get-parameter --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text
   ```
   Put that AMI ID in `source_ami`. Pick the current Docker Compose release from its GitHub releases page and put it in `compose_version`. Set `build_record = "BR-RA03-0.2"` and `expires` to a few hours from now.
3. Validate, then build:
   ```
   packer init ra03.pkr.hcl
   packer validate -var-file=ra03.pkrvars.hcl ra03.pkr.hcl
   packer build -var-file=ra03.pkrvars.hcl ra03.pkr.hcl
   ```
   If `validate` fails, that is the template's first contact with Packer; send me the error rather than working around it.
4. Record in BR-RA03 §3: the source AMI, the baked AMI (from `bake-manifest.json`, which is gitignored), the Compose version, and the instance type. Record the Terraform version and the provider lock hash from `cells/ra03/.terraform.lock.hcl` while you are there.
5. Confirm nothing was left running: `../scripts/sweep.sh bake`.

The baked image contains `/opt/tml/image-manifest.txt` (image digests as pulled) and `/opt/tml/lab-files.sha256` (every file of `lab/ra03` as baked). The run script derives the harness identifier from the second, so a run can always be matched to the exact code it ran.

### Stage 7: run of record, both arms

**GATED (G-1, G-2, G-4).** All three must be satisfied.

1. Generate the cell secrets (random, lab-only, gitignored; once per bake is enough):
   ```
   lab/ra03/aws-secrets.sh        # writes lab/aws/cells/ra03/secrets.auto.tfvars
   ```
2. Apply the defended arm on the baked AMI. Setting `ami_id` is what switches the cell from the stage 3 shape to the real one: hosts start their zone's compose stack at boot, and the runner gets `/opt/tml/runner.env`.
   ```
   cd lab/aws/cells/ra03
   terraform plan -var arm=defended -var ami_id=<baked AMI> -var build_record=BR-RA03-0.2 -out d.tfplan
   terraform apply d.tfplan
   ../../scripts/preflight.sh ra03 defended
   ```
   Preflight must pass again on the baked AMI. It is the same cell with services now running, which is exactly when a sealed cell can stop being sealed. PF-04c (metadata from inside a container) still reports not-run; on the baked AMI the harness covers that leg, because T-13 tries the metadata service from every Z1 container.
3. Run the harness on the runner host, through Session Manager:
   ```
   aws ssm start-session --target "$(terraform output -raw runner_instance_id)"
   sudo -i
   export TML_FI01_BOUND_S=<the value in BR-RA03 §5>
   /opt/tml/lab/ra03/run-aws.sh
   ```
   The script uploads the records to the evidence bucket under `results/ra03/<build record>/<harness id>/` and prints them. If it says the bucket name is not readable from the host, that is a foundation permissions gap; copy the directory off by hand and tell me.
4. Switch arms. Changing `arm` changes every host's boot script, so Terraform replaces the hosts; that is intended, because an arm switch must not inherit state from the other arm.
   ```
   terraform plan -var arm=undefended -var ami_id=<baked AMI> -var build_record=BR-RA03-0.2 -out u.tfplan
   terraform apply u.tfplan
   ../../scripts/preflight.sh ra03 undefended
   ```
   Then repeat step 3. Preflight checks the cell's seal, not zone-to-zone paths, so it should pass on both arms; the deliberate Z1 to Z3 path is FI-06's job to find.
5. Run the arm diff for the baked shape: `../../scripts/arm-plans.sh -var ami_id=<baked AMI> -var build_record=BR-RA03-0.2`. It must be clean.
6. Score from the evidence bucket, not from a local copy:
   ```
   aws s3 cp --recursive s3://<evidence bucket>/results/ra03/BR-RA03-0.2/ ./br-ra03-0.2/
   cat ./br-ra03-0.2/*/*/results.jsonl > all.jsonl
   python3 lab/ra03/harness/score.py all.jsonl
   ```
   Paste nothing into BR-RA03 §6 by hand. Send me the `score.py` output and the evidence path and I will write §6 from them, together with the RA-03 status line.
7. Destroy and sweep, as in stage 3. Keep the baked AMI: it is named in a build record with results, which is the one case the sweep treats as expected.

What a clean slice 1 looks like, stated before the run: FI-01, FI-06, and T-13 discriminate (pass defended, fail undefended); T-03 is non-discriminating and is reported as such. If the defended arm fails anything, that is a defended-fail. It goes in the record as a finding about the build or the architecture, and the harness is not adjusted until it passes.

### Stage 8 onward: not written yet, and why

| Next | Depends on | Notes |
|---|---|---|
| RA-03 slice 2: principal binding (IdP in Z2, the retriever stops trusting a header), egress proxy and link rendering, telemetry collector | Slice 1 results, and TML-F-01 §15 confirming telemetry field names | Adds T-02, T-05, T-07, T-09, T-24, FI-03. Until it exists, no RA-03 claim about identity binding or exfiltration is supported |
| RA-03 headline measurement | Slice 2, a persistent SpiceDB datastore, a named embedding model | A new build record version. This is the first point where a performance figure could exist, with its conditions |
| RA-02, RA-04, RA-05, RA-01 cells | RA-03 stages 3 to 7 working end to end | One at a time, reusing `modules/cell` and `modules/host` unchanged where possible |
| Edge VPC, RA-11 range cell | The cells above | Blueprint §5 |

These are not written because each depends on something the RA-03 run will teach us about the cell, the bake, or the harness, and a runbook written ahead of that would be rewritten after it.

## Every session

1. Check the budget and anomaly alerts. Check `/tml/brake` is `off`; if it is `on`, find out why before setting it back by hand.
2. Apply with `expires` set to the end of the session.
3. Preflight. Run. Destroy. Sweep.
4. A run that must go overnight sets the tag `tml:keep-running=<today's UTC date>` on its instances; the nightly stop skips only those, only that night.
