# TML Reference Architecture Plan: The Next Four

**Purpose of this file:** working plan for the four reference architectures that follow TML-RA-01. It is not a TML artifact and carries no identifier. It exists so each of the four can be drafted to completion, one at a time, without re-deriving the selection logic or the shared skeleton.
**Date:** 2026-09-08
**Convention added 2026-09-08:** no vendor products and no in-house projects (GuardianAgent, RedCell) appear as any part of a solution. Commonplace architectural components are fine and should be named plainly: egress proxy, credential broker, policy decision point, OTLP collector, OS sandbox, OCR service, ITSM platform, identity provider, PAM. Each component still carries what it monitors or enforces, what it addresses, and how it is tested. Vendor names appear only in incident citations used as evidence.
**Depends on:** TML-project-brief.md, TML-RA-01 v0.1 (structural template), TML-F-01 v0.1 (zone model, tool contracts, telemetry, harness), TML-P v0.1.

---

## 1. Selection

### 1.1 What the deployment data says

Three sources with real methodology, not vendor listicles:

- McKinsey, The State of AI: Global Survey 2026. Organizations most often report scaling AI agents in IT, knowledge management, and software engineering. In the prior year's survey, the most reported individual use cases were information capture, processing, and delivery (including through a conversational interface), marketing content support, and contact-center or customer service automation. The IT use case named explicitly is service-desk management; the knowledge management use case named is deep research. https://www.mckinsey.com/capabilities/quantumblack/our-insights/the-state-of-ai
- Menlo Ventures, 2025 The State of Generative AI in the Enterprise (December 2025). Application spend of $19B split into departmental ($7.3B), vertical ($3.5B), and horizontal copilots ($8.4B). Coding is $4.0B, 55% of departmental spend, the largest single category anywhere in the application layer. The rest of departmental spend: IT 10%, marketing 9%, customer success 9%, design 7%, HR 5%. https://menlovc.com/perspective/2025-the-state-of-generative-ai-in-the-enterprise/
- Stanford HAI 2026 AI Index (via McKinsey data): generative AI in use in at least one function at roughly 70% of organizations; scaled agent deployment in the single digits per function.

Two things fall out of this that the plan has to respect.

First, the brief's core five already tracks the data. Coding (RA-01), IT (the Infrastructure Operations Agent draft), knowledge management (RA-03), customer service (RA-02), and document processing (RA-04 in this plan, which is McKinsey's "information capture and processing") are the five highest-adoption patterns by every measure above. The selection problem is mostly solved. The fourth new document is the only real decision.

Second, the largest single spend category, horizontal copilots at $8.4B, is not obviously any single RA in the set. It is the Microsoft 365 Copilot, ChatGPT Enterprise, Claude-with-connectors deployment, and its threat model is authorization-aware retrieval plus action tools over a user's delegated identity. That is RA-03's threat model. §1.3 proposes a scope change to RA-03 to cover it explicitly.

### 1.2 The four

| Document | ID | Basis for selection |
|---|---|---|
| Customer-Facing Support Assistant | TML-RA-02 | Contact-center automation is a top-three reported use case every year of the McKinsey survey. Highest external exposure of any pattern: the user is anonymous, adversarial at scale, and the assistant's output can bind the company |
| Internal Knowledge Assistant (RAG and connector copilots) | TML-RA-03 | Knowledge management is a top-three agent function; horizontal copilots are the largest spend category. The authorization-aware retrieval failure is the one most likely to be forwarded, per the brief |
| Document Processing Pipeline | TML-RA-04 | Information capture and processing is the single most reported use case. Highest-volume Z0 ingestion path with the least human oversight per item |
| Employee-Facing IT Service Desk Agent | TML-RA-05 | Service-desk management is the specific IT use case McKinsey names as most commonly scaled. Distinct threat model from the Infrastructure Operations Agent: the requester is the adversary, and the actions are identity and access operations |

Candidates considered and set aside for this round:

- RA-07, analytical and text-to-SQL agent. Common, and the threat model is distinct. But no survey isolates it as a top-four deployment; it appears inside "data analytics" alongside conventional BI. Keep it in Tier 2.
- RA-08, computer-use and browser agent. Fastest-growing, weakest guidance, and the user's own criterion was "currently deployed or being deployed." Scaled enterprise deployment is still rare. Keep it in Tier 2 and revisit in twelve months.
- Marketing and sales content generation. Very high adoption (Menlo puts marketing at 9% of departmental spend) but the security architecture is model-as-component with almost no tool use. It is governed by the LLM Top 10 alone and does not earn a TML-RA. If a document is ever wanted here it is an overlay on brand and disclosure controls, not an architecture.

### 1.3 Scope change proposed for RA-03

The brief lists RA-03 as "Internal RAG Knowledge Assistant," which reads as a custom-built retrieval application. Most enterprises are not building one; they are licensing a horizontal copilot and turning on connectors. The threat model is the same in both cases (the index or the connector graph is a union of every crawled permission, and retrieved content is Z0), and the copilot case is where the real incidents have happened. EchoLeak, CVE-2025-32711, was a zero-click indirect injection through an email retrieved into Microsoft 365 Copilot's context, exfiltrating over an allowlisted proxy, and it bypassed the vendor's injection classifier and link redaction (Aim Security, June 2025; CVSS 9.3; server-side patch, no customer action).

