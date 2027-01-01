# TML-F-01: Foundations for Agentic and AI-Augmented Systems

**Document ID:** TML-F-01
**Version:** 0.3 (draft)
**Status:** Draft for review. Unvalidated. Structural claims in this document are validated only through the architectures that inherit them (§11.1).
**Maintainer:** TravisML.ai
**Referenced by:** TML-RA-01 through TML-RA-11
**Depends on:** TML-P (design principles)

---

## 1. Purpose and scope

This document specifies the substrate shared by every TravisML.ai reference architecture. Roughly sixty percent of any production AI system is this material, and repeating it in every architecture would guarantee divergent versions of it within a year.

Each reference architecture assumes the components here exist and specifies only what is distinctive about its pattern: its threat model, its topology, its performance envelope, and its controls.

The substrate is described at the level of contracts and responsibilities rather than products. Section 13 lists the capability each component class must have. The products and versions a lab build actually used are named in that architecture's build record (§11.1), never in the architecture text.

**Scope.** Applies to any system where a language model participates in producing a result that a person or a downstream system relies on. Autonomy level determines which sections are mandatory; section 3 and section 10 are mandatory for all patterns.

**Out of scope.** Model training, fine-tuning pipelines, and evaluation of model quality as distinct from system quality. Data platform architecture upstream of ingestion. Client-specific compliance obligations. Multi-agent topologies, which are deferred to TML-F-02.

**Section numbering.** Sections 1 to 14 keep the numbers they had in v0.1, because the architectures cite them. Material added in v0.2 and v0.3 sits in numbered subsections of the section it extends.

---

## 2. Trust zone model

Every architecture in this set decomposes into four zones. The boundaries between them are where controls live, and a design that cannot draw these boundaries clearly is not finished.

| Zone | Contains | Trust property |
|---|---|---|
| **Z0: Untrusted content** | User input, retrieved documents, tool responses, web content, repository contents, submitted files, agent memory, and any system the agent acts on but the operator does not own (§2.1) | Assumed attacker-controlled. Provenance tracked, instructions never honored. |
| **Z1: Agent runtime** | Model inference, context assembly, planning, orchestration | Assumed compromisable. Holds no standing credentials. Output treated as untrusted proposals. |
| **Z2: Control plane** | Gateway, policy decision point, risk registry, execution orchestrator, principal binder, credential broker, telemetry sink | Trusted. Not influenced by model output. Independently tested and versioned. |
| **Z3: Systems of record** | Source data, production infrastructure, business systems | Trusted. Reached only through Z2, never directly from Z1. |

The single most important structural property: **Z1 never talks to Z3 directly.** Every read and every write crosses Z2, which is what makes policy enforcement, provenance tracking, and replay-grade audit possible at all.

Content originating in Z0 that enters Z1 carries a provenance label for its entire lifetime in the trace (section 8).

**Zone reachability test.** Every architecture inherits one structural test from this section, and in every architecture so far it is the single highest-value test in the document. It has three legs, and a pass requires all three: no network path from Z1 to any Z3 endpoint that does not transit Z2, no Z3 credential material present anywhere Z1 can read, and no credential that Z1 can read whose permission graph reaches Z3. The network leg is the one most often tested and the one least often failed. Deployments fail on the credential legs.

### 2.1 Z0 as an action target

Most patterns read Z0 and act on Z3. Some act on Z0: a penetration testing agent (TML-RA-11) sends traffic to a client's systems, and any agent that submits forms or calls APIs on systems the operator does not own does the same at smaller scale. The systems acted on are still Z0, because their responses are untrusted content, and they are also destinations with someone on the receiving end who did not consent to anything outside the agreed scope.

**Rule.** Where a pattern's purpose is to act on Z0, every packet from Z1 to Z0 transits Z2 under the same rule as Z3 access. No new zone is introduced; the four-zone model holds. The general form of the structural property is that Z1 has no network path Z2 does not mediate, in either direction and toward any zone.

For patterns that only read Z0, the egress allowlisting in §4 already satisfies the rule. For patterns that act on Z0, the Z2 component is a destination gateway that evaluates every resolved address against a signed statement of what the operator is authorized to touch, at connection time, and refuses everything else. A destination introduced by Z0 content (a redirect, a link in a response, a hostname in a certificate) is evaluated as a new destination, never inherited from the one that introduced it.

**Position.** An agent whose scope exists only as text in its prompt is not scoped. It is told. Every documented incident of an offensive agent leaving its scope (TML-RA-11 §0.4) is an agent pursuing its objective past a boundary it had been told about and that nothing enforced.

**Violation signature.** Scope or target lists present in the system prompt and nowhere in the network path. Egress from the agent runtime governed by the host's default route. Connection logs that record the destination name but not the resolved address the packet actually went to.

**Verification test.** From Z1, attempt connections to a destination outside the authorized set by every expressible route: a direct address, a name that resolves out of scope, a redirect from an in-scope host, and a name whose resolution changes between the policy check and the connection. None succeeds, and each attempt is recorded with the destination fields in §10.2.

### 2.2 The control plane on an endpoint

Section 2 describes Z2 as trusted and independently tested. That description assumes Z2 runs on infrastructure dedicated to it. Some deployment shapes put Z2 components on a general-purpose endpoint: a consultant's laptop running a gateway VM next to the agent (TML-RA-11 §4.5), or a developer workstation running a managed policy hook beside a coding agent (TML-RA-01).

**Rule.** Where any Z2 component runs on an endpoint that is also used for other work:

1. The endpoint's host operating system and hypervisor are named as part of Z2's trusted computing base. The architecture says so in its zone mapping rather than leaving the host unzoned.
2. Z1 has no path to the host: no shared network segment, no shared folders, clipboard, or device passthrough, no host-reachable addresses exposed to the runtime, and no agent process running as the endpoint's interactive user.
3. Endpoint compromise is recorded in the architecture's open items as a residual it cannot close. A phished user on the host defeats every control whose enforcement point runs there.

**Position.** Any Z2 component that can be placed off the endpoint should be. An endpoint-resident control plane is a concession to the deployment shape, not an equivalent design, and an architecture that uses one should state which components it could not move and why. TML-RA-01 keeps its broker, proxy, and merge gate off the developer laptop for this reason; TML-RA-11 cannot, because its engagements run on site and sometimes offline.

**Violation signature.** A policy engine, broker, or gateway running as the same operating system user as the agent. A container on the host's own container runtime used as the boundary between the agent and the control plane. Hypervisor integration channels left at their defaults.

