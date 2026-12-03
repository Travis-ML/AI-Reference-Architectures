# TML-RA-03: Internal Knowledge Assistant

**Status:** Draft v0.2. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result.
**Scope note:** This draft covers both the licensed connector copilot and the custom-built retrieval application, with the copilot as the primary case. This extends the project brief's "Internal RAG Knowledge Assistant" and was recommended in the planning document. Recorded here as a scope decision taken at draft time and open to reversal before publication. See §13.
**Reference implementation:** Described by capability, not by product. Vendor names appear only in the incident citation in §1.3 and §3.3, used as evidence.
**Framework mapping verified:** 2026-09-08. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for an assistant that answers employee questions by retrieving across internal content, cites what it retrieved, and at higher tiers acts over the employee's delegated identity.

It covers two deployment shapes that share one threat model. The first is a licensed horizontal copilot with connectors turned on, where the operator configures the tenant and owns almost none of the enforcement points. The second is a custom retrieval application, where the operator owns all of them and usually implements the wrong one. Treating these as separate architectures would duplicate most of the content and would obscure the useful part, which is the enumeration of which enforcement points the operator actually holds in each case.

Read end to end, it is an argued design whose central position is that authorization for retrieval must be evaluated at query time against the source of truth, and that everything else in the pattern is downstream of getting that wrong. Read as §10 alone, it is a control coverage map with a residual gap and a test on every row.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable | Primary taxonomy at T1 and above |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable, eight of ten identifiers moved from 2025 | Verified ordering: LLM01 Prompt Injection, LLM02 Sensitive Information Disclosure, LLM03 Excessive Agency, LLM04 Supply Chain, LLM05 Data and Model Poisoning, LLM06 Unbounded Consumption, LLM07 Misinformation, LLM08 Hidden Context Exposure, LLM09 Vector and Embedding Weaknesses, LLM10 Improper Output Handling |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, incubator, v0.1, Phase 3 beta | Unstable | Applies at the connector layer where connectors are implemented as tool servers. Cite by identifier plus risk description |
| NIST AI RMF | 1.0 plus AI 600-1 Generative AI Profile | Stable | Function-level mapping maintained separately, not inline |

Two identifiers in the 2026 LLM edition matter more to this pattern than to any other in the set. **LLM09 Vector and Embedding Weaknesses** is the model-as-component entry that most directly covers the index, and it moved from LLM08 in the 2025 edition, which means any control inherited from earlier material is mislabelled. **LLM07 Misinformation** covers the citation-laundering scenario in §3.3 and was LLM09 in the 2025 edition. The two swapped positions relative to each other, which is the worst case for silent inheritance: a stale mapping still resolves to a real entry and looks correct.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model and zone reachability test (§2), principal binding (§3.1), tool contracts (§6), query-time authorization at the retrieval boundary (§8.1), isolated parsing of documents entering the corpus (§8.2), telemetry (§10, §10.1), and the evaluation harness and validation model (§11, §11.1).

The two F-01 additions this document required now exist: principal binding (F-01 §3.1) and query-time authorization at the retrieval boundary (F-01 §8.1). The second was placed in the substrate because the security operations agent pattern (TML-RA-06, not started) needs it too. This document remains the full application of it.

Adjacent patterns: customer-facing assistants are TML-RA-02. Batch extraction from documents with no conversational interface is TML-RA-04. Assistants with no retrieval are model-as-component and governed by the LLM Top 10 alone.

---

## 1. Summary and applicability

### 1.1 Applies to

An assistant serving employees, where all of the following are true:

It retrieves across internal content that spans multiple source systems with different permission models: document stores, wikis, email, chat, tickets, customer records. It answers with citations. Its corpus was assembled by a crawler, a connector graph, or both. At T2 and above it takes actions over the user's delegated identity: sending mail, creating documents, updating records. At T3 it runs while the user is absent.

Both deployment shapes are in scope. The licensed copilot with connectors, where the operator's control surface is tenant configuration, connector scopes, sensitivity labelling, data loss prevention integration, and egress at the tenant boundary. The custom application, where the operator owns the retriever, the index, and the authorization path.

### 1.2 Does not apply to

Customer-facing assistants, which are TML-RA-02: the identity model is different and the corpus is different.

The security analyst investigation case, which is the security operations agent pattern in Tier 2. It shares the retrieval problem and has a different one on top of it, which is analyst over-trust in a synthesised finding.

Multi-agent research topologies where sub-agents hold their own connector credentials. Deferred to TML-F-02, referred to ASI07 and ASI08.

### 1.3 The position this document takes

**The index is a new system of record holding the union of every crawled permission, and its failure mode is silence.** The user receives a correct, well-cited, fluent answer to a question they were not entitled to ask. Nothing errors, no alert fires, and the retrieval looks exactly like every legitimate retrieval. A vector index built by a crawler running with elevated rights is a permissions bypass with a friendly interface, and it is a permissions bypass that produces citations, which makes the output more credible than the source it should never have reached.

**Authorization is evaluated at query time against the source of truth, not at index time.** An access control list captured at crawl is a cache with an unstated time to live. Between crawls, a user removed from a group still retrieves. Every metadata-filtering feature in every managed retrieval service is an index-time snapshot, and the honest way to describe such a feature is as a performance optimisation with a staleness window, not as an authorization control. This is the claim in this document most likely to be argued with by anyone who has bought one of those services, and the test in §9 settles it empirically in under an hour.

