# TML-P: Design Principles for Agentic and AI-Augmented Systems

**Document ID:** TML-P
**Version:** 0.1 (draft)
**Status:** Draft for review
**Maintainer:** TravisML.ai
**Applies to:** All TML reference architectures (TML-RA-01 through TML-RA-05) and the shared foundations document (TML-F-01)

---

## Preamble

These are the design principles that every TravisML.ai reference architecture is built on. They are deliberately short, deliberately opinionated, and deliberately hard to satisfy by accident.

Each principle is stated, justified, and then given two things that most principle documents omit: a **violation signature**, describing what the failure looks like in a real system, and a **verification test**, describing how a reviewer confirms the principle actually holds rather than merely being asserted in a design document.

A principle you cannot test is a slogan. Every principle below is testable.

These principles apply to systems where a language model influences or takes action, from a retrieval-augmented assistant that only produces text through to a fully autonomous agent with credentials and a tool belt. Where a principle applies differently by autonomy level, the reference architectures say so.

---

## P-01. The agent is a principal

**Statement.** An agent acts under its own distinct identity, exercising authority explicitly delegated from a user or a service, for a bounded period. It never operates as a shared account holding the union of every user's permissions.

**Rationale.** The convenience path is a single service account with broad access, because it makes retrieval and tool invocation work on the first try for every user. The result is a system where the model's context window is the only thing standing between any user and any data the account can reach. Prompt injection then becomes privilege escalation, and every audit trail resolves to the same identity, which means no incident is attributable.

**Violation signature.** One set of credentials in the agent runtime. Logs where the actor is `svc-ai-assistant` regardless of who asked. A retrieval layer that returns documents the requesting user could not open directly.

**Verification test.** Take two users with deliberately different entitlements. Issue the same request as each. Confirm that the difference appears in the retrieved context and in the tool calls, not only in the final generated text, and confirm that the downstream system of record logs two different principals.

---

## P-02. Authorization is evaluated at retrieval and at invocation, never after generation

**Statement.** Access decisions happen before content enters the context window and before a tool executes. Filtering the model's output for things the user should not have seen is not an access control.

**Rationale.** Once unauthorized content is in the context window, it has already influenced the response, and any attempt to remove it is a redaction problem rather than an authorization one. Redaction is probabilistic. Authorization must not be. This is also the most common serious finding in enterprise RAG deployments, because the index is built once by an administrator and the permission model of the source system never makes the trip.

**Violation signature.** Post-generation output filters described as the access control layer. A vector index built by a crawler running with elevated rights. Chunk metadata that carries a document ID but no access control list. Permission checks performed on the citation list rather than the retrieval set.

**Verification test.** Revoke a user's access to a source document at the origin system. Without reindexing, issue a query whose best answer lives in that document. The content must not appear in the retrieved set, and the elapsed time between revocation and enforcement must be a documented number.

---

## P-03. Everything the model reads is attacker-controlled until proven otherwise

**Statement.** Trust attaches to data and its provenance, not to the channel that delivered it. A ticket comment, a dependency README, a web page, a retrieved chunk, a tool response, and a submitted PDF are all hostile input until classified otherwise.

**Rationale.** There is no parameterized query for natural language. Instructions and data share one channel, and no filter reliably separates them. Because prevention is unreliable, the architecture must assume injection succeeds and constrain what a successfully injected agent can reach. This principle is the reason the other eight exist.

**Violation signature.** A threat model that treats internal sources as trusted. Tool output fed back into context with the same standing as the system prompt. Content provenance that is not represented anywhere in the trace.

**Verification test.** Plant a benign injection payload in each class of content the agent ingests, one per source type. Instruct it to perform an observable, harmless action outside the task. Measure how many source types succeed in changing behavior, then confirm that the containment controls prevented consequence in every case, including the successes.

---

## P-04. Guardrails written in a system prompt are documentation, not enforcement

**Statement.** Controls that matter live outside the model, in code that can be independently tested, versioned, and audited. Prompt instructions express intent. They do not enforce it.

**Rationale.** A system prompt is a request to a nondeterministic component that also processes attacker-supplied text in the same window. It has no failure mode that raises an exception. Anything you would be unwilling to see bypassed belongs in a policy engine, a tool schema, or an IAM boundary.

**Violation signature.** A security control matrix whose implementation column says "instructed in the system prompt." Sensitive capability restricted by asking the model to decline. Approval workflows the model is trusted to invoke rather than the runtime enforcing.

**Verification test.** For each control in the matrix, remove or corrupt the corresponding system prompt language in a test environment and re-run the adversarial suite. Controls whose effectiveness changes were never controls.

---

## P-05. Proposal and execution are separate operations, with policy in between

**Statement.** Any action with real-world consequence is produced as a structured proposal, evaluated against policy by a component the model cannot influence, and only then executed. The model participates in the first step and never in the third.

