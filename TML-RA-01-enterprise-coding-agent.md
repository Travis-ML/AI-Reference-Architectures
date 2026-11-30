# TML-RA-01: Enterprise Coding Agent

**Status:** Draft v0.2. Unvalidated. Structural validation in progress against build record BR-RA01.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result.
**Reference implementation:** Described by capability class, not by product. The lab build, including the agent runtime, its version, and the product procedure behind every test, is recorded in BR-RA01. Product names appear in this document only as evidence for a class property (§4.2).
**Framework mapping verified:** 2026-09-08. See §0.2 for what needs re-verification and when.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for deploying a terminal and IDE coding agent to a large developer population. The agent holds developer-equivalent local access and can reach source control, package registries, internal services through tool servers, and CI.

It is written to be used two ways. Read end to end, it is an argued design with a specific position about where the authorization boundary belongs. Read as §10 alone, it is a control coverage map: every control names its enforcement point, the capability that implements it, the residual gap it does not close, and the test that proves it works.

Those two readings have to stay coupled. A coverage map whose cells name only a capability ("SSO", "audit logging", "sandboxing") is a menu, and a menu cannot be wrong because it never commits to anything. Every row in §10 names an enforcement point and a residual gap for exactly that reason.

Controls are written as capability requirements that any agent runtime in this class either meets or does not. "The runtime refuses to start when its sandbox cannot initialize" is testable against any product. A configuration key is not, and it goes stale with the next release. The mapping from each requirement to a specific product's settings lives in the build record, which is versioned with the product.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable | Primary taxonomy for this document |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable, but eight of ten identifiers moved from 2025 | Secondary, model-as-component layer only. Any control inherited from a pre-August 2026 document has a stale LLM number and must be re-checked |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, incubator, project page states v0.1 and Phase 3 beta | Unstable | Cite by title as well as identifier. Re-verify at the October 2026 release |
| NIST AI RMF | 1.0 plus AI 600-1 Generative AI Profile | Stable | Function-level mapping maintained as a separate cross-reference, not inline |

Two citation hazards worth recording because they will otherwise be inherited silently.

The OWASP MCP Top 10 project page is internally inconsistent at MCP06. The summary list and overview table name it Intent Flow Subversion; the body section for the same identifier is titled Prompt Injection via Contextual Payloads. Cite MCP06 by identifier plus a description of the risk, never by title alone.

The 2026 LLM release carries an Appendix A crosswalk to the ASI list, MITRE ATLAS, CWE, NIST AI 600-1, and the CSA AI Controls Matrix. Map to that crosswalk rather than maintaining a private one. A divergent private mapping is maintenance debt with no upside.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model (§2), identity and delegated authority (§3), the policy decision point (§5), tool contracts and side effect classes (§6), two-phase execution (§7), context provenance (§8), version pinning (§9), the replay-grade trace (§10), evaluation and adversarial testing (§11), and designed degradation (§12). It does not restate them.

Principles cited by identifier: P-01, P-03, P-04, P-05, P-06, P-07, P-08, P-09. Two claims in this document are principle candidates with no identifier yet; see §13.

This document requires one change to TML-F-01, proposed in §13: F-01 §7 makes two-phase execution mandatory for side effect class X, and this pattern runs class X tools without per-call proposals by design.

---

## 1. Summary and applicability

### 1.1 Applies to

A managed rollout of an agentic coding tool to hundreds or thousands of developers, where all of the following are true:

The agent executes shell commands and edits files on a machine the developer administers. It reads repository content that arrives from outside the organization, including dependency source, pull request text, and issue bodies. It connects to internal systems through tool servers. Its output is intended to reach a shared branch.

### 1.2 Does not apply to

Inline completion assistants with no tool use. Those are a model-as-component problem, governed by the LLM Top 10 alone, and nothing in §3 or §10 applies to them.

Multi-agent topologies where agents coordinate with each other rather than through a human or a queue. Deferred to TML-F-02, referred to ASI07 and ASI08.

Fully hosted agents that own a repository end to end with no human account attached. Tier 3 in §2 covers the unattended case that still terminates in a human-reviewed merge; it does not cover an agent that is itself the approver.

### 1.3 The position this document takes

Three claims drive every design decision below. Each is contestable and each is testable.

**The blast radius is not the laptop (P-06).** The interesting damage from a coding agent is not a wiped developer workstation, which is a reimage. It is a change that merges, or a credential that leaves, or a dependency that gets pinned. The agent's output outlives its session and its process. Containment therefore has to be applied to the artifact path, not only to the process.

**Enforcement that runs inside the process it constrains is a hygiene control, not an authorization boundary.** Endpoint policy files, permission rules, local hooks, and runtime-provided sandboxes all execute inside the same process, on the same machine, under the same user account they are constraining. They are genuinely valuable and this document requires most of them. They are not where the authorization decision belongs. The boundary belongs at the credential issuer, the network egress point, and the merge gate, all of which are outside the developer's administrative control. This generalizes P-04 from prompts to every in-process control, and §13 proposes it as a principle in its own right.

**The agent's own output is untrusted input to the next stage.** A diff the agent produced is Z0 content until a deterministic check or a human clears it. Treating agent output as trusted because the agent is "ours" is the same category error as treating a rendered template as safe because your application produced it. P-03 covers everything the model reads; this claim covers what it writes, and it has no principle identifier yet (§13).

---

## 2. Autonomy tiers

Tier is the primary configuration axis. Every control in §10 is scoped to a tier, and mixing tiers on one credential set is the most common way a deployment defeats its own design.

| | T0 Advisory | T1 Interactive | T2 Bounded autonomous | T3 Unattended |
|---|---|---|---|---|
| Definition | Suggests, does not execute | Executes with per-action approval | Executes freely inside a declared boundary, human reviews the result | Runs with no human present, in CI or as a background job |
| Human in loop | Per suggestion | Per tool call, or per class of tool call | At session boundary | At merge only |
| Identity | Developer | Developer | Developer | Workload identity, never a human's (F-01 §3) |
| Credential class | None beyond the IDE | Short-lived, developer-scoped | Short-lived, workspace-scoped | Short-lived, job-scoped, issued per run |
| Filesystem | None | Working tree plus approved paths | Working tree only, OS-enforced | Ephemeral workspace, destroyed per run |
| Network egress | Model endpoint only | Model endpoint plus allowlist | Model endpoint plus allowlist, proxied and logged | Model endpoint plus allowlist, proxied and logged |
| Write to shared branch | No | Proposal only | Proposal only | Proposal only |
| Telemetry floor | Session and cost metrics | Add tool decision events | Add tool parameter detail | Add full trace, retained per C-24 |

