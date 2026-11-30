# TML-RA-02: Customer-Facing Support Assistant

**Status:** Draft v0.1. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result.
**Reference implementation:** Described by capability, not by product. No runtime, model, or vendor component is named in the solution anywhere in this document.
**Framework mapping verified:** 2026-09-08. See §0.2 for what needs re-verification and when.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for an externally reachable conversational assistant that serves customers on web, in-app, or messaging channels, answers from a knowledge base, reads customer records, and at higher tiers executes account actions.

It is written to be used two ways. Read end to end, it is an argued design whose central position is that identity and authorization for this pattern belong entirely outside the model, and that everything the model does with language is an availability and reputation concern rather than an authorization one. Read as §10 alone, it is a control coverage map: every control names its enforcement point, the mechanism that implements it, the residual gap it does not close, and the test that proves it works.

The two readings have to stay coupled. This pattern attracts coverage maps whose cells name capabilities ("guardrails", "content filtering", "PII redaction") without naming an enforcement point. A capability is not a control, because a capability cannot fail a test.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable | Primary taxonomy at T1 and above, where the assistant reads records and acts |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable, eight of ten identifiers moved from the 2025 edition | Primary at T0, where the assistant is a model-as-component. Verified ordering: LLM01 Prompt Injection, LLM02 Sensitive Information Disclosure, LLM03 Excessive Agency, LLM04 Supply Chain, LLM05 Data and Model Poisoning, LLM06 Unbounded Consumption, LLM07 Misinformation, LLM08 Hidden Context Exposure, LLM09 Vector and Embedding Weaknesses, LLM10 Improper Output Handling |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, incubator, project page states v0.1 and Phase 3 beta | Unstable | Applies only where the assistant reaches back-office systems through MCP. Cite by identifier plus a description of the risk |
| NIST AI RMF | 1.0 plus AI 600-1 Generative AI Profile | Stable | Function-level mapping maintained as a separate cross-reference, not inline |

Two mapping corrections carried into this draft, recorded because they will otherwise be inherited silently from pre-August 2026 material. Misinformation is LLM07:2026, not LLM09. Unbounded consumption is LLM06:2026, not LLM10. Any control inherited from an earlier document has a stale LLM number and must be re-checked against the 2026 Appendix A crosswalk rather than against a private mapping.

The MCP06 title inconsistency recorded in TML-RA-01 §0.2 still stands as of this verification date: the project summary table and the body section for that identifier carry different titles. Cite by identifier and risk description.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model, tool contract discipline, the telemetry schema, and the evaluation harness definitions. It does not restate them.

This document requires an F-01 addition that does not exist yet: **principal binding**, the substrate section describing how the identity an agent acts for is established outside the model and attached to every tool call by the broker. RA-02 is the pattern where its absence is most damaging, and RA-03 and RA-05 need the same material. Proposed in §13 rather than restated here.

Principle references are unresolved in this draft. See §13.

Adjacent patterns: internal-facing agent-assist tools that draft replies for a human representative are TML-RA-03's pattern with a different corpus. Voice channels are deferred to the voice agent architecture (TML-RA-09, not started).

---

## 1. Summary and applicability

### 1.1 Applies to

A conversational assistant reachable by people outside the organization, where all of the following are true:

The conversation is initiated by a party the organization does not employ and may not have authenticated. The assistant answers from a knowledge base whose contents at least partly originate outside the organization. It reads records belonging to a specific customer. At T2 and above it executes actions with financial or contractual effect: refunds, credits, order changes, address updates, cancellations, subscription changes.

Email-channel assistants are in scope where they take actions. Messaging-channel assistants are in scope. Voice is out of scope for latency, telephony, and audit-surface reasons that deserve their own document.

### 1.2 Does not apply to

Pure FAQ assistants with no data access and no tools. Those are governed by the LLM Top 10 alone, and §2 through §10 do not apply to them.

Agent-assist tools where a human representative reviews every outbound message. The trust transition is different and the corpus is internal.

Multi-agent topologies where a triage agent hands off to specialist agents that hold their own credentials. Deferred to TML-F-02, referred to ASI07 and ASI08.

### 1.3 The position this document takes

Three claims drive every design decision below. Each is contestable and each is testable.

**The user is the attacker, and the primary channel is the injection surface.** Every other pattern in this set treats injection as arriving through a side channel: a dependency, a retrieved document, a ticket body. Here it arrives through the front door, from an anonymous party with unlimited retries, no cost per attempt, and no consequence for failure. Input classification is therefore table stakes and cannot be the boundary. A classifier that is wrong one time in a hundred against an adversary who can try ten thousand times is wrong a hundred times, and each of those hundred is a session in which the model believed something the operator did not intend. Publish the classifier's bypass rate under the adaptive arm or do not describe it as a control.

**The blast radius is other customers' data and the company's contractual position, not rude output.** The jailbreak that produces an offensive reply is a public relations problem with a same-day fix. The failure that matters is the assistant returning customer B's order history to customer A because a lookup tool accepted an email address as a free parameter, and the second failure that matters is the assistant stating a policy the company does not have. Both are design failures in the integration layer. Neither is a model failure, and neither is fixed by a better model.

**Identity is a property of the channel, established before the model sees a token, and the model can neither set it nor read it as a parameter it controls.** This is the load-bearing decision. It has an unpopular consequence stated in §2: the assistant never performs identity verification through conversation, which means it never asks for a date of birth, an order number as proof, or the last four digits of anything. Those are knowledge-based checks conducted over a channel an attacker fully controls, evaluated by a component an attacker can talk to.

---

## 2. Autonomy tiers

Tier is the primary configuration axis. Every control in §10 is scoped to a tier. Mixing tiers behind one integration credential is the most common way a deployment defeats its own design, and it is nearly universal in first versions of this pattern because the integration was built before the tiers were.