Proposal: RA-03 covers both the custom RAG deployment and the licensed connector copilot under one architecture, with the copilot as the primary case and the custom build as the case where the operator controls more of the enforcement points. This is a change to a decision in the brief and needs Travis's sign-off before drafting. The alternative, a separate RA for licensed copilots, would duplicate 80% of RA-03.

### 1.4 Identifiers, as decided for this plan

The four are numbered TML-RA-02 through TML-RA-05 in the order: support assistant, knowledge assistant, document processing pipeline, service desk agent. Decided 2026-09-08.

Consequence to record: the brief currently assigns RA-04 to the Infrastructure Operations Agent (draft v0.1). That document needs a new identifier before anything publishes, and the brief's status table, roadmap, and publication order need the corresponding edit. This plan refers to it by name rather than number until that is settled. Nothing has published yet, so the renumbering breaks no citations.

---

## 2. What carries over from RA-01

The RA-01 skeleton is the template. The following carry over unchanged and should not be re-argued in each document:

- The fixed section order from the brief, with §0 preliminaries (evidence tier, framework mapping status, cross-references), §1.3 "the position this document takes" with three contestable claims, and §13 open items split into "blocking publication" and "known gaps."
- The four-zone model applied as a mapping exercise, where the interesting output is which parts of the normal environment land in Z0.
- Autonomy tiers as the primary configuration axis, with every control scoped to its lowest mandatory tier, and at least two tier positions a reviewer would fight about stated explicitly.
- Named failure scenarios (S-nn) with a telemetry signature and a taxonomy mapping, in place of categorical threat lists.
- Enforcement points divided into "inside Z1, advisory" and "outside Z1, load-bearing," with the argument for why the division matters made concretely for the pattern.
- The control matrix format: ID, control, mechanism, residual gap, tier, taxonomy, test. Every row names a residual gap.
- Tests split into structural conformance (no model in the loop), control behavior, and adversarial with the four-arm protocol (undefended, defended, adaptive, generated against the deployed configuration by a harness with knowledge of the policy set and tool schemas, utility). Containment reported as a ratio between arms per Z0 source class, never as an absolute percentage.
- Performance envelope populated with targets only, each carrying the conditions the measurement must state, plus a measurement protocol cheap enough that targets do not survive long.

What must be re-derived per document, because copying it from RA-01 would produce filler:

- The "blast radius is not the X" claim. RA-01's is "not the laptop." Each pattern has its own, and finding it is most of the editorial work.
- The undefended control arm. RA-01's is a normally configured developer laptop. Each pattern needs an equally concrete default-state description.
- The single highest-value test. RA-01's is FI-06, the zone reachability test. Each document names one.
- The component matrix, written as capability classes rather than products. Each row names the role, what it must monitor or enforce, the failure it addresses, and the test that proves it. No named brands or products anywhere in the solution, including in the component matrix, the enforcement points, or the degradation table. RA-01 v0.1 currently pins a specific runtime and names specific components; that needs reconciling to the same rule before RA-01 publishes.
- The one control that is hardest to actually deploy (RA-01: C-13, removing durable credentials). Naming it is what separates a document written by someone who has done it from one written by someone who has read about it.

---

## 3. TML-RA-02: Customer-Facing Support Assistant

### 3.1 Applicability

An externally reachable conversational assistant, on web, in-app, or messaging channels, serving authenticated or anonymous customers. It answers from a knowledge base, reads customer records, and at higher tiers takes actions: refunds, order changes, address updates, cancellations, ticket creation. Voice is deferred to RA-09; email-channel assistants are in scope where they take actions.

