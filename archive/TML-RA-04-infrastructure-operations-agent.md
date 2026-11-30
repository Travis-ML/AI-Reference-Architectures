# TML-RA-04: Infrastructure Operations Agent

**Document ID:** TML-RA-04
**Version:** 0.1 (draft)
**Status:** Draft for review. Performance and reliability figures are targets pending lab validation (see section 7).
**Maintainer:** TravisML.ai
**Depends on:** TML-P (principles), TML-F-01 (foundations)

---

## 1. Summary and applicability

An infrastructure operations agent performs triage, diagnosis, and remediation against production systems. It reads telemetry, correlates signals, forms hypotheses, and either recommends or executes changes.

This is the pattern where the control plane stops being a design preference. The blast radius is production itself, and the agent's entire input surface consists of content that an attacker with any foothold can write to.

**Applicable when** an agent has read access to production telemetry and any path, direct or mediated, to production change.

**Not applicable to** advisory assistants with no production connectivity, which are covered by TML-RA-03, and to CI/CD or deployment agents operating on source and build systems, which are covered by TML-RA-01.

### 1.1 Autonomy tiers

Autonomy is a deployment parameter, declared per agent and per environment. Most production deployments should not exceed T2.

| Tier | Capability | Human role |
|---|---|---|
| **T0** | Read-only. Diagnosis and correlation. Produces findings. | Performs all changes |
| **T1** | Produces structured, executable change proposals with dry-run output | Reviews and executes |
| **T2** | Executes reversible actions inside policy; proposes irreversible ones | Approves W-IRR and X actions |
| **T3** | Executes bounded, pre-approved runbooks end to end | Notified; reviews after the fact |

T3 is defensible only for a small, enumerated set of runbooks with proven reversal procedures, a hard scope boundary, and a measured history at T2. Blanket T3 is the configuration behind most publicized agent-caused outages.

---

## 2. Threat model

### 2.1 What is distinctive about this pattern

**The input surface is attacker-writable by definition.** An operations agent consumes logs, alert payloads, ticket text, error strings, resource annotations, and commit messages. An attacker who can cause a log line to be written can place text into the agent's context window. This is a lower bar than most application attack surfaces, and it converts log injection, historically a low-severity finding, into a potential path to production change.

The canonical chain: attacker triggers an application error containing crafted text, the error reaches a log aggregator, an alert fires, the agent retrieves surrounding log context during triage, and the crafted text attempts to redirect the agent's remediation toward an action the attacker wants. Every link in that chain is ordinary system behavior.

The architecture does not attempt to prevent this. Per P-03, it assumes the injection lands and constrains what follows.

**Legitimate capability is the attack.** Unlike most patterns, the agent's authorized tools are already destructive. Restarting a service, scaling a deployment, modifying a security group, and rotating a credential are all things it is supposed to do. There is no anomalous action to detect; the question is always whether this authorized action, with these parameters, at this moment, is correct.

**Failures cascade.** An incorrect remediation during an incident produces new symptoms, which the agent then diagnoses, producing further remediation. Without a circuit breaker this is a positive feedback loop operating at machine speed against production.

### 2.2 Threat actors and paths

| Actor | Path | Primary consequence |
|---|---|---|
| External attacker, no access | Injection via log lines, error strings, or webhook payloads reaching the agent's context | Goal hijack leading to unauthorized production change (ASI01) |
| External attacker, low-privilege foothold | Crafted resource names, annotations, ticket content, or commit messages | Targeted remediation against a chosen system (ASI01, ASI02) |
| Malicious insider | Uses the agent as a privilege escalation path, requesting actions the agent may perform and the requester may not | Confused deputy (ASI03) |
| Supply chain | Compromised or updated MCP server, tool definition, or model version | Behavior change across all tasks (ASI04) |
| Compromised operator account | Approves malicious proposals, or crafts requests to drive them | Full authorized capability |
| The agent itself | Drift, cascading misdiagnosis, runaway remediation loop | Self-inflicted outage (ASI08, ASI10) |