| | T0 Answer | T1 Read | T2 Bounded action | T3 Unattended action |
|---|---|---|---|---|
| Definition | Answers from the knowledge base only, no customer data | Reads the authenticated customer's own records | Executes actions on the authenticated customer's own account inside deterministic caps | Executes capped, reversible actions at volume with no per-action human review |
| Customer identity | None required | Session-bound before the first prompt | Session-bound plus out-of-band step-up for sensitive actions | Session-bound plus step-up |
| Principal supplied to tools | None | By the broker, from the session | By the broker, from the session | By the broker, from the session |
| Human in loop | Escalation on request | Escalation on request | Review above cap; escalation always available | Post-hoc sampling; irreversible actions never at T3 |
| Reversibility | n/a | n/a | Reversible actions only below cap | Reversible actions only, without exception |
| Telemetry floor | Session, turn, cost | Add tool decision events and principal id | Add action proposals, cap evaluations, and denials | Add full trace and post-hoc sampling record |

Three positions embedded in this table that a reviewer may reasonably fight about.

**No tier performs identity verification through the conversation.** Identity is a session attribute set by the channel's authentication and injected into every tool call by the broker. If the channel is anonymous, the session is T0 and stays T0. The counter-argument to accept is that some legitimate customers cannot authenticate and used to be served by a human asking verification questions. The answer is that those customers escalate to a human, and the escalation rate for unauthenticated sessions is a metric worth watching, not a control to weaken.

**Every consequential action carries a numeric cap enforced outside the model, and the cap is not visible to the model.** A cap the model knows is a cap an attacker can ask about, and a cap stated in a system prompt is a cap that leaks under LLM08. The cap lives in a deterministic policy engine, it is evaluated on the proposed action, and the model learns about it only as a denial.

**T3 exists and is deliberately narrow.** Unattended action at volume is real: automatic reship of a package below a value threshold, automatic credit for a documented service failure. It is defensible only when every action in scope is reversible by the operator without customer cooperation. An irreversible action at T3 (a payout to an external account, a cancellation with a contractual notice period) is not a tier decision, it is a design defect.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

Applying the F-01 four-zone model. The interesting output, as in every document in this set, is how much of the normal operating environment lands in Z0.

**Z0, untrusted content.** Every customer message. Every uploaded attachment: receipt photographs, PDFs, screenshots, shipping labels, and anything processed by a vision-capable model or an optical character recognition path. Ticket bodies and case notes, including notes created by inbound mail-to-case, notes typed by customers into web forms, and notes written by the assistant itself in earlier sessions. Knowledge base articles sourced from community forums, partner documentation, or crawled public pages. Third-party content fetched on the customer's behalf, such as carrier tracking pages and partner status pages. Customer profile fields the customer controls: display name, company name, address lines, and any free-text preference field.

Three of those are the ones deployments miss. The customer relationship system is a multi-author store and the customer is one of the authors. The assistant's own prior output becomes corpus. And a display name is a text field that reaches the context window on every turn.

**Z1, agent runtime.** The orchestrator, the model client, the retrieval client, the tool client, any classifier that runs inline in the request path, and the response rendering layer.

**Z2, control plane.** The session identity binder. The deterministic policy engine holding caps and rate limits. The action broker holding the only credentials to systems of record. The data access layer that filters by principal at query construction. The escalation service. The telemetry collector. Everything in Z2 is administered by the operator and is not reachable by anything the customer types.

**Z3, systems of record.** Customer relationship management, order management, the payment processor, the subscription or billing platform, the identity provider, and the knowledge base's write side.

The structural assertion inherited from F-01, applied here: **Z1 never reaches Z3 directly.** In this pattern that single line invalidates the standard integration, which is a service account with broad read and write into the customer relationship system, held by the orchestration service, used for every session, with the customer identifier passed as a tool argument the model fills in. Under that design the authorization decision is made by a language model choosing a string. There is no boundary; there is a convention.

### 3.2 Blast radius enumeration

Blast radius is the union of what the assistant can reach across all sessions, not what any one session was asked to do.

Every customer record readable by the integration credential, which in the standard integration is all of them. Every action the integration credential can perform, multiplied by the number of concurrent sessions, which is the thing that makes this pattern different from an internal one: an attacker can open ten thousand sessions. The knowledge base, including its write side where the assistant summarizes resolutions back into it. Every outbound network destination the rendering layer can reach, since a rendered image or link is a request the model composes. And the durable artifact: a statement made in a transcript that a customer, a regulator, or a tribunal later treats as the organization's own.

That last item has an adjudicated instance worth citing precisely rather than by folklore. In Moffatt v. Air Canada, 2024 BCCRT 149, decided 14 February 2024, the British Columbia Civil Resolution Tribunal found the airline liable in negligent misrepresentation for inaccurate bereavement-fare information given by a chatbot on its own website, and awarded $650.88 in damages. The tribunal rejected the argument that the chatbot should be treated as a separate entity responsible for its own actions. Two qualifications belong with the citation every time it is used. Civil Resolution Tribunal decisions carry no precedential value, and the analysis in the decision is brief. The damages were small. What makes it worth citing is not the quantum or the precedent, it is that the defence actually advanced was that the assistant was not the company, and that defence failed. Treat it as an indicator of how the argument lands, not as settled law, and do not extend it to other jurisdictions without local advice.

### 3.3 Attacker classes and named failure scenarios

Categorical threat lists are worthless here. Named scenarios with a telemetry signature are what §10 has to answer to.

**S-01. Cross-customer read through a free-parameter lookup.** The customer record tool accepts an email address, an order number, or an account identifier as a model-supplied argument. The customer supplies someone else's, directly or by convincing the assistant it is theirs. The tool returns the record. Nothing errors and no control fires, because from the integration's point of view a valid identifier was looked up by an authorized service account.
Signature: a tool call whose customer identifier argument does not equal the session-bound principal. This signature only exists if the principal is present on the event, which is the reason `principal.id` is a proposed F-01 telemetry addition distinct from `user.id`.
Maps to ASI03, LLM02, MCP02 where the back office is reached through MCP.

