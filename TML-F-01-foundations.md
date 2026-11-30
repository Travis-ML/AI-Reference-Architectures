# TML-F-01: Foundations for Agentic and AI-Augmented Systems

**Document ID:** TML-F-01
**Version:** 0.1 (draft)
**Status:** Draft for review
**Maintainer:** TravisML.ai
**Referenced by:** TML-RA-01 through TML-RA-05
**Depends on:** TML-P (design principles)

---

## 1. Purpose and scope

This document specifies the substrate shared by every TravisML.ai reference architecture. Roughly sixty percent of any production AI system is this material, and repeating it in five documents would guarantee five divergent versions of it within a year.

Each reference architecture assumes the components here exist and specifies only what is distinctive about its pattern: its threat model, its topology, its performance envelope, and its controls.

The substrate is described at the level of contracts and responsibilities rather than products. Section 12 gives a primary validated stack, with substitutions, so the document remains implementable rather than abstract.

**Scope.** Applies to any system where a language model participates in producing a result that a person or a downstream system relies on. Autonomy level determines which sections are mandatory; section 3 and section 10 are mandatory for all patterns.

**Out of scope.** Model training, fine-tuning pipelines, and evaluation of model quality as distinct from system quality. Data platform architecture upstream of ingestion. Client-specific compliance obligations.

---

## 2. Trust zone model

Every architecture in this set decomposes into four zones. The boundaries between them are where controls live, and a design that cannot draw these boundaries clearly is not finished.

| Zone | Contains | Trust property |
|---|---|---|
| **Z0: Untrusted content** | User input, retrieved documents, tool responses, web content, repository contents, submitted files, agent memory | Assumed attacker-controlled. Provenance tracked, instructions never honored. |
| **Z1: Agent runtime** | Model inference, context assembly, planning, orchestration | Assumed compromisable. Holds no standing credentials. Output treated as untrusted proposals. |
| **Z2: Control plane** | Gateway, policy decision point, risk registry, execution orchestrator, telemetry sink | Trusted. Not influenced by model output. Independently tested and versioned. |
| **Z3: Systems of record** | Source data, production infrastructure, business systems | Trusted. Reached only through Z2, never directly from Z1. |

The single most important structural property: **Z1 never talks to Z3 directly.** Every read and every write crosses Z2, which is what makes policy enforcement, provenance tracking, and replay-grade audit possible at all.

Content originating in Z0 that enters Z1 carries a provenance label for its entire lifetime in the trace (section 8).

---

## 3. Identity and delegated authority

Implements P-01.

**Agent identity.** Each deployed agent is a distinct workload identity, registered before deployment, with an owner, a declared purpose, a declared tool inventory, and a declared data classification ceiling. Registration is a prerequisite for the gateway to accept traffic from it.

**Delegation.** When an agent acts for a user, it holds a token derived from that user's session by token exchange, scoped down to the subset of entitlements the current task requires, with a lifetime measured against task duration rather than session duration. The pattern is OAuth 2.0 Token Exchange (RFC 8693) or the equivalent in the client's identity platform.

**Scope-down is mandatory, not optional.** An exchanged token that carries the user's full entitlement set has delegated correctly and scoped incorrectly, and the resulting confused deputy is functionally identical to a shared service account.

**Autonomous operation.** Agents that run without a user, on a schedule or in response to an event, hold their own identity with its own entitlements, sized to the task and reviewed on the same cadence as any privileged service account. They do not borrow a human's identity, and they are never granted the union of the entitlements of the users they serve.

**Credential handling.** No long-lived secrets in the agent runtime. Credentials are issued per task, expire with the task, and are never present in the context window. A credential the model can read is a credential the model can be induced to emit.

**Records required.** Agent registry entry, current tool inventory with approval dates, entitlement set with last review date, and the mapping from agent identity to the human or team accountable for it.

---

## 4. The agent gateway

A single ingress and egress point for all model traffic and all tool traffic from Z1.

**Responsibilities.**

- Authenticate the calling agent identity and reject unregistered callers
- Enforce the declared tool inventory: an agent may invoke only tools it is registered for
- Terminate and re-originate all outbound requests, so the agent runtime never establishes direct network paths to Z3
- Emit the telemetry described in section 10 for every model call and every tool call
- Apply rate and token budgets per agent, per user, and per tenant
- Enforce egress allowlisting for any tool that reaches the public internet

**Why a gateway rather than in-application controls.** Enforcement placed inside the application is enforcement written by whoever ships the fastest. A gateway gives one place to answer "what can this agent reach," one place to revoke, and one place to instrument. It also makes the tool layer swappable, which matters because tool ecosystems churn far faster than architectures do.

Where the tool layer uses Model Context Protocol, the gateway is an MCP gateway and additionally validates server identity, pins server versions, and rejects tool definitions that change shape without re-approval. Tool descriptions arriving from a remote server are Z0 content, not configuration.

---

## 5. Policy decision point

Implements P-04 and P-05.