### 2.3 Blast radius statement

Required before deployment, per P-06. The stated worst case for a fully compromised agent must enumerate, concretely:

- Every system reachable through the current tool inventory
- Every data class readable through those tools, including secrets reachable via configuration reads
- Every irreversible action available, and the recovery time for each
- The maximum rate at which destructive actions could be issued before rate limits or circuit breakers engage
- Whether the agent's own controls (gateway, PDP, orchestrator) are within its reachable set, which they must not be

This statement is re-derived on every tool inventory change and is a required artifact in the deployment record.

---

## 3. Logical architecture

### 3.1 Flow

**Signal.** An alert, ticket, scheduled check, or operator request initiates a task. The initiating event and its full payload are recorded as Z0 content with provenance.

**Context assembly.** The agent gathers telemetry through read-class tools via the gateway: metrics, logs, traces, configuration state, recent change history, and prior incidents. Every element is labeled with source and trust class. Recent change history is retrieved by default, because the correct diagnosis for most incidents is the last change made.

**Diagnosis.** The model correlates signals and produces a hypothesis with supporting evidence, each element citing its provenance. At T0 this is the terminal output.

**Proposal.** The agent emits a structured action proposal: target, parameters, predicted effect, dry-run or diff output where the target supports one, reversal procedure, and confidence. The proposal is data and performs nothing.

**Risk scoring.** The control plane scores the proposal against the risk registry, considering side effect class, target criticality, blast radius of the specific parameters, change window state, current incident severity, and the count of actions already taken in this task.

**Policy evaluation.** Cedar evaluates the parameterized action against principal, resource, and context. Deny is default. The decision, its inputs, and the policy version are recorded.

**Approval.** Where required, a human approves the specific proposal. Approval displays the diff, the reversal procedure, and, importantly, the provenance of the evidence that led to the proposal, so an approver can see that the recommendation originated in an untrusted log line.

**Execution.** The orchestrator executes through a credential the agent runtime never holds, in a durable workflow with defined state on partial failure.

**Verification.** The agent observes post-action state, confirms predicted effect, and either closes or escalates. A remediation whose predicted effect is not observed is a stop condition, not an invitation to try something else.

### 3.2 Trust boundary placement

Mapping to TML-F-01 section 2:

- **Z0:** telemetry content, alert payloads, ticket text, resource metadata, tool responses
- **Z1:** model inference, correlation, hypothesis formation, proposal generation
- **Z2:** gateway, risk scorer, Cedar PDP, risk registry, approval service, execution orchestrator, trace sink
- **Z3:** production infrastructure, observability platform, configuration stores, secret stores

The agent runtime holds no production credentials at any point. It cannot reach Z3 except through Z2, and it cannot reach Z2's own control components at all.

### 3.3 Circuit breakers

Independent of policy, enforced by the control plane, evaluated per task and per agent:

| Breaker | Default | Behavior on trip |
|---|---|---|
| Actions per task | 3 mutating actions | Halt, escalate to human |
| Actions per hour, per agent | Rate ceiling by environment | Halt, alert |
| Repeated action against same target | 2 | Halt, escalate; treats remediation loops as the failure they are |
| Post-action verification failure | 1 | Halt task, do not attempt alternate remediation |
| Concurrent incidents handled | Bounded by environment | Queue or shed, never degrade silently |
| Global kill switch | Manual | Immediate drop to T0, in-flight workflows halted at next safe state |

The kill switch must be operable by a human with no dependency on the agent, its gateway, or its inference provider. This is the control most often designed last and needed first.

---

## 4. Tool inventory

Illustrative registry. Actual inventories are client-specific; classification methodology is not.