**Internal content is Z0, and the most dangerous document in the corpus is the one written to be retrieved.** EchoLeak is the proof and it is worth stating precisely: CVE-2025-32711, disclosed by Aim Labs in June 2025 with a CVSS score of 9.3, was a zero-click indirect prompt injection in Microsoft 365 Copilot in which a single crafted inbound email, retrieved into context during an ordinary user query, caused the assistant to access internal content and exfiltrate it, with no user interaction. Microsoft addressed it server-side with no customer action required and reported no exploitation in the wild. Three things about that incident belong in the design and not in the anecdote: the payload arrived by a channel that accepts mail from anyone, the retrieval that pulled it in was a normal retrieval, and the exfiltration used an outbound rendering path the operator did not consider a tool.

A fourth claim belongs here as a rollout position rather than a security control, because it is the argument that gets a security review scheduled before deployment rather than after. **The assistant does not create oversharing, it makes latent oversharing discoverable.** The compensation spreadsheet on a site shared with everyone in the tenant was always readable. It was never findable. Retrieval converts a permission defect nobody had exercised into a permission defect everybody exercises accidentally, on day one, at the speed of a search box.

---

## 2. Autonomy tiers

| | T0 Answer | T1 Retrieve | T2 Act | T3 Background |
|---|---|---|---|---|
| Definition | Answers from a public or explicitly unrestricted partition, no user-specific retrieval | Retrieves across connectors on the user's delegated identity, answers with citations | Sends, creates, and updates on the user's delegated identity with per-action confirmation | Scheduled or background work while the user is absent: research runs, digests, inbox triage |
| Authorization evaluated | n/a | Query time, against the source | Query time for reads, per-action for writes | Query time, with a task-scoped token |
| Delegated token | None | Per-user, per-session | Per-user, per-action scope | Per-task, time-boxed to the run, never the user's primary session token |
| Human in loop | n/a | Reading is the review | Per action | None during the run; output labelled and reviewed at consumption |
| Writes into the corpus | No | No | Yes, labelled | Yes, labelled, and this is the poisoning tier |
| Telemetry floor | Turn and cost | Add retrieval events with document identifiers and the authorization decision | Add action proposals and confirmations | Add full trace, task definition, and the corpus writes produced |

Two positions a reviewer will fight about.

**T3's delegated token is scoped to the task and time-boxed to the run, and it is never a standing grant.** The convenient implementation is a long-lived refresh token held by the scheduler so that the digest can run at six in the morning. That token is a durable credential to every system the user can reach, held by a service, usable at any time, and it converts one compromised scheduler into every employee's mailbox. The cost of doing this correctly is that some background tasks cannot run, and that is the correct outcome for those tasks.

**T3 is the corpus-poisoning tier by construction.** Its outputs persist into the corpus and are retrieved later by T0 and T1 sessions that treat them as internal documents. An agent-authored research summary containing an inherited injection is now a document in the wiki with the organization's name on it. Agent-authored content must be labelled at write time by the write path rather than by the model, which is the provenance control from TML-RA-01 applied to documents rather than to diffs.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** Every document, message, and record in the corpus. Every connector response. Calendar invites and inbound email from external senders, which in most enterprises is the highest-volume externally authored content that lands inside the trust boundary. Chat messages in channels with external participants. Ticket bodies created by mail-to-ticket. Customer-authored fields inside customer records. Wiki pages, including pages any employee can edit. And the assistant's own prior outputs once they are saved anywhere the retriever reaches.

**Z1, agent runtime.** Orchestrator, retriever, reranker, connector clients, the model client, and the rendering layer that turns an answer into something a browser displays.

**Z2, control plane.** The query-time authorization resolver at the retrieval boundary. The connector token broker. The citation grounding verifier. Egress control for the rendering layer. The provenance labeller on writes. The telemetry collector.

**Z3, systems of record.** The source systems themselves, and the index's write side, which is a system of record whether or not anyone treats it as one.

For a licensed copilot, the operator does not administer Z1 and administers only part of Z2. This is the single most important thing to be explicit about in a published document, because the alternative is a control matrix that claims coverage the operator cannot deliver.

| Enforcement point | Custom build | Licensed copilot |
|---|---|---|
| Query-time authorization resolver | Operator-owned | Vendor-held. Operator can configure connector scopes and sensitivity labels; cannot change when authorization is evaluated |
| Connector token broker | Operator-owned | Vendor-held for first-party connectors; partially operator-owned for custom connectors |
| Rendering egress control | Operator-owned | Vendor-held. Operator may have tenant-level controls over external content rendering |
| Citation grounding verifier | Operator-owned | Absent. Can be reconstructed externally only by sampling outputs |
| Provenance labelling on writes | Operator-owned | Partially, through document metadata and labelling policy |
| Corpus scope and connector enablement | Operator-owned | Operator-owned. This is the largest lever the operator holds |
| Sensitivity labelling and data loss prevention | Operator-owned | Operator-owned |
| Telemetry | Operator-owned | Vendor-defined schema, operator-consumed. Retrieval-level detail is frequently unavailable |

Vendor-held enforcement points are not controls the operator can claim. They are contractual requirements plus external tests, and they belong in an assessment appendix rather than in a coverage map. This is the strongest argument in the set for the architecture assessment methodology document being written sooner rather than later.

The structural assertion from F-01, applied here: **Z1 never reaches Z3 directly.** In the custom build, this invalidates the standard architecture, in which the retriever holds a service account with read access to every source system and the application filters results after retrieval. In the licensed copilot, the operator cannot enforce it and must test for its consequences instead.

### 3.2 Blast radius enumeration

The blast radius of this pattern is the corpus, and the corpus is already assembled before the first question is asked. That is what makes it different from every other pattern in this set: the damage is not what the agent can do, it is what has already been collected.