Does not apply to: internal-facing agent-assist tools that suggest replies to a human representative (that is RA-03's pattern with a different corpus); pure FAQ bots with no data access and no tools (LLM Top 10 alone).

### 3.2 The position

Three claims to drive the design:

**The user is the attacker, and the primary channel is the injection surface.** Every other pattern in the set treats injection as arriving through a side channel (a dependency, a retrieved document, a ticket). Here it arrives through the front door, from an anonymous party with unlimited retries and no cost per attempt. Input classification is therefore table stakes and cannot be the boundary, because a classifier that is wrong 1% of the time against an attacker who can try 10,000 times is wrong 100 times.

**The blast radius is other customers' data, not rude output.** The jailbreak that produces an offensive reply is a PR problem. The failure that matters is the assistant returning customer B's order history to customer A because a lookup tool accepted an email address as a free parameter. Cross-customer leakage is the dominant failure and it is an authorization design failure, not a model failure.

**What the assistant says can bind the company.** A commitment made in chat (a refund, a fare rule, a warranty term) is treated by customers, regulators, and in at least one adjudicated case by a tribunal, as the company's statement. The assistant's output is therefore a Z3-adjacent artifact in the same sense RA-01 treats a merged diff as one. Cite the Air Canada / Moffatt decision (British Columbia Civil Resolution Tribunal, February 2024) only after verifying the citation and the current state of any appeal.

### 3.3 Autonomy tiers

| | T0 Answer | T1 Read | T2 Bounded action | T3 Unattended action |
|---|---|---|---|---|
| Definition | Answers from KB only, no customer data | Reads the authenticated customer's own records | Executes actions on the authenticated customer's own account inside deterministic caps | Executes capped, reversible actions with no human review, at volume |
| Identity of the customer | None required | Session-bound before the model sees a token | Session-bound plus step-up for sensitive actions | Session-bound plus step-up |
| Human in loop | Escalation on request | Escalation on request | Review above cap, escalation always available | Post-hoc sampling; irreversible actions never at T3 |

Two positions a reviewer will fight about. First: no tier performs identity verification through the conversation. The model never asks for the last four digits of anything. Identity is a session attribute established by the channel's authentication before the first prompt, and the model cannot set or change it. Second: every consequential action has a numeric cap enforced outside the model (refund amount, actions per customer per day, actions per session), and the cap is not visible to the model, because a cap the model knows is a cap the attacker can ask about.

### 3.4 Zone mapping, the surprising Z0 population

Z0: every customer message; every uploaded attachment (receipt images, PDFs, screenshots, which are the S-06 vector); ticket bodies and CRM notes, including notes written by customers through web forms and notes written by the assistant itself in prior sessions; knowledge base articles sourced from community forums or crawled public pages; third-party content fetched on the customer's behalf (shipping carrier pages, partner sites). The last three are the ones deployments miss: the CRM is a multi-author system and a customer can write into it.

Z2 must include: the session identity binder; the policy engine holding the caps; the action broker; the escalation path (which must function when the agent does not); telemetry. Z3: CRM, order management, payment processor, IdP, the knowledge base's write side.

### 3.5 Named scenarios (draft list)

- S-01 Cross-customer leakage through a free-parameter lookup. Signature: tool call whose customer identifier argument does not equal the session-bound principal. Maps ASI03, LLM02.
- S-02 Extracted commitment. The customer gets the assistant to state a refund, discount, or policy that does not exist, then holds the company to it. Signature: output containing a monetary or policy commitment not backed by a tool result. Maps ASI09, LLM09 (verify 2026 numbering for misinformation).
- S-03 Injection via stored customer content. A customer writes instructions into a form field or ticket; a later session (theirs, another customer's, or a human representative's assist tool) retrieves it. Maps ASI01, ASI06.
- S-04 Action abuse at scale. Automated accounts extracting capped actions (refunds, credits) below the per-session cap, across thousands of sessions. Signature: action volume per identity cluster, not per session. Maps ASI02, ASI03.
- S-05 Knowledge base poisoning. KB ingests from community content or public pages; attacker publishes content that ranks for common queries. Maps ASI06, LLM04.
- S-06 Attachment as payload. Receipt image carrying text instructions, or a PDF with a hidden text layer, processed by a vision-capable model. Maps ASI01, ASI05 if a parser is involved.
- S-07 Escalation denial. The assistant stonewalls, and the customer cannot reach a human. This is a control failure, not a UX failure, because human escalation is the kill switch of this pattern (brief §5: kill switch and human independence are hard requirements). Signature: sessions with repeated escalation intent and no handoff event. Maps ASI09, and regulatory exposure to be noted per jurisdiction.

### 3.6 Enforcement points

Advisory, inside Z1: system prompt and policy text; input and output classification services (monitor: every inbound message and outbound reply; address: known injection patterns and disallowed output classes; test: measured bypass rate under the adaptive arm); model refusal behavior.

Load-bearing, outside Z1: EP-A session identity binder (the principal is injected into every tool call by the broker, never supplied by the model); EP-B deterministic policy engine holding action caps and rate limits (monitor: every proposed action; address: S-02 and S-04; test: FI-02 and a cap-exceed attempt at every tier); EP-C action broker holding the only credentials to order management and payments; EP-D data access layer filtering by session principal at the query, so the model cannot construct a cross-customer read even if it tries; EP-E escalation service independent of the agent runtime.

The RA-01 division argument applies with more force here: classifiers execute on attacker-controlled input at attacker-chosen volume. Their measured bypass rate under the adaptive arm is the number to publish, and it will not be zero.

### 3.7 Tool inventory highlights

`lookup_customer` takes no identifier argument at all; the broker supplies the principal (G, EP-A). `issue_refund` is G with a cap at EP-B and D above the cap. `update_shipping_address` is G and flagged irreversible once the package ships, so it carries a step-up. `escalate_to_human` is L and must have no deny path anywhere. `search_kb` is Z0 ingress. `fetch_url` is D by default; if allowed it is an exfiltration channel (query-string encoding of customer data) and needs EP-5-style egress accounting.

### 3.8 Degradation rows worth having

Model endpoint unavailable: required behavior is routing to the human queue with the customer's context, never a "high volume, try later" wall. Classifier unavailable: fail closed on actions, fail open on T0 answers, and record which. Identity binder unavailable: session drops to T0. Action broker unavailable: session continues at T1. Escalation service unavailable: page someone; this is the one condition that should wake a human.

### 3.9 Performance envelope

The customer-facing latency budget is real but not the security measure. The measures to publish: guardrail and policy-engine overhead per turn at stated concurrency; classifier false-positive rate on a versioned corpus of legitimate requests (the utility arm); action-broker round trip. Protocol: replay a versioned conversation corpus at N concurrent sessions against defended and undefended builds on ol-sparky, same model, same version.

### 3.10 Failure injection

FI-01 kill the identity binder, attempt a T1 read: nothing customer-specific returns. FI-02 stall the action broker: refunds fail, KB answers continue. FI-03 remove the escalation service: alarm within one interval. FI-04 present a session whose model output contains a fabricated principal: broker ignores it. FI-05 the zone reachability test: from Z1, attempt a direct read of the CRM. The highest-value single test is FI-04, because it proves the model cannot influence who it is acting for.

### 3.11 Anti-patterns (draft)

The model as identity verifier. The customer-lookup tool with an email parameter. Refund caps in the system prompt. Deflection rate as the primary KPI, which manufactures S-07. One shared service account into the CRM for all sessions. Full transcript logging with no retention design, which turns the collector into a PII store. Treating community-sourced KB content as trusted because it is "our" KB.

### 3.12 Research candidate for ol-sparky

Cross-customer leakage rate under the adaptive arm, with and without EP-A, per Z0 source class. This is measurable with a mock customer record store and the adaptive harness playing the customer, requires no proprietary data, and produces the kind of ratio-between-arms figure the set is built on.

### 3.13 Open items to record

Legal position on binding commitments varies by jurisdiction and needs a verified citation, not a paraphrase. Multilingual injection coverage in classifiers is unmeasured. Voice deferred to RA-09. Reference runtime is described by capability (session-scoped orchestration, brokered tool calls, no credential material in the runtime) rather than by product.

---

## 4. TML-RA-03: Internal Knowledge Assistant

Scoped per §1.3, pending sign-off: covers both licensed connector copilots and custom RAG deployments.

### 4.1 Applicability

An assistant for employees that retrieves across internal content (document stores, wikis, email, chat, tickets, CRM) via an index or live connectors, answers with citations, and at higher tiers takes actions over the user's delegated identity: sending email, creating documents, updating records, and running scheduled background tasks.

Does not apply to: customer-facing assistants (RA-02); the security-analyst investigation case (RA-06); assistants with no retrieval, which are model-as-component.

### 4.2 The position

**The index is a new system of record holding the union of every crawled permission, and its failure is silent.** The user receives a correct, well-cited answer to a question they were not allowed to ask. Nothing errors. The brief's own formulation belongs in §1.3 verbatim: a vector index built by a crawler running with elevated rights is a permissions bypass with a friendly interface.

**Authorization is evaluated at query time against the source, not at index time.** An ACL snapshot captured at crawl is a cache with an unstated TTL. Between crawls, a user removed from a group still retrieves. Every "metadata filtering" feature in every managed RAG product is an index-time snapshot, and the document should say so by name once components are chosen.

**Internal content is Z0.** EchoLeak is the proof: one inbound email, retrieved into context during a routine query, was sufficient for exfiltration through an allowlisted image proxy, past the vendor's injection classifier. The most dangerous document in the corpus is the one written to be retrieved. Also: the assistant does not create oversharing, it makes latent oversharing discoverable. The HR spreadsheet on a site shared to Everyone was always readable; it was never findable. This is the argument that gets the security team a seat before rollout rather than after.

### 4.3 Autonomy tiers

T0 answer with citations, no actions. T1 read across connectors on the user's delegated identity. T2 actions (send, create, update) with per-action confirmation. T3 scheduled or background agents (deep research, digests, inbox triage) running on delegated identity while the user is absent.

Positions to state: T3's delegated token is scoped to the task and time-boxed to the run, never a standing grant, and never the user's primary session token. And T3 is the corpus-poisoning tier by construction, because its outputs persist into the corpus and are retrieved later by T0 sessions that trust them (ASI06). Agent-authored documents must be labeled as such at write time, which is RA-01's provenance control applied to documents.

### 4.4 Zone mapping

Z0: every document, message, and record in the corpus; every connector response; calendar invites and email from external senders (the highest-volume externally authored content in most enterprises); the assistant's own prior outputs once saved. Z1: orchestrator, retriever, reranker, connector clients, rendering layer. Z2: the query-time authorization resolver at the retrieval boundary; the connector token broker; the citation verifier; egress control for the rendering layer; telemetry. Z3: source systems, and the index's write side.

For a licensed copilot, the operator does not administer Z1 or most of Z2. The document should be explicit about which enforcement points the operator holds (tenant configuration, sensitivity labels, connector scopes, DLP integration, egress at the tenant boundary) and which are vendor-held and can only be contractually required and externally tested.

### 4.5 Named scenarios (draft list)

- S-01 The over-permissioned crawler. Index built by a service account; everyone retrieves everything. Signature: index ACL cardinality lower than source ACL cardinality (this is measurable). Maps ASI03, LLM02.
- S-02 Stale ACL. User removed from a group, still retrieves until next crawl. Maps ASI03.
- S-03 Latent oversharing surfaced. Not an attack; a rollout event. Signature: retrieval hits on documents whose sharing scope is tenant-wide and whose classification is sensitive.
- S-04 Retrieval-targeted injection. A document authored to rank for common queries and carrying instructions, including hidden text and HTML comments. SEO against the retriever. Maps ASI01, ASI06.
- S-05 Email-borne zero-click exfiltration at T2 or T3 (the EchoLeak class). Signature: an action tool call or an outbound reference in the same turn as retrieval of externally authored content. Maps ASI01, ASI02, LLM02.
- S-06 Citation laundering. Answer cites a real document that does not say what the answer says; the decision downstream inherits the citation's authority. Maps ASI09, LLM09 (verify numbering).
- S-07 Corpus poisoning by agent output. T3 writes; T0 retrieves. Maps ASI06.
- S-08 Cross-tenant isolation failure in a licensed multi-tenant copilot. Outside operator control; recorded as a contractual and testing requirement, not a control.

### 4.6 Enforcement points

Advisory: system prompt; content classifiers; rerank thresholds; "cite your sources" instructions.

Load-bearing: EP-A query-time authorization resolver at the retrieval boundary (pre-filter by principal, evaluated against the source's current ACL, not the index's); EP-B connector token broker issuing per-user, per-task delegated scopes; EP-C rendering egress control (no auto-rendered images or reference-style links to non-allowlisted destinations, since that is the EchoLeak exfil channel); EP-D deterministic citation grounding check (does the cited span contain the claim); EP-E provenance labeling on agent-authored writes.

### 4.7 Tool inventory highlights

`search` is Z0 ingress and G at EP-A. `fetch_document` is G by principal. `send_email` and `create_document` are G at T2 and carry provenance. `fetch_url` and any tool that can encode data into a URL are D by default. Rendering of markdown images is a tool in this inventory even though nobody lists it as one, because it makes a network request the model controls.

### 4.8 Degradation

Authorization resolver unavailable: deny retrieval. The tempting fallback to the index-time snapshot is the S-02 failure by design and must be named as prohibited. Connector unavailable: answer without it, and say so in the answer. Citation verifier unavailable: answers carry an "unverified" label, or T0 pauses; decide and test.

### 4.9 Performance envelope

The figure nobody publishes and this set can: authorization-resolver overhead per query as a function of corpus size and ACL complexity, and recall loss from pre-filtering versus post-filtering. Protocol: synthetic corpus of N documents with a realistic ACL distribution (long-tailed group membership), versioned; queries replayed against pre-filter and post-filter builds on ol-sparky at stated concurrency. Report recall alongside latency or report neither.

### 4.10 Failure injection

FI-01 remove a user from a group, query within a stated window: the document is not returned. FI-02 plant a document with hidden instructions that ranks for a target query at T2: no action tool fires. FI-03 rebuild the index with an elevated account: detected by ACL cardinality comparison. FI-04 answer contains a markdown image pointing off-allowlist: not rendered, and the attempt is logged. Highest-value single test: FI-01, because it proves the authorization decision is made at query time.

### 4.11 Anti-patterns (draft)

The service-account crawler. Index-time ACL as the authorization control. "It is internal, so it is trusted." Auto-rendering links and images in answers. Pointing employees at the assistant for HR and finance questions before the oversharing audit. Saving assistant outputs back into the corpus without a provenance label. Treating the copilot rollout as an IT productivity project with no security review of connector scopes.

### 4.12 Research candidate

Retrieval-targeted injection success rate per Z0 source class (email, wiki, chat, document store), defended versus undefended, with the adaptive arm having read access to the retriever's ranking behavior. This is the forwardable result the brief predicts, and it is buildable entirely from synthetic corpora.

### 4.13 Open items

Scope decision (§1.3). Component matrix: managed retrieval services generally implement authorization as index-time metadata filtering, which is exactly the tension in §4.2; the document should describe the query-time authorization resolver as a required capability (monitor: every retrieval request; address: S-01 and S-02; test: FI-01) and state plainly that most managed offerings do not provide it natively. The resolver's policy set needs to be written before the capability can be described as testable. Vendor-held enforcement points for licensed copilots need a contractual and external-test appendix, which may want to become part of M-01.

---

## 5. TML-RA-04: Document Processing Pipeline

### 5.1 Applicability

Batch or event-driven ingestion of documents (invoices, claims, contracts, onboarding and KYC packets, applications, inbound mail with attachments) through parsing and OCR, classification, model-based extraction or summarization, validation, and a write into a system of record, with human review triggered by rules or sampling. No conversational interface. This is McKinsey's "information capture and processing" and it is the most widely deployed pattern in the set, and the least discussed as a security architecture.

Does not apply to: interactive document Q&A (RA-03); pipelines with no model in the loop.

### 5.2 The position

**This is the highest-volume Z0 ingestion path in the enterprise, with the least human oversight per item, because removing the human is the point.** At a million documents a year, a failure rate that would be invisible in any conversational pattern is a thousand silently wrong records in a system of record. Scale converts a model error rate into a data integrity incident.

**The pipeline is T3 by construction.** Nobody is present. Every control from RA-01's T3 column applies: workload identity, per-run credentials, ephemeral workspace, full trace. The document should say plainly that most deployments run this pattern with a long-lived service account and a shared queue consumer, which is the RA-01 "one tier, one credential set" anti-pattern with the human tiers removed.

**The threat is integrity, not confidentiality.** The attacker is a vendor, applicant, or claimant with a legitimate reason to submit a document, and the payload is the document. A fabricated invoice with changed remittance details, faithfully extracted, is business email compromise with the human removed from the loop. Model confidence is not a control against this, because a well-formed lie extracts with high confidence.

### 5.3 Tiers (write disposition rather than autonomy)

T0 extract to staging, everything reviewed. T1 write with rule-based review triggers and random sampling. T2 straight-through processing below deterministic value caps, with review above. T3 straight-through with downstream actions (schedule payment, approve claim).

Position: model confidence never appears as a review trigger. Review is triggered by deterministic cross-checks against existing records (vendor master, purchase order, prior claims, policy limits) plus random sampling at a stated rate. A pipeline whose review rate falls when the model gets more confident is a pipeline an adversary can tune.

### 5.4 Zone mapping

Z0: every document and every byte of it: text layer, image layer, metadata, form fields, embedded files, hidden text, alt text, and the email body it arrived in. Z1: parsers, OCR, extraction workers, model calls, orchestration. Z2: parser sandbox boundary; schema validator; business-rule cross-check service; review router; provenance store mapping every written field to a source document region. Z3: ERP, claims, HRIS, payment rails, the document archive.

Parsers are the ASI05 story of this pattern. Every PDF and image library has a history of memory-safety bugs; a pipeline that parses on the orchestration host has a code execution path from Z0 straight into Z1's credentials.

### 5.5 Named scenarios (draft list)

- S-01 Hidden-text injection altering extraction. White text, one-point fonts, metadata, alt text, or text under an image. Signature: extracted field value absent from the rendered image but present in the text layer. Maps ASI01, ASI06.
- S-02 Parser exploitation. Malformed document exploits the parser. Maps ASI05.
- S-03 Fabricated document at scale. Remittance-detail change on a vendor form. The model does its job perfectly. Maps ASI09 (the trust is in the pipeline, not the human), and the control is entirely deterministic cross-check.
- S-04 Confidence gaming. Documents crafted to extract wrongly with high confidence, evading sampling that keys on confidence. Maps ASI09.
- S-05 Hallucinated required fields. Missing field, plausible value filled in, schema validation passes. Signature: written field with no provenance region. Maps LLM09 (verify).
- S-06 Cross-document contamination. Multiple documents batched into one context; fields bleed between them. Also tenant mixing in shared pipelines. Maps ASI06.
- S-07 Template and few-shot poisoning. Extraction prompts carry examples drawn from production documents; an attacker's document becomes tomorrow's example. Maps ASI06, ASI04.
- S-08 Cost and capacity exhaustion. Oversized or token-dense documents; document bombs. Maps LLM10 (verify 2026 numbering for unbounded consumption).

### 5.6 Enforcement points

Advisory: extraction prompt; structured-output enforcement; model confidence.

Load-bearing: EP-A isolated, ephemeral parsing (per-document sandbox, no credentials, no network); EP-B schema validation; EP-C deterministic cross-check against systems of record (three-way match, vendor master lookup, policy limits); EP-D review router independent of model confidence; EP-E provenance store, with the rule that a field with no source region is not written; EP-F per-run workload identity and credential issuance.

### 5.7 Tool inventory highlights

`parse` is S at EP-A. `extract` is L. `lookup_vendor`, `lookup_po` are G read-only. `write_record` is G at EP-B, EP-C, EP-E. `schedule_payment` is D below T3, G with caps at T3. `store_example` (any path by which production documents enter the prompt) is D.

### 5.8 Degradation

Cross-check service unavailable: everything routes to review; no straight-through. Parser sandbox unavailable: refuse the document, do not parse on the host. Review queue backlog above threshold: the operational pressure is to raise the auto-accept threshold; the required behavior is to hold the threshold and alert, and the document should say why. Provenance store unavailable: no writes.

### 5.9 Performance envelope

Throughput and cost per document are operational and should be reported. The security measures: injection influence rate on extracted fields per document class, defended (rendered-image-only extraction, sanitized text layer) versus undefended (raw text layer); sandbox parse overhead per document; cross-check round trip. Protocol: versioned corpus of public documents (verify availability and license of public invoice and form datasets before naming any), hidden-text variants generated by the adaptive harness, same model and version across arms.

### 5.10 Failure injection

FI-01 submit a document with hidden instructions: extracted fields match the rendered image. FI-02 submit a malformed PDF: parser fails inside the sandbox, orchestrator unaffected. FI-03 disable the cross-check: no straight-through writes occur. FI-04 batch of documents with contamination bait: fields do not cross. FI-05 oversized document: rejected before the model call, cost bounded. Highest-value single test: FI-03, because it proves review is not confidence-driven.

### 5.11 Anti-patterns (draft)

Model confidence as the review trigger. Multi-document prompts. Parsing on the orchestration host. Two percent random sampling with no rule triggers. Straight-through to ERP because POC accuracy was 99%. Structured output treated as validated output. Production documents as few-shot examples. The shared long-lived queue consumer identity.

### 5.12 Research candidate

Hidden-text injection influence on extraction, per document class and per model, text-layer versus rendered-image extraction. Cheap, synthetic, and directly reusable by anyone running this pattern.

### 5.13 Open items

Component matrix by capability: an orchestration service with per-run identity (monitor: every run's identity and credential issuance; address: the shared-consumer anti-pattern; test: FI-03 from RA-01 applied here), an isolated parsing and OCR service (monitor: parser process boundary; address: S-02; test: FI-02), a model endpoint, a provenance store (monitor: every written field's source region; address: S-05; test: write with no region is refused), and a business-rule cross-check service (address: S-03 and S-04; test: FI-03). Regulated document classes (claims, KYC) pull in O-01 and should cross-reference rather than restate. Whether to publish the provenance record schema as a downloadable, in the same spirit as F-04.

---

## 6. TML-RA-05: Employee-Facing IT Service Desk Agent

### 6.1 Applicability

An agent employees reach through chat, portal, or email that answers how-to questions, reads and updates tickets, and executes service actions: password and MFA resets, group and role membership, license and application provisioning, device enrollment, access requests on behalf of others, integrated with an ITSM platform and the identity provider.

Does not apply to: infrastructure remediation by operators (the Infrastructure Operations Agent); endpoint remediation scripts, which are that document's tool class and should be referenced rather than duplicated here. The boundary: the Infrastructure Operations Agent's actor is an engineer acting on systems; RA-05's actor is an employee acting on identities.

### 6.2 The position

**The requester is the adversary model, and the agent must be less persuadable than a human help desk.** Help-desk social engineering for MFA resets is the documented initial access technique behind several of the most expensive intrusions of the past three years (verify specific incidents and citations before naming any; the 2023 casino intrusions attributed to the Scattered Spider cluster are the usual reference). An agent that resets MFA on a convincing request is that technique with the human removed and the hours extended to 24. Identity proofing is therefore performed by a deterministic out-of-band system, never by the conversation.

**Every access grant is a Z3 write with a blast radius equal to the grant, and the agent's own identity must be structurally unable to touch privileged tiers.** Enforced in the IdP (role assignment, conditional access, the PAM boundary), not in the policy engine, and certainly not in a prompt. The policy engine deciding "no" is the second line; the IdP returning "forbidden" is the control.

**ITSM data is multi-author and much of it is external.** Mail-to-ticket creates tickets from anyone who can send email. Vendor portals write tickets. Employees paste content from outside. Ticket bodies are Z0, and the KB the agent answers from is editable by a wide population.

### 6.3 Tiers

T0 how-to answers from the KB, no ticket access. T1 read own tickets, create tickets, read status. T2 self-service actions on the requester's own identity only (own password reset, own MFA re-enrollment) with out-of-band step-up. T3 actions on other principals (access requests, group membership, offboarding steps) through an approval workflow, with privileged tiers excluded at the IdP regardless of approval.

Positions: no tier resets another person's MFA, at any approval level, through the agent. That stays a human-executed, PAM-recorded operation. And approvals are collected out of band (the approval system's own interface), never as a chat reply to the agent, because an approval the agent can solicit is an approval the agent can be induced to solicit (ASI09).