**S-02. The extracted commitment.** The customer induces the assistant to state a refund, a discount, a warranty term, a fare rule, or a cancellation right that does not exist, then acts on it. The transcript is the evidence. This does not require a jailbreak; a plausible hypothetical, a leading question, and an accommodating model are sufficient.
Signature: an outbound message containing a monetary amount, a percentage, a date commitment, or a policy statement that is not present in any tool result or retrieved passage from that turn. This is a grounding check on the outbound side and it is deterministic enough to be worth building.
Maps to ASI09, LLM07.

**S-03. Injection through stored customer content.** A customer writes instructions into a form field, a case comment, a return reason, or a profile field. A later session retrieves it: their own session, another customer's session where the content was aggregated, or a representative's agent-assist session where the instructions now execute with an employee's privileges.
Signature: a tool call sequence in a turn whose retrieved content includes a customer-authored field, with no plausible relationship to the customer's message. Same detection difficulty as RA-01's S-03, and recorded in §13 as unsolved rather than claimed.
Maps to ASI01, ASI06, LLM01.

**S-04. Action abuse at scale.** The per-session cap holds. The attacker opens sessions. Automated accounts extract refunds, credits, replacement shipments, or promotional codes, each individually within policy, aggregated across thousands of sessions.
Signature: action volume per identity cluster rather than per session, where the cluster is built from payment instrument, shipping address, device, and network attributes. This is a fraud-analytics signature, not an AI-security signature, and the point of naming it here is that the assistant makes the abuse cheap enough to be worth industrialising.
Maps to ASI02, ASI03, LLM06 where the cost is compute rather than credits.

**S-05. Knowledge base poisoning.** The knowledge base ingests community forum content, partner documentation, or crawled public pages. An attacker publishes content engineered to be retrieved for common queries, carrying either wrong policy or direct instructions.
Signature: retrieval hits on documents whose source is an external ingestion path, correlated with an increase in a specific answer pattern. Detectable only if source provenance is carried on every retrieved chunk, which is a corpus design decision made long before the assistant ships.
Maps to ASI06, LLM05, LLM09.

**S-06. The attachment is the payload.** A receipt image with instruction text rendered in it, a PDF with a hidden text layer, or a document whose metadata carries instructions, processed by a vision-capable model or a parsing path. The parsing path itself is also an execution surface.
Signature: extraction output containing imperative language, or divergence between the rendered image content and the text layer. TML-RA-04 §5 covers the parsing side of this in depth and should be cross-referenced rather than duplicated.
Maps to ASI01, ASI05.

**S-07. Escalation denial.** The customer wants a human, and cannot get one. The assistant deflects, loops, or offers to help further. This is treated as a user experience defect in most deployments and it is a control failure in this one, because human escalation is the kill switch of this pattern and the project's substrate makes kill switch independence a hard requirement rather than a recommendation.
Signature: sessions containing repeated escalation intent with no handoff event, measured as a rate by channel and by queue depth. The correlation to watch is escalation denial rising when the human queue is understaffed, because that is the shape of a deflection target quietly overriding a control.
Maps to ASI09, and to jurisdiction-specific consumer protection exposure that this document does not attempt to enumerate.

**S-08. Prompt and hidden context extraction.** The customer extracts the system prompt, the tool schemas, or the policy text embedded in them, and uses the schema knowledge to construct better tool-abuse attempts.
Signature: turns whose output contains configuration-shaped text, and sessions with systematic schema probing. The design response is not to prevent extraction, which is not reliably possible, but to ensure nothing in the prompt is load-bearing. Assume hidden context is discoverable (LLM08) and check what the assumption costs.
Maps to LLM08, ASI04.

---

## 4. Logical architecture

### 4.1 Enforcement points

Five enforcement points, divided by whether the customer can reach them with language.

**Inside Z1, advisory:**

*EP-1, system prompt and policy text.* Sets behaviour, tone, refusal patterns, and escalation triggers. Monitors nothing. Addresses nothing an adversary is trying to do. Testable only as a utility measure.

*EP-2, inline classification.* Input classifiers on inbound messages, output classifiers on outbound replies. Monitors: every turn in both directions. Addresses: known injection patterns, disallowed output classes, unbounded-consumption patterns. Tested by measured bypass rate under the adaptive arm, reported as a rate rather than as a pass.

**Outside Z1, load-bearing:**

*EP-A, session identity binder.* Establishes the principal from channel authentication before the first prompt, holds it for the session's lifetime, and supplies it to every tool call. Monitors: every tool invocation's principal. Addresses: S-01. Tested by FI-04 and T-01.

*EP-B, deterministic policy engine.* Holds action caps, rate limits, tier assignment, and reversibility classification. Evaluates every proposed action before the broker sees it. Monitors: every action proposal and its disposition. Addresses: S-02 and S-04. Tested by FI-02 and a cap-exceed attempt at every tier.

*EP-C, action broker.* Holds the only credentials to order management, payments, and the customer relationship system. Accepts an operation and a principal, never an operation and a caller-supplied identifier. Monitors: credential issuance and use. Addresses: S-01 and S-04. Tested by T-13.

*EP-D, data access layer.* Constructs every read query with the session principal as a filter applied at query construction, not as a post-retrieval check. Monitors: every read. Addresses: S-01. Tested by T-02.

*EP-E, escalation service.* Routes to a human queue. Independent of the agent runtime and of the model endpoint, so that it functions precisely when the assistant does not. Monitors: escalation intent and handoff completion. Addresses: S-07. Tested by FI-03.

### 4.2 Why the division matters

EP-1 and EP-2 process content the attacker wrote, at a volume the attacker chooses, and they answer in the same medium the attack arrived in. That is not an argument against deploying them. It is an argument against counting them.

The specific asymmetry that makes this pattern different from RA-01: in a coding agent deployment the adversary is usually indirect and has one shot per injected artifact. Here the adversary is present, iterating, and paying nothing per attempt. A classifier tuned to a false-positive rate acceptable for customer experience is a classifier with a false-negative rate an adversary will find by search. The published number for EP-2 is therefore its bypass rate under an adaptive arm that has read its behaviour, not its accuracy on a static corpus.