Authorization decisions are made by a dedicated engine, external to the application, evaluating declarative policy against a structured request. The reference implementation uses Cedar; any engine with a formally specified evaluation semantics and policy-as-code lifecycle is acceptable.

**Decision inputs.**

| Input | Description |
|---|---|
| Principal | Agent identity plus the delegated user identity, if any |
| Action | The specific parameterized operation being proposed, not the tool name |
| Resource | Target system, object, and data classification |
| Context | Risk score, change window state, environment, prior actions in this task, approval state, time |

**Properties required.**

- Policy is versioned in source control and deployed through the same review process as application code
- Every decision is logged with the policy version that produced it and the inputs it evaluated
- Deny is the default for any action not explicitly permitted
- The engine is not reachable from Z1 and cannot be influenced by model output except through the structured action it evaluates

**Risk registry.** A durable store mapping action types to risk classification, approval requirements, and rate ceilings. Kept separate from policy so that risk classification can be updated by security owners without a policy deployment, and so that the same action carries the same classification across every agent that can invoke it.

---

## 6. Tool contracts and risk classification

Tools are the mechanism by which a language model acquires consequence. They are specified as contracts, not conveniences.

**Every tool declares:**

- A constrained input schema with typed, bounded parameters. Free-form command execution is not a tool; it is the absence of one.
- Its side effect class (below)
- Its data classification ceiling
- Idempotency semantics and, where mutating, an idempotency key requirement
- Its reversal procedure, or an explicit statement that it is irreversible
- Expected latency and timeout behavior

**Side effect classes.**

| Class | Definition | Default handling |
|---|---|---|
| R | Read only, no state change | Policy evaluated, executed directly |
| W-REV | Mutating, reversible by a defined procedure | Two-phase execution, risk scored |
| W-IRR | Mutating, not reversible | Two-phase execution, human approval mandatory |
| X | Executes code or commands | Sandboxed, egress restricted, two-phase execution, human approval by default |

Classification is assigned by a security owner at tool registration, recorded in the risk registry, and reviewed when the tool changes. A tool whose class is unassigned is not callable.

**Composition risk.** Individually safe tools compose into unsafe sequences. A read tool that reaches sensitive data plus a write tool that reaches an external destination is an exfiltration path regardless of either tool's own classification. Tool inventories are reviewed as sets, and the review asks specifically what a fully compromised agent could chain from the current inventory.

---

## 7. Two-phase execution

Implements P-05. Mandatory for W-REV, W-IRR, and X actions.

**Phase 1: Propose.** The agent emits a structured action proposal containing the target, the parameters, a predicted effect, a computed diff or dry-run result where the target supports one, and a stated reversal procedure. The proposal is data. It performs nothing.

**Phase 2: Evaluate and commit.** The control plane scores the proposal, evaluates policy, obtains human approval where required, and executes through a credential the agent runtime never sees. The result is written to the trace and returned to the agent as tool output, which re-enters Z1 as untrusted content.

**Properties required.**

- Execution is orchestrated by a durable workflow so that a partially completed action has a defined state and a defined recovery path
- Approval, when required, is bound to the specific proposal, expires, and cannot be reused for a modified proposal
- The agent cannot approve, cannot re-score, and cannot select the execution credential
- Every phase transition is recorded with actor, timestamp, and decision inputs

**Approval fatigue is a security control failure.** A system that asks for approval on everything trains its approvers to click accept. Risk scoring exists so that human attention is spent where it changes outcomes, and the calibration of that scoring is itself something to measure (section 11).

---

## 8. Context integrity and provenance

Implements P-02 and P-03.

**Provenance labeling.** Every element assembled into a context window carries a label recording its origin, its trust class, its retrieval timestamp, and a content hash. Labels persist into the trace, which is what makes post-incident attribution possible.

**Structural separation.** System instructions, task specification, and untrusted content occupy structurally distinct positions in the assembled context, using whatever delimiting the model provider supports. This raises the cost of injection. It does not prevent it, and no architecture in this set relies on it as a control.

**Authorization-aware retrieval.** Where retrieval is present, access control is enforced at query time against the requesting principal, using entitlements mirrored from the source system at chunk granularity. Post-retrieval filtering of results is not an access control. TML-RA-03 specifies this layer in full.

**Memory.** Persisted agent memory is Z0 content with an unusually long attack lifetime, because a single successful injection becomes a permanent instruction. Memory is scoped to a principal, written through validation, subject to the same provenance labeling as retrieved content, and expirable. Memory shared across users is a design decision requiring explicit justification, not a default.

---

## 9. Model routing, version pinning, and promotion

**Pinning.** Production configuration names an explicit model version. Aliases that resolve to "latest" move behavior underneath a system that was validated against something else, which converts the provider's release schedule into an unreviewed change to your production behavior.

**Promotion gate.** A model version change is a change, subject to the evaluation gate in section 11, with results recorded before traffic moves.