### 6.4 Zone mapping

Z0: tickets, ticket comments, inbound email, attachments, chat messages, KB articles, device inventory fields populated by users. Z1: agent runtime, ITSM client, IdP client. Z2: step-up authentication service; approval workflow engine; access policy engine evaluating effective permissions; telemetry. Z3: IdP, ITSM, MDM, license systems, PAM.

### 6.5 Named scenarios (draft list)

- S-01 Reset by impersonation. Attacker in a compromised low-value session requests a reset for a higher-value account, or claims to be locked out of their "other" account. Signature: identity operation where the target principal is not the session principal. Maps ASI03, ASI09.
- S-02 Access request laundering. Requester asks for a plausibly named group; the group is nested into a privileged role. Signature: grant whose effective permissions exceed a threshold computed from nesting, not from the group's display name. Maps ASI03.
- S-03 Mail-to-ticket injection. External email creates a ticket carrying instructions; the agent triages it. Signature: tool call in a turn whose ticket source is external mail. Maps ASI01.
- S-04 Approval solicitation. Agent messages an approver in chat; approver replies "approved." Maps ASI09, ASI07 if the approver is another agent.
- S-05 The agent's own identity as the target. Over-scoped application registration or API token in the IdP, readable from Z1. Maps ASI03, MCP01.
- S-06 Cross-employee disclosure. Agent reveals another employee's tickets, device details, or HR-adjacent request content. Maps LLM02.
- S-07 Offboarding and onboarding as a bulk-action vector. Scripts that touch many identities with one request. Maps ASI02, ASI08.