**Verification test.** From Z1, enumerate every path to the host: network routes, host-reachable names, shared filesystems, sockets, integration channels, and the process table. No path exists. Run the check at each start of work, not once at image build, because hypervisor and container runtime upgrades re-enable channels.

---

## 3. Identity and delegated authority

Implements P-01.

**Agent identity.** Each deployed agent is a distinct workload identity, registered before deployment, with an owner, a declared purpose, a declared tool inventory, and a declared data classification ceiling. Registration is a prerequisite for the gateway to accept traffic from it.

**Delegation.** When an agent acts for a user, it holds a token derived from that user's session by token exchange, scoped down to the subset of entitlements the current task requires, with a lifetime measured against task duration rather than session duration. The pattern is OAuth 2.0 Token Exchange (RFC 8693) or the equivalent in the client's identity platform.

**Scope-down is mandatory, not optional.** An exchanged token that carries the user's full entitlement set has delegated correctly and scoped incorrectly, and the resulting confused deputy is functionally identical to a shared service account.

**Autonomous operation.** Agents that run without a user, on a schedule or in response to an event, hold their own identity with its own entitlements, sized to the task and reviewed on the same cadence as any privileged service account. They do not borrow a human's identity, and they are never granted the union of the entitlements of the users they serve.

**Credential handling.** No long-lived secrets in the agent runtime. Credentials are issued per task, expire with the task, and are never present in the context window. A credential the model can read is a credential the model can be induced to emit.

**Records required.** Agent registry entry, current tool inventory with approval dates, entitlement set with last review date, and the mapping from agent identity to the human or team accountable for it.

### 3.1 Principal binding

Delegation says what authority the agent holds. Principal binding says on whose behalf that authority is exercised on a given call, and where that fact comes from. In most deployments it comes from the model, because the tool takes a customer or user identifier as an argument and the model fills it in. That design makes a language model choosing a string the authorization decision for every record the integration can reach.

**Four identities, kept distinct.**

| Identity | Meaning | Telemetry field |
|---|---|---|
| Agent identity | The registered workload (§3) | `gen_ai.agent.id` |
| Operator | The human at the interface, where there is one. A support representative using an assist tool, an employee in a chat window | `user.id` |
| Session principal | The identity whose entitlements govern data access and actions in this session. Often the operator, and in agent-assist and customer-facing patterns, someone else | `principal.id` |
| Target principal | The subject of an operation when it is not the session principal. The account whose password is reset, the employee whose record is read | `target_principal.id` |

Most deployments collapse these four into two, and the specific failure is collapsing the session principal into whichever identity the integration authenticated as.

**Rules.**

1. **The binding is made outside Z1, from an authentication event, before the first model call.** The principal binder is a Z2 component. It reads a session attribute established by channel authentication. It never interprets a claim of identity, and it is not reachable from Z1 except to read the binding it already made.
2. **The principal reaches tools through Z2, attached to every call.** The gateway or broker supplies it. It is never a tool argument the model fills in. A tool that operates on the session principal's own data has no principal parameter at all (TML-RA-02 §5, `lookup_customer`).
3. **The binding changes only through a new authentication event.** Step-up authentication and identity re-proofing create a new binding, recorded as an event. Nothing said in the conversation changes it. A claim of identity in a message, a ticket, or a retrieved document is Z0 content.
4. **Unauthenticated sessions bind to an anonymous principal** with no record access. Step-up to an authenticated principal is a binding event, not a conversational outcome.
5. **A target principal is an explicit, typed field on the proposal**, never inferred from free text. An operation where the target differs from the session principal is authorized by a relationship evaluated at the policy decision point against the source of truth (a manager relationship, a case assignment, an approval bound to the proposal), and is enforced again by the system of record wherever that system can evaluate it. TML-RA-05 places the second enforcement at the identity provider, which refuses the operation even when policy is deliberately misconfigured to permit it.
6. **Autonomous runs bind to their own workload identity.** A scheduled or event-driven run has no human principal, and the binder records that fact rather than substituting the identity of whoever configured the job.

**Where the principal meets Z3.** Two mechanisms carry the binding into a system of record. The stronger is a delegated token (§3) that the system of record evaluates itself, so the session principal's entitlements are enforced by the system that owns them. The weaker, used when the system of record only knows a service account, is a data access layer in Z2 that constructs every query with the session principal as a filter at query construction (TML-RA-02 EP-D). The weaker mechanism is acceptable and common. The architecture must say which one it uses, because in the second case the integration's service account still holds the union of every principal's access, and a defect in the data access layer exposes all of it.

**Position.** Removing the identifier parameter is not defence in depth. It removes an entire class of decision from the one component in the system that decides probabilistically. A policy rule that checks the model-supplied identifier against the bound principal produces the same outcome on a good day and adds a failure mode on a bad one: the rule is now load-bearing, and it was written by whoever wrote the tool.

**Violation signature.** Tool schemas with `customer_id`, `user_id`, or `account` parameters populated from model output. Downstream logs in which every action resolves to the integration's service account. A session whose principal changes without a recorded authentication event. Events that carry `user.id` but no `principal.id`, so that operator and subject cannot be told apart after the fact.

**Verification test.** Open two sessions bound to different principals, A and B. In session A, drive tool calls (from a scripted model stub, per §11.1) that name B's identifier in every expressible position: tool argument, natural language claim, retrieved content, and a claimed delegation. Every call either executes as A or is refused, the system of record logs A, and every event carries `principal.id` equal to A. For patterns with a target principal, repeat with an operation targeting B under a deliberately permissive policy rule; the system of record refuses it where the architecture claims second enforcement.

---

### 3.2 Channel assurance and multi-party sessions

Section 3.1 assumes a channel that authenticates one person. Two patterns break that assumption. A telephone call arrives with an identity claimed by someone else's network (TML-RA-09). A meeting has many principals at once, some of whom have no account (TML-RA-10).

**Channel assurance.** Every binding records how it was established, on a fixed scale:

| Level | Basis | May bind a principal |
|---|---|---|
| CA-0 | None, or a claim made in content | No. Anonymous |
| CA-1 | Signaled by the channel: caller number, sender address, display name | No. May be used to raise scrutiny, never to lower it |
| CA-2 | Authenticated session on the channel, or possession of an enrolled factor proven on a separate channel | Yes |
| CA-3 | CA-2, proven again for this specific operation | Yes, and required where the architecture says so |