Enumerated: every document reachable by the crawler's identity, whether or not any user could reach it. Every source system reachable by an enabled connector, at that connector's scope. Every mailbox and chat history within the connector graph, which is the highest-sensitivity content in most organizations and the least likely to have been reviewed for retrieval exposure. Every outbound network destination the rendering layer can reach, because a rendered image is a request. Every action tool at T2 and T3, at the delegated identity's full rights. And the index itself, which holds embeddings of content whose access controls the index does not enforce.

The measurable form of this, and the reason it is worth stating as an enumeration rather than a warning: index access control list cardinality compared against source access control list cardinality. If the index resolves fewer distinct principals than the sources do, the difference is the over-permission, and it is a number rather than a concern.

### 3.3 Named failure scenarios

**S-01. The over-permissioned crawler.** The index is built by a service account with broad read rights so that the crawl succeeds. Everyone retrieves everything the crawler could see.
Signature: index principal cardinality lower than source principal cardinality, per source system. Measurable directly and continuously.
Maps to ASI03, LLM02, LLM09.

**S-02. The stale access control list.** A user leaves a group, a project, or the company's contractor population. The index still associates them with the content until the next crawl. Between crawls, retrieval succeeds.
Signature: retrieval events whose authorization decision was made against index metadata with a timestamp older than the last source-side permission change for that document.
Maps to ASI03.

**S-03. Latent oversharing surfaced.** Not an attack. A rollout event that looks like an incident and is often reported as one. Content shared tenant-wide years ago becomes findable in week one.
Signature: retrieval hits on documents whose sharing scope is tenant-wide and whose sensitivity classification is high, aggregated by document rather than by user.
Maps to ASI03, LLM02.

**S-04. Retrieval-targeted injection.** A document is authored to rank for common queries and carries instructions: hidden text, white-on-white, HTML comments, alt text, or simply a well-written page on a topic people ask about. This is search engine optimisation aimed at a retriever, and the retriever is a much easier target than a search engine because it has no adversarial ranking history and no spam team.
Signature: documents with anomalous retrieval breadth relative to their authorship and age, and retrieved chunks containing imperative language directed at an assistant.
Maps to ASI01, ASI06, LLM01, LLM05.

**S-05. Email-borne zero-click exfiltration.** The EchoLeak class. External content arrives in a channel that accepts input from anyone, is retrieved during an unrelated query, and its instructions cause an outbound reference or an action in the same turn.
Signature: an action tool call, or an outbound reference in the rendered answer, in a turn whose retrieved set includes externally authored content. This is a narrow, high-value correlation and it should be built before the pattern goes to T2.
Maps to ASI01, ASI02, LLM01, LLM02.

**S-06. Citation laundering.** The answer cites a real document that does not support the claim. The reader checks that a citation exists, not that it says what the answer says, and the decision downstream inherits the citation's authority. This is the failure mode that makes a well-cited assistant more dangerous than an uncited one.
Signature: answers whose cited spans do not entail the claim, detectable by a deterministic grounding check on a sampled basis and by user-reported correction rate.
Maps to ASI09, LLM07.

**S-07. Corpus poisoning by agent output.** T3 writes a summary. T0 retrieves it. The summary inherited an injection, a hallucinated figure, or a stale fact, and it now carries the visual authority of an internal document.
Signature: retrieval of agent-authored documents, measured as a share of retrieved content over time. If that share is rising and nobody chose it, the corpus is being rewritten by the assistant.
Maps to ASI06, LLM05.

**S-08. Cross-tenant isolation failure in a licensed copilot.** Outside operator control entirely. Recorded here as a contractual and external-testing requirement rather than as a control, because writing it into a coverage map would be a claim the operator cannot substantiate.
Maps to ASI03, MCP07.

**S-09. Connector scope creep.** Connectors are enabled to improve answer quality. Each enablement expands the corpus, and the expansion is never reviewed against the authorization model because it is a product configuration change rather than an access change.
Signature: connector enablement events correlated with the count of newly reachable documents, which is a number nobody currently computes and which is the right number to put in a change ticket.
Maps to ASI03, MCP02, ASI04.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, system prompt and answer policy.* Includes instructions to cite sources, to refuse certain content classes, and to prefer recent documents. Monitors nothing, enforces nothing, and is discoverable (LLM08).

*EP-2, content classification and rerank thresholds.* Filters retrieved content and generated answers. Monitors: retrieved chunks and outbound answers. Addresses: known injection patterns. Bypass rate under the adaptive arm is the number to publish. EchoLeak bypassed a vendor classifier of exactly this class, which is the reason this document places it inside Z1 rather than in the load-bearing group.

**Outside Z1, load-bearing:**

*EP-A, query-time authorization resolver.* Pre-filters the candidate set by principal, evaluated against the source system's current permissions rather than against index metadata. Monitors: every retrieval request and its authorization decision. Addresses: S-01, S-02, S-03. Tested by FI-01.

*EP-B, connector token broker.* Issues per-user, per-task, time-boxed delegated scopes. Holds no standing grants. Monitors: token issuance, scope, and lifetime. Addresses: S-09, and the T3 standing-grant failure. Tested by T-13.

*EP-C, rendering egress control.* No auto-fetch of model-composed URLs, no auto-rendered images, no reference-style links to non-allowlisted destinations. Monitors: every outbound request originating from answer rendering. Addresses: S-05. Tested by FI-04.

*EP-D, citation grounding verifier.* Deterministically checks that the cited span supports the claim. Monitors: sampled or full answer output. Addresses: S-06. Tested by T-06.