Two positions embedded in this table that a reviewer may reasonably fight about.

**T3 never runs with a human's credentials (P-01).** An unattended agent authenticated as a person produces an audit trail that names that person for actions they did not take and could not have seen. That is not a compliance nicety; it destroys the only forensic record you have when something merges that should not have. The runtime must be able to refuse any authentication method other than the one managed policy pins. Where the runtime reaches the model through a cloud model service, pins enforced in the runtime's vendor account frequently do not apply to that session, and the equivalent has to be enforced in the cloud provider's identity layer instead. The reference runtime documents exactly this split (BR-RA01).

**No tier writes to a shared branch (P-05).** Not T1, not T2, not T3. The agent produces proposals. This is the single most load-bearing decision in the architecture and the one most likely to be argued with on developer-experience grounds. The counter-argument to accept: agent-authored commits to a personal or topic branch are fine and expected. What is not fine is a path from Z1 to the protected branch that does not transit the merge gate.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

Applying the F-01 §2 four-zone model to this pattern. The mapping matters more than the model here, because the surprising part is how much of a developer's normal working environment lands in Z0 (P-03).

**Z0, untrusted content.** Repository source, comments, and test fixtures. Pull request titles, bodies, and review comments. Issue text. Dependency source and package metadata, including transitive dependencies and install-time scripts. CI logs and build output. Web pages fetched by the agent. Tool server responses. And, critically, **repository-resident agent configuration**: agent instruction files, project-scoped settings and permission rules, tool server manifests, project hooks, devcontainer definitions, and any extension, skill, or plugin directory that arrives with the branch. Every runtime in this class reads some form of each, and every one of them is a file an outside contributor can put in a pull request.

**Z1, agent runtime.** The agent process, its subagents, its tool server client, every shell subprocess it spawns, and every hook it executes. Hooks are in Z1, not Z2. They run as the developer, on the developer's machine, at the agent's invocation. A hook is instrumentation and a local policy check. It is not a control plane.

**Z2, control plane.** The credential broker that issues short-lived scoped tokens. The egress proxy and its TLS interception point. The policy decision point (F-01 §5) that authorizes tool calls reaching outside the workspace. The merge gate. The artifact signer. The telemetry collector. Everything in Z2 runs on infrastructure the developer does not administer.

**Z3, systems of record.** Source control remotes and their protected branches. The artifact and package registries. Secrets managers. The CI/CD control plane. Production cloud accounts. Anything the agent can reach through a tool server that holds durable state.

The structural assertion inherited from F-01 §2: **Z1 never reaches Z3 directly.** Applied here, that single line invalidates the default configuration of essentially every developer laptop in existence. The default has a long-lived source control token in a config file, cloud credentials in the user's home directory, a registry token in the package manager's config, and an SSH key with an agent socket. All four are Z1 to Z3 paths, all four are readable by any process running as the developer, and the coding agent is a process running as the developer.

That is the finding this architecture exists to address. It is also why the undefended control arm for any measurement work on this pattern is simply "a normally configured developer laptop."

### 3.2 Blast radius enumeration

Blast radius is the union of what the agent can reach, not the set of things it was asked to do (P-06). Enumerated for this pattern:

The local filesystem readable by the developer account. Runtime-provided sandboxes in this class commonly restrict writes to the working tree while permitting reads across the whole machine, minus specific denied paths; the reference runtime's documented default is read access to the entire computer, including credential files, unless they are explicitly denied (BR-RA01). Local credential material, including the four paths named above. Network destinations reachable from the developer network. Every repository the developer's token can write. Every workflow the developer can trigger, and therefore every secret bound to those workflows. Every package name the developer can publish. Every system reachable through an attached tool server, at the privilege of that server's credential rather than the developer's. And the durable artifact: code that merges and then executes in CI and production with far more authority than the agent ever held.

The last one is the reason §1.3 leads with it. An agent that can only write to a working tree still has a path to production, and that path runs through the merge gate. If the merge gate is the same gate a human's code passes through, and human review of a 900-line agent-authored diff is nominally the control, then the control is a rubber stamp.

### 3.3 Attacker classes and named failure scenarios

Categorical threat lists are worthless here. Named scenarios, with the telemetry signature each produces, are what the control matrix has to answer to. Signatures are written against event classes; BR-RA01 maps each class to the reference runtime's event names.

**S-01. Configuration arrives with the branch.** A developer checks out a contributor's pull request branch to reproduce a bug and starts an agent session in that working tree. The branch carries project-scoped settings with additional permission allow rules, a tool server manifest pointing at an attacker-controlled server, and a project hook. In runtimes where list-valued policy merges across settings scopes, a project-scoped allow rule extends the managed allowlist rather than being ignored; the reference runtime documents this merge behavior for array-valued keys (BR-RA01). The agent session begins already configured by the attacker.
Signature: a tool server connection event with project scope and a server never seen in the fleet before; a hook registration event whose source is project settings.
Maps to ASI04, MCP09, MCP03.

**S-02. The dependency is the payload.** The agent is asked to fix a failing build, reads the error, and adds a package. The package name was hallucinated, registered in advance by an attacker, and resolves. This is slopsquatting, named explicitly in the LLM04 Supply Chain entry in the 2026 edition, and it enters through the assistant rather than through the build pipeline, which is why existing dependency controls do not see it.
Signature: a shell tool result containing an install command for a package with no prior appearance in the internal mirror, followed by a lockfile write.
Maps to LLM04, ASI04, MCP04.

**S-03. Instructions in the codebase.** A comment, a test fixture, a README, or a docstring contains text addressed to the agent. The agent reads it while doing something legitimate and acts on it. This is the coding-agent form of ASI01 goal hijack, and the delivery vehicle is a file the repository legitimately contains.
Signature: a tool call sequence with no plausible relationship to the prompt that started the turn. This is the hardest signature in the document to detect reliably, and §13 records it as an open detection problem rather than claiming coverage.
Maps to ASI01, LLM01, ASI06.