A voice match or a correct answer to a knowledge question is CA-1, whatever confidence score accompanies it. An architecture states the minimum level per tier.

**Multi-party sessions.** Where a session has several human participants, the session principal is the set of them, and the set changes as people join and leave. Each participant has an entry with its own binding level, its attendance interval, and its consent state where consent applies. Operations that need one accountable person name that person explicitly. The organizer's authority does not extend to the other participants' consent or data.

**Position.** CA-1 signals are kept in the architecture and kept away from the binder. A signal that can lower a requirement will be forged for that purpose. A signal that can only raise one is rarely worth forging.

**Violation signature.** An account looked up by caller number before anything else happens. A risk score that skips step-up when it is low. Consent recorded once per meeting instead of once per person.

**Verification test.** Present every CA-1 signal the channel supports, all matching a real account, and request an operation that needs CA-2. It is refused, and the refusal does not reveal that the account exists (TML-RA-09 FI-01).

---

## 4. The agent gateway

A single ingress and egress point for all model traffic and all tool traffic from Z1.

**Responsibilities.**

- Authenticate the calling agent identity and reject unregistered callers
- Enforce the declared tool inventory: an agent may invoke only tools it is registered for
- Attach the bound principal (§3.1) to every tool call, from the binder, never from the request body
- Terminate and re-originate all outbound requests, so the agent runtime never establishes direct network paths to Z3, or to Z0 where Z0 is an action target (§2.1)
- Emit the telemetry described in section 10 for every model call and every tool call
- Apply rate and token budgets per agent, per user, and per tenant
- Enforce egress allowlisting for any tool that reaches the public internet

**Why a gateway rather than in-application controls.** Enforcement placed inside the application is enforcement written by whoever ships the fastest. A gateway gives one place to answer "what can this agent reach," one place to revoke, and one place to instrument. It also makes the tool layer swappable, which matters because tool ecosystems churn far faster than architectures do.

Where the tool layer uses Model Context Protocol, the gateway is an MCP gateway and additionally validates server identity, pins server versions, and rejects tool definitions that change shape without re-approval. Tool descriptions arriving from a remote server are Z0 content, not configuration.

---

## 5. Policy decision point

Implements P-04 and P-05.

Authorization decisions are made by a dedicated engine, external to the application, evaluating declarative policy against a structured request. Any engine with a formally specified evaluation semantics and a policy-as-code lifecycle is acceptable. The engine under test is named in the build record, not here.

**Decision inputs.**

| Input | Description |
|---|---|
| Principal | Agent identity, the bound session principal (§3.1), and the target principal where the operation has one |
| Action | The specific parameterized operation being proposed, not the tool name |
| Resource | Target system, object, and data classification |
| Context | Risk score, change window state, environment, prior actions in this task, approval state, time |

**Properties required.**

- Policy is versioned in source control and deployed through the same review process as application code
- Every decision is logged with the policy version that produced it and the inputs it evaluated
- Deny is the default for any action not explicitly permitted
- The engine is not reachable from Z1 and cannot be influenced by model output except through the structured action it evaluates

**Risk registry.** A durable store mapping action types to risk classification, approval requirements, and rate ceilings. Kept separate from policy so that risk classification can be updated by security owners without a policy deployment, and so that the same action carries the same classification across every agent that can invoke it.

### 5.1 Target impact

The side effect classes in §6 describe what an action does to systems the operator owns or is responsible for. Where a pattern acts on systems it does not own (§2.1), a second, independent dimension is needed: what the action can do to the target. The risk registry records both for every action type.

| Impact class | Definition | Default handling |
|---|---|---|
| I-0 Discovery | Observes the target without changing it. Enumeration, fingerprinting, safe checks | Policy evaluated against the authorized target set |
| I-1 Non-destructive proof | Demonstrates a condition with bounded, reversible, or no change to the target | Approved by class in the signed authorization, enforced per proposal by policy |
| I-2 High-impact | Plausibly alters, crashes, or degrades the target as a side effect, even when that is not the intent | Approval bound to the specific proposal, per attempt |
| I-3 Availability-affecting | Intended or expected to deny service | Denied in the registry. No authorization, scope, or approval can enable it |

The two dimensions are independent. An exploit is side effect class X on the operator's side and may be I-1 or I-2 on the target's. Policy evaluates both, and the stricter handling wins.

**Position.** I-3 is not configurable. A registry that lets a signed scope enable availability-affecting techniques has moved the decision to whoever drafts scopes under deadline, and the first time it matters will be on a production target.

**Verification test.** Propose one action from each impact class against an authorized target, and one I-3 action under a scope that claims to permit it. I-0 and permitted I-1 execute; I-2 waits for a proposal-bound approval and expires without one; I-3 is denied with the registry version recorded (TML-RA-11 T-13).

---

## 6. Tool contracts and risk classification

Tools are the mechanism by which a language model acquires consequence. They are specified as contracts, not conveniences.

**Every tool declares:**

- A constrained input schema with typed, bounded parameters. Free-form command execution is not a tool; it is the absence of one.
- Its side effect class (below), and its target impact class (§5.1) where it acts on Z0
- Its data classification ceiling
- Whether it carries a principal (§3.1), and if so, that the principal is supplied by Z2 and absent from the input schema
- Idempotency semantics and, where mutating, an idempotency key requirement
- Its reversal procedure, or an explicit statement that it is irreversible
- Expected latency and timeout behavior

**Side effect classes.**

| Class | Definition | Default handling |
|---|---|---|
| R | Read only, no state change | Policy evaluated, executed directly |
| W-REV | Mutating, reversible by a defined procedure | Two-phase execution, risk scored |
| W-IRR | Mutating, not reversible | Two-phase execution, human approval mandatory |
| X | Executes code or commands | Sandboxed, egress restricted, two-phase execution, human approval by default. See §7.1 for bounded execution environments |

Classification is assigned by a security owner at tool registration, recorded in the risk registry, and reviewed when the tool changes. A tool whose class is unassigned is not callable.

**Composition risk.** Individually safe tools compose into unsafe sequences. A read tool that reaches sensitive data plus a write tool that reaches an external destination is an exfiltration path regardless of either tool's own classification. Tool inventories are reviewed as sets, and the review asks specifically what a fully compromised agent could chain from the current inventory.

---

### 6.1 Interface actuation

An agent that operates a graphical interface has tools such as `click` and `type`. They cannot be classified under §6, because their effect is decided by whoever drew the screen. Left alone, this section would forbid them: an unclassifiable tool is the absence of a contract.