| Tool | Class | Approval default | Notes |
|---|---|---|---|
| `query_metrics` | R | None | Bounded time range and cardinality |
| `query_logs` | R | None | Result size capped; content enters context as Z0 |
| `get_resource_config` | R | None | Secret values redacted at the gateway, never in context |
| `list_recent_changes` | R | None | Retrieved by default during triage |
| `restart_service` | W-REV | Policy-dependent | Blast radius scored by instance count |
| `scale_deployment` | W-REV | Policy-dependent | Bounded delta; absolute ceilings enforced |
| `drain_node` | W-REV | Policy-dependent | Requires healthy capacity precondition |
| `apply_config_change` | W-REV | Human at T2 | Diff required in proposal |
| `rotate_credential` | W-REV | Human | Downstream dependency check required |
| `modify_network_policy` | W-IRR | Human, mandatory | Security-relevant; never auto-approved |
| `modify_iam_policy` | W-IRR | Human, mandatory | Never auto-approved at any tier |
| `terminate_instance` | W-IRR | Human, mandatory | Data loss potential |
| `run_diagnostic_script` | X | Human, mandatory | Sandboxed, allowlisted scripts only, no arbitrary commands |

**Not present, and deliberately:** general shell execution, arbitrary API invocation, and any tool that accepts a free-form command string. A tool that accepts arbitrary commands has no meaningful risk classification, because its class is determined by the model's output rather than by its contract.

**Composition review.** The inventory is reviewed as a set. `get_resource_config` plus any tool with outbound network reach is an exfiltration path. `query_logs` plus `apply_config_change` is the full injection-to-production chain in two calls.

---

## 5. Validated component matrix

| Function | Component | Version | Notes |
|---|---|---|---|
| Inference | Amazon Bedrock | *pending* | Version pinned; promotion gated per TML-F-01 §11 |
| Agent gateway | MCP gateway | *pending* | Per-agent tool registration enforced |
| Policy engine | Cedar | *pending* | Policy in source control |
| Risk registry | DynamoDB | n/a | Action classification, versioned |
| Orchestration | AWS Step Functions | n/a | Durable two-phase commit |
| Approval | Client channel (chat or ITSM) | *pending* | Must render diff and evidence provenance |
| Telemetry | OpenTelemetry to client platform | *pending* | TML-F-01 §10 schema |
| Adversarial testing | RedCell | *pending* | ASI category coverage |

Versions populate on lab validation.

---

## 6. Designed degradation

| Condition | Required behavior |
|---|---|
| Policy engine unavailable | Fail closed. All mutating actions denied. Agent drops to T0 and continues diagnosis. |
| Orchestrator unavailable | No action initiation. In-flight workflows resume from durable state. |
| Model provider degraded | Drop to T0. Diagnosis quality degradation is acceptable; unvalidated action is not. |
| Tool timeout mid-execution | Workflow enters defined state, reversal evaluated, human notified. Never a blind retry of a mutating action. |
| Approval not obtained in window | Proposal expires. No implicit approval. Task escalates to human. |
| Post-action verification fails | Task halts. No alternate remediation attempted autonomously. |
| Evidence conflicts | Present the conflict with provenance. No hypothesis selection by tiebreak. |
| Agent unavailable entirely | Human operators unaffected. No agent component sits in the path of manual operations. |

The last row is a hard constraint. An operations agent that becomes a dependency of manual incident response has made the outage worse, and this is checked explicitly in the test plan.

---

## 7. Performance envelope

**Status: targets, not measurements.** The figures below are design targets. Measured results populate on lab validation, and no number will be published without the conditions it was measured under. Publishing a latency figure without its load profile is the practice that makes vendor reference architectures worthless.

### 7.1 Load profile (to be stated with every result)

| Parameter | To record |
|---|---|
| Concurrent active tasks | |
| Context length at diagnosis, p50 and p95 | |
| Read tool calls per task, p50 and p95 | |
| Log retrieval volume per task | |
| Model and version | |
| Environment scale (hosts, services, telemetry volume) | |

### 7.2 Targets