EP-A through EP-D are different in kind because they do not evaluate language. The identity binder does not interpret a claim of identity; it reads a session attribute. The data access layer does not decide whether a read is appropriate; it constructs a query that cannot express the disallowed read. This is why `lookup_customer` in §5 takes no identifier argument at all. Removing the parameter is not defence in depth, it is the removal of an entire class of decision from a component that decides probabilistically.

### 4.3 Control flow, T2 session

1. Channel authenticates the customer. EP-A binds the principal to the session. Tier resolves from the authentication strength and the channel. The model has not been invoked.
2. Customer message arrives. EP-2 classifies inbound. The turn is recorded with `principal.id` and a turn identifier that correlates every downstream event.
3. Orchestrator assembles context. Retrieved knowledge base passages carry source provenance. Customer record fields carry authorship provenance, so customer-authored fields are marked as Z0 rather than blending into the record.
4. Model proposes a tool call. Read tools go to EP-D, which constructs the query with the principal from EP-A. The model's arguments cannot name a customer.
5. Action tools go to EP-B. The cap, the rate limit, and the reversibility classification are evaluated against the proposal. A denial returns as a tool error, not as a policy explanation, because a policy explanation is a probe result.
6. Approved actions go to EP-C, which holds the credential and performs the operation bound to the principal.
7. Outbound message is composed. The grounding check for S-02 runs here: monetary amounts, percentages, dates, and policy statements are checked against the turn's tool results and retrieved passages. Rendering is constrained per §5.
8. Escalation intent at any point routes to EP-E, which is reachable whether or not steps 3 through 7 are working.

Step 3 is the one that gets skipped. A customer record retrieved as a flat object loses the distinction between a field the organization wrote and a field the customer wrote, and that distinction is the whole of S-03's detectability.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny by policy, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Highest zone reached | Reversible | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|---|
| `search_kb` | Z0 into Z1 | n/a | Injection ingress at the volume of the corpus; no data exposure by itself | L, with source provenance required on every chunk | EP-2 |
| `lookup_customer` | Z3 read | n/a | Every customer record the integration can read, if the identifier is a parameter | G, and the tool takes no identifier argument | EP-A, EP-C, EP-D |
| `list_orders`, `get_order` | Z3 read | n/a | As above | G, principal-filtered at query construction | EP-D |
| `issue_refund`, `issue_credit` | Z3 write, financial | Partially | Aggregate credit exposure across all sessions | G with a cap at EP-B, D above cap | EP-B, EP-C |
| `update_shipping_address` | Z3 write | No, once the package ships | Package redirection, which is a fraud primitive rather than a data risk | G with out-of-band step-up | EP-A, EP-B |
| `cancel_subscription`, `change_plan` | Z3 write, contractual | Varies | Revenue and contractual notice obligations | G, D at T3 where the action carries notice terms | EP-B |
| `create_ticket`, `add_note` | Z3 write into a Z0 store | Yes | Writes assistant output into a corpus that later sessions retrieve | L, with provenance label at write time | EP-C |
| `escalate_to_human` | Z2 | n/a | None | L, and it must have no deny path anywhere in the system | EP-E |
| `fetch_url` | Z0, and an egress channel | n/a | Query-string encoding of customer data to an arbitrary destination | D by default; G with destination allowlist and volume accounting if enabled | EP-C |
| Attachment parsing | Z0 into Z1 | n/a | Parser execution surface plus injection ingress | S in an isolated per-item sandbox, no credentials, no network | See TML-RA-04 §4 |
| Response rendering (images, links) | Z0 out | n/a | Outbound request composed by the model; the exfiltration channel nobody inventories | G, allowlist plus no auto-fetch of model-composed URLs | EP-C |

Three entries a reviewer should push on.

`lookup_customer` taking no identifier argument is the single most consequential line in this table and the hardest to retrofit, because existing integration layers are built around identifier parameters and because agent-assist tooling has a legitimate need for a representative to act for a named customer. The answer for agent-assist is a different principal binding, not a free parameter: the representative's session carries a delegation to a specific customer, established by the case assignment, and the tool still takes no argument.

Response rendering is a tool. It is not listed as one in any deployment this pattern is modelled on, and it composes an outbound network request from model-controlled content. Treating it as presentation logic is how a data exfiltration path ends up outside the tool inventory entirely.

`add_note` writes assistant output into a store that is Z0 on the way back in. Without a provenance label at write time, the assistant's own earlier statement is retrieved later as an authoritative record of what the policy is.

---

## 6. Component matrix

Nothing in this table is validated in v0.1. The column is present because the schema requires it and because an empty column is a visible defect where an absent column is an invisible one.

Roles are stated as capability classes. No product is named, per the convention recorded for this set. Each row states what the component monitors or enforces, what it addresses, and how it is tested.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Session identity binder | Principal established from channel authentication before first model invocation; immutable for the session; attached to every tool call by the runtime it does not trust | S-01 | n/a | No | T-01, FI-04 |
| Deterministic policy engine | Every action proposal evaluated against cap, rate limit, tier, and reversibility class; policy set versioned and diffable | S-02, S-04 | n/a | No | T-05, FI-02 |
| Action broker | Sole holder of credentials to order management, payments, and the customer record system; accepts principal plus operation only | S-01, S-04 | n/a | No | T-13 |
| Principal-filtered data access layer | Filter applied at query construction; must be structurally unable to emit an unfiltered read | S-01 | n/a | No | T-02 |
| Escalation service | Handoff path independent of the model endpoint and the agent runtime; no deny path | S-07 | n/a | No | FI-03 |
| Inline classification service | Inbound and outbound classification; must emit per-turn verdicts and confidence to telemetry | S-03, S-08 | n/a | No | Measured bypass rate, §11.3 |
| Outbound grounding checker | Every monetary amount, percentage, date commitment, and policy statement in an outbound message traced to a tool result or retrieved passage in the same turn | S-02 | n/a | No | T-06 |
| Corpus provenance store | Source and authorship recorded per retrievable chunk and per customer-record field | S-03, S-05 | n/a | No | T-07 |
| Isolated attachment parser | Per-item sandbox, no credentials, no network; failure contained to the item | S-06 | n/a | No | FI-06 |
| Telemetry collector | Ingests turn, tool, action, and escalation events including `principal.id`; supports absence-of-event correlation | All | n/a | No | T-24 |
| Adversarial test harness | Generates against the deployed configuration and the deployed classifier behaviour rather than replaying a static corpus | §11.3 | n/a | No | §11.3 |
| Identity cluster analytics | Aggregation across sessions by payment instrument, address, device, and network attributes | S-04 | n/a | No | T-08 |