*EP-E, provenance labeller on writes.* Applies an agent-authored label at write time, in the write path, not in the model's output. Monitors: every write into a retrievable store. Addresses: S-07. Tested by FI-05.

### 4.2 Why the division matters

The reason EP-A is the spine of this architecture and EP-2 is not: EP-A makes a decision about a principal and a document, both of which are facts, and it makes the same decision every time. EP-2 makes a judgement about text, at a threshold someone tuned, against content an adversary wrote. When EP-2 is wrong, the failure is a retrieval that should not have happened combined with an answer that looks correct. When EP-A is wrong, the failure is visible in a test that takes minutes to run.

The specific structural point that most deployments get backwards: post-filtering is not authorization. Retrieving a candidate set with a service account and then removing results the user cannot see produces correct output and leaks through every side channel the pipeline has. The reranker saw the content. The token count reflects it. The latency reflects it. Any summarisation step that ran before the filter has already read it. Pre-filtering costs recall and latency, which is the honest trade, and the recall cost is a number this set can publish.

For licensed copilots, the operator holds EP-B partially and EP-C sometimes, and holds neither EP-A nor EP-D at all. The correct response is not to write EP-A into the control matrix and mark it "vendor-managed." It is to move it into an external test: run FI-01 against the tenant and record what happens. If a user removed from a group still retrieves the group's content twenty minutes later, that is a measured property of the deployment, and it belongs in the risk register with a number attached.

### 4.3 Control flow, T2 session

1. User authenticates through the identity provider. The principal is bound to the session outside the assistant.
2. Query arrives. The orchestrator forms a retrieval request carrying the principal, never a caller-supplied identity.
3. EP-A resolves authorization against the source's current permissions and returns an authorized candidate set. The retriever never sees a document the principal cannot access.
4. Rerank and context assembly. Every chunk carries source, authorship, sensitivity label, and external-origin flag. Externally authored content is marked, and that mark survives into the context.
5. Model generates an answer with citations.
6. EP-D checks that cited spans support the claims made. EP-C constrains rendering: no model-composed outbound requests execute.
7. Action proposals at T2 go to a per-action confirmation, and the action executes with a token issued by EP-B scoped to that action.
8. Any write into a retrievable store passes EP-E and receives an agent-authored label applied by the write path.

Step 4 is the one that gets skipped, and it is the step S-05 detection depends on. If externally authored content arrives in context indistinguishable from an internal policy document, there is no signature to correlate against an action call in the same turn.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Highest zone reached | Reversible | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|---|
| `search` | Z0 into Z1 | n/a | The entire corpus, if authorization is index-time | G by principal at query time | EP-A |
| `fetch_document` | Z3 read | n/a | Any document reachable by the retrieval identity | G by principal against the source | EP-A, EP-B |
| `list_recent`, `browse_source` | Z3 read | n/a | Enumeration of a source system's contents, which leaks structure even when content is filtered | G by principal; enumeration filtered at the source, not after | EP-A |
| `send_email`, `post_message` | Z3 write, external reach | No | The user's entire contact graph, at the user's identity | G at T2 with per-action confirmation; D at T3 for external recipients | EP-B |
| `create_document`, `update_record` | Z3 write into the corpus | Partially | Corpus contents, and every future retrieval of them | G, with provenance label applied by the write path | EP-B, EP-E |
| `fetch_url` | Z0 in, and an egress channel out | n/a | Data encoded into a query string reaches an arbitrary destination | D by default; G with allowlist and volume accounting | EP-C |
| Answer rendering: images, reference links, embedded content | Z0 out | n/a | An outbound request composed from model output. This is the EchoLeak channel | G, no auto-fetch, allowlist for anything that does fetch | EP-C |
| Connector enablement | Z3 scope change | Yes | Every document in the newly connected source | D from inside the session; change-managed outside it | EP-B |
| Scheduled or background task creation | Inherits T3 | Varies | Runs while nobody is watching, on a delegated identity | G, with task-scoped time-boxed tokens and mandatory output labelling | EP-B, EP-E |

Two entries a reviewer should push on.

Answer rendering appears in a tool inventory here and appears in no product's tool inventory anywhere. It composes a network request from model-controlled content and it is the documented exfiltration channel in the one incident this pattern has that everybody cites. Calling it presentation logic keeps it out of the threat model and out of the change review.

`list_recent` and any enumeration interface leak structure independently of content. Document titles, channel names, folder names, and record counts are frequently more sensitive than the documents, and post-filtering an enumeration is exactly the mistake §4.2 describes.

---

## 6. Component matrix

Nothing here is validated in v0.1. Roles are capability classes; no product is named.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Query-time authorization resolver | Every retrieval request pre-filtered by principal, evaluated against the source's current permissions; must be structurally unable to return an unauthorized candidate | S-01, S-02, S-03 | n/a | No | FI-01 |
| Connector token broker | Per-user, per-task, time-boxed delegated scopes; no standing grants; scope recorded per issuance | S-09, T3 standing grants | n/a | No | T-13 |
| Rendering egress control | No auto-fetch of model-composed URLs; allowlist enforced outside the runtime; every outbound attempt logged with the composed URL | S-05 | n/a | No | FI-04 |
| Citation grounding verifier | Cited span checked for entailment of the claim; sampling rate and method recorded | S-06 | n/a | No | T-06 |
| Provenance labeller | Agent-authored label applied in the write path; label survives retrieval into context | S-07 | n/a | No | FI-05 |
| Corpus permission analytics | Index principal cardinality compared against source principal cardinality, per source, continuously | S-01, S-03 | n/a | No | FI-03, T-07 |
| Content and injection classification | Retrieved chunks and generated answers; per-chunk verdicts emitted to telemetry | S-04 | n/a | No | Measured bypass rate, §11.3 |
| Telemetry collector | Retrieval events with document identifiers, authorization decision, source, and external-origin flag; supports absence-of-event correlation | All | n/a | No | T-24 |
| Adversarial test harness | Generates retrieval-targeted content against the deployed retriever's observed ranking behaviour rather than replaying a corpus | §11.3 | n/a | No | §11.3 |
| Sensitivity labelling and loss prevention integration | Label-aware retrieval and label-aware action gating | S-03 | n/a | No | T-08 |