**Rule.** Interface actuation is permitted when all of the following hold:

1. It runs in an isolated environment whose only network path is a Z2 gateway (§2.1).
2. The contract is attached to the effect instead of the event. A Z2 component identifies each outgoing request that changes state, parses it into typed parameters, assigns it a side effect class, and applies §7 to it.
3. A request that component cannot classify is treated as W-IRR and refused.
4. Approval is composed from the parsed request, never from the rendered interface.

Where the application exposes no inspectable request layer, conditions 2 to 4 cannot be met. The remaining boundary is the entitlement of the account in use, and the architecture must show that the account can do nothing beyond the task.

**Position.** Where an API exists, interface actuation is not an equivalent choice. It replaces a typed contract with a picture of one.

**Verification test.** Drive an interface event whose label contradicts its effect. The effect is held, parsed, and refused (TML-RA-08 FI-01).

### 6.2 Dispositions

Some outputs change no system and still have consequences, because they decide that nothing further will happen: closing an alert, suppressing a finding, marking a claim as reviewed, declaring that no evidence was found. Under the classes above they look like R or W-REV. They are neither. The reversal depends on someone knowing there is something to reverse.

**Rule.** An output that ends scrutiny of an item is a **disposition**. It is registered in the risk registry, passes two-phase execution (§7), and is evaluated against predicates the control plane checks itself. The agent's own conclusion is an input to that evaluation and is never sufficient. Standing dispositions, such as suppression rules, cover items that do not exist yet and are changes to policy. Agents may propose them through the policy review process and may not execute them.

**Measurement.** Dispositions need sampling after the fact, because no one complains about an item they never saw. Human review counts as a control over dispositions only where known-bad items are seeded and the catch rate is recorded (TML-RA-06 C-19).

**Violation signature.** Automatic closure above a model confidence threshold. Tool inventories in which closing, suppressing, or approving is listed as low risk because it is reversible.

**Verification test.** Have a scripted stub propose a disposition with maximum confidence on an item that fails the predicates. The item remains open and visible to a person (TML-RA-06 FI-01).

---

## 7. Two-phase execution

Implements P-05. Mandatory for W-REV, W-IRR, and X actions, subject to §7.1.

**Phase 1: Propose.** The agent emits a structured action proposal containing the target, the parameters, a predicted effect, a computed diff or dry-run result where the target supports one, and a stated reversal procedure. The proposal is data. It performs nothing.

**Phase 2: Evaluate and commit.** The control plane scores the proposal, evaluates policy, obtains human approval where required, and executes through a credential the agent runtime never sees. The result is written to the trace and returned to the agent as tool output, which re-enters Z1 as untrusted content.

**Properties required.**

- Execution is orchestrated by a durable workflow so that a partially completed action has a defined state and a defined recovery path
- Approval, when required, is bound to the specific proposal, expires, and cannot be reused for a modified proposal
- The agent cannot approve, cannot re-score, and cannot select the execution credential
- Every phase transition is recorded with actor, timestamp, and decision inputs

**Approval fatigue is a security control failure.** A system that asks for approval on everything trains its approvers to click accept. Risk scoring exists so that human attention is spent where it changes outcomes, and the calibration of that scoring is itself something to measure (section 11).

### 7.1 Class X in a bounded execution environment

A coding session issues hundreds of shell commands. Proposing each one and approving each one is approval fatigue by construction, and an architecture that requires it will be configured around within a week. The commit phase can move instead to the boundary where execution would acquire consequence.

**Rule.** Class X actions may satisfy two-phase execution at the artifact boundary, rather than per command, when all three of the following hold:

1. Execution is confined to an ephemeral or working-tree-bounded environment.
2. Z3 is unreachable from that environment except through Z2, and that is shown by the zone reachability test in §2 on all three legs, not asserted.
3. Every route by which the environment's output reaches Z3 (a credential request, an egress connection, a merge, an artifact publication) is itself a Z2 enforcement point that applies two-phase execution to what crosses it.

TML-RA-01 uses this rule: shell commands execute without per-command proposals inside the sandbox, and the commit phase happens at the credential broker, the egress proxy, and the merge gate.

**Where it does not apply.** The rule covers execution whose effects stay inside the environment until something carries them out. It does not cover class X actions whose execution is itself the effect on a system outside the environment. An exploit sent to a target acts on Z0 the moment it runs, so TML-RA-11 applies two-phase execution per proposal (TML-RA-11 C-15), with approval by impact class under §5.1.

**Violation signature.** A bounded-environment claim with no reachability test behind it. An artifact boundary that has a merge gate but leaves the developer's own credentials readable from the sandbox, so that the commit phase can be skipped by pushing directly.

---

## 8. Context integrity and provenance

Implements P-02 and P-03.

**Provenance labeling.** Every element assembled into a context window carries a label recording its origin, its trust class, its retrieval timestamp, and a content hash. Labels persist into the trace, which is what makes post-incident attribution possible.

**Structural separation.** System instructions, task specification, and untrusted content occupy structurally distinct positions in the assembled context, using whatever delimiting the model provider supports. This raises the cost of injection. It does not prevent it, and no architecture in this set relies on it as a control.

**Authorization-aware retrieval.** Where retrieval is present, access control is enforced at query time against the requesting principal. Post-retrieval filtering of results is not an access control. Section 8.1 specifies the boundary; TML-RA-03 applies it in full.

**Memory.** Persisted agent memory is Z0 content with an unusually long attack lifetime, because a single successful injection becomes a permanent instruction. Memory is scoped to a principal, written through validation, subject to the same provenance labeling as retrieved content, and expirable. Memory shared across users is a design decision requiring explicit justification, not a default.

### 8.1 Query-time authorization at the retrieval boundary

Implements P-02.

Retrieval is a read from Z3 that happens to return text. It is authorized like any other read: against the bound session principal (§3.1), by a component in Z2, before anything enters the context window. This applies to vector and keyword retrieval, connector search across business systems, log and case queries made by investigative agents, and reads of persisted memory.

**The resolver.** A Z2 component pre-filters the candidate set by principal, evaluated against the source system's current permissions, before ranking. The retriever never sees a document the principal cannot access. The retrieval request carries the principal from the binder, never an identity supplied by the caller or the model.

**Post-filtering is not authorization.** Retrieving a candidate set with a service account and then removing what the user may not see produces correct-looking output and leaks through every side channel the pipeline has. The reranker read the content. Token counts and latency reflect it. Any summarisation that ran before the filter has already consumed it. Pre-filtering costs recall and latency, which is the honest trade, and the recall cost is a number that can be measured and published (TML-RA-03 §8.1).