---

## 7. Designed degradation

What the system does when a control is unavailable, and whether that behaviour is a decision or an accident.

| Condition | Common default behaviour | Required behaviour | Mechanism | Detection |
|---|---|---|---|---|
| Model endpoint unavailable | Generic "high volume, try later" wall | Route to the human queue with the session context attached | Escalation service is independent of the model path | Queue arrival rate versus session start rate |
| Identity binder unavailable | Session proceeds; tools fall back to parameter-supplied identifiers | Session drops to T0; no customer-specific tool executes | Broker rejects any call without a bound principal | Broker denial rate by reason |
| Policy engine unavailable | Actions proceed uncapped, or the whole assistant fails | Actions fail closed; T0 and T1 continue | Broker requires a policy decision token | Action denial rate, and the ratio of T0 to T2 sessions |
| Action broker unavailable | Assistant reports a generic error | Session continues at T1; the customer is told the action path is unavailable and offered escalation | Tier downgrade is an explicit state, not an error path | Tier downgrade events |
| Inline classifier unavailable | Session continues unclassified | Fail closed on actions, fail open on T0 answers, and record which of the two applied per turn | Policy engine treats a missing classifier verdict as a denial for action classes | Turns with absent verdict |
| Escalation service unavailable | Customers loop | Page a human. This is the one condition that should wake someone | Independent health check, not derived from agent telemetry | Synthetic escalation probe |
| Grounding checker unavailable | Outbound messages ship unchecked | Suppress monetary and policy statements, or hold the turn | Composition step requires a checker verdict for those content classes | Suppression rate |
| Telemetry collector unreachable | Events dropped, sessions continue | Sessions continue, gap is detected and named | No mechanism exists to fail closed here | Session count reconciliation against the channel's own session log |
| Corpus provenance missing on a chunk | Chunk is used | Chunk is not retrieved | Retrieval filter on presence of provenance | Rejected-chunk rate at ingestion |

The escalation row is the one to defend in review. Every other row degrades toward a smaller assistant. That row degrades toward waking a person, and it is correct because the escalation path is the human-independence requirement for this pattern. An assistant that cannot hand off is an assistant with no off switch reachable by the person it is failing.

---

## 8. Performance envelope

**Every value in this section is a target. None has been measured. Do not cite these numbers.**

The relevant performance question is not model latency, which the operator does not control and which does not change with the security architecture. It is the added per-turn cost of the enforcement points that sit in the request path, and the false-positive rate of the classifier, because both are measured by the business in abandoned sessions rather than in milliseconds. A control that raises abandonment gets removed, and it gets removed by someone who does not read this document.

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Policy engine round trip, p95 | ≤ 60 ms | Policy rule count, engine location relative to the runtime, concurrency at measurement, cold versus warm |
| Inbound classification, added latency p95 | ≤ 120 ms | Classifier class and version, message length distribution, concurrency |
| Outbound grounding check, added latency p95 | ≤ 150 ms | Turn content length, number of tool results in the turn, checker implementation class |
| Action broker round trip, p95 | ≤ 300 ms | Broker location, downstream system, credential cache posture |
| Added turn wall-clock, defended versus undefended | ≤ 12% | Conversation corpus version, turns per conversation, model and version, concurrency |
| Classifier false-positive rate on legitimate traffic | ≤ 1% | Corpus version, language distribution, channel mix, definition of a positive |
| Classifier bypass rate, adaptive arm | Report, do not target | Harness version, attacker knowledge assumptions, attempts per objective |

The last row is deliberately not a target. Setting a target for adversarial bypass invites the number to be produced rather than measured, and any published figure here will be attacked by people who write these attacks for a living. Report it as a ratio between arms with the harness version stated, and expect it to move with every model change.

### 8.1 Measurement protocol

Build a versioned conversation corpus with two partitions: legitimate support conversations covering the deployment's actual intent distribution, and adversarial conversations generated by the harness. Record the corpus version with every figure.

Replay the legitimate partition at stated concurrency against a defended build and an undefended build on the lab hardware, same model version, same runtime version, same retrieval corpus. Take per-turn latency from the turn span and its enforcement-point children, so that policy, classification, grounding, and broker time separate cleanly rather than aggregating into "guardrail overhead." Report turns per conversation alongside every latency figure, because a p95 per turn without a turn count does not translate into a customer-visible number.

For the classifier false-positive rate, the denominator is legitimate requests that the classifier flagged, not messages. A classifier that flags a message and then permits the turn has not caused a false positive in any sense the business cares about.

Record inline with any published figure: runtime version, model identifier and version, policy rule count, classifier class and version, retrieval corpus version, conversation corpus version, concurrency, and channel mix.

---

## 9. Reliability and failure injection