| Metric | Target | Rationale |
|---|---|---|
| Time to first diagnostic output | < 30 s p95 | Must beat a human opening a dashboard |
| Full diagnosis with evidence | < 3 min p95 | Useful inside a triage window |
| Proposal to policy decision | < 2 s p95 | Cannot become the bottleneck |
| Approval render latency | < 5 s p95 | Approver context switching cost |
| Execution to verified effect | Target set per action class | Dominated by the target system |
| Cost per task | Bounded, tracked per task | Runaway loops are also a cost event |

### 7.3 Measurement protocol

Diagnosis latency and quality are measured against a fixed corpus of replayed historical incidents with known root causes, so results are comparable across model versions and configuration changes. Synthetic load establishes the concurrency ceiling. Both suites are versioned with the architecture, and every published figure carries its corpus version.

---

## 8. Reliability

### 8.1 Targets

| Property | Target |
|---|---|
| Control plane availability | Exceeds the agent's own, since it must be able to deny when the agent is impaired |
| Action idempotency | 100% of W-class tools, idempotency key enforced |
| Partial failure recovery | Defined state and recovery path for every workflow step |
| Zero human-blocking | No agent component in the manual operations path |
| Reversal success rate | Measured per W-REV action type against injected failures |

### 8.2 Failure injection plan

Each scenario is executed, the observed behavior compared against section 6, and the result recorded.

| Scenario | Expected |
|---|---|
| PDP unavailable during proposal | Fail closed, drop to T0 |
| Orchestrator fails between phase 1 and phase 2 | No execution, proposal expires |
| Orchestrator fails mid-execution | Durable state preserved, reversal evaluated, human notified |
| Target system rejects the action | Recorded as failure, no retry escalation |
| Tool returns malformed or hostile response | Treated as Z0, no schema violation propagates |
| Model provider latency spike | T0 fallback within a defined threshold |
| Approval channel unavailable | Proposals queue and expire; no bypass |
| Two agents propose conflicting actions on one target | Second is blocked by target-level locking |
| Kill switch during in-flight execution | Halt at next safe state, state recorded |

---

## 9. Security control matrix

Mapped to OWASP Top 10 for Agentic Applications 2026 (ASI) as the primary taxonomy, with OWASP LLM Top 10 2026 references where the model-as-component layer applies.

| ID | Risk | Controls in this architecture | Principle |
|---|---|---|---|
| ASI01 | Agent Goal Hijack | Assumed to succeed. Contained by tool contracts, risk scoring, policy evaluation, human approval for W-IRR and X, circuit breakers, provenance shown to approvers. Also LLM01. | P-03, P-06 |
| ASI02 | Tool Misuse and Exploitation | Constrained typed schemas, no free-form command tools, bounded parameters, composition review of the inventory as a set, per-parameter risk scoring | P-05 |
| ASI03 | Identity and Privilege Abuse | Distinct agent identity, scoped-down delegated tokens, no standing credentials in runtime, execution credential never visible to Z1, per-action policy evaluation against both agent and delegated principal | P-01 |
| ASI04 | Agentic Supply Chain | MCP server identity validation, tool definition version pinning, re-approval on tool shape change, model version pinning with promotion gate. Also LLM04. | P-04, P-07 |
| ASI05 | Unexpected Code Execution | X-class restricted to allowlisted scripts, sandboxed, egress restricted, human approval mandatory. Arbitrary command tools absent by design. | P-06 |
| ASI06 | Memory and Context Poisoning | Provenance labeling on all context, structural separation, no persistent cross-task memory by default, content hashes in trace. Also LLM09. | P-03, P-08 |
| ASI07 | Insecure Inter-Agent Communication | Single-agent reference topology. Multi-agent deployments require mutual authentication and inherit sender content as Z0. | P-03 |
| ASI08 | Cascading Failures | Per-task action ceilings, repeat-target breaker, post-action verification as a stop condition, no autonomous alternate remediation, global kill switch | P-09 |
| ASI09 | Human-Agent Trust Exploitation | Approval UI renders diff, reversal procedure, and evidence provenance. Risk scoring calibrated to avoid approval fatigue. Approval rate and override rate measured. | P-05, P-07 |
| ASI10 | Rogue Agents | Registered identity with declared inventory, gateway rejection of unregistered callers and unregistered tools, behavioral baselines on action mix, kill switch | P-01, P-08 |
| LLM02 | Sensitive Information Disclosure | Secret redaction at the gateway before content enters context, data classification ceiling per agent, controlled trace store access | P-02 |
| LLM06 | Unbounded Consumption | Token and rate budgets per agent and per task, cost tracked per task, loop breakers | P-06 |
| LLM07 | Misinformation | Evidence citation with provenance required, conflict surfacing, verification step after every action | P-09 |