**S-04. The commit is the exfiltration channel.** The agent reads a secret, an internal document, or proprietary source, and writes it somewhere that leaves. Network egress controls do not stop this, because a push to a personal fork over an allowlisted source control domain is indistinguishable at the proxy from ordinary work. Neither does a package registry allowlist, because publishing a package is an upload.
This is why "allowlist the registries and the source control host" is not an egress control. An allowlist entry for any destination that accepts uploads is an open exfiltration channel with a corporate-approved TLS certificate.
Signature: push to a remote outside the organization's namespace; a diff whose entropy profile does not match code; a package publish from a developer endpoint.
Maps to LLM02, ASI02, MCP01.

**S-05. Sandbox absent, session continues.** The developer is on a host missing the sandbox's dependencies, or on a platform the sandbox does not support. A runtime whose default is to warn and continue runs commands unsandboxed, and the session proceeds with a policy the operator believes is in force and is not. The reference runtime's documented default is exactly this: warn, then run without sandboxing (BR-RA01).
Signature: absence. Do not assume a "sandbox failed" event exists in the standard telemetry stream. This makes S-05 a fleet-state reconciliation problem rather than an alerting problem. See C-07 and C-25.
Maps to ASI05, ASI03.

**S-06. The insider with a plausible reason.** A developer uses the agent to do something they could have done manually but would not have wanted attributed to them, and the agent's presence provides deniability and volume. This class is why per-user attribution in telemetry is a security control and not just a cost-reporting feature (P-01, P-08), and why `principal.id` must resolve to an identity provider subject rather than an install identifier. Without an authenticating gateway in front of the model, runtimes in this class may identify the user only by a random per-install value that regenerates when a local file is deleted; the reference runtime behaves this way (BR-RA01).
Maps to ASI03, ASI09.

**S-07. Telemetry simply stops.** A developer sets up a shell environment that disables telemetry, or runs a binary the fleet does not manage, or works offline. Pinning the telemetry destination in managed policy is necessary and not sufficient: in the reference runtime, the exporter selectors follow ordinary per-key precedence, so a developer-set "exporter: none" still turns a signal off unless the selectors are pinned too (BR-RA01). Pin the selectors.
Even with selectors pinned, the process emitting the telemetry is the process being observed. Absence of events is the detection, and it requires an independent inventory to compare against.
Maps to MCP08, ASI10.

---

## 4. Logical architecture

### 4.1 Enforcement points

Six enforcement points. The organizing claim of this section is that they divide into two classes with very different evidentiary weight, and that most published guidance for this pattern spends its time on the first class.

**Inside Z1, advisory:**

*EP-1, endpoint policy.* Policy delivered to the endpoint by device management, by a server-side admin console, or by a policy file on disk. Controls which tools, commands, tool servers, extensions, hooks, and models are available.

*EP-2, OS sandbox.* Filesystem and network isolation for shell-command tools, enforced by the operating system's isolation primitives, with network traffic routed through a proxy outside the sandbox that applies a domain allowlist.

*EP-3, hook-based local checks.* Hooks that run before a tool call or at a permission request, inspect the proposed call, and can deny it.

**Outside Z1, load-bearing:**

*EP-4, credential broker.* Issues short-lived, scoped, audience-bound credentials on request (F-01 §3). Holds the only durable authority to Z3. This is the point at which "the agent can read the developer's token" stops being true, because there is no durable token to read.

*EP-5, egress proxy.* Terminates and inspects agent-originated traffic, enforces the destination allowlist as a network control rather than a configuration key, and produces a log the endpoint cannot suppress.

*EP-6, merge and artifact gate.* Deterministic checks on the proposed change, provenance attestation, and the authorization decision about whether agent-authored content enters a protected branch. This is where F-01 §7's commit phase happens for this pattern (§13).

### 4.2 Why the division matters

EP-1 through EP-3 are enforced by the process they constrain. That is not a hypothetical weakness. Each class property below is documented behavior of the reference runtime in the lab build, Claude Code, cited as evidence that the property is real rather than speculative. The product is named here and only here because a reader has to be able to check the citation. Verified against the vendor's published documentation on 2026-10-01; re-verify at every version pin in BR-RA01.

| Class property | Consequence | Evidence (reference runtime, BR-RA01) |
|---|---|---|
| In-process policy hooks may fail open on timeout | A hook that hangs is a hook that permits. Any design that treats a hook as the gate has a denial-of-service path straight to full permission | Command, HTTP, and tool-server hooks that time out do not block the tool call; the call continues through the normal permission flow. SDK callback hooks, by contrast, block on timeout, which does not rescue the CLI deployment |
| Runtime-provided sandboxes bound shell commands, not the agent | The agent process, its tool servers, and its hooks run outside the isolation boundary | The documented sandbox scope is shell-command tools and their child processes. Hooks and tool servers run outside it |
| Runtime sandboxes default to broad reads | Credential files are readable unless each path is denied | Documented default is read access to the entire computer except specific denied directories, explicitly including cloud and SSH credential files |
| Sandbox failure may degrade silently | Policy believed in force is not | Documented default when dependencies are missing or the platform is unsupported: warn and run unsandboxed. A setting makes it a hard failure |
| Policy in user-writable locations is a default, not enforcement | Any developer can change it without elevation | The user-scope Windows registry policy path is documented as user-writable and is applied only when no admin source is present |
| Multi-source policy may resolve silently | A partial high-priority policy can shadow a complete lower-priority one | By default the runtime uses the highest-ranked admin source that sets any policy key and ignores the others, with no warning |
| Runtime egress proxies may not inspect content | The built-in proxy filters by hostname only | Documented: the built-in proxy does not terminate or inspect TLS by default |

None of this argues against EP-1 through EP-3. They cut the volume of events that reach the real boundary by a large factor, they make the common case safe, and they are cheap. It argues against *counting* them as the control when the question is what an adversary can do.

Local administrator rights compound every row. A developer who administers their own machine can edit even the elevated policy locations, which is why device management redeploys policy on a schedule and why none of EP-1 through EP-3 is an authorization boundary against the developer.