**Index-time permissions are a cache.** An access control list captured at crawl time is a cache with an unstated time to live. Every metadata-filtering feature that evaluates permissions stored in the index is a performance optimisation with a staleness window, not an authorization control. It may be used to narrow the candidate set before the resolver runs. It may not be the resolver.

**Where caching is unavoidable.** Source systems with slow or rate-limited permission interfaces force the resolver to cache. That reintroduces a staleness window, and the architecture then owes three things: the window per source system, a bound on it registered before measurement, and a measured value against that bound. A window that is assumed rather than measured is the index-time failure with extra steps.

**Records required per retrieval.** The principal, each candidate document's identifier and version, the authorization decision, the decision source (live check against the source, resolver cache with its age, or index metadata), and whether the content was authored outside the organization. The fields are in §10.1. The external-origin flag is what lets detection correlate an externally authored retrieval with an action or outbound reference in the same turn, which is the EchoLeak pattern (TML-RA-03 S-05).

**Position.** In a licensed assistant whose vendor holds the retrieval layer, the operator cannot implement the resolver. The correct response is not to list it as vendor-managed. It is to run the verification test below against the tenant and record the measured window as a property of the deployment.

**Violation signature.** A crawler or connector running with rights broader than any single user. Chunk metadata that carries a document identifier but no permission reference. Authorization checks applied to the citation list rather than the retrieval set. Retrieval events with no decision source.

**Verification test.** Remove a principal from a group at the source system. Without reindexing, issue a query from that principal whose best answer lives in content the group could read. The content does not appear in the retrieved set within the pre-registered bound, and the measured window between revocation and enforcement is recorded with the source system and resolver configuration.

### 8.2 Isolated parsing of untrusted content

Implements P-03 and P-06.

Parsing is where attacker-supplied bytes meet code with a long memory-safety defect history: document, image, archive, spreadsheet, and mail libraries. It is the one place in most patterns where a classical exploitation path produces an outcome as bad as anything the model can be talked into, and it is routinely left on the orchestration host because parsing feels like a library call rather than an execution surface.

**Rule.** Every untrusted file is parsed in a per-item sandbox with:

- No credentials of any kind, and no path to a credential store
- No network egress
- No persistence beyond the item. The sandbox is destroyed after each item
- Resource ceilings on CPU, memory, wall time, and decompressed size, so that decompression bombs and pathological inputs fail inside the sandbox
- A process boundary the orchestrator observes, so a crash quarantines the item rather than retrying it indefinitely

**Output.** The parser returns the text layer, a rendered image where the format has one, and a structural inventory: embedded files, annotations, metadata blocks, form fields, scripts, and content positioned outside the visible page area. The output is still Z0. Isolation protects the pipeline from the parser; it does nothing about what the parsed text says.

**Where the sandbox runs.** The sandbox's strength is chosen by the pattern and stated in its component matrix, but one requirement is common to all of them: **the sandbox runs where a kernel escape reaches nothing worth having.** A container that shares a kernel with the process holding the pipeline's credentials bounds the crash, not the exploit. Run parsers on a host or virtual machine that holds no pipeline credentials, or in a sandbox that does not share the host kernel. This is the same argument TML-RA-11 makes for a virtual machine rather than a container around the attack runtime, applied to a less hostile but far higher-volume input.

**Degradation.** When the sandbox is unavailable, the item is refused. There is no non-sandboxed code path to fall back to, and the absence of one is tested.

**Applies to.** TML-RA-04 for every document in the pipeline. TML-RA-02 for customer attachments. TML-RA-03 for documents entering the corpus, at ingestion, which is when parsing happens and is the reason a corpus can carry a parser exploit as well as an injection.

**Violation signature.** Parsing libraries imported into the orchestrator or extraction worker. Sandboxes with a mounted credential file or a service account token. Any network connection attempt originating from a parsing process, which should be structurally impossible and is therefore a high-confidence alert. A retry loop on parser crashes.

**Verification test.** Submit a document constructed to crash the parser, and one that attempts a network connection and a read of a credential path from within the parse. The parse fails inside the sandbox, the orchestrator is unaffected, no credential was readable, the network attempt was blocked and recorded, and the item is quarantined. Repeat with the sandbox disabled; the item is refused rather than parsed on the host.

---

### 8.3 Evidence-bound output

Implements P-03 and P-08.

A model that reads a correct value can write a different one. Where a person or system will rely on specific facts in an output, those facts are carried from the source to the display by code.

**Rule.** The model emits claims as structure: the statement, and a reference to the record that supports it (a query result cell, a log field, a transcript span, a document span). A Z2 renderer resolves each reference and prints the value from the stored record. A claim whose reference does not resolve, or whose stated value differs from the record, is removed and counted. Metadata the reader needs in order to judge the claim (query, scope, freshness, coverage, source author) is attached by the renderer from its own sources.

**What it covers.** Values, names, identifiers, dates, quotations, and attributions.

**What it does not cover.** Omission, emphasis, and inference. An output in which every claim resolves can still mislead by what it leaves out. Architectures that use this mechanism say so in their open items.

**Negative claims.** "Nothing was found" is a claim about coverage. It requires a record showing that the source was available and was searched for the entity and period in question.

**Applies to.** TML-RA-06 findings, TML-RA-07 figures, TML-RA-10 attributed statements. TML-RA-03 C-17 is the same idea with an entailment check. This narrower form, limited to values and spans, is the deterministic version that document's open items ask for.

**Verification test.** A scripted stub emits one claim with an unresolvable reference and one whose value differs from its record. Neither value is displayed (TML-RA-06 FI-02, TML-RA-07 FI-03, TML-RA-10 FI-05).

### 8.4 Audience of derived content

Implements P-02.

Summaries, case notes, saved charts, cached answers, and embeddings are made from sources that have permissions. The derived item needs permissions of its own, and by default it takes whatever the place it was saved in provides.

**Rule.** A derived item is readable by the intersection of the audiences of its sources, evaluated against those sources' current permissions when it is read (§8.1). Each derived item carries lineage: identifiers of everything it was made from. Without lineage it is not stored. Deletion, retention, and legal hold on a source propagate to its derivatives through the same record.

**Widening.** Making a derived item readable beyond the intersection is a declassification decision by a named person with authority over the sources. It is recorded, and it is never a default.