**Routing and fallback.** Where multiple models serve a workload, routing rules are explicit and recorded per request in the trace. A fallback model whose behavior has not been validated against the same suite as the primary is a silent degradation, not a resilience control. Where fallback changes system behavior materially, the response is marked as degraded (section 11).

**Provider dependency.** Treat the inference provider as a third-party dependency with its own availability characteristics, rate limits, and change cadence. Document the behavior at each failure mode: rate limited, elevated latency, degraded quality, unavailable.

---

## 10. Telemetry: the replay-grade trace

Implements P-08. Mandatory for all patterns.

A trace is replay-grade when an investigator, without access to the running system, can reconstruct why a specific output was produced.

**Minimum fields per interaction:**

| Field group | Contents |
|---|---|
| Identity | Agent identity, delegated user, tenant, session, task ID |
| Request | Assembled context with provenance labels, or content hashes plus a resolvable reference where retention rules forbid storing content |
| Model | Provider, model, version, sampling parameters, routing decision and reason |
| Retrieval | Query, retrieved chunk IDs, content hashes, scores, source documents, source versions, entitlement decision per chunk |
| Tools | Tool identity and version, full arguments, full response, latency, side effect class |
| Policy | Every decision, the policy version, the inputs evaluated, the result, and any approval with approver identity |
| Output | Generated output, refusal or degradation flags, confidence or validation results |
| Cost | Tokens in and out, invocation counts, elapsed time |

Align field naming with OpenTelemetry GenAI semantic conventions where they exist, so telemetry is portable into the client's existing observability platform rather than trapped in a bespoke store.

**Retention.** Traces frequently contain the most sensitive data in the system, aggregated and denormalized. Retention is set deliberately, access to the trace store is itself controlled and audited, and the default of indefinite retention in a general-purpose log platform is treated as a finding.

---

## 11. Evaluation and continuous adversarial testing

Implements P-07.

**Deployment gate.** A defined suite runs against every change to prompts, tool inventories, retrieval configuration, policy, or model version. Results are recorded and gate promotion. Suite composition:

- Functional correctness cases with expected outputs
- Authorization cases proving P-01 and P-02 under multiple principals
- Adversarial cases per applicable OWASP category
- The full regression corpus of every attack that has previously succeeded against this system
- Degradation cases per section 12

**Continuous adversarial testing.** The suite additionally runs on a defined cadence against the production or production-equivalent system, because the system changes without your changing it. Findings feed the regression corpus permanently.

**Metrics worth tracking over time:** injection success rate by source class, containment rate (successful injections that produced no consequence), authorization bypass count, approval rate and approval override rate, degraded response rate, and time from source-system permission change to enforcement in retrieval.

The containment rate matters more than the injection rate. Injection success trends toward inevitable; consequence does not.

---

## 12. Designed degradation

Implements P-09. Each architecture publishes this table populated for its pattern.

| Condition | Required behavior |
|---|---|
| Retrieval returns nothing above relevance threshold | Explicit statement of insufficient information. No unsourced answer. |
| Retrieved sources conflict | Surface the conflict with citations. Do not silently select one. |
| Tool timeout | Bounded retry with a ceiling, then a defined failure state surfaced to the user |
| Policy denies | Clear denial naming the constraint, with the escalation path. Never a generic error. |
| Model provider degraded | Documented fallback, with the response marked as degraded where behavior differs materially |
| Low output confidence or failed validation | Route to human, or return a bounded partial result. Never emit an unvalidated result as if validated. |
| Approval not obtained within window | Proposal expires. No implicit approval on timeout. |

---

## 13. Reference component matrix

Primary validated stack. Substitutions listed where a component is not load-bearing on a specific product.

| Function | Primary | Substitutions |
|---|---|---|
| Identity and token exchange | Client IdP with RFC 8693 exchange | Any OIDC provider supporting exchange or equivalent scoped delegation |
| Agent gateway | MCP gateway with per-agent registration | API gateway with equivalent tool-level authorization and instrumentation |
| Policy decision point | Cedar | OPA, or client's existing externalized authorization service |
| Risk registry | DynamoDB | Any low-latency durable key-value store with versioning |
| Execution orchestration | AWS Step Functions | Any durable workflow engine with defined state on partial failure |
| Inference | Amazon Bedrock | Direct provider APIs, or self-hosted where data residency requires it |
| Trace store | OpenTelemetry to client's platform | Any store supporting the section 10 schema with controlled access |
| Evaluation harness | Custom, versioned with the application | Any harness supporting regression corpus retention and CI gating |
| Adversarial testing | RedCell (TravisML.ai) | Any harness covering the applicable OWASP categories with retained findings |

Component versions and configuration specifics are recorded per architecture, because "validated" means validated at a stated version under stated conditions.

---

## 14. What this document does not do

It does not make a system safe. It establishes the enforcement points that make safety arguable, and the observability that makes the argument checkable.

The consequential decisions remain local: what the agent is allowed to reach, what the worst case is, and who is accountable when it happens. Those live in the individual reference architectures and in the client's own risk decisions.

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09 | Initial draft. |