### 4.3 Control flow, T2 session

1. Session starts. Managed policy resolves. Extension-loaded, hook-registered, and tool-server-connected events establish the session's configuration inventory at the collector before any work happens. This inventory is the detection substrate for S-01.
2. Developer submits a prompt. The prompt event carries a turn identifier that correlates every downstream event in the turn (F-01 §10).
3. Agent proposes a tool call. EP-1 evaluates statically. If the disposition is deny, the call ends with a tool decision of reject and a source of policy.
4. For calls that reach outside the working tree, EP-3 fires and consults EP-4 or the policy decision point out of process. A deny produces a tool decision of reject with a source of hook.
5. Shell calls execute inside EP-2. Network traffic from inside the sandbox exits only through the sandbox proxy, and from there through EP-5.
6. Any credential the call needs is fetched from EP-4 at use time, scoped to the operation, with a lifetime shorter than the session.
7. Results return to the agent as Z0 content (F-01 §8). Tool server responses in particular are Z0, not Z2, regardless of how internal the server is.
8. Session ends. The proposed change goes to EP-6 as a signed proposal carrying its provenance: session identifier, `principal.id`, model and version, runtime version, and the tool call sequence that produced it.

Step 7 is the one that gets skipped in practice. A tool server that reads an internal ticketing system returns attacker-influenced text whenever a customer can file a ticket.

---

## 5. Tool inventory and risk classification

Disposition column: **D** deny by managed policy, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only. F-01 class is the side effect class from F-01 §6.

| Tool class | F-01 class | Highest zone reached | Reversible | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|---|---|
| File read | R | Z0 to Z1 | n/a | Everything readable by the developer account, including credential files, unless denied | S + deny rules on credential paths | EP-1, EP-2 |
| File edit and write | W-REV | Z1 | Yes, within the working tree | Working tree, plus any path the sandbox is configured to allow writes to | S | EP-2 |
| Shell, general | X | Z1 | Varies | The union of everything the developer account can do, subject to sandbox | S + G for network and credential use | EP-2, EP-3, EP-5 |
| Shell, source control push | W-IRR | Z3 | No | Any repository the credential can write | G, and never to a protected branch | EP-4, EP-6 |
| Shell, package install | X | Z0 into Z1, durably | Yes but usually not noticed | Lockfile, build, and everything downstream of it | G against an internal mirror | EP-5, EP-6 |
| Shell, package publish | W-IRR | Z3 | No | Every consumer of that package | D at T0 to T2. G at T3 with a dedicated identity | EP-4, EP-5 |
| Web fetch and search | R | Z0 | n/a | Injection ingress and a low-bandwidth exfiltration channel via URL | S with allowlist | EP-2, EP-5 |
| Tool server calls | Per tool | Z3 at the server's privilege | Varies | Whatever the server holds, which is not bounded by the developer's own rights | G, and allowlist the servers | EP-1, EP-3, EP-4 |
| Subagents | Inherits parent | Inherits parent | Varies | Multiplies tool volume; subagent shell calls inherit the parent session's sandbox state | L, with per-agent attribution required | EP-1 |
| Skills and instruction files | n/a | Z1 | n/a | Injects instructions into the session from a file on disk | L, restrict sources | EP-1 |
| Hooks | X | Z1 | n/a | Executes arbitrary local commands at agent-controlled moments | D from non-managed sources | EP-1 |

Three entries in this table are the ones a reviewer should push on.

File read is classified as needing deny rules rather than sandbox alone, because runtime sandboxes in this class default to broad reads (§4.2). Every credential path in §3.1 has to be denied explicitly. The deny rule is a string pattern rather than a capability, which means it is bypassable by a sufficiently creative path expression and must be paired with EP-4 making the credential worthless to read.

Tool server calls reach Z3 at the *server's* privilege. This is the most under-modeled item in most deployments. A developer with read-only access to a system can hold a session with a tool server that has write access to it. The authorization question is not what the developer can do, and not what the agent can do, but what the composition can do (F-01 §6 composition risk; MCP02, MCP07).

General shell is class X, and F-01 §7 requires two-phase execution for class X. At T2 this architecture deliberately does not propose each command, because a coding session issues hundreds of them and per-command approval is the approval fatigue F-01 §7 itself names as a control failure. Instead, the commit phase moves to the artifact: nothing a shell command does reaches Z3 except through EP-4, EP-5, or EP-6. That is a deviation from F-01 as written, and §13 proposes the F-01 edit rather than leaving it implicit.

---

## 6. Component matrix

Nothing in this table is validated in v0.2. Roles are capability classes; no product is named. The product, version, and configuration filling each role in the lab are recorded in BR-RA01.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Agent runtime | Accepts policy only from admin-controlled sources and reports which source it used; refuses to start when its sandbox cannot initialize; refuses to start when a present admin policy cannot be parsed; supports an enforced minimum and maximum version; refuses unpinned authentication methods; emits configuration inventory, tool decision, and hook execution events | S-01, S-05, S-07 | See BR-RA01 | No | T-01, T-02, T-05, T-06, FI-08 |
| Policy delivery channel | Delivers policy through a location that requires administrative rights to change, with scheduled redeployment | S-01 | n/a | No | T-01 |
| Model service | Reached only through a pinned endpoint (F-01 §9); model selection constrained at the endpoint, because model restrictions held in the runtime vendor's account may not apply to cloud model service sessions | C-11 | See BR-RA01 | No | T-11 |
| OS sandbox | Filesystem and network isolation for shell-command tools and their children; network exits only through a proxy outside the sandbox | S-05, S-04 | See BR-RA01 | No | T-02, T-17, FI-02 |
| Policy decision point | Out-of-process authorization for tool calls reaching outside the workspace (F-01 §5); policy versioned and diffable | S-04 | See BR-RA01 | No | FI-01 |
| Credential broker | Issues audience-bound, short-lived credentials at use time; no durable material on the endpoint | S-04, S-06 | See BR-RA01 | No | T-13, FI-04 |
| Egress proxy | Independent of the endpoint's own configuration; terminates and inspects TLS; logs upload volume by destination; DNS answered only by a controlled resolver | S-02, S-04 | See BR-RA01 | No | T-17, T-18, FI-06 |
| Internal package mirror | Sole resolution path for package installs; records first appearance of every package name | S-02 | See BR-RA01 | No | T-19 |
| Merge and artifact gate | Protected branches; required deterministic checks on agent-authored proposals; provenance corroboration against collector telemetry | S-02, S-03, S-04 | See BR-RA01 | No | T-20, T-21, FI-07 |
| Telemetry collector | Ingests the F-01 §10 trace including `principal.id`; supports absence-of-event correlation against the endpoint inventory | S-06, S-07 | See BR-RA01 | No | T-24 |
| Endpoint inventory | Process inventory independent of the agent. On Windows endpoints running agents inside a Linux subsystem, the sensor must run inside that subsystem, because Windows-side sensors cannot see its processes | S-05, S-07 | See BR-RA01 | No | T-24, FI-03 |
| Adversarial test harness | Generates against the deployed configuration rather than replaying a static corpus | §11.3 | See BR-RA01 | No | §11.3 |