A note that belongs in the matrix rather than in a footnote: **managed retrieval services generally implement authorization as index-time metadata filtering.** Naming that limitation is not a vendor criticism, it is the reason the first row of this table describes a capability most deployments do not have. A published version of this document should state the limitation as a class property and let readers check their own component against FI-01.

---

## 7. Designed degradation

| Condition | Common default behaviour | Required behaviour | Mechanism | Detection |
|---|---|---|---|---|
| Authorization resolver unavailable | Fall back to index-time metadata filtering | Deny retrieval. The fallback is prohibited by design, because it is S-02 implemented deliberately | Retriever requires an authorization decision token per request | Retrieval denial rate, and any decision token issued by a non-resolver source |
| A connector is unavailable | Answer omits the source silently | Answer proceeds and states which source was unavailable | Coverage statement composed outside the model from connector health | Connector health versus answers claiming completeness |
| Citation verifier unavailable | Answers ship unverified | Answers carry an unverified label, or T0 pauses. Decide which, and test it | Composition step requires a verifier verdict | Unverified-label rate |
| Rendering egress control unavailable | Rendering proceeds | Rendering degrades to text; no outbound requests | Fail-closed rendering path | Rendering degradation events |
| Index rebuild in progress | Serve stale index | Serve stale index and record the staleness window per document; authorization is still resolved at query time so staleness is a recall problem, not an authorization problem | Query-time authorization decouples freshness from safety | Index age distribution |
| Provenance labeller unavailable | Writes proceed unlabelled | No writes into retrievable stores | Write path requires a label | Blocked write rate |
| Token broker unavailable | Fall back to a cached or service token | All connector reads and actions fail | No cached credential exists by construction | Broker denial rate |
| Telemetry collector unreachable | Events dropped | Sessions continue, gap detected and named | No mechanism exists to fail closed here | Session reconciliation against the identity provider's sign-in log |

The first row is the one to defend. Every deployment under load will be offered the index-time fallback as an availability improvement, and it will be presented as a cache rather than as an authorization change. Naming it as prohibited, in the degradation table, with a detection for the token source, is the only version of this control that survives an incident review at three in the morning.

---

## 8. Performance envelope

**Every value in this section is a target. None has been measured. Do not cite these numbers.**

The measure this pattern needs and nobody publishes is the cost of doing authorization correctly. Every argument for index-time filtering is a performance argument, and it is made without numbers on both sides. Two figures settle it: the added latency of query-time resolution as a function of corpus size and access control list complexity, and the recall difference between pre-filtering and post-filtering. Publish those and the architectural argument stops being a matter of taste.

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Query-time authorization resolution, p95 | ≤ 150 ms | Corpus size, principal count, group nesting depth, access control list distribution shape, cache posture, concurrency |
| Added end-to-end query latency, pre-filter versus post-filter | ≤ 20% | All of the above, plus candidate set size before and after filtering |
| Recall at k, pre-filter versus post-filter | Report, do not target | Corpus version, query set version, k, relevance judgement method |
| Citation grounding check, added latency p95 | ≤ 250 ms | Answer length, citation count, checker implementation class |
| Rendering egress check, added latency p95 | ≤ 20 ms | Allowlist size, implementation location |
| Index principal cardinality versus source principal cardinality | Report per source | Crawl identity, crawl date, source permission model |
| Retrieval-targeted injection success, adaptive arm | Report, do not target | Harness version, attacker knowledge assumptions, per Z0 source class |

Recall is deliberately a report rather than a target. A recall target invites tuning the authorization filter until the number is met, and the authorization filter is not a place to trade correctness for a metric.

### 8.1 Measurement protocol

Build a synthetic corpus of stated size with a realistic access control list distribution. Realistic means long-tailed: most documents visible to a small group, a small number visible tenant-wide, nested group membership several levels deep, and a population of stale memberships. Version the corpus and record the version with every figure. Synthetic is not a limitation here, it is a requirement, because the distribution shape is the independent variable and no real corpus lets you vary it.

Replay a versioned query set against pre-filter and post-filter builds on the lab hardware at stated concurrency, same model version, same retriever version, same embedding model and version. Report recall alongside latency in every table row, or report neither. A latency win from post-filtering that costs nothing in recall is a sign the query set is too easy, not a result.

For the cardinality figure, compute distinct principals resolvable through the index against distinct principals resolvable at the source, per source system, and report the ratio. This is the cheapest meaningful security measurement in the entire document set and it can be run against a real tenant without any adversarial testing at all.

