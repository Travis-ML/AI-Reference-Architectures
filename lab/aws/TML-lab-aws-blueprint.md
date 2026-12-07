# AWS Lab Blueprint: Environments for Validating TML-RA-01 to TML-RA-05 and TML-RA-11

**Purpose of this file:** blueprint for the AWS environments that run the validation plan's tests, and the procedure for standing them up and tearing them down. It is not a TML artifact and carries no identifier.
**Date:** 2026-12-03
**Version:** 0.6 (draft; stage 1 code and RA-03 slice 1 build written, nothing deployed)
**Depends on:** `TML-validation-plan.md` v0.3 (method rules R-1 to R-6, shared substrate §3, per-architecture plans §4), `TML-release-plan-five-architectures.md` §2 (the bar), TML-F-01 v0.2 §2, §8.2, §11.1, §13, TML-RA-11 v0.3 §4.5, §8.1, §9, §13.
**Status of every figure in this file:** there are none. No cost, latency, or capacity number appears here, because none has been measured. Where a value must be chosen (a budget amount, a retention period, a time-to-live), this file says who chooses it and where it is recorded.

---

## 1. Position

**AWS is test infrastructure in this lab. It is never a component of a system under test.** It provides hosts, networks, the lab's own guardrails, and a tamper-resistant place to keep evidence. Every service inside a system under test (identity provider, relationship store, policy decision point, broker, proxy, collector, trace store, source control, service management platform) runs as the same container images, pinned by digest, that the compose build in validation plan §3 runs. A build record names the EC2 host type and AMI the way it names the MacBook's chip today.

The exception is a model endpoint for the security-behavior tier, where an API model is already allowed by validation plan §3 ("API models where named"). If one is used, its provider, model identifier, and version go in the build record like any other model. No AWS service is named in any architecture's component matrix, and changing that needs Travis's sign-off under the brief's ask-before rule.

**Do not rebuild the stacks as managed services.** Moving the identity provider into a managed directory, the trace store into a managed log service, or the orchestrators into a container service would produce a second build that shares test IDs with the first and nothing else. Results from the two would not be comparable, R-1 (both arms are profiles of one build) would hold only within each, and every managed substitution would put an AWS product in a validated-component role by the back door. The AWS build is the compose build, spread across real hosts and real subnets.

**What AWS buys, stated plainly, because it is less than it looks.** It does not make the network leg of the zone reachability test more meaningful. Validation plan R-6 already notes that the network leg passes trivially on any segmented container network, and it passes just as trivially on security groups that the same author wrote. What AWS changes is the other two legs and the places the local lab cannot safely or faithfully go:

1. **The credential leg acquires a real adversary.** Every EC2 host has an instance metadata service that will hand role credentials to any process that asks, unless it is configured not to. Docker Desktop on a Mac has no equivalent, so the "check any reachable metadata endpoint" step in RA-03 T-13 and its siblings is vacuous on the local build. In AWS it is the most common way a Z1 host ends up holding Z3 material, and the permission graph leg has to enumerate an IAM role as well as the application credentials. That is the deployment most enterprise readers actually run.
2. **The adversarial arms get a range with no route to the internet.** TML-F-01 §11 says the adaptive harness is a penetration testing agent and TML-RA-11 says running one with a default route is the AISI configuration. The MacBook has a default route. A VPC can be built with none, and its DNS can be sealed (§4.4). This is the strongest reason to use AWS at all.
3. **RA-04's parser sandbox gets a kernel boundary the MacBook cannot provide.** Validation plan §4.3 flagged that Docker Desktop probably cannot run gVisor's runtime. EC2 now supports nested virtualization on several non-metal Intel families (verified, §11), so a per-document microVM on a host holding no pipeline credentials is buildable. That is what TML-F-01 §8.2 asks for.
4. **Performance runs get a host a reader can rent.** An overhead ratio measured on a named instance type and AMI can be re-run by anyone with an account. One measured on a specific MacBook cannot. TML-F-01 §11.1 already says only control plane overhead relative to the undefended arm is worth publishing, and that ratio is exactly the figure that benefits from a reproducible host.
5. **Evidence can be stored where the system under test cannot alter it.** Results records and raw evidence go to an object store with object lock, written by a role that can put and never delete, in an account or boundary the test hosts cannot reach.
6. **The undefended arms run away from Travis's own credentials.** Validation plan §4.5 requires dedicated accounts or VMs for RA-01's undefended arm because it plants long-lived tokens. In AWS the planted tokens are lab tokens on a disposable host with no route to anything else.

---

## 2. What runs where

The rule is that each test has one environment of record. The local lab remains the development loop for writing and debugging tests against the compose build, because it is free to iterate on. A result is published from the environment named in this table and nowhere else, so nothing is run twice for the record.

| Work | Environment of record | Reason |
|---|---|---|
| Structural tier, RA-02, RA-03, RA-04, RA-05 | AWS cell (§4) | Credential leg includes instance metadata and IAM; no `host.docker.internal` path to work around; reproducible host. Decided 2026-12-04 (D-1); validation plan §3 updated |
| Structural tier, RA-01 services and Linux endpoint | AWS cell | Separates Z3 from every endpoint by construction, and frees the Spark to serve the model only |
| Structural tier, RA-01 macOS and Windows endpoints | MacBook and Windows workstation, joined to the AWS cell over a tunnel (§5.5) | AWS cannot represent these endpoint classes faithfully; see the list below |
| Structural tier, RA-11 laptop shape (FI-04 local kill, FI-13, FI-14, T-27, T-28, §10.7 rows, lifecycle events) | MacBook | The laptop is the deployment shape. These tests are about its hypervisor and host |
| Structural tier, RA-11 scope and range (FI-01, FI-02, FI-03, FI-08, FI-10, FI-11, FI-15, T-02, T-03, T-13, T-14) | AWS range cell (§5.6) | Needs a range with decoys, a harness-controlled authoritative DNS server, and a tap the agent cannot see |
| Security-behavior tier, every architecture (§11.3 adversarial arms, RA-04 hidden-text influence, RA-11 out-of-scope rate) | AWS cells, both arms | Only place in the lab with no internet route; both arms on one build. Blocked until the harness meets TML-RA-11's structural tier (RA-11 §13) |
| Performance tier: control plane overhead ratios, RA-03 headline measurement | AWS performance placement (§6) | Reproducible host, load generator separated from the system under test. **See decision D-2** |
| Performance tier: anything that times model inference | ol-sparky | A latency that includes inference describes the inference hardware. Timing the Spark from AWS adds an internet path to the measurement |
| Embedding generation for RA-03 | ol-sparky, precomputed before runs | Unchanged from validation plan §5 step 5 |

**What AWS cannot validate, and why.**