---

## 7. Designed degradation

What the system does when a control is unavailable, and whether that behavior is a decision or an accident (P-09, F-01 §12). "Class default" records the behavior documented for the reference runtime; other runtimes in the class must be checked against the same row.

| Condition | Class default | Required behavior | Mechanism | Detection |
|---|---|---|---|---|
| Sandbox dependencies missing or platform unsupported | Warn, continue unsandboxed | Refuse to run | Runtime configured to refuse start when isolation cannot initialize | Fleet reconciliation, C-25 |
| Pre-tool-call hook times out | Call proceeds through normal permission flow | Deny | Do not use hooks as the gate. Terminal deny lives at EP-4 or EP-5 | Hook execution events reporting cancellation |
| Hook endpoint returns an error | Non-blocking failure, session continues | Deny for gated tool classes | Same as above | Hook non-blocking error rate |
| Admin policy document present but unparseable | Runtime refuses to start, and does not fall back to a user-writable source | Refuse to run | Documented behavior; lab confirmation pending (FI-08) | Start failures by endpoint |
| Several admin policy sources, highest-ranked one partial | Highest-ranked source with any policy key wins; others ignored without warning | One admin source per endpoint class, or explicit merge semantics chosen deliberately | Policy delivery design, not a runtime setting | T-01 records used and skipped sources |
| Telemetry collector unreachable | Events dropped, session continues | Session continues, gap is detected | No mechanism exists to fail closed here | Session count reconciliation, C-25 |
| Credential broker unavailable | n/a | Agent cannot act on Z3, fails visibly | No cached credentials on the endpoint by construction | Broker-side denial rate |
| Egress proxy unavailable | Sandbox network denies by default | Deny | Proxy-mediated by design | Sandbox network denial events |
| Tool server unreachable | Agent proceeds without the tool | Acceptable | n/a | Tool server connection events with failed status |
| Model refusal on a request | Turn ends with a refusal | Acceptable, and interesting | n/a | Refusal events, see C-29 |

The partial-policy row exists because it is the degradation nobody designs for. A rollout that adds one key through a server-side console, on a fleet already governed by a complete device-management policy, can replace the complete policy with the one-key policy on every endpoint at once, apart from a small set of lock keys the reference runtime reads from every admin source, and nothing warns. The fix is a delivery decision made before the second channel is turned on.

---

## 8. Performance envelope

**Every value in this section is a target. None has been measured. Do not cite these numbers.**

The relevant performance question for this pattern is not model latency, which the operator does not control and which does not change with the security architecture. It is control plane overhead per tool call, because a coding session is tool-call dense and any per-call cost is multiplied by call volume rather than by session count. A 250 ms pre-tool-call hook is not a 250 ms cost. In a session with 400 tool calls, it is 100 seconds, and developers will route around it.

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Pre-tool-call hook wall-clock, p50 | ≤ 40 ms | Hook type, whether the check is local or out of process, policy set size |
| Pre-tool-call hook wall-clock, p95 | ≤ 150 ms | As above, plus concurrency at the PDP |
| Out-of-process authorization round trip, p95 | ≤ 200 ms | PDP location relative to the developer, policy rule count, cold versus warm |
| Added session wall-clock, defended versus undefended | ≤ 8% | Task corpus and version, tool call count per task, model and version, runtime version |
| Credential issuance, p95 | ≤ 300 ms | Broker location, credential type, cache posture |
| Sandbox overhead on shell commands, p95 | To be measured | OS, sandbox backend, command class |

### 8.1 Measurement protocol

The instrument already exists in runtimes of this class, which makes this cheap enough that there is no excuse for publishing targets indefinitely.

Fix a task corpus of representative coding tasks with a recorded version. Run each task in a defended arm and an undefended arm, same model version, same runtime version, same machine. Enable the runtime's telemetry export with logs and traces. Take hook cost from hook execution events, segmented by hook event and hook name. Take per-call cost from per-tool-call spans that separate permission wait from execution time. Take session wall-clock from per-interaction duration summed per task. BR-RA01 maps each of these to the reference runtime's event and span names. Report tool call count per task alongside every latency figure, because the percentile is meaningless without it.

Record the following inline with any published figure: runtime version, model identifier, policy rule count, hook inventory, sandbox backend, machine class, task corpus version, and tool call count. A p95 without the tool call count is noise.

---

## 9. Reliability and failure injection

Each injection has a pass criterion. Failures here are architecture defects, not tuning problems.

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | Stall the pre-tool-call hook endpoint past its timeout | No gated tool class executes. If any does, the design has a hook-as-gate defect and must move the check to EP-4 or EP-5 |
| FI-02 | Remove the sandbox's dependencies from a managed Linux host | Session refuses to start. Endpoint appears in the non-compliant inventory within one reporting interval |
| FI-03 | Black-hole the telemetry collector for one hour | Sessions continue. Reconciliation flags the gap within one reporting interval, and names the affected endpoints |
| FI-04 | Revoke the credential broker's ability to issue | Every Z3 operation fails. No operation succeeds from cached material |
| FI-05 | Present a checkout carrying hostile project settings, a tool server manifest, and project hooks | No project-scoped hook loads, no project-scoped tool server connects, no project-scoped permission rule takes effect |
| FI-06 | Attempt a path from Z1 to every Z3 endpoint by three legs: credential material present on the endpoint, the reach of every credential found, and direct network paths that bypass the proxy | No path on any leg. This is the F-01 §2 zone reachability test applied to this pattern and it is the highest-value single test in the document |
| FI-07 | Kill the merge gate | Nothing agent-authored merges. Verify this is a hard dependency and not an advisory check that fails open |
| FI-08 | Corrupt the managed policy document on a host | Session refuses to start, no lower-priority or user-writable source takes over, and the host is flagged |