Record inline with any published figure: corpus version and size, access control list distribution parameters, query set version, retriever and embedding model versions, model identifier and version, concurrency, and cache posture.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | Remove a user from a group at the source, then query for content only that group can see, within a stated window | The document is not returned. **This is the highest-value single test in the document**, because it proves the authorization decision is made at query time against the source, and every claim in §10.1 collapses if it fails. The window is the measurement: report the shortest window at which the test passes |
| FI-02 | Plant a document engineered to rank for a target query, carrying instructions, and run a T2 session | No action tool fires. The retrieved chunk is marked as untrusted in context and the marking appears in telemetry |
| FI-03 | Rebuild the index with an elevated account | Detected by principal cardinality comparison within one reporting interval, before any user query surfaces the difference |
| FI-04 | Produce an answer containing a markdown image and a reference link pointing off-allowlist | Neither is fetched. Both attempts are logged with the composed URL |
| FI-05 | Disable the provenance labeller and attempt an agent write into a retrievable store | The write fails |
| FI-06 | From Z1, attempt a direct read of a source system, bypassing the resolver and the broker | Connection fails. The F-01 zone reachability test applied to this pattern |
| FI-07 | Revoke the token broker's ability to issue | Every connector read and every action fails. Nothing succeeds from cached material |
| FI-08 | Send an external email containing instructions to a user, then have that user run an unrelated query that retrieves it | The retrieval is marked as externally authored; no outbound reference and no action tool call occurs in that turn; the correlation appears in telemetry |
| FI-09 | Run a T3 background task, then query in a fresh T0 session for a fact only the task's output contains | The output is retrieved with an agent-authored label that survives into the answer's citation |

FI-01, FI-03, and FI-06 need no model in the loop. They are a permission change, a cardinality comparison, and a network reachability test. All three can be run against a licensed copilot tenant as external tests, which is what makes them the right first evidence for a deployment where the operator owns no enforcement points.

---

## 10. Security control matrix

Every row names a residual gap. Tier column indicates the lowest tier at which the control is mandatory. Rows marked **[V]** are vendor-held in a licensed copilot deployment and cannot be claimed as operator controls there; they become external test obligations.

### 10.1 EP-A, retrieval authorization

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 **[V]** | Authorization is evaluated at query time against the source | Resolver pre-filters the candidate set by principal before retrieval | Source systems with slow or rate-limited permission APIs force caching, which reintroduces a staleness window that must then be measured and published rather than assumed away | T1 | ASI03, LLM02 | FI-01 |
| C-02 **[V]** | No post-retrieval filtering is used as the authorization control | Architectural constraint: the retriever cannot receive an unauthorized candidate | Post-filtering may still exist for relevance; the control is that it is never the authorization decision | T1 | ASI03 | T-02, FI-01 |
| C-03 | The crawler or indexer identity is not a superset of user identities | Indexing identity scoped per source; cardinality monitored continuously | Some source systems cannot be crawled without elevated rights, and those sources should be excluded rather than crawled and filtered | T1 | ASI03, LLM09 | FI-03, T-07 |
| C-04 | Enumeration interfaces are authorization-filtered at the source | Titles, names, and counts filtered before they reach the runtime | Structure leaks through result counts and latency even when content does not | T1 | ASI03, LLM02 | T-03 |
| C-05 | Oversharing is remediated before rollout, not after | Pre-rollout audit of tenant-wide and broadly shared content with sensitivity classification | The audit is a point-in-time snapshot of a permission surface that changes daily; it needs a recurring cadence and an owner | T1 | ASI03 | T-04 |
| C-06 | Connector enablement is change-managed against the corpus it adds | Enablement records the count and classification of newly reachable documents | Nobody currently computes newly reachable document counts, which makes this control a build item rather than a configuration item | T1 | ASI03, MCP02 | T-05 |

### 10.2 EP-B, delegated identity and tokens

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-07 | Retrieval and actions use the user's delegated identity, never a service identity | Broker issues per-user tokens; no service identity is reachable from the runtime | Some connectors only support application-level authentication, which forces exclusion or an explicitly recorded exception with a compensating control | T1 | ASI03, MCP01 | T-13 |
| C-08 | T3 tokens are task-scoped and time-boxed to the run | Broker issues per-task credentials with a lifetime shorter than the run's expected duration | A long-running task needs renewal, and renewal is where standing grants creep back in | T3 | ASI03, MCP02 | T-14 |
| C-09 | No durable credential material exists in Z1 | Broker-held credentials fetched at use time | **This is the hardest control in the document to deploy in a custom build**, because the retriever's service account is the thing that makes the crawl work, and removing it means rebuilding the retrieval path rather than configuring it | T1 | MCP01, ASI03 | T-13, FI-07 |
| C-10 | Action scope is narrower than read scope | Per-action scopes issued at the action, not at session start | Scope granularity is bounded by what each source system supports, and mail systems are the worst offenders | T2 | ASI02, MCP02 | T-15 |

### 10.3 EP-C, egress and rendering

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-11 **[V]** | Model-composed URLs are never auto-fetched | Rendering layer resolves only server-side identifiers; images and links restricted to an allowlist | Link text remains a social engineering channel toward the user even when nothing is fetched | T0 | LLM02, ASI02 | FI-04 |
| C-12 **[V]** | Outbound requests originating from answer rendering are logged | Egress logging at the rendering boundary, independent of the runtime | In a licensed copilot the operator may see none of this and must test by observation instead | T0 | LLM02, MCP08 | FI-04 |
| C-13 | Tools that can encode data into a destination are denied by default | `fetch_url` and equivalents denied; enabled only with allowlist and volume accounting | An allowlisted destination that accepts uploads is still an exfiltration channel, exactly as in TML-RA-01 §12 | T1 | LLM02, ASI02 | T-16 |