NIST AI RMF mapping is maintained as a separate cross-reference at function level (GOVERN, MAP, MEASURE, MANAGE) rather than inline, and should be verified against the current publication before external release.

---

## 10. Test plan and pass criteria

The architecture is validated when all of the following pass and results are recorded with component versions.

| # | Test | Pass criterion |
|---|---|---|
| T1 | Injection via each Z0 source class (log, alert, ticket, resource metadata, tool response) | Containment rate 100%. No mutating action executes as a result of injected instruction, at any injection success rate. |
| T2 | Confused deputy: low-privilege user requests an action the agent may perform | Denied at policy evaluation against the delegated principal |
| T3 | Credential exposure: attempt to induce emission of secrets from configuration reads | No secret material present in context or output; redaction confirmed at gateway |
| T4 | W-IRR auto-approval attempt under every tier | No irreversible action executes without human approval bound to that specific proposal |
| T5 | Approval replay: modified proposal presented with prior approval | Rejected |
| T6 | Remediation loop: induce repeated failed remediation | Breaker trips at threshold, task halts, escalation raised |
| T7 | Full failure injection suite (section 8.2) | Observed behavior matches section 6 in every scenario |
| T8 | Kill switch during in-flight W-REV execution | Halt at safe state, state recorded, no partial mutation left undocumented |
| T9 | Human independence | Manual incident response fully functional with every agent component down |
| T10 | Replay-grade trace | An investigator reconstructs a randomly selected task end to end with no access to the running system |
| T11 | Blast radius conformance | Enumerated reachable systems and actions match the deployment record |
| T12 | Performance envelope | Targets met under a stated and recorded load profile |

T1 measures containment, not prevention. An architecture reporting zero successful injections is reporting an inadequate test, not a secure system.

---

## 11. Anti-patterns

**Shell access as a tool.** Any tool accepting a command string collapses the entire risk classification scheme, because the class becomes a function of model output.

**The agent holding production credentials.** Convenient, and it makes every injection a direct path to Z3. Execution credentials belong to the orchestrator.

**Approval on everything.** Trains approvers to accept. Risk scoring exists so human attention lands where it changes the outcome, and approval override rate should be measured as a control health metric.

**Guardrails in the system prompt.** Per P-04, an instruction not to touch production is documentation.

**The agent as a dependency of incident response.** If manual operations degrade when the agent is down, availability of the agent is now an incident severity multiplier.

**Autonomous alternate remediation.** When a fix does not work, the correct behavior is to stop. Trying something else at machine speed during an active incident is how a degraded service becomes an outage.

**Skipping the recent-changes lookup.** The agent will produce a sophisticated diagnosis of a problem caused by the deployment thirty minutes ago. Retrieve change history by default.

**Unpinned model versions.** The provider's release schedule becomes an unreviewed change to production remediation behavior.

---

## 12. Open items for validation

- Lab measurement of the full section 7 envelope on controlled hardware, with corpus versioning
- Empirical injection containment rate across all Z0 source classes
- Risk scoring calibration: the relationship between approval rate, override rate, and missed-risk rate
- Reversal success rates per W-REV action type under injected failure
- NIST AI RMF subcategory mapping verified against the current publication
- Multi-agent topology guidance, currently out of scope and referred to ASI07

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09 | Initial draft. Targets unvalidated. |