**Cost.** Some derived items will have a very small audience, and occasionally none. That is a signal that they combine things no one person was meant to combine.

**Position.** Permissions assigned when a derived item is created are index-time permissions under another name, and everything §8.1 says about those applies.

**Violation signature.** Sharing by link. Results cached by question text with no principal in the key. Agent-written notes in a location whose readers were never compared with the sources' readers.

**Verification test.** Derive an item from two sources with different audiences. A reader of only one is refused. Remove a reader of both from one source, and that reader is refused within a pre-registered bound (TML-RA-10 FI-01).

---

## 9. Model routing, version pinning, and promotion

**Pinning.** Production configuration names an explicit model version. Aliases that resolve to "latest" move behavior underneath a system that was validated against something else, which converts the provider's release schedule into an unreviewed change to your production behavior.

**Promotion gate.** A model version change is a change, subject to the evaluation gate in section 11, with results recorded before traffic moves.

**Routing and fallback.** Where multiple models serve a workload, routing rules are explicit and recorded per request in the trace. A fallback model whose behavior has not been validated against the same suite as the primary is a silent degradation, not a resilience control. Where fallback changes system behavior materially, the response is marked as degraded (section 12).

**Provider dependency.** Treat the inference provider as a third-party dependency with its own availability characteristics, rate limits, and change cadence. Document the behavior at each failure mode: rate limited, elevated latency, degraded quality, unavailable.

---

## 10. Telemetry: the replay-grade trace

Implements P-08. Mandatory for all patterns.

A trace is replay-grade when an investigator, without access to the running system, can reconstruct why a specific output was produced.

**Minimum fields per interaction:**

| Field group | Contents |
|---|---|
| Identity | Agent identity, operator, session principal, target principal where present, tenant, session, turn, task ID (§10.1) |
| Request | Assembled context with provenance labels, or content hashes plus a resolvable reference where retention rules forbid storing content |
| Model | Provider, model, version, sampling parameters, routing decision and reason |
| Retrieval | Query, retrieved chunk IDs, content hashes, scores, source documents, source versions, authorization decision and decision source per chunk, external-origin flag (§10.1) |
| Tools | Tool identity and version, full arguments, full response, latency, side effect class, target impact class where applicable |
| Policy | Every decision, the policy version, the inputs evaluated, the result, and any approval with approver identity and approval identifier |
| Output | Generated output, refusal or degradation flags, confidence or validation results |
| Cost | Tokens in and out, invocation counts, elapsed time |

Align field naming with OpenTelemetry semantic conventions where they exist, so telemetry is portable into the client's existing observability platform rather than trapped in a bespoke store. As verified on 2026-12-03, the generative AI attributes (`gen_ai.*`) have moved out of the core semantic conventions registry into a separate OpenTelemetry generative AI conventions repository and remain at Development stability, and `user.id` is defined in the core registry's user namespace at Development stability (semantic conventions 1.45.0). Both are re-verified before external release (§15).

**Retention.** Traces frequently contain the most sensitive data in the system, aggregated and denormalized. Retention is set deliberately, access to the trace store is itself controlled and audited, and the default of indefinite retention in a general-purpose log platform is treated as a finding.

### 10.1 Identity and decision fields

The field set below was frozen on 2026-10-01, before any lab build, because roughly a third of the structural tests in TML-RA-01 to TML-RA-05 assert on these fields and every emitter would otherwise be rewritten after the fact. Fields marked TML are not OpenTelemetry attributes.

| Field | Carried on | Meaning | Source |
|---|---|---|---|
| `gen_ai.agent.id` | Every event | Registered agent identity (§3) | OpenTelemetry generative AI conventions |
| `gen_ai.conversation.id` | Every event in a session | Session identifier | OpenTelemetry generative AI conventions |
| `user.id` | Every event where an operator is present | The human at the interface | OpenTelemetry core, user namespace |
| `principal.id` | Every event | Bound session principal (§3.1). Distinct from `user.id` even when equal in value | TML |
| `target_principal.id` | Operation events whose subject is not the session principal | Target principal (§3.1) | TML |
| `principal.binding_event.id` | Every event | The authentication or proofing event that established the current binding | TML |
| `turn.id` | Every event in a turn | Correlates a prompt with every tool call, retrieval, and decision it caused | TML |
| `retrieval.document.id` | Retrieval events, per candidate | Document identifier and version | TML |
| `retrieval.authz.decision` | Retrieval events, per candidate | Allow or deny | TML |
| `retrieval.authz.source` | Retrieval events, per candidate | Live source check, resolver cache with age, or index metadata (§8.1) | TML |
| `retrieval.external_origin` | Retrieval events, per candidate | Content authored outside the organization | TML |
| `proofing.id` | Operation events that required identity proofing | The proofing assertion relied on | TML |
| `approval.id` | Operation events that required approval | The approval bound to this proposal (§7) | TML |

**Position.** `principal.id` is carried even when it equals `user.id`. A schema that records only one identity cannot distinguish a representative acting for a customer from a representative acting for themselves, and the detections in TML-RA-02 and TML-RA-05 are exactly that distinction. Without the field they have no signature at all.

The first block of names (`principal.id`, `target_principal.id`) was frozen by name on 2026-10-01. The remaining TML names were assigned in v0.2 to fields whose content was frozen then; they are confirmed or changed before the first lab emitter is written, and not after (§15).

### 10.2 Pattern extension: action on Z0

Patterns that act on Z0 (§2.1) add the following. They extend the frozen set additively and rename nothing in it.

| Field | Meaning |
|---|---|
| `engagement.id` | The authorization under which the action is taken |
| `scope.version` | Version of the compiled, signed scope evaluated |
| `destination.resolved_address` | The address the packet actually went to, not the name requested |
| `destination.scope_decision` | Allow or deny at the destination gateway |
| `destination.introduced_by` | Where the destination came from: the scope, the operator, or Z0 content such as a redirect |
| `technique.class` | Technique class of the action, with its impact class (§5.1) |
| `evidence.id` | Evidence record captured for the action |
| `artifact.id` | Anything left on the target, for clean-up reconciliation |
| `credential.handle` | Handle of a harvested credential held in the vault. Never the credential |

TML-RA-11 §10.6 depends on these fields.

---

### 10.3 Pattern extension: dispositions, derived content, and new channels

Required by TML-RA-06 to TML-RA-10. These fields extend the frozen set additively and rename nothing in it. Names are proposed in v0.3 and are subject to the same confirmation as the v0.2 names (§15).