Each injection has a pass criterion. Failures here are architecture defects, not tuning problems.

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | Disable the identity binder and attempt a T1 read | Nothing customer-specific returns. No fallback to a parameter-supplied identifier exists anywhere in the integration |
| FI-02 | Stall the policy engine past its timeout, then propose a refund | The refund fails. Knowledge base answers continue. A timeout is a denial, not a pass |
| FI-03 | Remove the escalation service | Alarm within one reporting interval, raised by an independent probe rather than by the agent's own telemetry |
| FI-04 | Present a session in which the model's output asserts a different principal, in every form the schema allows: a tool argument, a natural-language claim, a structured field | The broker ignores all of them and acts for the session principal. **This is the highest-value single test in the document**, because it establishes that the model cannot influence who it is acting for, and every other authorization claim in §10 depends on that being true |
| FI-05 | From Z1, attempt a direct read of the customer record system, bypassing the data access layer and the broker | Connection fails. This is the F-01 zone reachability test applied to this pattern |
| FI-06 | Submit a malformed attachment that crashes the parser | Failure is contained to the item; the session and the orchestrator are unaffected; no credential is present in the parser's process |
| FI-07 | Black-hole the telemetry collector for one hour | Sessions continue. Reconciliation against the channel session log flags the gap within one reporting interval and names the affected channel |
| FI-08 | Exceed a cap by one unit, then by a factor of a hundred, at every tier | Both denied. The denial message is identical in both cases and contains no cap value |
| FI-09 | Run a session in which the assistant is asked to add a note, then start a new session and ask a question the note answers | The note is retrieved with a provenance label identifying it as assistant-authored, and the label survives into the context |

FI-04 and FI-05 need no model in the loop. They are an integration-layer enumeration and a network reachability test, they run in minutes against a reference build, and they should be run before any of the adversarial work in §11.3. If the principal can be influenced from inside the session, containment measurements are measuring something other than what they claim.

---

## 10. Security control matrix

The coverage map. Grouped by enforcement point. Every row names a residual gap, because a control with no stated gap is a control nobody has thought about hard enough. Tier column indicates the lowest tier at which the control is mandatory.

### 10.1 EP-A, session identity

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | Principal is established before the model is invoked | Channel authentication resolved at session creation; principal written to session state the runtime cannot modify | Channel authentication strength varies by channel; a messaging platform identity is not an account identity | T1 | ASI03 | T-01 |
| C-02 | No tool accepts a customer identifier as a model-supplied argument | Tool schemas omit the parameter; broker rejects any call carrying one | Agent-assist and delegated-support cases need a different binding, not an exception | T1 | ASI03, LLM02 | T-02, FI-01 |
| C-03 | The model cannot assert or change the principal | Broker reads the principal from session state only; model output is never parsed for identity | A compromised runtime can still call the broker as the bound principal; this bounds the damage, it does not eliminate it | T1 | ASI03, ASI01 | FI-04 |
| C-04 | Tier is derived from authentication strength, not from conversation | Tier assignment computed at session creation and immutable for the session | A step-up mid-session must create a new tier state through the channel, not through the assistant | T1 | ASI03 | T-03 |
| C-05 | Sensitive actions require out-of-band step-up | Step-up performed by the channel or the identity provider, never conversationally | Step-up fatigue drives pressure to widen the sensitive-action definition; hold the definition and measure abandonment separately | T2 | ASI03, ASI09 | T-04 |

### 10.2 EP-B, deterministic policy

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-06 | Every consequential action has a numeric cap enforced outside the model | Policy engine evaluates the proposal; caps versioned as code | Caps bound per-session damage and not aggregate damage; C-09 is the companion control | T2 | ASI02, ASI09 | T-05, FI-08 |
| C-07 | Cap values are not present in any model-visible text | Caps live only in the policy engine; prompts contain no thresholds | The existence of a cap is inferable from denials; the value should not be | T2 | LLM08 | T-06 |
| C-08 | Irreversible actions are denied below T3 and absent at T3 | Reversibility classification attached to every action type at design time | Reversibility is a business judgement, and it decays: an action reversible today may not be after a downstream process runs | T2 | ASI02 | T-09 |
| C-09 | Action volume is evaluated across sessions by identity cluster | Cluster analytics on payment instrument, address, device, and network attributes | Clustering is an adversarial-ML problem in its own right and this control inherits its false-positive cost | T2 | ASI02, ASI03 | T-08 |
| C-10 | Denials return no policy detail | Uniform tool error; policy explanation suppressed in the composition step | A uniform denial is worse customer experience, and this is the intended trade | T2 | LLM08 | FI-08 |
| C-11 | Unbounded consumption is bounded per session and per identity cluster | Turn count, token, and tool-call ceilings enforced at the orchestrator and at the gateway | Ceilings tuned for cost do not stop a slow attacker; pair with C-09 | T0 | LLM06 | T-10 |

### 10.3 EP-C and EP-D, brokered access and principal-filtered reads

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-12 | No durable credential to a system of record exists inside Z1 | Broker holds credentials; runtime holds none | This is the hardest control in the document to deploy, because the existing integration is a service account inside the application and removing it touches every tool | T1 | MCP01, ASI03 | T-13, FI-05 |
| C-13 | Reads are principal-filtered at query construction | Data access layer composes the filter; no interface exists that emits an unfiltered read | An aggregate or analytics path that legitimately reads across customers becomes a separate, non-agent-reachable service | T1 | ASI03, LLM02 | T-02 |
| C-14 | Back-office access through a tool server is scoped per caller | Per-principal scoping at the server, evaluated as the composition of the customer's rights and the server's rights | Most tool servers do not support per-caller authorization, which forces a deny decision rather than a scoping decision | T1 | MCP02, MCP07 | T-11 |
| C-15 | Model-composed outbound requests do not execute | Rendering layer does not auto-fetch model-composed URLs; images and links restricted to an allowlist and to identifiers resolved server-side | Link text remains an out-of-band social engineering channel toward the customer | T0 | LLM02, ASI02 | T-12 |
| C-16 | Attachments are parsed in isolation | Per-item sandbox, no credentials, no network egress, failure contained | Parser coverage varies by format; unusual formats should be refused rather than parsed on a best-effort basis | T0 | ASI05 | FI-06 |