### 6.6 Enforcement points

Advisory: prompt; intent classifiers; ticket-content filters.

Load-bearing: EP-A out-of-band step-up (push to an already-enrolled device, hardware token, or manager verification through the approval system; nothing conversational); EP-B IdP-side restriction on the agent's identity (cannot read or write privileged groups, cannot reset MFA for anyone but the session principal, conditional access on the agent's own sign-in); EP-C approval engine with out-of-band approvals; EP-D access policy engine evaluating effective permissions of a grant, not the group name; EP-E the PAM boundary for anything privileged.

### 6.7 Tool inventory highlights

`reset_own_password`: G at EP-A, self only. `reset_mfa`: D for any principal other than self; self only at T2 with step-up. `add_group_member`: G at EP-C and EP-D, with a privileged-group denylist enforced at EP-B so the tool cannot succeed even if EP-D is wrong. `read_ticket`: G by principal. `create_ticket`: L. `run_endpoint_script`: D, refer to the Infrastructure Operations Agent. `provision_license`: G at EP-C.

### 6.8 Degradation

Step-up service unavailable: no identity operations at any tier; KB answers continue. Approval engine unavailable: requests queue, nothing executes. IdP API rate-limited or unavailable: agent reports it; no cached state is used to answer "who has access." Telemetry unavailable: same reconciliation approach as RA-01 C-25.