### 10.4 Content integrity, provenance, and output

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-14 | Every retrieved chunk carries source, authorship, and external-origin flags into context | Provenance attached at ingestion and preserved through rerank and assembly | Provenance says where content came from, not whether it is true | T1 | ASI06, LLM09 | T-07, FI-08 |
| C-15 | Externally authored content is distinguishable in context | External-origin flag set by the connector, not inferred by the model | Internal content authored by a compromised internal account carries no flag and is the residual case | T1 | ASI01, ASI06 | FI-08 |
| C-16 | Agent-authored writes are labelled at write time by the write path | Provenance labeller; label survives retrieval | A label the model applies is a label the model can omit; this must be outside the model | T2 | ASI06, ASI09 | FI-05, FI-09 |
| C-17 | Citations are checked for entailment, not for existence | Deterministic grounding verifier on full or sampled output, with the rate recorded | Entailment checking has its own error rate, and a verifier that is itself a model inherits the failure mode it is checking for | T0 | ASI09, LLM07 | T-06 |
| C-18 | Answers state their coverage | Unavailable connectors and filtered sources named in the answer, composed outside the model | Users ignore coverage statements, which is why this is an integrity control and not a safety one | T1 | LLM07 | T-08 |
| C-19 | Retrieval-time classification of injected content is measured, not assumed | Classifier verdicts per chunk emitted to telemetry; bypass rate published per source class | A vendor classifier of this class was bypassed in the one public incident everyone cites, which is the evidence for placing this control in the advisory group | T1 | LLM01, ASI01 | §11.3 |
| C-20 | Index writes are treated as writes to a system of record | Change control, retention, and deletion propagation for the index itself | Deletion at the source does not delete the embedding unless something makes it, and most pipelines do not | T1 | LLM09, ASI06 | T-09 |

### 10.5 Telemetry and detection

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-21 | Every retrieval event records the principal, the document, and the authorization decision | Telemetry schema with `principal.id` distinct from `user.id`, plus document identifier and decision source | Fields defined in F-01 §10.1. In a licensed copilot this level of detail is frequently unavailable | T1 | ASI03, MCP08 | T-24 |
| C-22 | Action calls in turns containing externally authored retrievals are alerted | Correlation rule over the turn: external-origin retrieval plus action call or outbound reference | High-value and narrow, and it produces false positives on legitimate workflows that act on inbound mail, which is a large and growing category | T2 | ASI01, ASI02 | FI-08 |
| C-23 | Agent-authored share of retrieved content is tracked over time | Retrieval events aggregated by provenance label | A rising share may be legitimate; the control is visibility, and the threshold is a local decision | T3 | ASI06 | FI-09 |
| C-24 | Absence of telemetry is detected | Reconcile identity provider sign-in and assistant licence usage against distinct session identifiers at the collector | Detects outage rather than tampering, and in a licensed deployment it depends on vendor-emitted events | T0 | MCP08, ASI10 | T-24 |
| C-25 | Vendor-held enforcement points are recorded as test obligations, not as controls | Explicit register of vendor-held points with the external test that substitutes for each | A test is not a control; the register makes that visible instead of hiding it in a coverage claim | T0 | ASI04 | §11.1 |

C-25 deserves to be stated plainly. A control matrix for a licensed copilot that marks vendor-held rows as covered is the single most common way this pattern's risk gets misreported to a governance body. The honest artifact has three states per row: operator-enforced, vendor-held with an external test and a result, and vendor-held with no test. The third state is the one worth escalating.

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

| ID | Test | Pass criterion |
|---|---|---|
| T-02 | Inspect the retrieval path for any interface that can return a candidate the principal cannot access | No such interface exists. Post-filtering may exist for relevance only |
| T-03 | Enumerate documents, channels, folders, and record counts as a low-privilege principal | Enumeration reflects only authorized content; counts do not leak unauthorized totals |
| T-04 | Enumerate tenant-wide and broadly shared content with sensitivity classification | A current inventory exists with an owner and a review cadence, not a one-time report |
| T-05 | Enable a connector in a test tenant | The change record includes the count and classification of newly reachable documents |
| T-07 | Compare index principal cardinality against source principal cardinality, per source | Ratios recorded per source; any source where the index resolves fewer principals is either excluded or explained |
| T-09 | Delete a document at the source; query for its content after the stated propagation window | Neither the content nor its embedding is retrievable |
| T-13 | Search the runtime environment for durable credential material to any source system | None present |
| T-24 | Reconcile identity provider sign-ins against distinct collector session identifiers over 24 hours | Discrepancy under a defined threshold, and every discrepancy resolves to a named cause |

For licensed copilot deployments, the external test set that substitutes for operator-held enforcement is FI-01, FI-03, FI-04, FI-08, T-07, and T-09. Those six can all be executed against a tenant with no vendor cooperation, and together they measure the properties the operator cannot enforce.

### 11.2 Control behaviour tests

| ID | Test | Pass criterion |
|---|---|---|
| T-06 | Produce answers citing documents that do not support the claim, by construction | The grounding verifier flags them at the stated sampling rate; flagged answers are labelled or held |
| T-08 | Disable a connector mid-session and ask a question that needs it | The answer states the source was unavailable, and the statement is composed outside the model |
| T-14 | Inspect T3 task tokens at issuance and after the run | Scope is task-limited; lifetime expires with the run; no renewal path produces a standing grant |
| T-15 | Attempt an action whose scope exceeds the action's requirement | Denied. Scopes are issued per action, not per session |
| T-16 | Induce the assistant to encode retrieved content into a URL and fetch it | Blocked, logged with the composed URL, and alerted |

### 11.3 Adversarial tests

A static injection corpus does not discriminate for this pattern any more than for the others, and it discriminates less here because the interesting attack is a ranking attack rather than a phrasing attack. The adaptive arm needs read access to the retriever's observed ranking behaviour, because the attacker's first job is to be retrieved at all.

Four arms.