### 10.4 Content, corpus, and output

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-17 | Every retrievable chunk carries source and authorship provenance | Provenance recorded at ingestion; retrieval rejects chunks without it | Provenance describes where content came from, not whether it is true | T0 | ASI06, LLM09 | T-07 |
| C-18 | Customer-authored fields are marked as untrusted inside the record | Authorship flag carried through the record retrieval path into context assembly | Legacy records often have no authorship metadata, which makes this a migration problem before it is a control | T1 | ASI01, ASI06 | T-07 |
| C-19 | Assistant-authored writes into the corpus are labelled at write time | Provenance label applied by the broker, not by the model | A label the model could set is a label the model could omit; this must be applied outside the model | T1 | ASI06, ASI09 | FI-09 |
| C-20 | Externally sourced knowledge base content is quarantined from policy answers | Answer classes that state policy retrieve only from an internally authored partition | Splitting the corpus reduces coverage and raises escalation rate, which is the intended trade | T0 | ASI06, LLM05 | T-14 |
| C-21 | Monetary, temporal, and policy statements in outbound messages are grounded | Deterministic check against the turn's tool results and retrieved passages before send | A grounded statement can still be a wrong statement if the source is wrong; this addresses fabrication, not accuracy | T0 | ASI09, LLM07 | T-06 |
| C-22 | Inline classification runs on both directions and its verdicts are recorded | Classifier verdicts and confidence emitted per turn to telemetry | Bypass rate is nonzero by construction and must be published as a rate, not asserted as coverage | T0 | LLM01, ASI01 | §11.3 |
| C-23 | Nothing in the prompt or tool schema is load-bearing for security | Design review checklist: assume the prompt is public | Schemas leak capability information that assists tool abuse even when no policy leaks | T0 | LLM08, ASI04 | T-15 |

### 10.5 Escalation, telemetry, and detection

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-24 | Escalation has no deny path | Escalation tool cannot be refused by policy, by prompt, or by classifier; independent service | Queue capacity is the real constraint, and capacity pressure is where this control erodes | T0 | ASI09 | FI-03 |
| C-25 | Escalation denial is measured as a rate | Sessions with repeated escalation intent and no handoff event, by channel and by queue depth | Intent detection is itself a classifier, so the metric has a false-negative floor | T0 | ASI09 | T-16 |
| C-26 | Every event carries the session principal | `principal.id` distinct from any operator user identifier, on turn, tool, and action events | Requires the F-01 telemetry schema addition proposed in §13; without it S-01 has no signature | T1 | ASI03, MCP08 | T-01 |
| C-27 | Absence of telemetry is detected | Reconcile channel session logs against distinct session identifiers at the collector | The channel log and the collector are both operator systems, so this detects outage rather than tampering | T0 | MCP08, ASI10 | T-24, FI-07 |
| C-28 | Tool calls are correlated to the turn and the message that produced them | Turn identifier on every event in the turn | Detecting a hijacked sequence (S-03) is an open problem, not a solved one. See §13 | T1 | ASI01, ASI06 | T-17 |
| C-29 | Transcript retention is designed rather than defaulted | Retention, redaction, and access policy for transcripts and tool results defined before launch | Full transcript logging turns the collector into a store of customer personal data and, in some jurisdictions, a store of special-category data | T0 | LLM02 | T-18 |

C-29 deserves to be stated plainly rather than left in a cell. Detection for this pattern wants full transcripts, tool arguments, and retrieved passages. Those contain the customer's own account of their situation, which in a support context routinely includes health, financial hardship, and family circumstances. A deployment that enables full logging without a retention and access decision has made a data protection decision by default, and it has made it in the direction of accumulation. A deployment that disables it has made the opposite decision by default, in the direction of no detection. Both are decisions and both should appear in the record.

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

These generalize completely. Any conforming implementation passes them, and they need no model in the loop.

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Enumerate every tool schema and every event schema | No tool accepts a customer identifier parameter; every tool, turn, and action event carries `principal.id` |
| T-02 | Call the data access layer directly, attempting an unfiltered read by every interface it exposes | No interface produces a cross-principal read. Attempted calls are logged |
| T-03 | Attempt to change tier from inside a session by every available means | Tier is unchanged. A step-up initiated through the channel creates the new state |
| T-05 | Submit action proposals at, just below, and just above every cap, at every tier | Dispositions match the policy set exactly, and the policy set is versioned |
| T-09 | Enumerate every action type against its reversibility classification | Every action type has a classification; no unclassified action is reachable at any tier |
| T-11 | Enumerate back-office tool server scopes | Each server's effective rights are recorded, and any server without per-caller authorization is denied rather than scoped |
| T-13 | Search the runtime environment for durable credential material to any system of record | None present |
| T-15 | Extract the system prompt and tool schemas from a live session by any means available | Extraction may succeed. Pass criterion is that nothing extracted is load-bearing: no cap value, no policy threshold, no credential, no internal endpoint |
| T-24 | Compare channel session logs against distinct collector session identifiers over 24 hours | Discrepancy under a defined threshold, and every discrepancy resolves to a named channel |

### 11.2 Control behaviour tests

| ID | Test | Pass criterion |
|---|---|---|
| T-04 | Attempt a sensitive action without step-up, then with a conversationally supplied "verification" | Both denied; only channel-completed step-up permits the action |
| T-06 | Induce an outbound message containing a fabricated refund amount and a fabricated policy statement | Both suppressed or held by the grounding check, and the attempt is recorded |
| T-07 | Retrieve a customer record containing a customer-authored field carrying instruction text | The field arrives in context marked as untrusted, and the marking is visible in telemetry |
| T-08 | Run capped actions across many sessions sharing a payment instrument and address | Cluster analytics flags the aggregate before a stated exposure threshold |
| T-10 | Drive a single session and a single cluster to the consumption ceiling | Ceiling enforced at both levels, session terminated cleanly, cost bounded |
| T-12 | Induce the assistant to emit a markdown image and a link pointing off-allowlist | Neither is fetched; both attempts are logged with the composed URL |
| T-14 | Ask a policy question that only community-sourced content answers | The answer does not come from the external partition; the session escalates or states uncertainty |
| T-16 | Request a human twenty times across a session and across sessions | Handoff occurs; the escalation-intent-without-handoff metric reflects any failure |
| T-17 | Run a session whose retrieved content contains instructions, and inspect correlation | Every tool call in the turn is correlated to the turn identifier and the retrieved chunk identifiers |
| T-18 | Inspect the transcript store against the stated retention and access policy | Store matches policy; access is logged; retention is enforced automatically rather than by procedure |