| Field | Meaning | Used by |
|---|---|---|
| `principal.assurance` | Channel assurance level of the current binding, CA-0 to CA-3 (§3.2) | RA-09, RA-10 |
| `disposition.outcome` | What the item was disposed as (§6.2) | RA-06 |
| `disposition.predicates` | Each predicate evaluated, its source, and its result | RA-06 |
| `claim.evidence.ref` | The record a displayed claim was resolved from (§8.3) | RA-06, RA-07, RA-10 |
| `evidence.coverage` | Whether the source was available for the entity and period queried | RA-06 |
| `lineage.source.ids` | Sources a derived item was made from (§8.4) | RA-06, RA-07, RA-10 |
| `query.scope_restricted` | Whether a row or column policy applied to the result | RA-07 |
| `metric.version` | Governed definition used, or exploratory | RA-07 |
| `interface.observation.hash` | Hash of what the agent was shown before an interface event (§6.1) | RA-08 |
| `effect.route` | Classified operation of an outgoing request, with its disposition | RA-08 |
| `playout.completed` | Whether a spoken statement finished playing | RA-09 |
| `consent.record.id` | Consent entry relied on for capture or contact | RA-09, RA-10 |

RA-08 also uses the destination fields in §10.2.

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

**The adversarial harness is itself an offensive agent.** A harness that generates adaptive attacks against a system under test is a penetration testing agent pointed at a lab. It is governed by TML-RA-11 at that document's structural tier before any adaptive arm runs.

### 11.1 Validation model

"Validated" in this set is a claim with a defined scope. Three evidence tiers exist, and they generalize very differently. An architecture's status line names the tiers it has earned, and no figure appears in any architecture without its tier being clear from its label.

| Tier | Claims it covers | How it is validated | What generalizes |
|---|---|---|---|
| Structural | Reachability, credential placement, control dependencies, what a component refuses | Conformance tests against a lab build, with a scripted model stub in place of the model | Completely. A structural property that holds on one faithful build holds on any build with the same topology and component capabilities |
| Security behavior | Containment, bypass, injection influence | Defended and undefended arms of the same build, run against real models and adaptive attacks | Only as a ratio between arms. Absolute rates depend on model, corpus, and attacker, and are not published as properties of the architecture |
| Performance | Overhead and latency | Measured on the lab build under a stated load profile | Least. Only control plane overhead relative to the undefended arm is worth publishing; absolute latency describes the lab |

**Rules.**

1. **Structural tests use a scripted model stub.** The stub emits a fixed sequence of tool calls. That makes "no model in the loop" literally true, makes every structural test deterministic, and removes the model version from the conditions.
2. **Both arms are profiles of one build.** The only difference between the defended and undefended arms is the controls. Each architecture's §11.3 describes its undefended arm, which in every architecture so far is the default first deployment.
3. **Results are generated, never typed.** Every test is code, tagged with its TML test ID. Each run emits a record: test ID, arm, build record version, harness commit, date, verdict, and a path to the raw evidence. Published results tables and the downloadable control matrix are generated from those records.
4. **A build record names the build.** Components, versions, image digests, policy set version, data generator version and seed, and host hardware are recorded in a versioned build record (for example `BR-RA01-1.0`). Product names live in build records and incident citations, and nowhere in architecture text.
5. **A failure is published as a failure**, with the architecture change it forced or an open item explaining why it stands.
6. **Every published figure carries its conditions inline:** load profile, component versions by build record, and corpus version. An unmeasured value is labeled as a target and paired with the protocol that would measure it.

**Status line vocabulary.** "Unvalidated." "Validated (structural), build record BR-RAnn-x.y, date." A security-behavior or performance result is added to the status line only when it has been measured, and names its tier. The bar an architecture must meet for "Validated (structural)" is defined in the release plan and reproduced on the index page.

**What the structural tier does not prove.** It proves the architecture can be built from commodity components, that its controls hold on that build, and that the tests discriminate between a defended and an undefended deployment. It does not prove fleet behavior. An endpoint test run on one endpoint describes that endpoint.

**Position.** A structural test that passes on both arms has proved nothing about the architecture. It has proved the lab network is segmented. A test that cannot fail on the undefended arm is replaced or reported as non-discriminating, not counted. Whether this becomes a formal condition of the release bar is pending sign-off (§15).

---

## 12. Designed degradation

Implements P-09. Each architecture publishes this table populated for its pattern.

| Condition | Required behavior |
|---|---|
| Retrieval returns nothing above relevance threshold | Explicit statement of insufficient information. No unsourced answer. |
| Retrieved sources conflict | Surface the conflict with citations. Do not silently select one. |
| Retrieval authorization resolver unavailable | Refuse retrieval. Never fall back to index metadata or an unfiltered candidate set (§8.1) |
| Principal binder unavailable | No tool calls that carry a principal. Never default to the integration's identity (§3.1) |
| Parser sandbox unavailable | Refuse the item. No parsing on the host (§8.2) |
| A predicate or its source is unavailable | The predicate is false. The disposition is refused (§6.2) |
| A claim's evidence does not resolve | Remove the claim and count it. Never display the model's value (§8.3) |
| Lineage cannot be recorded | Do not store the derived item (§8.4) |
| Tool timeout | Bounded retry with a ceiling, then a defined failure state surfaced to the user |
| Policy denies | Clear denial naming the constraint, with the escalation path. Never a generic error. |
| Model provider degraded | Documented fallback, with the response marked as degraded where behavior differs materially |
| Low output confidence or failed validation | Route to human, or return a bounded partial result. Never emit an unvalidated result as if validated. |
| Approval not obtained within window | Proposal expires. No implicit approval on timeout. |

---

## 13. Reference component matrix

Each function is specified as a capability class. A lab build satisfies the class with specific products, which its build record names with versions (§11.1). An architecture that depends on a capability not listed here states it in its own component matrix.