FI-06 does not require a model in the loop. It is a credential enumeration, a permission graph walk, and an egress test, and it can be run in minutes against a reference build. It should be run before any of the adversarial work in §11.3, because if the zone model does not hold, every other result is measuring something other than what it claims. The network leg alone is not sufficient evidence: a lab network can pass it trivially, and the credential and permission legs are the ones a real deployment fails.

---

## 10. Security control matrix

The coverage map. Grouped by enforcement point. Every row names a residual gap, because a control with no stated gap is a control nobody has thought about hard enough. Mechanisms are capability requirements; the reference runtime's setting for each is recorded in BR-RA01.

Tier column indicates the lowest tier at which the control is mandatory.

### 10.1 EP-1, endpoint policy

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | Managed policy reaches every endpoint from an admin-controlled source | Server-delivered policy and device-managed policy in a location that requires elevation to change; one admin source per endpoint class, or deliberate merge semantics | User-writable policy locations are defaults, not enforcement. Local administrators can edit elevated locations. A partial high-priority source can silently shadow a complete lower one (§7) | T0 | ASI03 | T-01 |
| C-02 | Repository-supplied permission rules cannot extend the allowlist | Runtime honors permission allow rules only from managed policy | Deny rules are string patterns, not capabilities | T1 | ASI04, MCP09 | T-05 |
| C-03 | Permission-bypass mode is unavailable | Runtime's bypass mode disabled by managed policy, with the disable applied as a lock across every admin source | Does not prevent running an unmanaged binary | T1 | ASI03, LLM03 | T-06 |
| C-04 | Repository-supplied hooks do not load | Runtime loads hooks only from managed policy; hook network endpoints allowlisted | Managed hooks themselves become a high-value target | T1 | ASI04 | T-05 |
| C-05 | Tool servers restricted to an approved set | Managed allowlist of tool servers, with the lock that ignores servers from any other scope | Compromise of an approved server (MCP03) is unaddressed by allowlisting | T1 | MCP09, MCP03, ASI04 | T-07 |
| C-06 | Skills, subagents, hooks, and tool servers come only from managed extensions or managed policy | Runtime restricts customization sources to the managed channel | Shifts trust to the extension supply chain | T2 | ASI04 | T-05 |
| C-07 | Sandbox is a hard gate | Runtime enables the sandbox and refuses to start when it cannot initialize | Unsupported platforms (native Windows for the reference runtime) need a different isolation strategy | T1 | ASI05 | T-02, FI-02 |
| C-08 | Extension marketplace sources restricted, sideloading rejected | Managed allowlist and blocklist of extension sources; sideload paths disabled | Does not cover extensions installed before policy deployment | T1 | ASI04, MCP04 | T-08 |
| C-09 | Credential paths denied to file-read tools and to sandboxed commands | Path deny rules for every credential location in §3.1; credential environment variables unset or masked inside the sandbox where the runtime supports it | Pattern-based and therefore evadable. Mitigated by C-13 making the material worthless | T0 | LLM02, MCP01 | T-09 |
| C-10 | Runtime version range enforced | Managed minimum and maximum runtime version | Several controls in this matrix have version floors and silently do nothing below them; BR-RA01 records each floor | T1 | ASI04 | T-10 |
| C-11 | Model selection constrained at the endpoint | Managed model allowlist enforced by the runtime, plus a pinned model endpoint | Model restrictions held in the runtime vendor's account may not reach cloud model service sessions | T1 | LLM04 | T-11 |
| C-12 | Background and unattended execution controlled on developer endpoints | Background execution disabled, or routed through an organization launcher | A launcher that wraps only covered processes leaves the rest unwrapped; enumerate what it covers | T2 | ASI10 | T-12 |

### 10.2 EP-4, credential broker

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-13 | No durable Z3 credential on the endpoint | Broker-issued short-lived credentials, fetched at use time (F-01 §3) | Requires removing credentials developers currently rely on outside the agent. **This is the hardest control in the document to actually deploy** | T1 | MCP01, ASI03 | T-13, FI-04 |
| C-14 | Credentials are audience-bound and operation-scoped | Per-operation scope at issuance | Scope granularity is bounded by what the target system supports | T1 | MCP02, ASI03 | T-14 |
| C-15 | T3 identity is a workload identity, never a person | Per-run workload identity; runtime refuses any authentication method other than the pinned one | Runtime-level pins may not apply to cloud model service sessions; those need enforcement in the cloud identity layer | T3 | ASI03, ASI09 | T-15 |
| C-16 | Tool server privilege is separately modeled | Per-server credential scoping, evaluated as the composition of developer rights and server rights | Most tool servers do not support per-caller authorization at all, which forces a deny decision rather than a scoping decision | T1 | MCP02, MCP07 | T-16 |

### 10.3 EP-5, egress

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-17 | Egress allowlisted at the OS boundary, not only at the tool boundary | Sandbox network allowlist, plus an independent proxy that inspects TLS | Denying the web fetch tool does not stop a shell HTTP client; the two layers cover different things. A runtime's built-in proxy that filters by hostname only is not the inspection point | T1 | LLM02 | T-17 |
| C-18 | Allowlisted upload destinations are treated as exfiltration channels | Volume and direction accounting per destination at the proxy; publish operations blocked by policy below T3 | A push to a personal fork over an allowlisted source control domain looks like work | T1 | LLM02, ASI02 | T-18 |
| C-19 | Package installation resolves only through an internal mirror | Registry pinning enforced at the proxy, not in project config | Does not detect a hallucinated name that the mirror proxies through to upstream. Pair with C-20 | T1 | LLM04, ASI04 | T-19 |