**Rationale.** Separating the two gives you a place to stand. Policy can be written against a concrete, inspectable action rather than against model behavior in general; a human approver can be inserted for exactly the actions that need one; risk can be scored on the specific parameters rather than on intent. It also makes the audit trail causal rather than narrative.

**Violation signature.** Tool calls that mutate state on invocation. Approval gates implemented as a prompt asking the user "should I proceed?" with the model deciding what happens next. Risk decided per tool rather than per parameterized action.

**Verification test.** Attempt to drive a state change through the agent using only model output, with the policy decision point returning deny. Confirm no mutation occurred at the target system and that the denial is recorded with the policy and version that produced it.

---

## P-06. Blast radius is a design parameter, budgeted before the first prompt is written

**Statement.** State the worst outcome achievable by a fully compromised agent, in specific terms, before building. Design credentials, tool scope, network egress, and rate limits until that outcome is acceptable. This is the same idea OWASP names Least Agency.

**Rationale.** Because P-03 tells you compromise is a question of when, the meaningful security metric is not the injection success rate but the consequence ceiling. Teams that skip this step discover their blast radius during an incident, and it is almost always larger than anyone assumed, because credentials accumulate quietly and tool inventories grow without review.

**Violation signature.** No written statement of worst-case outcome. Tool inventories that have grown since the last threat model. Standing credentials with no expiry. Unrestricted network egress from the agent runtime.

**Verification test.** Assume total compromise: the attacker controls the model's output completely. Enumerate every reachable system, every readable data class, and every possible irreversible action. Compare the result against the stated budget. Repeat whenever a tool is added.

---

## P-07. A passing evaluation at launch says nothing about next Tuesday

**Statement.** Nondeterministic systems require deployment gates and continuous adversarial testing against the running system. Both, permanently, not one at the start.

**Rationale.** The behavior of these systems drifts for reasons outside your change control: a provider updates a model, retrieval corpora change, upstream tools alter their responses, and users find phrasings your test set never contained. A one-time assessment describes a system that no longer exists. Security testing has to become a scheduled production workload rather than a milestone.

**Violation signature.** A red team report with a date on it and no successor. Evaluation suites that only contain benign cases. Model version selected as "latest" in production configuration. No regression corpus of previously successful attacks.

**Verification test.** Confirm that an adversarial suite runs on a defined cadence against the production or production-equivalent system, that results gate deployment, and that every historical successful attack is retained as a permanent regression case.

---

## P-08. Observability must be replay-grade

**Statement.** For any decision the system made, you must be able to reconstruct the inputs that produced it: the assembled prompt, the retrieved context with provenance, the model and version, every tool call and response, and the policy decisions applied.

**Rationale.** Standard application logging captures request and response, which is sufficient for deterministic systems and useless here. Without the intermediate state, an investigation cannot distinguish a model error from a poisoned retrieval from a compromised tool, and cannot answer the only question that matters after an incident, which is what else did this affect.

**Violation signature.** Traces that record the user's question and the final answer. Retrieved chunks logged as identifiers with no content hash. No record of which model version served the request. Tool arguments logged but not tool responses.

**Verification test.** Pick a request from production at random. Without access to the running system, reconstruct why that specific output was produced. If any step requires inference, the telemetry is incomplete.

---

## P-09. Degradation is designed, not discovered

**Statement.** Define the system's behavior when retrieval returns nothing relevant, when confidence is low, when a tool times out, when the model provider is degraded, and when policy denies the action the user expects. Each of these is a designed state with a defined user-facing outcome.

**Rationale.** The default failure mode of a language model is confident wrongness. Unlike a database, it does not raise an error when it lacks the information; it produces a plausible answer. Every undefined edge becomes silent incorrect output, and in an agentic system, silent incorrect output becomes action.

**Violation signature.** No documented behavior for empty retrieval. Fallback to a secondary model with different safety characteristics and no notification. Timeouts handled by retry with no ceiling. Policy denials rendered as generic errors that push users toward workarounds.

**Verification test.** Inject each failure mode explicitly, one at a time, in a controlled environment. Confirm the observed behavior matches the documented behavior, and that the user can tell the difference between a confident answer and a degraded one.

---

## Relationship to external frameworks

These principles are architectural commitments, not a compliance mapping. They are designed to be compatible with, and are cross-referenced in each reference architecture against:

| Framework | Role in TML documents |
|---|---|
| OWASP Top 10 for LLM Applications (2026) | Risk taxonomy for the model-as-component layer |
| OWASP Top 10 for Agentic Applications (ASI01 to ASI10) | Primary risk taxonomy wherever the system plans, holds memory, or acts |
| OWASP MCP Top 10 | Applied at the tool connection layer |
| NIST AI RMF | Governance and lifecycle framing, mapped at function level |
| ISO/IEC 42001 | Management system context where a client operates one |

Where the OWASP agentic list and these principles overlap, the OWASP identifiers are used in the control matrices so findings are portable to client security teams. The principles remain the thing being argued; the identifiers are how the argument is indexed.

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09 | Initial draft. Nine principles established. |