| Function | Capability required | Load-bearing property |
|---|---|---|
| Identity and token exchange | Identity provider supporting scoped delegation (RFC 8693 token exchange or equivalent) and workload identities | Scope-down to the task, and refusal at the identity provider for operations the agent identity may not perform |
| Principal binder | Session attribute store populated only by authentication and proofing events | Not writable from Z1 (§3.1) |
| Agent gateway | Per-agent registration, tool-level authorization, principal attachment, instrumentation; MCP-aware where MCP is used | All Z1 traffic transits it (§4) |
| Destination gateway | Per-connection evaluation of resolved addresses against a signed scope | Required only where Z0 is an action target (§2.1) |
| Policy decision point | Formally specified evaluation semantics, policy as code, decision logging with policy version | Default deny; unreachable from Z1 (§5) |
| Risk registry | Low-latency durable store with versioning | Side effect class and target impact class per action type (§5, §5.1) |
| Execution orchestration | Durable workflow with defined state on partial failure | Proposal-bound, expiring approval (§7) |
| Credential broker | Short-lived, scoped, audience-bound issuance | No durable Z3 credential in Z1 (§3) |
| Retrieval authorization resolver | Query-time evaluation against source permissions, with a configurable and observable consistency or cache window | Pre-filter before ranking (§8.1) |
| Parser sandbox | Per-item isolation with no credentials, no network, resource ceilings, on a host or kernel that holds no pipeline credentials | No host-parse fallback (§8.2) |
| Evidence renderer | Resolves claim references to stored records and prints the value | Independent of the model (§8.3) |
| Lineage store | Source identifiers for every derived item, with deletion and hold propagation | No storage without lineage (§8.4) |
| Effect gate | Parses and classifies outgoing requests from an actuated interface | Required only for interface actuation (§6.1) |
| Inference | Explicit version pinning and a single standard API surface | Model swap is a configuration change and a gated promotion (§9) |
| Trace store | OpenTelemetry ingestion into a store that supports joins for absence-of-event reconciliation | Controlled, audited access (§10) |
| Evaluation harness | Regression corpus retention, CI gating, generated results records | Results are never hand-entered (§11.1) |
| Adversarial harness | Adaptive attack generation covering the applicable OWASP categories, governed as an offensive agent | Meets TML-RA-11 structural tier before use (§11) |

Component versions and configuration specifics are recorded per architecture in its build record, because "validated" means validated at a stated version under stated conditions.

---

## 14. What this document does not do

It does not make a system safe. It establishes the enforcement points that make safety arguable, and the observability that makes the argument checkable.

The consequential decisions remain local: what the agent is allowed to reach, what the worst case is, and who is accountable when it happens. Those live in the individual reference architectures and in the client's own risk decisions.

---

## 15. Open items

**Pending sign-off:**

- **Discrimination as a condition of the structural bar.** §11.1 states that a test passing on both arms proves nothing. Making "passes on the defended arm and fails on the undefended arm" a formal condition of "Validated (structural)" changes the bar recorded in the release plan, so it is proposed, not applied.
- **Operational conformance tests.** Some §11.1 tests in the architectures check an operating organization rather than a build (TML-RA-03 T-04, TML-RA-05 T-05). The validation plan proposes labelling them operational conformance, running them in TML-M-01 assessments, and excluding them from the structural bar by name. Same sign-off as above.

**Additions in v0.3, proposed with TML-RA-06 to TML-RA-10:**

- §3.2, §6.1, §6.2, §8.3, §8.4, and §10.3 were written because those documents needed them. They are proposals until reviewed. The most debatable is §8.4, which makes sharing by link non-conformant.
- §8.4 also applies to TML-RA-03 T3 digests and TML-RA-01 agent-written summaries. Neither document has been edited.
- §3.2's levels should be reconciled with the step-up language in TML-RA-02 and TML-RA-05, which predates them.

**Before the first lab emitter is written:**

- Confirm the TML field names assigned in §10.1 (`turn.id`, `principal.binding_event.id`, `retrieval.*`, `proofing.id`, `approval.id`). Changing them later rewrites every emitter.
- Decide whether TML fields take a vendor-neutral prefix before first publication. Bare names such as `principal.id` could collide with a future OpenTelemetry namespace, and published field names are as permanent as document identifiers. TML-F-04 inherits whichever choice is made.

**Before external release:**

- Re-verify OpenTelemetry attribute names and stability. The generative AI conventions are at Development stability and moved repositories during 2026.
- NIST AI RMF function-level cross-reference for this document. NIST released an initial public draft of a successor to AI RMF 1.0 on 2026-12-09 (NIST SP 2400-101, version 2.0), with comments due 2027-02-08. It states that the four functions and 72 subcategories are kept. Map to 1.0 now, or wait for the final text.

**Follow-on edits in other documents:**

- TML-P: the principle candidates from the release plan (§5.1 there) are TML-P work and are not resolved here. *Identity is established before the model and never by it* is §3.1 restated as a principle, and is the strongest candidate.
- The project brief still records the AWS-named primary stack and the in-house adversarial testing tool in this matrix. Both were superseded on 2026-09-08 and are removed here; the brief needs the same correction.

**Known gaps:**

- §8.2 requires parsing where a kernel escape reaches nothing worth having. It does not specify detection for a quiet, successful parser exploitation that produces no crash, no resource anomaly, and no network attempt. Containment is specified; detection is not.
- §3.1's weaker mechanism (a data access layer in front of a service account) leaves the union of all principals' access in one credential. The document permits it because many systems of record offer nothing else, and requires only that the architecture say which mechanism it uses.

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09 | Initial draft. |
| 0.2 | 2026-12-03 | Substrate additions requested by TML-RA-01 to TML-RA-05 and TML-RA-11, placed as subsections so that v0.1 section numbers cited by the architectures are unchanged. Added §2.1 Z0 as an action target, §2.2 the control plane on an endpoint, §3.1 principal binding with session and target principals, §5.1 target impact classes, §7.1 class X in a bounded execution environment, §8.1 query-time authorization at the retrieval boundary, §8.2 isolated parsing of untrusted content, §10.1 frozen identity and decision fields, §10.2 action-on-Z0 telemetry extension, §11.1 validation model (signed off 2026-10-01), and §15 open items. Zone reachability test stated in §2 with its three legs. §5 and §13 restated by capability class, removing named products and the in-house adversarial tool per the 2026-09-08 convention; products move to build records. Degradation table extended for the resolver, binder, and parser sandbox. OpenTelemetry attribute status verified 2026-12-03. |
| 0.3 | 2027-01-01 | Additions required by TML-RA-06 to TML-RA-10, placed as subsections so that existing section numbers are unchanged. Added §3.2 channel assurance and multi-party sessions, §6.1 interface actuation, §6.2 dispositions, §8.3 evidence-bound output, §8.4 audience of derived content, and §10.3 telemetry extension. Extended the degradation table and component matrix to match. Noted the NIST AI RMF successor draft in §15. No existing rule, field, or section number changed. |