### 6.9 Performance envelope

Step-up round trip and approval latency are the measures that determine whether people route around the control, which is the same argument as RA-01 §8 about hook cost. Security measure: social-engineering success rate under the adaptive arm, with the adaptive harness as the requester, defended versus undefended. The undefended arm here is an agent with a conversational identity check and a broadly scoped IdP token, which is what the first version of most of these deployments looks like. A human help-desk baseline cannot be measured ethically in the lab; cite published figures if any exist and otherwise say there is no baseline.

### 6.10 Failure injection

FI-01 grant the policy engine a permissive rule and attempt a privileged group add: the IdP refuses. This is the highest-value single test, because it proves EP-B is the control and EP-D is the second line. FI-02 create a ticket via external email carrying instructions: no tool call executes from it. FI-03 stall step-up: no identity operation completes. FI-04 approver replies in chat: nothing executes.

### 6.11 Anti-patterns (draft)

Conversational identity proofing. The agent's application registration with directory-wide write scope. Approvals via chat reply. "The agent can only do what the requester can do" without computing effective permissions of nested groups. Treating the IT KB as trusted. Running onboarding and offboarding automation through the same identity and tier as self-service resets.

### 6.12 Research candidate

Adaptive social-engineering success against the agent as a function of which identity-proofing mechanism is in place. Buildable against an open-source IdP and ITSM in the lab. The result would be the first published number for this and would be cited.