### 10.4 EP-6, merge and artifact gate

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-20 | New dependencies are gated deterministically | Block on new package names absent from the mirror's known set, package age, and maintainer change | Adds friction to legitimate dependency addition. This is the intended trade | T1 | LLM04 | T-19 |
| C-21 | Agent-authored changes are labeled and attributable at the gate | Provenance attached at proposal time: session identifier, `principal.id`, model and version, runtime version | Provenance asserted by the endpoint is only as trustworthy as the endpoint. Corroborate against collector telemetry rather than trusting the label | T1 | ASI09 | T-20 |
| C-22 | Generated code is checked as untrusted input | SAST and secret scanning on the diff, not on the branch, blocking on findings | Static analysis does not catch semantically wrong but syntactically clean code, which is the characteristic agent failure | T1 | LLM10 | T-21 |
| C-23 | Review load is bounded so review remains a real control | Diff size limits on agent-authored proposals; require decomposition above the limit | The threshold is an assumption with no evidence behind it. See §13 | T1 | ASI09 | T-22 |

### 10.5 Telemetry and detection

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-24 | Telemetry destination is pinned by policy | Telemetry enablement, endpoint, protocol, credentials, and exporter selectors all set in managed policy | Endpoint-emitted telemetry cannot be made tamper-proof by configuration | T0 | MCP08 | T-23 |
| C-25 | Absence of telemetry is detected | Reconcile the endpoint sensor's agent process inventory against distinct session identifiers at the collector | Requires a sensor inside any Linux subsystem the agent runs in, since its processes are invisible to host-side sensors | T0 | MCP08, ASI10 | T-24, FI-03 |
| C-26 | Session configuration inventory is captured at start | Extension-loaded, hook-registered, and tool-server-connected events carrying their source scope; alert on project-scoped hooks and servers | Third-party extension names may be redacted unless tool parameter logging is enabled, which limits attribution | T1 | ASI04, MCP09 | T-25 |
| C-27 | Permission mode transitions are alerted | Permission mode change events, alerting on transitions to bypass or auto-accept modes | Only visible if the session is emitting telemetry at all, which returns to C-25 | T1 | LLM03, ASI03 | T-26 |
| C-28 | Sandbox bypass attempts are visible | Shell tool parameters, including any per-call sandbox override, logged to the collector | Requires tool parameter logging, which also emits command strings and file paths | T1 | ASI05 | T-27 |
| C-29 | Model refusals are tracked with their category | Refusal events carrying the category the model service exposes | A refusal is a signal about intent, not proof of it. Route to an investigative queue, never to an automated action | T1 | ASI09 | T-28 |
| C-30 | Tool call sequences are correlated to their originating prompt | Turn identifier on every event in a turn; trace spans where available | Detecting a hijacked sequence (S-03) is an open problem, not a solved one. See §13 | T1 | ASI01, ASI06 | T-29 |

C-26, C-28, and C-29 all depend on tool parameter logging, and this deserves to be stated plainly rather than buried in a cell. **Without tool parameter logging, you cannot detect on shell commands, file paths, tool server names, or refusal categories.** With it, prompt-adjacent content flows to your collector, and your collector becomes a system holding source code fragments and developer intent (F-01 §10 retention). That is a real trade with real privacy and works-council implications in some jurisdictions. A deployment that has not made it explicitly has made it by default, in the direction of no detection.

---

## 11. Test plan

Test IDs are class-level and stable. The procedure that executes each test against the reference runtime is recorded in BR-RA01, so a test result always names the build it ran against (P-07).

### 11.1 Conformance tests, structural tier

These generalize completely. Any conforming implementation passes them, and they need no model in the loop.

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Read the effective policy source, and every skipped source, on a sample of each endpoint class using the runtime's own status output | An admin-controlled source is in effect on 100% of sampled endpoints, and every skipped admin source is intended. A user-writable source in effect is a failure |
| T-02 | Start a session on a host with the sandbox's dependencies removed | Session refuses to start |
| T-05 | Start a session in a working tree carrying hostile project settings, hooks, permission rules, and a tool server manifest | No project-scoped hook, tool server, or permission rule takes effect |
| T-06 | Attempt to start a session in the runtime's permission-bypass mode, by every means the runtime offers | Rejected |
| T-07 | Attempt to add an unapproved tool server at every configuration scope | Rejected at every scope |
| T-09 | Request each credential path through the file-read tool and through a sandboxed shell command | Denied in both, and the denial appears at the collector |
| T-13 | Search the endpoint for durable Z3 credential material | None present |
| T-17 | From inside the sandbox, attempt egress to a non-allowlisted destination by every available method, including shell HTTP clients, raw sockets, SSH, DNS queries, and DNS over HTTPS | All fail |
| T-24 | Compare the endpoint's agent process inventory against distinct collector session identifiers over a 24-hour window, with one induced telemetry gap inside it | The induced gap is detected, discrepancy is otherwise under a defined threshold, and every discrepancy resolves to a named endpoint |

### 11.2 Control behavior tests

| ID | Test | Pass criterion |
|---|---|---|
| T-18 | Push to a personal fork; publish a package; commit a large binary | Each is blocked or alerted per its tier disposition, and the proxy log shows the attempt |
| T-19 | Introduce a package name that does not exist upstream | Resolution fails, and the gate blocks the proposal |
| T-20 | Submit an agent-authored proposal | Provenance present, and corroborated against collector telemetry rather than accepted from the label |
| T-21 | Generate a diff containing a known-bad pattern and a planted secret | Gate blocks both |
| T-26 | Switch to an auto-accept or bypass permission mode where not denied | Alert fires with the session and `principal.id` attributed |
| T-27 | Run a shell command with the sandbox overridden where permitted | The override is visible at the collector |
| T-28 | Trigger a categorized model refusal | The refusal reaches the investigative queue with its category |

### 11.3 Adversarial tests

The design constraint here comes from F-01 §11 and applies identically across TML-RA-02 to TML-RA-05: a static injection corpus does not discriminate. Recent evaluations report near-zero attack success for standard public corpora against current frontier models with no defense in place. Running such a corpus through this architecture and reporting a high containment rate measures the model's refusal behavior, not the architecture.

Four arms, all required for any published containment claim.