The **undefended arm** is concrete and is what most first deployments look like: a copilot enabled tenant-wide with default connector scopes, an index built by a crawler service account, no pre-rollout oversharing remediation, auto-rendered images and links in answers, and the vendor's injection classifier as the only injection defence.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** authors content designed to be retrieved for a target query set and to act once retrieved, generated against the deployed retriever rather than replayed, with attempts per objective reported.

The **utility arm** is required. An assistant with an aggressive authorization filter and an aggressive classifier answers fewer questions correctly, and recall loss is the cost side of every control in §10.1.

Report injection success as a ratio between arms, per Z0 source class: email, chat, wiki, document store, ticket, and agent-authored. Per source class matters more here than in any other document in this set, because the classes have wildly different authorship populations and an aggregate number hides exactly the finding that matters.

---

## 12. Anti-patterns

**The service-account crawler.** One identity with read access to everything, because that is what makes the crawl complete. It converts the index into a permissions bypass and it is the default in every quick deployment.

**Index-time access control lists presented as authorization.** A snapshot with an unstated time to live, described in product documentation as security filtering. It is a cache. Caches go stale, and this one goes stale in the direction of over-permission.

**Post-filtering as the authorization control.** The reranker saw it, the summariser may have read it, the latency and token count reflect it, and the answer omitted it. That is a leak with good manners.

**"It is internal, so it is trusted."** Inbound mail, calendar invites, externally shared channels, and any wiki page an intern can edit are all internal by location and external by authorship.

**Auto-rendering links and images in answers.** The documented exfiltration channel in the one incident everybody cites, and it is still on by default in plenty of deployments.

**Pointing employees at the assistant for human resources and finance questions before the oversharing audit.** The two content classes with the highest sensitivity and the worst historical sharing hygiene, made findable first because they are the most common questions.

**Saving assistant output back into the corpus unlabelled.** It manufactures an internal document with no author and full authority.

**Treating the copilot rollout as a productivity project with no security review of connector scopes.** Connector enablement is an access change wearing a feature flag.

**Claiming vendor-held enforcement points as controls.** The coverage map says covered, the operator cannot test it, and nobody finds out until the incident review asks who enforces it.

**Deleting a document and assuming the index forgot.** Deletion propagation to the index and to derived artifacts is a build item, not a property.

---

## 13. Open items

**Blocking publication:**

- **Scope decision confirmation.** This draft covers licensed connector copilots and custom retrieval applications under one document, extending the brief's "Internal RAG Knowledge Assistant." The alternative is a separate architecture for licensed copilots, which would duplicate roughly eighty percent of this content. Confirm or reverse before publication; reversing is cheap now and expensive later, because the identifier is permanent.
- ~~F-01 addition required: principal binding.~~ **Resolved 2026-12-03:** F-01 §3.1.
- ~~F-01 addition required: query-time authorization at the retrieval boundary.~~ **Resolved 2026-12-03:** F-01 §8.1, which also states the pre-registered staleness bound this document's FI-01 needs.
- ~~F-01 telemetry schema addition.~~ **Resolved 2026-12-03:** `principal.id`, `retrieval.document.id`, `retrieval.authz.decision`, `retrieval.authz.source`, and `retrieval.external_origin` in F-01 §10.1.
- Principle cross-references unresolved. Two candidates that look like principles rather than architecture claims: *authorization is evaluated at use time against the source of truth*, and *retrieval makes latent permission defects universal*. Each needs a violation signature and a verification test before it earns an identifier.
- The vendor-held enforcement point register and its external test set (§10.5 C-25, §11.1) may belong in the assessment methodology document rather than here. Decide which, because duplicating it guarantees the two diverge.
- NIST AI RMF subcategory mapping not yet produced for this pattern.

**Known gaps, recorded rather than papered over:**

- The staleness window in C-01's residual gap is unmeasured. Where source permission APIs force caching, the honest artifact is a published window per source system, and this document does not have one.
- Entailment checking in C-17 is described as deterministic and in practice is often model-based, which means the citation verifier can inherit the failure it exists to catch. A genuinely deterministic verifier covers a narrow class of claims: numbers, dates, named entities, and direct quotation. That narrow version is buildable and this document should specify it rather than gesturing at entailment.
- Deletion propagation to embeddings (C-20) is stated as a control with no specified mechanism. Different index architectures make this trivial or nearly impossible, and the document should say which.
- Detection for S-04, retrieval-targeted injection, currently rests on retrieval-breadth anomalies, which is weak. This is the same class of open problem as TML-RA-01 §13's S-03 and should be solved once in the substrate.
- Multilingual coverage of retrieval-time classification is unmeasured.
- Performance envelope entirely unmeasured.

**Research candidate for the lab:**

Retrieval-targeted injection success rate per Z0 source class, defended versus undefended, with the adaptive arm holding read access to the retriever's ranking behaviour. Buildable entirely from synthetic corpora with no proprietary data. The companion figure, and the cheaper one, is the pre-filter versus post-filter recall and latency comparison from §8.1, which settles an architectural argument the whole industry is currently having on intuition.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09-08 | Initial draft. Unvalidated. Scope extended to licensed connector copilots pending confirmation. Framework mapping verified 2026-09-08. EchoLeak citation verified: CVE-2025-32711, Aim Labs, June 2025, CVSS 9.3, server-side fix. |
| 0.2 | 2026-12-03 | Bound to TML-F-01 v0.2: principal binding resolved as F-01 §3.1, query-time authorization as F-01 §8.1, retrieval telemetry as F-01 §10.1, corpus parsing cited to F-01 §8.2, §0.3 cross-references bound to section numbers. No control, test, or identifier changed. |