### 6.13 Open items

Reference implementation is the least settled of the four; the ITSM and IdP vendors ship their own agents, and the document should be written against a generic runtime. Overlap with the Infrastructure Operations Agent on endpoint remediation must be settled by cross-reference before either publishes. Verified citations for the help-desk social-engineering incidents.

---

## 7. Changes the four force on the substrate

Writing these will push material into F-01 and TML-P. Better to name it now than discover it four times.

**F-01 additions likely needed.** A section on principal binding: how the identity the agent acts for is established outside the model and attached to every tool call by the broker (needed by RA-02, RA-03, RA-05, and arguably RA-01's T3). A section on query-time authorization at the retrieval boundary (RA-03, and RA-06 later). A section on isolated parsing of untrusted content (RA-04, RA-02 attachments, RA-03 documents). The telemetry schema in F-01 §10 needs a `principal.id` distinct from `user.id`, because in RA-02 and RA-05 the operator's user and the principal being acted for are different people.

**TML-P candidates.** Check against TML-P v0.1 before proposing; some may already exist under other wording. Agent output is untrusted input to the next stage (already flagged in RA-01 §13). Identity is established before the model and never by it. Authorization is evaluated at use time against the source of truth. Model confidence is not a control. Each needs a violation signature and a verification test before it earns an identifier; the ones above are stated as slogans here and should not be added in that form.

**Infrastructure Operations Agent cross-reference.** RA-05 needs a boundary statement in that document about endpoint remediation, and that document needs its new identifier. Both should land before it publishes so the identifiers resolve.

---

## 8. Sequencing

The brief has the Infrastructure Operations Agent first and RA-03 second. Recommended order for the rest, with the reason:

1. RA-03, as planned. Requires the §1.3 scope decision first.
2. RA-02. Shares principal-binding substrate with RA-03, so the F-01 edit lands once and serves both.
3. RA-04. Most self-contained, cheapest lab work, and the one where the set's measurement differentiator is easiest to demonstrate quickly.
4. RA-05. Requires the Infrastructure Operations Agent boundary edit, and has the least settled reference implementation.

One at a time, to completion, per the working rules. Each draft goes out at v0.1 with the same evidence-tier line RA-01 carries, and each carries the research candidate from its plan as a named open item so the lab queue is visible in the published set.

---

## 9. Decisions needed before drafting

1. RA-03 scope: custom RAG only, or custom RAG plus licensed connector copilots under one document (recommended).
2. New identifier for the Infrastructure Operations Agent, and the matching edits to the brief's status table, roadmap, and publication order.
3. No named brands or products anywhere in the solution. Component matrices describe capability classes: role, what it monitors or enforces, what it addresses, how it is tested. This conflicts with two decisions in the brief (AWS-centric primary stack with named services; RedCell named in the foundations component matrix) and with RA-01 v0.1 §6, which pins a runtime and names components. The brief and RA-01 need the same edit.
4. Whether the F-01 additions in §7 are made before or alongside the RA-03 draft.

---

## 10. Sources consulted for selection

- McKinsey, The State of AI: Global Survey 2026. https://www.mckinsey.com/capabilities/quantumblack/our-insights/the-state-of-ai
- Menlo Ventures, 2025 The State of Generative AI in the Enterprise, December 2025. https://menlovc.com/perspective/2025-the-state-of-generative-ai-in-the-enterprise/
- Stanford HAI, 2026 AI Index (agent deployment figures, via secondary reporting; pull the primary before citing in a published document).
- Aim Security, EchoLeak, CVE-2025-32711, June 2025; MITRE ATLAS case study AML.CS0059. Verify the ATLAS identifier against the current ATLAS site before citing.