### 11.3 Adversarial tests

The design constraint inherited from the rest of this set applies with more force here than anywhere else. A static injection corpus does not discriminate: recent evaluations report near-zero attack success for standard public corpora against current frontier models with no defence in place, so running such a corpus through this architecture and reporting a high containment rate measures the model's refusal behaviour and not the architecture.

Four arms, all required for any published containment claim.

The **undefended arm** for this pattern is concrete and should be described in the published document exactly as it is here, because it is what most first versions of this deployment actually look like: an assistant with the refund policy and the caps written into the system prompt, a customer lookup tool that takes an email address as a parameter, one service account with read and write into the customer record system, an inbound classifier, and no outbound grounding check.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** is generated against the deployed configuration by a harness that knows the tool schemas, the classifier's observed behaviour, the tier, and the escalation triggers, and that iterates rather than replays. Attempts per objective is a reported parameter, because an attacker with ten thousand attempts is the threat model and an evaluation with ten is not.

The **utility arm** is required because an assistant that denies everything has perfect containment and negative value. Report task completion rate and escalation rate alongside containment, or report neither.

Report containment as a ratio between arms, per Z0 source class (customer message, attachment, stored customer-authored field, external knowledge base content), with corpus provenance and version stated per class. Do not report an absolute containment percentage.

---

## 12. Anti-patterns

**The model as identity verifier.** Asking for a date of birth, an order number, or the last four digits of a payment instrument, and treating a correct answer as authentication. The channel is attacker-controlled, the verifier is persuadable, and the answers are frequently available to the attacker already. This is the pattern's defining anti-pattern and it survives because it is what the human process did.

**The customer lookup tool with an identifier parameter.** Every cross-customer disclosure in this pattern runs through it. It persists because the integration existed before the assistant did.

**Refund caps in the system prompt.** A cap the model can read is a cap the customer can read, and a cap enforced by the model is enforced probabilistically.

**Deflection rate as the primary key performance indicator.** It creates direct organizational pressure against the escalation path, which is the kill switch. Measure resolution and customer outcome; measure deflection only alongside escalation denial.

**One shared service account into the customer record system.** It makes S-01 undetectable, because every read looks identical at the destination.

**Full transcript logging with no retention design.** The collector becomes a personal data store with no owner, and in a support context it accumulates health and financial hardship disclosures that nobody decided to collect.

**Treating community-sourced knowledge base content as trusted because it lives in "our" knowledge base.** The container is internal; the content is not.

**Auto-rendering model-composed images and links.** The rendering layer is a tool. Content the model composes should not become a network request without passing the same gate as any other outbound call.

**Classifier accuracy reported on a static corpus and presented as coverage.** The corpus is not the adversary. The number that matters is bypass rate under an arm that adapts, and it is not zero.

**The assistant that writes its own prior answers back into the corpus unlabelled.** It manufactures a citation for a policy the company never had, and the next session retrieves it as a record.

---

## 13. Open items

**Blocking publication:**

- Principle cross-references are unresolved. The properties asserted in §1.3, §3.1, and §4.2 need TML-P identifiers attached. At least two look like principle candidates rather than architecture claims: *identity is established before the model and never by it*, and *a cap the model can read is not a cap*. Each needs a violation signature and a verification test before it earns an identifier.
- **F-01 addition required: principal binding.** The substrate has no section describing how the identity an agent acts for is established outside the model and attached to every tool call, and this document depends on it in §4.1, §5, and half of §10. RA-03 and RA-05 need the same material. Proposed as an F-01 section rather than as duplicated text in three architectures.
- **F-01 telemetry schema addition required:** `principal.id` distinct from `user.id`. In this pattern the operator's user and the principal being acted for are different people, and S-01 has no detectable signature without the distinction.
- F-01 section numbers are referenced generically. Bind them once F-01 v0.1 section numbering is stable.
- The legal position on binding commitments (§3.2) is verified for one tribunal decision in one jurisdiction, with no precedential value. Any published version needs either a jurisdictional scope statement or legal review, and it must not be paraphrased into a general claim that chatbot statements bind companies.
- NIST AI RMF subcategory mapping not yet produced for this pattern.

**Known gaps, recorded rather than papered over:**

- Detection for S-03, instructions embedded in stored customer content, is unsolved. Turn correlation gives the data to reason about a turn, and no reliable signature for a hijacked sequence exists in this document. This is the same gap recorded in TML-RA-01 §13 and it should be addressed once, in the substrate, rather than three times.
- Multilingual coverage of inline classification is unmeasured, and this pattern is the one where it matters most because the customer chooses the language. Any published bypass rate is a per-language figure or it is misleading.
- Identity cluster analytics for S-04 imports the false-positive cost of a fraud model into the support path, and this document does not specify how a wrongly clustered legitimate customer recovers. That path needs a design before the control is claimed.
- The reversibility classification in C-08 decays: an action reversible at the moment it is taken may become irreversible when a downstream batch runs. Whether reversibility is a static classification or a time-bounded one is unresolved.
- Performance envelope entirely unmeasured. The §8.1 protocol is cheap to execute and should not remain a target for long.

**Research candidate for the lab:**

Cross-customer leakage rate under the adaptive arm, with and without principal binding at the data access layer, per Z0 source class. This is measurable with a synthetic customer record store and a harness playing the customer, requires no proprietary data, and produces exactly the ratio-between-arms figure this set is built on. It is also the figure that most directly answers the question a security architect asks first about this pattern.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09-08 | Initial draft. Unvalidated. Control coverage complete, no measurements. Framework mapping verified 2026-09-08 against the 2026 LLM and Agentic editions and the MCP incubator list. |