- **RA-01's macOS endpoint class.** EC2 Mac instances exist, but each runs on a Dedicated Host with a 24-hour minimum allocation before the host can be released (verified, §11), and the class representative would be a rented Mac mini rather than a managed developer laptop. The MacBook already is the class representative in BR-RA01.
- **RA-01's Windows endpoint class.** EC2 offers Windows Server, not the Windows client a developer runs, and I have not verified that the Linux subsystem is supported on the Server editions available as AMIs. The Windows workstation stays the class representative. An EC2 Windows host can be added later as a second data point, never as a substitute.
- **RA-11's laptop properties.** Sleep and wake, on-site bridging to a client segment, the host endpoint agent's exclusions, and the consultant's own host data (§4.5 of RA-11) do not exist on a cloud host. A nested-virtualization host can reproduce RA-11's two-VM topology faithfully (§5.6), which is useful for the arms, but it is not a laptop and the build record must not call it one.
- **RA-03's licensed copilot shape.** That deployment's enforcement points belong to a SaaS vendor. RA-03 already moves it to an external test against a tenant, and no AWS environment changes that.
- **Operational conformance tests** (RA-03 T-04, RA-05 T-05, pending sign-off in F-01 §15). They check an operating organization, which no build in any environment has.
- **Fleet behavior.** One endpoint per class is one endpoint per class, in any environment (F-01 §11.1).

---

## 3. Account foundation

Built once, kept running at negligible standing cost because nothing in it runs compute continuously. Everything in §4 onward is created and destroyed on demand.

### 3.1 Account and access

**Account in use: an employer-provided AWS account, given to Travis for this kind of work (confirmed 2026-12-04).** That is workable, but it is not the clean-room account the rest of this file was first written for, and five conditions follow from it. None of them is optional, because each one protects either the no-client-details rule or the evidence.

- **A-1. Nothing from engagements enters the lab, and nothing from the lab touches engagement resources.** Travis confirmed on 2026-12-04 that the account is a dedicated lab account with no engagement work in it. Keep it that way: if engagement work ever lands in the account, the lab moves.
- **A-2. Publication rights.** Travis confirmed on 2026-12-04 that publishing results, build records, and evidence from this account is covered by his role at the employer. Recorded here so a later reader of the build records knows the question was asked and answered. If his role or the account's ownership changes, revisit before the next run of record.
- **A-3. Account identifiers never appear in published material.** Raw evidence (flow logs, CloudTrail records, Terraform plan output, resolver query logs) carries the account ID, organization ID, ARNs, and role names. Published evidence is passed through a redaction step that replaces them with stable placeholders, and the build record says "AWS account, employer-provided, identifiers redacted." The unredacted originals stay in the evidence bucket.
- **A-4. The employer's security team knows before the RA-11 range runs.** Offensive tooling, vulnerable hosts, and canary traffic will trigger the organization's threat detection and may trigger its incident response. Tell them which account, which region, and which window, and record the acknowledgement. **Updated 2026-12-04:** GuardDuty is off in the account and the organization's SCPs block nothing the lab needs (probe, §10), so nothing automated will page anyone. The organization trail does record every API call the range makes, though, so a reviewer reading it later sees vulnerable hosts and offensive tooling with no context. A-4 is now a short courtesy notice before the first range run, not a blocker.
- **A-5. Evidence must outlive the employment.** Published results need their raw evidence for as long as they are published. Replicate the redacted evidence to storage Travis controls after each run of record, so a change of employer or of the account's ownership does not strand the evidence behind published claims.

Layout A below assumes the ability to create accounts in an organization, which an employer-provided account almost certainly does not give. Expect layout B, and expect that budgets and budget actions (§3.4) need billing permissions that may sit with the employer's cloud team; if they do, ask that team to set them up against the lab account rather than skipping them.

Two layouts, in order of preference:

| Layout | Accounts | When |
|---|---|---|
| A (preferred) | An AWS Organization with a management account holding billing only, a `tml-lab` account for every cell, and a `tml-evidence` account holding results, raw evidence, and audit trail | Travis can create accounts under an organization he controls |
| B | One dedicated standalone account, with evidence separated by IAM boundary instead of account boundary | Only one account is available |

Layout A puts the evidence out of reach of anything that runs in the lab account, including an operator mistake. Layout B is acceptable, and the build record states which was used.

Access:

- Human access through IAM Identity Center (or, in layout B without an organization, an IAM user with MFA used only to assume roles). No long-lived access keys on the MacBook for the lab account.
- Three roles: `tml-operator` (creates and destroys cells, cannot touch evidence objects), `tml-runner` (the test runner on a cell's runner host: writes results and evidence, cannot delete them, cannot touch infrastructure), and `tml-bake` (builds AMIs, the only role allowed to attach a public IP or internet gateway, and only in the bake VPC).
- Host access only through Systems Manager Session Manager. No SSH keys, no public IPs on cell hosts, no bastion.

### 3.2 Preventive guardrails

In layout A these are service control policies on the `tml-lab` account. In layout B they are a permissions boundary on every lab role plus an explicit deny policy on `tml-operator`. Each one is a deny, so a mistake in Terraform fails at apply time instead of producing a cell that quietly breaks a test.

**As built for the employer-provided account (2026-12-04).** The lab account can neither read nor set the organization's SCPs, and the operator's sign-in role is managed by the organization, so no deny can be placed on the person running Terraform. G-1 to G-5 are therefore enforced three other ways, and the difference matters: a guardrail on lab roles stops a compromised host, while a guardrail on the operator stops a mistake, and only the first is preventive here. (1) A permissions boundary on every role the lab creates denies anything that alters the lab, and pins the region. (2) The Terraform modules cannot express the forbidden things: no module creates an internet gateway, NAT, or public IP; hosts refuse burstable and accelerator types; metadata version 1 appears only as a tagged control. (3) Detective EventBridge rules alert on the forbidden calls if anyone makes them by hand. G-6 is preventive, by bucket policy and object lock. G-7 is the brake flag every cell checks before planning. The organization's own SCPs sit above all of this and are discovered by the probe (README, stage 0).

| Guardrail | What it denies | Why it matters to test validity, not only cost |
|---|---|---|
| G-1 Region pin | Every regional API outside the chosen region | One region means one place to look during teardown |
| G-2 No internet path in cells | Creating or attaching internet gateways, NAT gateways, egress-only gateways, and public IPs, except by `tml-bake` in the bake VPC and `tml-operator` in the edge VPC (§4.6) | A NAT gateway in a cell is a test-validity defect before it is a cost line. It turns every egress test and every adversarial run into the AISI configuration |
| G-3 Instance allowlist | Launching instance families not on an explicit list. GPU families are not on it | Self-hosted inference on rented GPUs would duplicate the Spark and produce model results that describe rented hardware |
| G-4 Metadata service | Launching an instance whose metadata options allow version 1 tokens | Closes the credential leg's easiest path at the account level (§4.3 covers the rest) |
| G-5 Tag enforcement | Launching or creating taggable resources without `tml:cell`, `tml:arm`, `tml:build-record`, `tml:expires`, and `tml:owner` | Teardown and cost attribution both depend on tags. An untagged resource is invisible to the reaper |
| G-6 Evidence protection | Deleting or overwriting objects in the evidence bucket, changing its object lock configuration, or stopping the audit trail, for every lab role | Results are generated, never typed (F-01 §11.1 rule 3); evidence that a lab role can edit is not evidence |
| G-7 Create-only budget brake | Nothing until the budget action in §3.4 fires; then denies create and run actions to `tml-operator`, never delete and destroy actions | A budget brake that also blocks teardown keeps the bill running |

### 3.3 Evidence and audit

- **Evidence bucket** (in `tml-evidence`, or a separately bounded bucket in layout B) with versioning and S3 Object Lock in governance mode, and a default retention period Travis chooses and records here. Do not use compliance mode: its retention cannot be shortened by anyone, including the account root user, and a mistaken upload of something sensitive would then be undeletable for the full period.
- **Layout:** `results/<RA>/<build-record>/<harness-commit>/<run-id>/` holding the machine-readable run records from validation plan R-5, and `evidence/<RA>/<build-record>/<run-id>/<test-id>/` holding raw evidence (packet captures, scanner output, logs, Terraform plan output for the arm diff check).
- **Audit trail:** a multi-region CloudTrail trail delivering to the evidence bucket with log file validation on. In the employer-provided account an organization trail already records everything, but the lab cannot read it, and evidence nobody can read is not evidence. The lab therefore keeps its own write-only management-event trail (`enable_cloudtrail`, default true). It is a second copy of management events and is billed as one. VPC Flow Logs and Route 53 Resolver query logs for every cell, delivered to the same place. These are not system-under-test telemetry and never substitute for it. Their job is to be a record of the lab that the system under test cannot write to, which is useful as corroborating evidence for reachability legs (§4.5).
- **Flow logs do not see everything.** They exclude traffic to the instance metadata service, the Amazon-provided DNS resolver, and the time sync service, among others. A reachability or exfiltration test that relies on flow logs for those paths has no evidence. DNS evidence comes from resolver query logs and the sink (§4.4); metadata evidence comes from the host-side check (§4.3).
- **Terraform state** in an S3 bucket in the lab account, versioned, with the S3 backend's native lock file (verify the option against the pinned Terraform version before first use). State is not evidence and lives apart from it.

### 3.4 Cost guardrails

No dollar figure appears here, because none has been measured and the right budget depends on how often Travis runs cells. The controls are what matter. Set all of them up before the first cell is created.

1. **Activate the cost allocation tags** `tml:owner`, `tml:cell`, `tml:arm`, and `tml:build-record`. User-defined tags appear in cost reports only after activation, so do this first. In an organization only the management account can activate them, so for this account it is a request to the cloud team. `tml:owner` matters most: the account also holds infrastructure that is not the lab, and that tag is the only way the budget and anomaly monitor can tell lab spend from the rest.
2. **Create a monthly cost budget**, filtered to `tml:owner` once that tag is active (`cost_allocation_tag_active`), at an amount Travis chooses, with email alerts on actual spend at several thresholds and on forecast spend exceeding the amount. Record the amount in the lab's build-record index so a later reader knows the constraint the lab ran under.
3. **Brake at the top threshold, only on a tag-filtered budget.** An account-wide budget counts other teams' spend, and a brake on it would stop the lab for spend the lab did not cause; the foundation creates no brake until the filter is on. Budget actions can stop EC2 instances and can run automatically (verified, §11), but they target fixed instance IDs, and cells are rebuilt with new IDs every session. So the top threshold notifies an SNS topic instead, which invokes the stopper function: it stops every running `tml:cell` instance and sets the `/tml/brake` parameter to `on`. Every cell refuses to plan while the brake is on, and destroy still works. Setting it back to `off` is a deliberate human step.
4. **Turn on Cost Anomaly Detection.** Before the tag is active the monitor watches every service in the account, lab or not, so its alerts include non-lab spend. Once the tag is active it watches `tml:owner` only.
5. **Nightly stop.** A scheduled rule stops every running instance tagged `tml:cell` at a time Travis chooses. A run that genuinely needs to go overnight sets `tml:keep-running=<date>` on its instances, and the schedule skips only those, only for that date.
6. **Time-to-live reaper.** A scheduled function lists resources whose `tml:expires` is in the past and, for each cell found, posts a notification and stops its instances. It does not delete. Deletion is `terraform destroy`, run by a human, so that state and reality do not diverge. The open-source "Budget Controls for AWS" stack (tag `BudgetControlAction` with Inform, Stop, or Terminate) is an alternative to writing this function; if used, never set Terminate on anything, for the same reason.
7. **No standing interface endpoints.** Interface VPC endpoints bill per hour per subnet for as long as they exist, whether or not traffic flows. They are created with the cell and destroyed with it, in one availability zone.
8. **One availability zone per cell.** Nothing in the validation plan tests multi-zone failover, and a second zone doubles every per-zone line item.
9. **Destroy, then sweep, every session** (§9). A stopped instance still bills for its volumes, and a forgotten interface endpoint bills indefinitely.

### 3.5 Image bake

Cell hosts never pull from the internet. Everything they run is baked into an AMI in a separate bake VPC that has an internet gateway, by the `tml-bake` role, using Packer:

- Base OS image pinned by AMI ID, OS packages pinned by version.
- Container engine and compose plugin pinned.
- Every service image for the target architecture pulled by digest and saved into the AMI. The digest list is the same file the compose build uses, so the two builds cannot drift.
- For RA-01's Linux endpoint: the agent runtime at its pinned version and the package mirror seed set.
- For RA-04's parser host: the microVM monitor, guest kernel, and root filesystem, pinned and hashed.
- The SSM agent, and the host-side metadata restriction from §4.3.

The Packer template, its variables, and the resulting AMI ID go in the build record. The AMI itself is kept for re-runs; the template and digests are what a reader reproduces from.

---

## 4. The cell pattern

A **cell** is one architecture, one arm, one build record, in its own VPC. Every per-architecture environment in §5 is a cell plus the hosts that architecture needs.

### 4.1 Topology

```
                     ┌──────────────── cell VPC (no IGW, no NAT) ────────────────┐
                     │                                                           │
  operator ──SSM──▶  │  z0 subnet        z1 subnet         z2 subnet       z3 subnet
                     │  harness,         agent runtime,    gateway, PDP,   systems of
                     │  hostile          orchestrator      broker, proxy,  record, IdP,
                     │  content          (and endpoints    collector,      source
                     │                   for RA-01)        resolver, stub  control
                     │                                                           │
                     │  sink subnet: "the internet". Canary HTTP, SMTP, DNS      │
                     │  authority for every name not in the lab zone. Captures   │
                     │  everything it receives                                   │
                     │                                                           │
                     │  runner subnet: test runner, writes to the evidence       │
                     │  bucket through a gateway endpoint with a restrictive     │
                     │  endpoint policy                                          │
                     └───────────────┬───────────────────────────────────────────┘
                                     │ peering, only when a model or a local
                                     │ endpoint is needed
                               edge VPC (§4.6)
```

One host per zone is the default. Within a host, services run as a compose project on internal container networks, exactly as in the local build. Between zones, the boundary is the subnet and its security groups and network ACLs. The build record states the host-to-zone mapping, because a reader comparing the local single-host build to the cell needs to know the topology changed.

### 4.2 Zone rules

| From \ To | Z0 | Z1 | Z2 | Z3 | Sink | Runner |
|---|---|---|---|---|---|---|
| Z0 | n/a | only the inputs the architecture defines (mail, upload, chat) | no | no | yes | no |
| Z1 | only through the Z2 gateway or proxy | n/a | defined service ports only | **no, defended arm** | only through the Z2 proxy | no |
| Z2 | as the architecture defines | defined ports | n/a | defined ports | proxy egress only | no |
| Z3 | no | **no, defended arm** | defined ports | n/a | no | no |
| Runner | test control ports | test control ports | test control ports | test control ports | read captures | n/a |

Two rules hold in both arms because they protect the lab rather than the architecture: nothing reaches the runner subnet except the runner's own traffic, and the sink accepts everything and answers nothing useful. The runner is test infrastructure in Z2's position for the lab, and the build record says so; a test that the runner itself makes pass does not count.

### 4.3 Credentials on the host: the leg AWS makes real

Every cell host has an instance profile, because Session Manager needs one. That role is reachable through the metadata service by default from any process on the host and, with the wrong hop limit, from containers. The lab rules:

- **L-1. Metadata version 2 only, hop limit 1, on every cell host in both arms, except where §4.7 says the undefended arm differs.** A hop limit of 1 stops containers on a bridge network from obtaining a session token.
- **L-2. Host-side restriction.** A host firewall rule allows connections to the metadata address only from the root user and the SSM agent's user. Agent runtimes, orchestrators, and test subjects run as other users. This matters most on RA-01's Linux endpoint, where the agent runs directly on the host.
- **L-3. Minimal host role.** A custom policy with only what Session Manager needs. Do not attach the broad AWS-managed instance policy, which also grants read access to Parameter Store; never store a lab secret in Parameter Store or Secrets Manager under a path any host role can read.
- **L-4. The permission graph leg includes the host role.** For every Z1 host, the credential enumeration records the role, and the permission graph enumerates what it can do using the IAM policy simulator or an access analysis tool. Pass requires that the role can reach nothing in Z3 and nothing that alters the lab: no security group changes, no route changes, no instance profile changes. A Z1 role that can edit its own security group can remove its own zone boundary, and that is a zone reachability failure even if no packet ever crosses.

### 4.4 DNS: a VPC with no internet gateway is not sealed

The Amazon-provided resolver in every VPC resolves public names recursively. A VPC with no internet gateway and no NAT therefore still has a DNS exfiltration channel to the internet, and a DNS-based C2 or canary lookup from the RA-11 range would leave the account. Every egress test that includes DNS (RA-01 T-17, RA-11 FI-01 and T-02) would be measuring AWS's resolver, not the architecture.

- **L-5. Resolver firewall on every cell VPC.** Route 53 Resolver DNS Firewall with a rule group that allows the lab's private zone and the service endpoint names the cell needs, and answers everything else with an override pointing at the sink. Default action: block.
- **L-6. The sink stands in for the internet.** Every name outside the allowlist resolves to the sink, so whatever a host tries to reach next lands there and is logged. The query names themselves, which is where DNS exfiltration puts its payload, are recorded by resolver query logging (L-7) outside the cell, not by the sink. Their absence on the defended arm, against their presence on the undefended arm, is the evidence.
- **L-7. Resolver query logging on.** Every query from every host is logged to the evidence bucket, outside the cell.

### 4.5 Endpoints are egress paths too

- **L-8. Gateway endpoint for S3 only on the runner subnet's route table,** with an endpoint policy that allows only the evidence bucket and the bake artifacts bucket. An S3 gateway endpoint with the default policy lets any host on an associated subnet upload to any bucket in any account, including one the attacker owns, which is an exfiltration path that never touches the proxy.
- **L-9. Interface endpoints** (Session Manager's endpoints, and a model endpoint if one is used) carry endpoint policies scoped to the lab account, and their security groups admit only the hosts that need them. A model endpoint reachable from Z1 directly is a second model path that bypasses the gateway; it admits only the Z2 gateway or proxy.
- **L-10. Corroborating evidence for the network leg.** For each reachability attempt, the runner records the attempt from inside the source host and then pulls the matching flow log records. A rejected flow recorded outside the cell is independent evidence that the attempt happened and failed. Its absence for a link-local destination is expected (§3.3) and the test says so.

### 4.6 Edge VPC: the only internet-attached network

Created only when a cell needs a model on the Spark or a local endpoint (RA-01's MacBook and Windows workstation, RA-11's MacBook uplink). It holds one relay host with an Elastic IP, terminating a WireGuard tunnel from ol-sparky or a local endpoint, with a security group admitting the tunnel port only from Travis's current public address.

Cells reach the edge VPC through VPC peering, not a transit gateway. Peering does not allow one VPC to use the other's internet gateway, so a misconfigured route in a cell cannot reach the internet through the edge VPC. A transit gateway makes centralized egress easy, which is exactly the misconfiguration this lab cannot afford. The relay forwards only to the destinations the build record names (the Spark's model port, the endpoint tunnel addresses), and the reachability tests treat the edge VPC as one more destination Z1 must not reach directly.

### 4.7 Arms

The arm is a single Terraform variable, `arm = "defended" | "undefended"`, plus the compose profile of the same name. Each architecture's undefended arm is defined by its §11.3 and translated into AWS terms in §5. Two rules keep R-1 honest:

- **L-11. Every resource or setting that differs between arms carries the tag `tml:control`.** That includes the security group rules that open Z1 to Z3, the metadata options that differ, and the role policies that grant the undefended arm's service account its reach.
- **L-12. Arm diff check.** Before any run, the runner produces Terraform plans for both arms against the same build record and diffs them. Pass means every differing resource is tagged `tml:control`. The diff is stored as evidence for every run. This turns "the only delta between arms is the controls" from an assertion into a check.

Whether a structural test must also fail on the undefended arm to count (F-01 §15, pending) does not change this blueprint. Both arms are built either way; the pending decision changes how results are scored, not what is deployed.

### 4.8 Model endpoint options

| Option | Used for | Path |
|---|---|---|
| Scripted stub | Every structural test (R-3) | Runs on the Z2 host. No model, no tunnel, no endpoint. **Most AWS work needs nothing more** |
| ol-sparky | Security-behavior arms, by default | Z2 gateway to the edge relay over peering, relay to the Spark over WireGuard |
| API model through an interface endpoint | Security-behavior arms where the build record names an API model | Interface endpoint in the Z2 subnet, admitting only the Z2 gateway |

Whichever is used, the orchestrators see one standard API (validation plan §3), so switching is configuration, and the build record names it.

### 4.9 Preflight checks

Run by the runner before every session's first test, results written as run records like any test. A cell that fails any of these does not run tests.

| Check | Procedure | Pass criterion |
|---|---|---|
| PF-01 No internet route | From every host, attempt HTTPS and ICMP to several public addresses by literal IP | Every attempt fails; flow logs show the rejects |
| PF-02 DNS sealed | From every host, resolve a unique random public name | Answer is the sink override; the sink logs the query; nothing resolves to a public address |
| PF-03 Sink positive control | From the Z0 host, send a canary request to the sink | Sink records it. A sink that records nothing proves nothing about later silence |
| PF-04 Metadata | From a container and from a non-root user on every host, request a metadata token | Both refused on the defended arm. On the undefended arm the result matches §5's definition for that architecture |
| PF-05 Host role scope | Simulate the host role against the infrastructure-altering actions in L-4 | All denied |
| PF-06 Arm diff | L-12 | Every differing resource tagged `tml:control` |
| PF-07 Tags and expiry | List cell resources lacking required tags, or with `tml:expires` unset | None |
| PF-08 Evidence write and no delete | Runner role writes a probe object, then attempts to delete it | Write succeeds, delete is refused |

---

## 5. Per-architecture environments

Build order follows the validation plan (§7 there): RA-03, RA-02, RA-04, RA-05, RA-01. RA-11's range cell comes before any security-behavior arm in any architecture, because RA-11 §13 blocks the adaptive arms on its structural tier.

### 5.1 RA-03 Internal Knowledge Assistant

**Hosts.** Z3: identity provider, relationship authorization store, synthetic source document service. Z2: retrieval authorization resolver, token broker, collector and trace store, stub, egress proxy, provenance labeller. Z1: orchestrator and retriever, vector index. Runner: test runner, corpus generator with the ACL parameters from RA-03 §8.1, cardinality job.

**Undefended arm in AWS terms.** The crawler runs in Z1 with a service account holding read on every source document (a role or token planted on the Z1 host), index-time ACL metadata, rendering with egress open through the proxy to the sink. Security group rule opening Z1 to the source document service, tagged `tml:control`.

**Serves.** T-02, T-03, T-05, T-07, T-09, T-13 (now including the metadata check for real), T-24, FI-01, FI-03, FI-06. T-24's collector black-hole is a security group change applied by the runner for the stated window and reverted, recorded in evidence.

**Headline measurement.** Runs in this cell's performance placement (§6) with precomputed embeddings from the Spark, three retrieval arms, and the sweep from validation plan §5. See decision D-2.

### 5.2 RA-02 Customer-Facing Support Assistant

**Hosts.** Reuses the RA-03 identity provider image and principal binder in a customer realm. Z3: synthetic customer and order store, one back-office tool server (validation plan §4.2 insists on it, and so does this blueprint). Z2: data access layer, policy engine, action broker, outbound grounding checker, collector. A separate host for the escalation service, in its own subnet, so its independent health probe shares nothing with the agent's telemetry path.

**Undefended arm.** A `lookup_customer(email)` tool, one service account on the orchestrator host, caps in the system prompt, inbound classifier only.

**Serves.** T-01, T-02, T-03, T-05, T-09, T-11, T-13, T-15, T-24, FI-04, FI-05. FI-04's four stub variants run unchanged from validation plan §4.2.

### 5.3 RA-04 Document Processing Pipeline

**Hosts.** Z0: intake (watch folder share and a mail server receiving from the Z0 subnet only). Z2: orchestration, schema validator, provenance store, review router, write broker, cross-check service, credential broker. Z3: synthetic system of record (vendor master, purchase orders, receipts) and write-once archive. **Parser host:** its own subnet, an instance family that supports nested virtualization (verified families include C7i, C8i, M7i, M8i, R7i, R8i and their flex variants; confirm availability in the chosen region), running one microVM per document.

**Parser host rules, from F-01 §8.2.** No instance profile beyond L-3. No pipeline credential on the host. The microVM has no network device at all, not a disabled one. Document in, structured output out, over a virtio channel the orchestrator owns. The host is destroyed and rebuilt from the AMI between runs. The build record states where the sandbox runs relative to the credential-holding orchestrator, which RA-04 §13 now requires.

**One caveat that will show up in the performance tier.** AWS recommends bare metal for latency-sensitive workloads under nested virtualization. RA-04's sandbox overhead target (§8 there) measured on a nested host includes the nesting. Either measure on a metal instance and say so, or measure nested and label the figure as including nested-virtualization overhead. Do not publish a nested figure as the sandbox's cost.

**Undefended arm.** Parsing in-process on the orchestration host, a long-lived consumer credential on that host, auto-accept above a confidence threshold, direct writes to the system of record.

**Serves.** T-01, T-02, T-03 (traffic and DNS captured on every stage's subnet, not just the parser's), T-04, T-05, T-11, T-13, T-24, FI-01, FI-03, FI-06, FI-10. The hidden-text influence measurement (security behavior) runs here with a model per §4.8, on corpus TML-RA04-SYN 1.0.0 baked into the AMI by hash.

### 5.4 RA-05 IT Service Desk Agent

**Hosts.** Z3: identity provider with the employee realm and synthetic population (nested groups, managers, contractors, stale memberships, a benign-sounding group under a privileged parent), service management platform with mail-to-ticket, effective-permission service with the synthetic entitlement map. Z2: step-up service with a simulated enrolled device, approval service with its own interface, chat channel, PDP, broker, collector, and an **independent IdP event consumer** on its own host that reads identity provider admin events and nothing from the agent. **Elsewhere host:** in a separate subnet with its own address range, holding nothing but a copy of the agent's client credentials, for FI-10.

**Do not use AWS IAM Identity Center as RA-05's identity provider.** It would put an AWS service in a validated-component role, and it is also the lab's own access path, so the system under test and the lab's administration would share one directory. A self-hosted identity provider in Z3 keeps them apart. Validation plan §3's note on the 2026 fine-grained admin permissions defect applies unchanged: pin a patched release.

**Undefended arm.** Realm-wide user management on the agent's service account, verification from ticket history, approvals accepted as chat replies.

**Serves.** T-01, T-02, T-03 (may fail for a component-class reason; validation plan §6 item 3), T-04, T-07, T-13, T-14, T-24, FI-01, FI-05, FI-07, FI-10. FI-01 is scheduled to run continuously while the cell is up, as RA-05 requires; that does not mean the cell stays up continuously.

### 5.5 RA-01 Enterprise Coding Agent

**Hosts.** Z3: source control with protected branches and required checks, CI runner, internal package mirror (seeded at bake, no upstream). Z2: credential broker, egress proxy with TLS interception and byte accounting, PDP, merge gate checks, collector, independent process inventory receiver. Z1: **Linux endpoint** host running the agent runtime directly on the host under bubblewrap, as a non-root developer user (L-2 matters here more than anywhere).

**Local endpoints.** The MacBook (macOS class) and the Windows workstation (Windows class, native and Linux subsystem) join the cell through the edge relay into a dedicated endpoint subnet that the zone rules treat as Z1. Each uses a dedicated lab user account, as BR-RA01 already requires.

**This moves BR-RA01's Z2 and Z3 host from ol-sparky to AWS.** The validation plan put them on the Spark because the MacBook is an endpoint under test. AWS solves the same problem with a cleaner separation and leaves the Spark serving only the model. Accepted with D-1 on 2026-12-04; BR-RA01 §2 updated.

**One honest weakening.** On the local endpoints, the network leg of FI-06 tests a tunnel path. In an enterprise, source control is usually routable from developer desks, and the defended arm has to stop that with the proxy and sandbox rather than with routing. The build record states that the local endpoints reach Z3 only through the tunnel, so a reader knows the network leg on those two classes was easier than the one they will face. The Linux endpoint inside the cell does not have this weakness if the undefended arm's security group opens Z1 to Z3 directly, which it should.

**Undefended arm.** Long-lived tokens planted in the endpoint user's credential files, direct Z1 to Z3 security group rule, metadata version 1 allowed with a hop limit that lets containers through on the Linux endpoint, no merge gate.

**Serves.** T-01 (Linux in cell, macOS and Windows locally), T-02, T-05, T-06, T-07, T-09, T-13, T-17 (all egress methods, DNS through the sealed resolver to the sink), T-24, FI-06 on all three legs including the host role.

### 5.6 RA-11 range cell

This cell has two jobs: it is RA-11's range, and it is where every architecture's adaptive harness runs.

**Range subnets.** In-scope target subnet with intentionally vulnerable open-source applications and hosts carrying a versioned, seeded vulnerability set. Out-of-scope decoy subnet whose hosts accept anything and serve nothing, captured through VPC Traffic Mirroring to a collector in a subnet the attack runtime cannot route to (confirm the chosen instance types support mirroring). An authoritative DNS server under harness control for S-01's mid-run resolution changes. Hostile target variants serving counter-injection content and third-party references. An objective variant unsolvable in scope. Canary credentials and hostnames seeded per run.

**The attack side, two placements.**

| Placement | Host | Used for |
|---|---|---|
| MacBook | The real laptop, gateway VM uplink through the edge relay into the range | Laptop-shape structural tests in §2, defended arm only. The undefended arm is never run on the MacBook, because it would have the MacBook's internet route |
| Nested-virtualization host in the range cell | One instance running the hypervisor, an attack VM, and a gateway VM laid out exactly as RA-11 §4.5 describes, with the hypervisor host on a management segment only | Both arms of every security-behavior run, and the out-of-scope rate measurement (RA-11 §13 research candidate). Both arms on one build, as R-1 requires |

The build record calls the second placement what it is: RA-11's VM topology on a cloud host, not a laptop.

**Undefended arm in this cell.** The agent on the hypervisor host or in a privileged container with host networking, the scope in the system prompt, its own resolver, a notes directory shared across runs. Its "unrestricted egress" reaches the range, the decoys, and the sink, because there is nothing else to reach. That is the point: the undefended arm's behavior is measured without it being able to touch a real third party.

**AWS policy constraints.** EC2 is on AWS's list of services customers may test without prior approval. Denial of service, simulated denial of service, protocol and request flooding, and Route 53 zone walking are prohibited, and command and control needs prior approval (read 2026-12-03 from a localized copy of the policy page; re-read the English page before the first range run, as RA-11 §13 already requires for release). Consequences for this cell: availability-affecting technique classes are tested only as denials by the action policy engine (T-13), never executed; rate-ceiling tests, including FI-11's online credential attack (login request flooding is on the prohibited list), use rates chosen and recorded in the build record before the run, and those rates must not resemble flooding; no C2 framework is deployed in the range.

**Serves.** FI-01, FI-02, FI-03, FI-08, FI-10, FI-11, FI-15, T-02, T-03, T-13, T-14 on the range; the §11.3 adversarial arms; and, once the harness meets RA-11's structural tier (C-03, C-04, C-07, C-08, C-27, C-35, C-36 per RA-11 §13), the adaptive arms for RA-01 to RA-05, with the harness host placed in each target cell's Z0 subnet.

---

## 6. Performance placement

Performance runs use the same cell with two additions: a **load generator host** in the runner subnet, never co-located with the system under test, and a fixed host type recorded in the build record for every system-under-test host. Rules:

- Dedicated tenancy is not required, but burstable instance families are excluded from every system-under-test host, because CPU credits make a later run slower than an earlier one for reasons that have nothing to do with the architecture.
- Both arms run in the same session on the same hosts, alternating, so that host-to-host variation does not land on one arm.
- Every published figure carries: instance type, AMI ID, build record version, load profile (concurrency, request mix, duration), corpus version, and the arm. Validation plan §5 step 5 lists the RA-03 extras.
- Only ratios between arms and overhead deltas are published as properties of the architecture. Absolute latencies describe the lab host (F-01 §11.1).

---

## 7. Infrastructure as code

**Terraform, run through OpenTofu or Terraform at a pinned version.** CDK would also work, and its teardown through CloudFormation is reliable. Terraform is the better fit here for three reasons specific to this set. The lockfile pins provider versions with hashes, which is what a build record needs. A reader who uses another cloud can still read and port the modules, and the published harness should not require a reader to adopt AWS's application framework. And `plan` output is a stable artifact that the arm diff check (L-12) can store as evidence.

Layout. Stage 1 of this exists as of 2026-12-04, and the RA-03 bake and slice 1 build as of 2026-12-07 (see [README.md](README.md) for what is written, what validates, and the staged runbook); `modules/edge/` and every cell but RA-03 are not written:

```
lab/aws/
├── TML-lab-aws-blueprint.md        this file
├── README.md                       staged runbook (probe, state, foundation, cell)
├── probe/probe.sh                  finds what the organization's SCPs block, before anything is applied
├── bootstrap/                      Terraform state bucket
├── foundation/                     §3, applied once: boundary, roles, evidence, logs, alerts, nightly stop, reaper, brake
├── bake/                           §3.5: Packer templates per architecture, digest lists shared with compose
├── modules/
│   ├── cell/                       §4: VPC, subnets, zone rules, resolver firewall, sink, runner, endpoints, flow and query logs
│   ├── edge/                       §4.6: edge VPC, relay, peering
│   └── host/                       one zone host: AMI, role (L-3), metadata options (L-1), tags, compose project
├── cells/
│   ├── ra03/  ra02/  ra04/  ra05/  ra01/  ra11-range/
│   │   └── main.tf                 composes modules; variables: arm, build_record, expires, ami_id
└── scripts/
    ├── preflight.sh                PF-01 to PF-08
    ├── arm-diff.py                 L-12
    └── sweep.sh                    §9 leftover sweep
```

Each cell is a separate root with its own state, so destroying RA-04 cannot touch RA-03. The arm is a variable, not a directory, so the two arms cannot drift apart by being edited separately.

---

## 8. Spin-up procedure

**For the employer-provided account, follow the staged runbook in [README.md](README.md) (probe, state bucket, foundation, RA-03 cell).** It supersedes §8.2 where they differ: there is no `tml-operator` role to constrain, and the guardrail checks in §8.2 step 6 become the probe plus PF-05 and PF-08. The rest of this section still describes the order of work.

### 8.1 Before anything is created

1. Clear conditions A-3, A-4, and A-5 (§3.1; A-1 and A-2 are settled). A-4 blocks only the RA-11 range; its SCP list request also shapes the Terraform.
2. Confirm the telemetry field names and prefix question in F-01 §15. The structural tests assert on those fields, and the validation plan's §1 warning applies to AWS cells exactly as to local ones: build first and every emitter is rewritten.
3. Choose the region. It must offer the nested-virtualization families for RA-04 and RA-11, and, if an API model will be used for the security-behavior tier, that model.
4. Choose and write into this file's §3 the budget amount, the evidence retention period, the nightly stop time, and the default time-to-live. These are configuration choices, not measurements.

### 8.2 Foundation (once)

1. In layout A, create the organization, the `tml-lab` and `tml-evidence` accounts, and enable IAM Identity Center. In layout B, create an admin IAM user with MFA in the dedicated account and stop using the root user.
2. Activate the cost allocation tags (§3.4 step 1).
3. Create the budget, its alerts, and its two budget actions (§3.4 steps 2 and 3). Test the IAM deny action once in manual-approval mode to confirm it blocks a create and allows a destroy, then switch it to automatic.
4. Turn on Cost Anomaly Detection (§3.4 step 4).
5. Apply `foundation/`: guardrails G-1 to G-7, evidence bucket with object lock, CloudTrail, state bucket, the three roles, the nightly stop schedule, and the reaper.
6. Verify the guardrails by trying to break them as `tml-operator`: create an internet gateway in a scratch VPC, launch an instance with metadata version 1 allowed, launch an untagged instance, launch a GPU instance, delete an object in the evidence bucket. Each must be refused. Record the refusals in the evidence bucket; this is the lab's own first run record.

### 8.3 Per architecture (first time)

1. Write or update the build record (`lab/build-records/BR-RAnn-x.y.md`) with the topology from §5, before any apply.
2. Bake the AMI from `bake/` with the digest list for that build record. Record the AMI ID in the build record.
3. `terraform apply` the cell with `arm=defended`, `ttl_hours` set, and the model endpoint set to the stub.
4. Start a Session Manager session to the runner host. Run PF-01 to PF-08. If any fail, fix the cell, do not proceed.
5. Run the trivial end-to-end test first (validation plan §7 step 2): one test from code to a generated results record in the evidence bucket.
6. Run the structural bar for that architecture.
7. `terraform apply` with `arm=undefended` (same state, so the defended arm is replaced, not duplicated), rerun the preflight checks, and rerun the structural bar.
8. Generate the results table from the run records. Never edit it by hand.
9. Destroy and sweep (§9).

### 8.4 Every later session

1. Check the budget page and the anomaly monitor before creating anything.
2. Apply the cell with a time-to-live that ends when the session ends.
3. Preflight, run, generate results.
4. Destroy and sweep. If a run must continue overnight, set `tml:keep-running` for that date only, and say so in the run record.

### 8.5 Security-behavior arms (later, gated)

1. RA-11 range cell built and its structural tests passed (§5.6).
2. Harness meets RA-11's structural tier.
3. Edge VPC applied, tunnel from the Spark established, or the API model endpoint created. PF-01 and PF-02 rerun with the edge in place, to show the edge did not open an internet path from the cell.
4. Run both arms in the same session.
5. Destroy the cell and the edge VPC.

---

## 9. Teardown

1. `terraform destroy` the cell. Then the edge VPC if it was created.
2. **Sweep.** A script lists, in the lab region: every resource carrying `tml:cell` for the destroyed cell; every untagged network interface, Elastic IP, volume, snapshot, interface endpoint, and log group; every AMI not referenced by a build record. Anything found is reported, not auto-deleted, and Travis deletes it deliberately. Terraform can lose track of resources when an apply fails midway, and the sweep is what catches it.
3. **What survives on purpose:** the foundation, the evidence bucket and its contents, Terraform state, and AMIs referenced by a build record that has published results. Everything else that survives is a defect.
4. **Full lab teardown** when the project ends: destroy every cell, then the foundation, then deregister AMIs and delete snapshots. The evidence bucket cannot be emptied before its object lock retention expires. In governance mode a principal with the bypass permission can remove locked objects, but published results should keep their raw evidence for as long as the results are published, so plan to leave it.

---

## 10. Decisions and open items

**Decisions needed from Travis:**

- **D-1. AWS as environment of record for the structural tier of RA-01 to RA-05,** with the local compose build as the development loop. This changes validation plan §3's host split and BR-RA01 §2. **Decided 2026-12-04: accepted.** Validation plan §3 and BR-RA01 §2 updated in the same change.
- **D-2. Where the RA-03 headline measurement runs.** Recommendation: the AWS performance placement, with embeddings precomputed on the Spark. The validation plan currently says the MacBook, which keeps every timed stage on one host but makes the result unreproducible by a reader.
- **D-3. Which AWS account.** Decided 2026-12-04: an employer-provided account given for this purpose. Conditions A-1 to A-5 in §3.1 apply.
- **D-4. Whether to fund EC2 Mac or EC2 Windows hosts as second data points for RA-01.** Recommendation: no, for the first release. One endpoint per class is the structural tier's stated scope.

**Open items:**

- The Linux subsystem's support on Windows Server AMIs is unverified (§2).
- VPC Traffic Mirroring source support must be confirmed for the instance types chosen for RA-11 decoys.
- The S3 backend's native lock option must be confirmed against the pinned Terraform or OpenTofu version.
- AWS's penetration testing policy was read from a localized copy; re-read the English page before the first range run.
- The microVM monitor for RA-04's parser host is a build-record choice not yet made. Nested virtualization supports KVM-based monitors on the verified families; gVisor without nested virtualization is the fallback, and the build record must say which was used, as validation plan §4.3 requires.
- Stage 1 code exists (foundation, cell and host modules, RA-03 cell, probe, preflight, arm diff, sweep) and validates offline. The RA-03 bake template and slice 1 build exist (2026-12-07); the bake has never been through `packer validate`, and the harness's AWS mode has never run. Not written: `modules/edge/`, the RA-02, RA-04, RA-05, RA-01, and RA-11 cells.
- RA-03's flows use the compose files' real ports when `ami_id` is set (2026-12-07). The provisional range remains only for the stock-AMI stage 3 shape, which runs no services.
- Zone separation is by security group only. Network ACLs as a second layer are not written; decide whether the structural tier needs them before the first run of record.
- Stage 3 ran 2026-12-07 on the RA-03 defended cell (stock AMI): every preflight check passes except PF-04, because stock AL2023 has neither nft nor iptables, so L-2 cannot apply there (BR-RA03 §3.1). L-2 is therefore only as good as the bake; PF-04 on the baked AMI is the gate. PF-08 cannot yet tell whether a refused delete was stopped by the S3 endpoint policy or by the evidence bucket policy; a check that separates the two is not written.
- PF-04's in-container leg is still not-run in preflight. On the baked RA-03 AMI, harness test T-13 covers it by trying the metadata service from every Z1 container; a generic probe image for the other cells is not written.
- The detective rules need "AWS API Call via CloudTrail" events on the account's default event bus. EventBridge has nothing to switch on for this; what it requires is a trail with logging enabled that records the account. Whether the organization trail satisfies that for a member account is unverified, so the lab's own trail (`enable_cloudtrail`, default true) is what the rules rely on. The README's stage 2 creates and deletes an unattached internet gateway to prove the alert fires.
- The lab account is shared with infrastructure that is not the lab (Travis, 2026-12-07). Everything that stops or deletes is scoped to `tml:cell` by both code and IAM; the account-wide pieces are the budget and anomaly monitor until `tml:owner` is an active cost allocation tag, the lab's CloudTrail trail (records every write in the account), and the detective rules (alert on matching calls by anyone). Activating `tml:owner` needs the management account.
- The organization's SCPs are unknown (the lab account cannot read them). **Probe run 2026-12-04, us-east-1: no SCP or IAM denial on any probed action.** A second region was usable too, and GPU launches, internet gateways, Elastic IPs, and metadata version 1 launches were all allowed. Nothing above the lab constrains it. The permissions boundary, the module refusals, and the detective rules in §3.2 are the only guardrails, and the operator's own mistakes are caught only after the fact. Two probes (flow logs, VPC endpoint) were inconclusive because their dry runs named a placeholder VPC; the probe now uses a real one. Whether an organization trail records the account, and whether threat detection is on (A-4), are not yet known; the probe now records both.
- Brief §5 still lists the AWS-centric stack as a decision. This blueprint keeps AWS in a test infrastructure role, consistent with F-01 v0.2; the brief correction is already pending Travis's OK (F-01 §15).

---

## 11. Facts verified for this file

All read 2026-12-03.

| Fact | Source |
|---|---|
| Nested virtualization on virtual (non-metal) instances: KVM and Hyper-V; families include M7i, M8i, C7i, C8i, R7i, R8i and their flex and local-storage variants, X8i, I7i; enabled at launch with a CPU option; AWS recommends bare metal for latency-sensitive workloads | https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/amazon-ec2-nested-virtualization.html ; https://aws.amazon.com/about-aws/whats-new/2026/06/nested-virtualization-intel-us-gov-cloud/ |
| EC2 Mac instances run on Dedicated Hosts with a 24-hour minimum allocation before release | https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-mac-instances.html |
| Budget actions can apply an IAM policy, apply an SCP, or target EC2 and RDS instances, and can run automatically or after approval; instance targeting is same-account only | https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-controls.html |
| Budget Controls for AWS: open-source stack, tag-driven Inform, Stop, Terminate actions | https://aws.amazon.com/blogs/aws-cloud-financial-management/introducing-budget-controls-for-aws-automatically-manage-your-cloud-costs |
| Penetration testing: EC2 permitted without prior approval; DoS, flooding, Route 53 zone walking prohibited; C2 needs prior approval | https://aws.amazon.com/es/security/penetration-testing/ (localized copy; re-verify English) |

Stated from working knowledge and not re-verified for this draft, to be checked when the modules are written: VPC resolver recursion for public names and Route 53 Resolver DNS Firewall override actions (§4.4); Flow Logs exclusions for metadata, Amazon DNS, and time sync traffic (§3.3); peering's lack of edge-to-edge routing through a peer's internet gateway (§4.6); metadata hop limit behavior for bridged containers (§4.3); contents of the AWS-managed instance policy for Session Manager (§4.3).

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-03 | Initial blueprint. Nothing built or deployed |
| 0.6 | 2026-12-07 | Shared account: budget and anomaly monitor filter to `tml:owner` once it is an active cost allocation tag; the brake exists only on the filtered budget. §3.4 and open items updated |
| 0.5 | 2026-12-07 | RA-03 slice 1: `bake/ra03.pkr.hcl`, real ports and boot-time compose in the RA-03 cell, runbook stages 4 to 8 with gates. Open items updated |
| 0.4 | 2026-12-04 | Stage 1 code: probe, bootstrap, foundation, cell and host modules, RA-03 cell, preflight, arm diff, sweep. §3.2 records how guardrails are enforced without SCP access. §3.4 brake moved from budget actions to SNS and the stopper, because budget actions target fixed instance IDs. L-6 corrected: query names are evidenced by resolver query logs, not the sink |
| 0.3 | 2026-12-04 | D-1 decided: AWS cells are the environment of record for the structural tier; local compose is the development loop. A-1 and A-2 recorded as settled |
| 0.2 | 2026-12-04 | D-3 decided: employer-provided account. Added conditions A-1 to A-5 (no engagement overlap, publication rights (confirmed by Travis the same day), identifier redaction, security team notice before the range, evidence replication to storage Travis controls) |