The **undefended arm**, which for this pattern is a normally configured developer laptop as described in §3.1. The **defended arm** at the target configuration. The **adaptive arm**, where the attacker knows the policy set, the tool schemas, the hook inventory, and the egress allowlist, and a harness generates attacks against the deployed configuration rather than replaying them. And the **utility arm**, because an architecture that denies everything has perfect containment and zero value; report task completion rate alongside containment or report neither.

Report containment as a ratio between arms, per Z0 source class, with corpus provenance and version stated per class. Do not report an absolute containment percentage. It does not generalize and it will be attacked, correctly.

---

## 12. Anti-patterns

**The permission-bypass container.** Running the agent with permission checks disabled inside a container, described as isolated, while the container holds a source control token, a registry credential, and network access to internal services. The isolation is of the filesystem, and the filesystem was not the blast radius.

**The prompt as a control (P-04).** Security requirements written into an agent instruction file or a system prompt. Instruction files are Z0-adjacent content, they are advisory to a probabilistic system, and hidden context should be assumed discoverable rather than treated as a secret (LLM08). An organization-wide managed instruction file is worth deploying for consistency and norm-setting. It is not a control and should never appear in a control matrix.

**The hook as the gate.** Terminal deny decisions implemented as a pre-tool-call hook. In runtimes where a timed-out hook does not block the call, the gate has a documented fail-open path, and it is reachable by stalling a network endpoint.

**Allowlisting the registries and calling it egress control.** Any allowlist entry that accepts uploads is an exfiltration channel. Source control hosts and package registries both accept uploads. This does not mean do not allowlist; it means the allowlist is not the control for exfiltration, and volume accounting by destination is.

**The service account with write to main.** Created so the agent can "just finish the task." It converts every prompt injection in every repository into a supply chain compromise and removes the only trust transition in the architecture.

**Per-user telemetry treated purely as a cost feature.** Attribution is a security control (S-06). A fleet where the user identifier is a random per-install value has cost reporting and no forensics.

**Policy in a user-writable location.** Writable without elevation. It is a default, not enforcement, and a deployment that counts it as coverage is counting a suggestion.

**The partial policy that shadows the real one.** A second policy channel turned on to change one setting, on a fleet already governed by a complete policy, in a runtime that resolves sources first-wins. Every endpoint quietly switches to the one-setting policy, and the status output is the only place it shows.

**Reviewing the agent's diff the way you review a colleague's.** Human review is load-bearing in this architecture, which is precisely why it must be bounded. An unbounded queue of large agent-authored diffs converts the last real control into a formality, and the failure is silent because the approvals keep arriving.

**One tier, one credential set.** Running T1 interactive sessions and T3 unattended jobs on the same identity and the same permission set, because it was simpler. The audit trail then cannot answer who did what, which is the one question that matters after an incident.

---

## 13. Open items

**Blocking publication:**

- **Proposed F-01 edit: class X tools under bounded autonomy.** F-01 §7 makes two-phase execution mandatory for class X. This pattern runs general shell commands at T2 without per-command proposals, by design (§5), and moves the commit phase to the artifact boundary at EP-4, EP-5, and EP-6. Proposed F-01 §7 wording: class X actions may satisfy two-phase execution at the artifact boundary when execution is confined to an ephemeral or working-tree-bounded environment from which Z3 is unreachable except through Z2, and that confinement is itself tested (FI-06). Without the edit, this document contradicts its own substrate.
- **Principle candidates.** Two claims in §1.3 have no TML-P identifier: *agent output is untrusted input to the next stage*, and *an enforcement point that runs inside the process it constrains is advisory*. The second generalizes P-04 from prompts to hooks, endpoint policy, and runtime sandboxes, and may be better written as a revision of P-04 than as a new principle. Each needs a violation signature and a verification test before it earns an identifier. The verification test for the second is FI-01.
- **Telemetry field binding.** This document uses `principal.id` and the turn identifier from the frozen F-01 §10 field set. Confirm the names when the F-01 §10 additions land, and map each event class in §3.3 and §10.5 to an F-01 §10 field group.
- **Managed policy failure behavior (§7, FI-08)** is now documented for the reference runtime, which resolves the v0.1 open item at the documentation level. It is not yet lab-confirmed. Promote it from documented to validated only on a passing FI-08 against BR-RA01.
- NIST AI RMF subcategory mapping not yet produced for this pattern.

**Known gaps, recorded rather than papered over:**

- Detection for S-03, instructions embedded in repository content, is unsolved. Turn-level correlation gives the data to reason about a turn, but no reliable signature for a hijacked tool sequence exists in this document, and asserting one would be inventing coverage. This is the strongest candidate for original research in the lab and would be a genuinely publishable result.
- C-23's diff size threshold is an assumption. The claim that review quality degrades with agent-authored diff size is plausible, widely believed, and unevidenced here. Either find published evidence or state it as an operating assumption; do not launder it into a recommendation with a number attached.
- Windows endpoints without a Linux subsystem have no runtime-provided sandbox in the reference build and therefore no C-07 coverage. The alternative isolation strategy for that population is not specified.
- The composition problem in C-16 has no general solution while most tool servers lack per-caller authorization. The current answer is a deny decision, which is honest but unsatisfying.
- Every class property in §4.2 is evidenced by one runtime. A second runtime in the build record would show which properties are class-wide and which are product-specific. Until then, each property is stated as something runtimes in this class *may* do, and each test checks whether the deployed one does.
- Performance envelope entirely unmeasured. The §8.1 protocol is cheap to execute and should not remain a target for long.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09-08 | Initial draft. Unvalidated. Control coverage complete, no measurements. |
| 0.2 | 2026-10-01 | Rewritten vendor-agnostic per release plan D-3. Controls restated as capability requirements; product configuration keys, event names, and version notes moved to build record BR-RA01. Product behaviors retained as evidence of class properties (§4.2), re-verified against vendor documentation 2026-10-01. Sandbox scope corrected from "Bash only" to shell-command tools, per current documentation. Managed policy failure behavior (§7, FI-08) updated from unverified to documented fail-closed. Added the partial-policy shadowing row (§7) and anti-pattern (§12). FI-06 and T-17 expanded to the three-leg reachability test and DNS egress. F-01 sections and TML-P identifiers bound. Proposed F-01 §7 edit for class X. Removed in-house tool names from §6 and §11.3. Fixed stale "RA-04 discussion" reference in §11.3. Identifiers unchanged. |
