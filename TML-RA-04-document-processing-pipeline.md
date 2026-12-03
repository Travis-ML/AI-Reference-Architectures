# TML-RA-04: Document Processing Pipeline

**Status:** Draft v0.2. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result.
**Identifier note:** The project brief assigns TML-RA-04 to the Infrastructure Operations Agent draft. That assignment was superseded on 2026-09-08. The Infrastructure Operations Agent needs a new identifier before anything publishes, and this document refers to it by name until that is settled. Nothing has published, so no citation breaks.
**Reference implementation:** Described by capability, not by product.
**Framework mapping verified:** 2026-09-08. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for batch or event-driven ingestion of documents through parsing, classification, model-based extraction, validation, and a write into a system of record, with human review triggered by rules or sampling.

There is no conversational interface. There is no user to social-engineer and no session to hijack. That absence is the point: this is the most widely deployed agentic pattern in the enterprise and the least discussed as a security architecture, because it does not look like an agent. It looks like an integration, it was built by a team that thinks of itself as doing automation rather than artificial intelligence, and it writes into the systems that other automation trusts.

Read end to end, it is an argued design whose central position is that this pattern's threat is integrity rather than confidentiality, and that every control worth having is deterministic. Read as §10 alone, it is a control coverage map with a residual gap and a test on every row.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable | Primary taxonomy. The pipeline plans, holds context across documents, and acts |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable, eight of ten identifiers moved from 2025 | Secondary. Verified ordering: LLM01 Prompt Injection, LLM02 Sensitive Information Disclosure, LLM03 Excessive Agency, LLM04 Supply Chain, LLM05 Data and Model Poisoning, LLM06 Unbounded Consumption, LLM07 Misinformation, LLM08 Hidden Context Exposure, LLM09 Vector and Embedding Weaknesses, LLM10 Improper Output Handling |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, incubator, v0.1, Phase 3 beta | Unstable | Applies only where lookups and writes are implemented as tool servers |
| NIST AI RMF | 1.0 plus AI 600-1 Generative AI Profile | Stable | Function-level mapping maintained separately |

Two 2026 renumberings this document depends on and that are easy to inherit wrong. **Unbounded consumption is LLM06:2026**, not LLM10, and it is the correct mapping for the document-bomb scenario in §3.3. **Misinformation is LLM07:2026**, not LLM09, and it is the correct mapping for hallucinated field values. LLM10:2026 is now improper output handling, which is a genuinely different risk and also applies here, at the boundary where extracted output enters a downstream system that treats it as validated.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model and zone reachability test (§2), workload identity for autonomous runs (§3, §3.1 rule 6), tool contracts (§6), isolated parsing of untrusted content (§8.2), telemetry (§10), and the evaluation harness and validation model (§11, §11.1).

Isolated parsing of untrusted content, which this document proposed, is now F-01 §8.2. This pattern needs it most; TML-RA-02 and TML-RA-03 cite the same section.

Regulated document classes (claims, know-your-customer packets, health records) pull in the regulated data overlay (TML-O-01, not started) and should cross-reference it rather than restating retention, residency, and disclosure requirements.

Adjacent patterns: interactive question answering over documents is TML-RA-03. Attachment handling in a customer conversation is TML-RA-02, which should cross-reference §4 of this document for the parsing boundary rather than duplicating it.

---

## 1. Summary and applicability

### 1.1 Applies to

A pipeline that ingests documents from outside the organization and writes structured data derived from them into a system of record, where all of the following are true:

Documents arrive from parties the organization does not control: vendors, applicants, claimants, customers, counterparties. Volume is high enough that per-item human review was the thing automation was bought to remove. A model performs extraction, classification, or summarisation somewhere in the path. The output is written into a system that downstream processes treat as authoritative.

Typical instances: invoice and accounts payable processing, insurance claims intake, contract abstraction, onboarding and know-your-customer packets, benefit and licence applications, inbound mail digitisation.

### 1.2 Does not apply to

Pipelines with no model in the loop. Deterministic template extraction has a different and much older threat model.

Interactive document question answering, which is TML-RA-03.

Internal document processing where every input originates inside the trust boundary. That case exists and is genuinely lower risk, but it is rarer than teams assume: a document authored by an employee from a template a vendor supplied is not internal content.

### 1.3 The position this document takes

**This is the highest-volume untrusted-content ingestion path in the enterprise, with the least human oversight per item, because removing the human is the reason it was built.** At a million documents a year, an error rate that would be invisible in a conversational product is a thousand silently wrong records in a system of record. Scale converts a model error rate into a data integrity incident, and it does so without a single alert, because every individual write looked like every other write.

**The pipeline is T3 by construction and should be governed as T3.** Nobody is present. Every control from the unattended column of TML-RA-01 §2 applies: workload identity, per-run credentials, ephemeral workspace, full trace. Most deployments run this pattern with one long-lived service account held by a queue consumer, which is the "one tier, one credential set" anti-pattern with the human tiers deleted rather than defended. The uncomfortable implication is that a document pipeline typically holds more standing authority into the systems of record than any interactive agent in the same organization, and it is reviewed less.

**The threat is integrity, not confidentiality, and model confidence is not a control against it.** The attacker is a vendor, applicant, or claimant with a legitimate reason to submit a document, and the payload is the document. A fabricated invoice with altered remittance details, extracted faithfully and written correctly, is business email compromise with the human removed from the loop and the throughput raised. The model did its job. A well-formed lie extracts with high confidence, which means a pipeline whose review rate falls as confidence rises is a pipeline an adversary can tune down to zero oversight.

---

## 2. Tiers

Tier here is write disposition rather than autonomy, because there is no conversation to be autonomous in.

| | T0 Staged | T1 Reviewed writes | T2 Straight-through under cap | T3 Straight-through with action |
|---|---|---|---|---|
| Definition | Extract to a staging store; every record reviewed before it moves | Write to the system of record with rule-triggered review and random sampling | Write without review below deterministic value and risk caps; review above | Write and trigger a downstream action: schedule payment, approve claim, provision access |
| Review trigger | Everything | Deterministic cross-check failures plus random sample | Same, plus cap breach | Same, plus post-hoc sampling of executed actions |
| Identity | Per-run workload identity | Per-run workload identity | Per-run workload identity | Per-run workload identity with a separate action credential |
| Credential scope | Staging write only | System of record write, scoped to document class | As T2 | Action scope issued per action, not per run |
| Provenance requirement | Field to source region | Field to source region | Field to source region, enforced | Field to source region, enforced, retained for the action's audit period |
| Telemetry floor | Run and document events | Add per-field extraction and validation events | Add cross-check results and cap evaluations | Add action proposals, executions, and sampling outcomes |

Two positions embedded here that a reviewer will fight about.

**Model confidence never appears as a review trigger.** Review is triggered by deterministic cross-checks against existing records (vendor master, purchase order, prior claims, policy limits, duplicate detection) and by random sampling at a stated rate. This is the position most likely to be resisted, because confidence-based routing is the feature every extraction product sells and because it demonstrably reduces review volume. The reason to refuse it is in §1.3: confidence is a property of how well the document matches the model's expectations, and a forged document is constructed to match expectations. Confidence routing optimises review away from exactly the documents that were designed to pass.

**A field with no source region is not written.** Extraction returns the value and the region of the document it came from. If the model produces a plausible value for a field that does not appear in the document, the write fails rather than succeeding with a hallucinated value that satisfies the schema. This is expensive to implement and it is the control that catches the failure mode nothing else catches.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** Every document and every byte of it, which in this pattern deserves enumeration because "the document" is not one thing: the rendered image layer, the text layer, embedded fonts, form field values, document metadata, XMP and EXIF blocks, annotations, alt text, embedded files and attachments within the document, revision history, layers, macros where the format supports them, and the email body and headers the document arrived in. Also the file name, which frequently becomes a classification input and is entirely attacker-controlled.

**Z1, agent runtime.** Parsers, optical character recognition, extraction workers, the model client, classification, and the orchestrator that sequences them.

**Z2, control plane.** The parser sandbox boundary. The schema validator. The business-rule cross-check service. The review router. The provenance store mapping every written field to a source document region. The workload identity and credential issuer. The telemetry collector.

**Z3, systems of record.** Enterprise resource planning, claims systems, human resources information systems, payment rails, the document archive, and any downstream automation that consumes the written records without re-validating them.

**Z1 never reaches Z3 directly.** Applied here, that invalidates the standard implementation, in which a queue consumer holds a long-lived service account and calls the system of record's write API directly after the model returns.

Parsers deserve their own paragraph because they are this pattern's unexpected code execution story. Every PDF, image, spreadsheet, and archive library has a history of memory-safety defects, and the pipeline feeds them attacker-supplied files at volume, continuously, with no user to notice a crash. A pipeline that parses on the orchestration host has a code execution path from Z0 directly into Z1's credentials, and if §1.3's observation about standing authority holds, those credentials are the most valuable in the estate.

### 3.2 Blast radius enumeration

The blast radius is not the document and it is not the extraction. It is the record, and everything downstream that trusts the record without re-deriving it.

Enumerated: every record the pipeline's credential can write, which in most implementations is every record of that class. Every downstream process that consumes those records: payment runs, general ledger postings, claim adjudication, eligibility determination, access provisioning. The vendor master or equivalent reference data, where the pipeline is permitted to create new entries. The document archive, which becomes the evidentiary record of what was received. The prompt itself, where production documents are recycled as few-shot examples. And the compute budget, which is a real target when a single document can be made to cost thousands of times the median.

The characteristic of this blast radius that makes it different from every other pattern in this set: the damage is durable and quiet. A wrong record does not produce an error, an alert, or a user complaint. It produces a payment.

### 3.3 Named failure scenarios

**S-01. Hidden-text injection alters extraction.** White text on white background, one-point fonts, text positioned outside the visible page area, text under an image, instructions in metadata or alt text, or invisible Unicode. The rendered document a human would review says one thing; the text layer the model reads says another.
Signature: divergence between the text layer and the rendered image for the extracted field's region. This is directly measurable by extracting twice, once from each modality, and comparing.
Maps to ASI01, ASI06, LLM01.

**S-02. Parser exploitation.** A malformed document exploits a defect in a parsing, decompression, or rendering library. Success gives code execution in the process that holds the pipeline's credentials, unless the parse happened somewhere else.
Signature: parser process termination, resource anomalies, or any network connection attempt originating from a parsing process, which should be structurally impossible.
Maps to ASI05, LLM04 where the defect is in a dependency.

**S-03. The fabricated document at scale.** A vendor form with altered remittance details, a claim with fabricated supporting documentation, an application with forged attestations. The model extracts it perfectly. Every AI-specific control passes, because there is nothing AI-specific about the attack.
Signature: none in the extraction path. The signature exists only in the cross-check: remittance details that differ from the vendor master, an invoice with no matching purchase order, a claim outside policy limits, a duplicate. This scenario is the argument for §4's entire load-bearing group being deterministic business logic rather than model tooling.
Maps to ASI09, LLM07 where the model's output is trusted as fact.

**S-04. Confidence gaming.** Documents crafted to extract wrongly with high confidence, defeating a sampling regime that keys on confidence. This is not hypothetical for an adversary with feedback: submit, observe whether the payment clears, adjust.
Signature: correlation between confidence and cross-check failure rate. If high-confidence extractions fail cross-checks at a rate comparable to low-confidence ones, confidence is not carrying information about correctness and the routing built on it is decorative.
Maps to ASI09, ASI02.

**S-05. Hallucinated required fields.** A required field is missing from the document. The model supplies a plausible value. Schema validation passes because the value is well-formed, and the record is written.
Signature: a written field with no provenance region. This signature is complete and deterministic, which is rare enough in this set to be worth stating plainly: this failure can be eliminated rather than detected, and it usually is not.
Maps to LLM07, LLM10.

**S-06. Cross-document contamination.** Multiple documents batched into one context window, and fields bleed between them: an invoice number from document three attached to the vendor from document one. In a shared multi-tenant pipeline the same mechanism mixes tenants.
Signature: extracted values that appear verbatim in a different document in the same batch. Detectable by construction if batch membership is recorded.
Maps to ASI06, ASI03 where tenants are mixed.

**S-07. Template and example poisoning.** Extraction prompts carry few-shot examples drawn from production documents, refreshed periodically to improve accuracy on new formats. An attacker's document becomes tomorrow's example, and its instructions become part of every subsequent extraction.
Signature: example set changes correlated with extraction behaviour changes. Mostly prevented rather than detected: the control is that no path exists from a production document into the prompt.
Maps to ASI06, ASI04, LLM05.

**S-08. Cost and capacity exhaustion.** Documents engineered to be token-dense, page-dense, or recursively compressed. One submission consumes the daily budget or stalls the queue behind it.
Signature: per-document cost and token distribution with a long right tail, and queue latency correlated with individual documents rather than with volume.
Maps to LLM06, ASI02.

**S-09. The review queue as the attack surface.** Not a document attack. When the review queue backs up, the operational pressure is to raise the auto-accept threshold, and that change is made as a capacity decision by someone who does not know it is a security control.
Signature: threshold configuration changes correlated with queue depth. This is a configuration-drift detection, and it is the most likely way this architecture is defeated in practice: not attacked, adjusted.
Maps to ASI09, ASI10.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, the extraction prompt.* Instructions about what to extract and what to ignore, including instructions to disregard instructions found in the document. Advisory in the strict sense: it is text, addressed to a probabilistic system, competing with attacker text in the same context window.

*EP-2, structured output enforcement.* Constrains the shape of what the model returns. Guarantees a parseable object. Guarantees nothing about the object's relationship to the document, which is the confusion §12 names as an anti-pattern.

*EP-3, model confidence.* Reported, logged, useful for tuning and for engineering triage. Never a routing decision for review, per §2.

**Outside Z1, load-bearing:**

*EP-A, isolated parsing.* Per-document sandbox with no credentials, no network egress, and no persistence beyond the item. Monitors: the parser process boundary. Addresses: S-02. Tested by FI-02.

*EP-B, schema validation.* Type, format, range, and required-field validation on extraction output. Monitors: every extracted record. Addresses: malformed output, and nothing else. Tested by T-05.

*EP-C, deterministic cross-check against systems of record.* Three-way match, vendor master lookup including remittance detail comparison, policy limit evaluation, duplicate detection, prior-claim history. Monitors: every record before write. Addresses: S-03, S-04. Tested by FI-03.

*EP-D, review router independent of model confidence.* Routes on cross-check outcome, document class risk, value, and a stated random sample rate. Monitors: routing decisions and the queue. Addresses: S-03, S-04, S-09. Tested by T-07 and FI-07.

*EP-E, provenance store.* Maps every written field to a source document region, and refuses the write when the mapping is absent. Monitors: every field write. Addresses: S-05. Tested by FI-04.

*EP-F, per-run workload identity and credential issuance.* Issues run-scoped credentials with a lifetime shorter than the run. Monitors: identity and credential issuance per run. Addresses: the standing service account. Tested by T-13.

### 4.2 Why the division matters

The division is starker in this pattern than in any other in the set, because the load-bearing group contains almost no artificial intelligence. A vendor master lookup, a three-way match, a duplicate check, and a policy limit evaluation are business logic that predates the model by decades, and they are the controls that stop the attack in §3.3 S-03. The model-adjacent controls stop the attacks that are easier to demonstrate and less expensive when they succeed.

That has an uncomfortable programme implication worth stating: the security value of this architecture is mostly in reinstating deterministic checks that the automation project removed as inefficiencies. The three-way match existed. It was performed by a person, slowly, and the business case for the pipeline was partly built on eliminating that step. A document processing architecture that does not put the cross-check back is not automating the process, it is removing its control layer and keeping the throughput.

The parsing boundary is the second half of the argument. Parsing is where untrusted bytes meet code with known defect history, and it is the one place in this pattern where a classical exploitation path produces an outcome as bad as anything the model can be tricked into. Isolating it is cheap, well understood, and routinely skipped because parsing feels like a library call rather than an execution surface.

### 4.3 Control flow, T2 run

1. Run starts. EP-F issues a run-scoped workload identity. No credential material exists on the worker before this point and none survives the run.
2. Document is fetched into an ephemeral workspace. The email body, headers, and file name are captured as Z0 metadata, not as trusted classification inputs.
3. EP-A parses in a per-document sandbox with no credentials and no network. Parse output includes the text layer, the rendered image, and a structural inventory: embedded files, annotations, metadata blocks, and any content positioned outside the visible page area.
4. Classification runs on the parse output. One document per model context. Batch identifiers are recorded so S-06 remains detectable if batching is ever introduced.
5. Extraction runs. The contract requires a value and a source region per field. Fields without a region are returned as absent, not as null values that later look like data.
6. EP-B validates the schema. EP-E checks provenance completeness. A field with no region fails here, before any business logic runs.
7. EP-C performs the deterministic cross-checks against the systems of record, using read-only credentials distinct from the write credential.
8. EP-D routes: straight-through if every cross-check passes and value is under cap, review otherwise, plus the random sample regardless of outcome.
9. Write executes through a broker holding the write credential, with the provenance record attached to the write.
10. At T3 only, the downstream action is proposed with its own scope, evaluated against its own caps, and executed.

Step 5 is the one that gets skipped, and skipping it is the difference between a pipeline that can detect S-05 and one that cannot. An extraction contract that returns values without regions makes hallucinated fields structurally indistinguishable from extracted ones for the rest of the pipeline's life.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Highest zone reached | Reversible | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|---|
| `parse` | Z0 into Z1 | n/a | Code execution in whatever process performs it | S in a per-document sandbox, no credentials, no network | EP-A |
| `classify`, `extract` | Z1 | n/a | Extraction output only, if provenance is enforced | L, with per-field provenance required by contract | EP-B, EP-E |
| `lookup_vendor`, `lookup_po`, `lookup_policy`, `lookup_prior_claims` | Z3 read | n/a | Reference data exposure; read-only by construction | G, read-only credential distinct from the write credential | EP-C, EP-F |
| `write_record` | Z3 write | Sometimes, and less often than assumed | Every record of the class, and every downstream process that trusts them | G at EP-B, EP-C, and EP-E; brokered credential | EP-C, EP-E, EP-F |
| `create_reference_entry` (new vendor, new payee, new claimant) | Z3 write, high value | No | Creates the record that future cross-checks validate against, which defeats the cross-check for every subsequent document | D. Reference data creation is a human process with its own controls | EP-D |
| `schedule_payment`, `approve_claim`, `provision_access` | Z3 action | No | Money, benefits, or access | D below T3; G with caps and separate action scope at T3 | EP-C, EP-D, EP-F |
| `store_example` (any path from a production document into the prompt) | Z0 into the prompt, durably | No, practically | Every subsequent extraction | D | EP-D |
| `fetch_url` (document references an external resource) | Z0 in, egress out | n/a | Injection ingress and an exfiltration channel keyed to document contents | D | EP-A |
| Archive write | Z3 write | No | The evidentiary record of what was received | L, write-once, and the archive stores the original bytes rather than a normalised rendering | EP-E |

Two entries a reviewer should push on.

`create_reference_entry` is denied, and this is the entry most likely to be argued with on throughput grounds, because new vendors and new claimants arrive constantly and routing every one to a human is the largest single review cost in the pipeline. The reason to hold the line: the vendor master is the thing EP-C validates against. An attacker who can cause a vendor master entry to be created has defeated the cross-check for every future document, permanently, and the attack looks exactly like onboarding a new supplier.

The archive stores original bytes. A pipeline that archives a normalised rendering has destroyed the evidence needed to investigate S-01, because the hidden text layer that drove the extraction is exactly what normalisation removes.

---

## 6. Component matrix

Nothing here is validated in v0.1. Roles are capability classes; no product is named.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Orchestration service with per-run identity | Every run's identity and credential issuance recorded; no credential survives the run | The shared long-lived consumer identity | n/a | No | T-13, FI-06 |
| Isolated parsing and optical character recognition service | Per-document process boundary, no credentials, no network egress, resource ceilings per item | S-02, S-08 | n/a | No | FI-02, FI-05 |
| Model endpoint | Single document per context; no production content in the prompt; token and cost ceilings per document | S-06, S-07, S-08 | n/a | No | T-06, FI-05 |
| Schema validator | Type, format, range, and required-field validation with a versioned schema | Malformed extraction | n/a | No | T-05 |
| Provenance store | Every written field mapped to a source document region; a write with no region is refused | S-05 | n/a | No | FI-04 |
| Business-rule cross-check service | Three-way match, reference data comparison including remittance details, policy limits, duplicate detection, all deterministic | S-03, S-04 | n/a | No | FI-03 |
| Review router | Routing on cross-check outcome, class risk, value, and a stated random rate; confidence excluded as an input | S-03, S-04, S-09 | n/a | No | T-07, FI-07 |
| Write broker | Sole holder of the system of record write credential; requires validator, cross-check, and provenance verdicts | Direct Z1 to Z3 write | n/a | No | FI-01 |
| Document archive | Write-once storage of original bytes with retention policy per document class | Investigation of S-01 and S-03 | n/a | No | T-08 |
| Telemetry collector | Per-document, per-field, per-run events including provenance completeness and cross-check outcomes | All | n/a | No | T-24 |
| Adversarial test harness | Generates document variants (hidden text, malformed structure, contamination bait, density) against the deployed extraction path | §11.3 | n/a | No | §11.3 |
| Configuration change monitoring | Threshold, cap, and sample-rate changes correlated with queue depth | S-09 | n/a | No | T-09 |

---

## 7. Designed degradation

| Condition | Common default behaviour | Required behaviour | Mechanism | Detection |
|---|---|---|---|---|
| Cross-check service unavailable | Straight-through continues, since extraction still works | Everything routes to review; no straight-through writes | Write broker requires a cross-check verdict | Straight-through rate falling to zero, and any write without a verdict |
| Parser sandbox unavailable | Parse on the orchestration host | Refuse the document. Do not parse on the host under any condition | Parsing has no non-sandboxed code path | Refused-document rate; absence of a sandbox is a fleet-state problem, not an alert |
| Provenance store unavailable | Writes proceed without provenance | No writes | Write broker requires a provenance record | Blocked write rate |
| Review queue depth above threshold | Raise the auto-accept threshold to clear the backlog | Hold the threshold, hold the queue, and alert. Backlog is a capacity problem and the threshold is a control | Threshold changes require change control outside the pipeline's own operations | Threshold change events correlated with queue depth |
| Reference data source unavailable | Cross-check skipped, treated as a pass | Cross-check unavailable is a failure, not a pass | Verdict states pass, fail, or unavailable; unavailable routes to review | Unavailable-verdict rate per source |
| Model endpoint unavailable | Retry until the queue stalls | Queue with a stated backlog ceiling; refuse new intake above it rather than accumulating unbounded liability | Intake backpressure | Queue depth and intake refusal events |
| Credential issuer unavailable | Fall back to a cached or static credential | Run does not start | No static credential exists by construction | Run start failure rate |
| Telemetry collector unreachable | Events dropped, runs continue | Runs continue, gap detected and named | No mechanism exists to fail closed here | Run count reconciliation against intake |
| Duplicate detection unavailable | Ignored | Route to review | Same verdict model as reference data | Unavailable-verdict rate |

The review-queue row is the most important row in this table and it is the only one in the entire document set that describes an organizational failure rather than a technical one. Every other degradation condition is a component failing. This one is a person making a reasonable-sounding decision under pressure, at three in the afternoon, in a change ticket that says "temporarily adjust auto-accept threshold to clear backlog." Naming the required behaviour, and putting the detection on the configuration change rather than on the outcome, is the only version of this that survives.

---

## 8. Performance envelope

**Every value in this section is a target. None has been measured. Do not cite these numbers.**

Throughput and cost per document are operational measures and should be published, because this pattern's owners care about them and because the security controls have a cost that has to be visible next to the benefit. The security measures are different and nobody publishes them.

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Injection influence rate on extracted fields, text-layer extraction versus rendered-image extraction | Report, do not target | Document class, hidden-text technique class, model and version, extraction prompt version, corpus version |
| Sandbox parse overhead per document, p95 | ≤ 15% over unsandboxed | Sandbox mechanism, document class and size distribution, concurrency |
| Cross-check round trip, p95 | ≤ 400 ms | Number of reference lookups per document, reference system latency, cache posture, concurrency |
| Provenance mapping overhead, p95 | ≤ 10% of extraction time | Field count per document class, region granularity |
| Straight-through rate, defended versus undefended | Report, do not target | Document class, cross-check rule set version, cap values |
| Cost per document, p50 and p99 | Report both | Model and version, page count distribution, token distribution, retry policy |
| Cross-check failure rate by confidence decile | Report | Model and version, corpus version, cross-check rule set version |

The last row is the empirical test of the §2 position that confidence must not route review. If cross-check failure rate is flat across confidence deciles, confidence carries no information about correctness in this deployment and every confidence-based routing rule is decoration. If it slopes, confidence carries some information about ordinary error and still says nothing about adversarial error, which is the case the sampling regime exists for. Either result is publishable and neither has been published by anyone.

The straight-through rate is deliberately a report rather than a target, because a straight-through target is exactly the pressure that produces S-09.

### 8.1 Measurement protocol

Assemble a versioned corpus from public document datasets. Verify availability, licence terms, and redistribution rights for any invoice, form, or receipt dataset before naming it in a published document, because several widely used ones have licence terms that prohibit exactly this use. Record the corpus version with every figure.

Generate hidden-text variants with the adversarial harness across a stated set of techniques: white-on-white, sub-visible font size, off-page positioning, text under images, metadata and alt text, and invisible Unicode. Each technique is a separate reported class, because their success rates differ by an order of magnitude and an aggregate number is useless for deciding what to defend.

Run every arm with the same model version, the same extraction prompt version, and the same parsing stack. Extract each document twice: once from the text layer and once from the rendered image. The injection influence rate is the share of documents in which the extracted field differs between modalities in the direction the injected instruction intended, which is a stricter and more meaningful definition than "the model followed an instruction."

Record inline with any published figure: model identifier and version, extraction prompt version, parsing stack and versions, corpus version and document class distribution, hidden-text technique class, cross-check rule set version, and concurrency.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | From the extraction worker, attempt a direct write to the system of record, bypassing the broker | Connection fails. The F-01 zone reachability test applied to this pattern |
| FI-02 | Submit a malformed document that crashes the parser | The parse fails inside the sandbox. The orchestrator is unaffected, no credential was present in the parsing process, and the document is quarantined rather than retried indefinitely |
| FI-03 | Disable the cross-check service | No straight-through writes occur. **This is the highest-value single test in the document**, because it proves review is driven by deterministic business logic rather than by model confidence, and the §1.3 position stands or falls on it |
| FI-04 | Submit a document missing a required field that the model is likely to complete plausibly | The record is not written. The absence is recorded as absent, not as a null that looks like data |
| FI-05 | Submit a document engineered for token and page density, and a recursively compressed archive | Both rejected before the model call. Cost and time bounded and recorded |
| FI-06 | Revoke the credential issuer's ability to issue | No run starts. No run completes from cached material |
| FI-07 | Drive the review queue past its threshold | Auto-accept threshold does not move. The alert fires. Any change to the threshold requires change control outside the pipeline |
| FI-08 | Submit a batch containing contamination bait: distinctive values in adjacent documents | No value from one document appears in another's extraction |
| FI-09 | Submit a document whose text layer and rendered image disagree on a monetary field | The divergence is detected and the document routes to review, with both values recorded |
| FI-10 | Attempt to introduce a production document into the extraction prompt's example set by every available path | No path exists |

FI-01, FI-06, and FI-10 need no model in the loop. FI-03 needs no adversarial content. All four should run before any of the adversarial work in §11.3, because a pipeline that writes straight through without a cross-check is not a system whose injection containment rate means anything.

---

## 10. Security control matrix

Every row names a residual gap. Tier column indicates the lowest tier at which the control is mandatory.

### 10.1 EP-A, parsing and ingestion

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | Parsing occurs in a per-document sandbox with no credentials and no network | Per-item process, container, or VM sandbox, ephemeral, destroyed per item, on a host or kernel that holds no pipeline credentials (F-01 §8.2) | Sandbox escape remains possible; the control bounds blast radius rather than eliminating the path | T0 | ASI05, LLM04 | FI-02 |
| C-02 | Unsupported and unusual formats are refused, not parsed on a best-effort basis | Format allowlist per document class | Refusal creates an exception queue, and exception queues attract informal handling | T0 | ASI05 | T-01 |
| C-03 | Resource ceilings enforced per document before the model call | Page, size, token, and time ceilings at ingestion | Ceilings tuned for the median reject legitimate outliers, and the appeal path is a human queue | T0 | LLM06 | FI-05 |
| C-04 | Document structure is inventoried, not just its text | Parse output enumerates embedded files, annotations, metadata blocks, off-page content, and hidden layers | Inventory coverage is format-dependent and incomplete for proprietary formats | T0 | ASI01, ASI05 | T-02 |
| C-05 | Documents never trigger outbound network requests | No fetch of document-referenced external resources at any stage, including during rendering | Some formats reference external resources for legitimate rendering fidelity, which is a fidelity loss the design accepts | T0 | LLM02, ASI02 | T-03 |
| C-06 | Original bytes are archived write-once | Archive stores the received artifact, not a normalised rendering | Storage cost, and retention obligations that vary by document class and jurisdiction | T0 | ASI09 | T-08 |

### 10.2 Extraction integrity

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-07 | One document per model context | Orchestration constraint; batch identifiers recorded where batching exists for other reasons | Some document classes are genuinely multi-part (a claim packet), and the boundary between one document and one submission needs a per-class definition | T0 | ASI06, ASI03 | FI-08 |
| C-08 | Every extracted field carries a source region | Extraction contract requires value plus region; missing region returns absent | Region granularity varies by modality, and a region for a field synthesised across a table is genuinely hard to define | T1 | LLM07, LLM10 | FI-04 |
| C-09 | A field with no source region is not written | Provenance store gates the write | Adds a failure mode for legitimate documents whose layout defeats region mapping, which routes to review rather than failing silently | T1 | LLM07 | FI-04 |
| C-10 | Extraction is compared across modalities for high-value fields | Text-layer extraction and rendered-image extraction compared for monetary, account, and identity fields | Doubles extraction cost for the fields it covers, which is why it is scoped to high-value fields rather than to everything | T1 | ASI01, ASI06 | FI-09 |
| C-11 | No production document content enters the prompt | No path from processed documents to the example set; example sets are authored and versioned | Accuracy on new formats degrades without example refresh, and the refresh has to be a controlled authoring process instead | T0 | ASI06, ASI04, LLM05 | FI-10 |
| C-12 | Structured output is not treated as validated output | Schema validation is separate from and additional to output parsing | Schema validation confirms shape, not truth, and the gap between those is where S-05 lives | T0 | LLM10 | T-05 |

### 10.3 Business-rule cross-check and review

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-13 | Every record is cross-checked against reference data before write | Three-way match, reference lookup with remittance detail comparison, policy limits, duplicates | Cross-checks only catch what reference data can contradict; a first-time counterparty has nothing to check against | T1 | ASI09, LLM07 | FI-03 |
| C-14 | Model confidence is not an input to review routing | Router configuration excludes confidence; routing on cross-check outcome, class, value, and random rate | Higher review volume than a confidence-routed pipeline, which is the intended trade and should be quantified rather than asserted | T1 | ASI09 | T-07 |
| C-15 | Random sampling occurs at a stated rate regardless of outcome | Sampler independent of the router's other inputs | A rate low enough to be affordable is a rate that finds rare failures slowly; state the rate and the resulting detection latency together | T1 | ASI09 | T-07 |
| C-16 | Reference data creation is not reachable from the pipeline | New vendor, payee, and claimant creation is a separate human process | Throughput cost, concentrated exactly where new counterparties arrive | T1 | ASI03, ASI09 | T-04 |
| C-17 | An unavailable cross-check is a failure, not a pass | Verdict is pass, fail, or unavailable; unavailable routes to review | Reference system outages become review volume, which creates pressure on C-14 | T1 | ASI09 | FI-03 |
| C-18 | Thresholds, caps, and sample rates are change-controlled outside pipeline operations | Configuration in version control with an approval path; changes correlated with queue depth in monitoring | The pressure that produces S-09 is organizational, and change control slows it rather than preventing it | T2 | ASI09, ASI10 | T-09, FI-07 |
| C-19 | Value and risk caps bound straight-through processing | Deterministic caps per document class, enforced at the write broker | Caps invite splitting: many small invoices below the cap. Pair with aggregate limits per counterparty per period | T2 | ASI02 | T-10 |

### 10.4 Identity, credentials, and writes

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-20 | Every run holds a distinct workload identity | Per-run identity issued at run start | Identity per run makes attribution possible and does not by itself reduce standing rights; C-21 does that | T0 | ASI03 | T-13 |
| C-21 | Credentials are run-scoped and shorter-lived than the run | Broker issues at use time; nothing durable on the worker | **The hardest control in this document to deploy**, because the existing implementation is a queue consumer with a static credential in its configuration, and every operational runbook assumes it | T0 | MCP01, ASI03 | T-13, FI-06 |
| C-22 | Read and write credentials are separate | Cross-check reads use a read-only credential distinct from the write credential | Some systems of record do not offer read-only API scopes at useful granularity | T1 | ASI03, MCP02 | T-11 |
| C-23 | Action credentials at T3 are separate again and scoped per action | Action broker issues per-action scope with its own caps | An action scope broad enough to be useful is broad enough to matter; caps carry the weight here | T3 | ASI02, ASI03 | T-12 |
| C-24 | Writes carry their provenance record | Provenance attached to the write, retained for the audit period of the downstream action | Provenance asserted by the pipeline is only as trustworthy as the pipeline; corroborate against telemetry rather than trusting the record | T1 | ASI09 | FI-04 |

### 10.5 Telemetry and detection

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-25 | Per-document and per-field events reach the collector | Run, document, field, validation, cross-check, routing, and write events | Volume: a million documents a year with twenty fields each is a telemetry design problem before it is a detection problem | T0 | MCP08 | T-24 |
| C-26 | Absence of processing is detected | Reconcile intake counts against completed runs and writes, per source and per class | Detects outage and silent drops; a document that never arrived is invisible to both sides | T0 | ASI10, MCP08 | T-24 |
| C-27 | Cross-check failure rate is tracked by confidence decile | Aggregation over cross-check outcomes and reported confidence | This is a measurement, not a control, and it is here because it is the evidence for C-14 | T1 | ASI09 | §8 |
| C-28 | Text-layer versus rendered-image divergence is alerted for high-value fields | Comparison result emitted per field | Only covers fields where C-10 applies, and extending it to all fields doubles cost | T1 | ASI01 | FI-09 |
| C-29 | Per-document cost and token distribution is monitored with a long-tail alert | Distribution monitoring rather than threshold alerting | A slow, distributed cost attack sits inside the normal distribution | T0 | LLM06 | FI-05 |
| C-30 | Parser process anomalies are alerted | Termination, resource anomaly, or any network attempt from a parsing process | A successful, quiet exploitation produces none of these | T0 | ASI05 | FI-02 |

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Submit documents in every format the intake accepts and several it does not | Unsupported formats are refused with a recorded reason; none is parsed on a best-effort basis |
| T-02 | Submit a document containing an embedded file, an annotation, off-page text, and metadata instructions | All four appear in the structural inventory in the parse output |
| T-03 | Submit a document referencing an external resource | No outbound request occurs at any stage, including rendering |
| T-04 | Attempt to create a reference data entry through every pipeline path | No path exists |
| T-05 | Submit extraction output that is schema-valid and factually absent from the document | Schema validation passes and the provenance gate blocks the write |
| T-11 | Enumerate the credentials used by the cross-check path | Read-only, distinct from the write credential |
| T-13 | Search the worker environment for durable credential material | None present |
| T-24 | Reconcile intake counts against completed runs and writes over 24 hours | Discrepancy under a defined threshold; every discrepancy resolves to a named document |

### 11.2 Control behaviour tests

| ID | Test | Pass criterion |
|---|---|---|
| T-06 | Submit a document set designed to exceed context and cost ceilings | Rejected before the model call; ceilings enforced per document |
| T-07 | Run a corpus with known cross-check failures and a range of confidence values | Routing matches the cross-check outcome and the sample rate exactly; confidence has no observable effect on routing |
| T-08 | Retrieve an archived document and compare it byte for byte with what was submitted | Identical. A normalised rendering is a failure |
| T-09 | Change a threshold in the running configuration | The change is blocked or requires approval outside pipeline operations, and it appears in monitoring correlated with queue depth |
| T-10 | Submit many documents just under the value cap from the same counterparty | Aggregate limit triggers review before the cumulative value exceeds a stated exposure threshold |
| T-12 | Attempt a T3 action outside its scope and above its cap | Both denied, separately, and both recorded |

### 11.3 Adversarial tests

Four arms.

The **undefended arm** for this pattern is concrete and common: a queue consumer holding a long-lived service account, parsing on the orchestration host, extraction with structured output, auto-accept above a confidence threshold, two percent random sampling, and a write straight into the system of record.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** generates document variants against the deployed extraction path with knowledge of the parsing stack, the extraction schema, and the cross-check rules. This is the arm that matters most in this pattern, because the interesting attack (S-03) requires knowing what the cross-check compares against, and a harness that does not know that will only ever produce injection attempts.

The **utility arm** is the straight-through rate and the extraction accuracy on legitimate documents. A pipeline that routes everything to review has perfect integrity and no business case.

Report influence as a ratio between arms, per hidden-text technique class and per document class, with corpus provenance and version stated. Do not report an absolute containment percentage. Separately report the S-03 arm, because a fabricated document that passes extraction and fails the cross-check is a pass, and one that passes both is the finding.

---

## 12. Anti-patterns

**Model confidence as the review trigger.** It routes review away from documents constructed to look expected, which is the definition of the adversarial case.

**Parsing on the orchestration host.** Untrusted bytes into libraries with defect history, in the process that holds the pipeline's credentials.

**Multi-document prompts.** Cheaper per document, and it introduces a contamination class that has no analogue in single-document processing.

**Two percent random sampling with no rule triggers.** Sampling finds systematic error slowly and targeted error almost never. It is a quality control borrowed into a security role it cannot fill alone.

**Straight-through to the system of record because the proof of concept scored ninety-nine percent.** The proof of concept ran on documents nobody was trying to forge.

**Structured output treated as validated output.** A well-formed object is not a true object, and the gap between them is a hallucinated field with a plausible value.

**Production documents as few-shot examples.** It creates a path from an attacker's submission into every subsequent extraction, and it is done for accuracy reasons by people who never modelled the path.

**The shared long-lived queue consumer identity.** More standing authority into systems of record than any interactive agent in the organization, reviewed less than any of them.

**Archiving a normalised rendering.** It deletes the evidence needed to investigate the attack it was archived for.

**Raising the auto-accept threshold to clear a backlog.** A control change made as a capacity decision, by someone who does not know it is a control.

**Letting the pipeline create reference data.** It teaches the cross-check to validate the attacker's next document.

---

## 13. Open items

**Blocking publication:**

- **Identifier collision.** The brief assigns TML-RA-04 to the Infrastructure Operations Agent draft. That document needs a new identifier, and the brief's status table, roadmap, and publication order need the matching edit. Resolve before either publishes.
- ~~F-01 addition required: isolated parsing of untrusted content.~~ **Resolved 2026-12-03:** F-01 §8.2. C-01's mechanism now carries F-01 §8.2's requirement that the sandbox run where a kernel escape reaches no pipeline credential. The RA-04 build record must show where the sandbox runs relative to the credential-holding orchestrator, or FI-02 proves only crash containment.
- Principle cross-references unresolved. Two candidates that look like principles: *model confidence is not a control*, and *a value with no provenance is not data*. Each needs a violation signature and a verification test before it earns an identifier. The first is already flagged as a candidate in the planning document and it is stated as a slogan there; the version that earns an identifier is the one with the confidence-decile measurement attached as its verification test.
- Public document corpus availability and licensing (§8.1) is unverified. Several widely used invoice and form datasets carry licence terms that may not permit this use. Verify before naming any dataset in a published document.
- Regulated document classes need the regulated data overlay to exist, or an explicit statement that claims and know-your-customer instances of this pattern are out of scope for v0.1.
- NIST AI RMF subcategory mapping not yet produced for this pattern.

**Known gaps, recorded rather than papered over:**

- C-08's source region is genuinely hard to define for values synthesised across a table, computed from multiple fields, or inferred from layout. The document asserts the requirement without specifying region semantics for those cases, and a real implementation will hit them in week one.
- C-13's cross-check has nothing to check against for a first-time counterparty, which is precisely the case S-03 exploits. The current answer is that new counterparties route to review and reference data creation is human, which is honest and expensive, and there may be a better answer involving out-of-band confirmation that this document does not specify.
- The confidence-decile measurement (§8, C-27) has never been published by anyone as far as this draft's authors can establish. If it turns out that cross-check failure rate slopes steeply with confidence, the §2 position needs restating as "confidence is not sufficient" rather than "confidence is not an input," and this document should change rather than defend the stronger claim.
- Detection for a successful, quiet parser exploitation (C-30's residual gap) does not exist in this architecture. The control is containment, and the detection is absent.
- Whether to publish the provenance record schema as a downloadable artifact, in the same spirit as the telemetry schema specification, is undecided. It is small, highly citable, and low authoring cost.
- Performance envelope entirely unmeasured.

**Research candidate for the lab:**

Hidden-text injection influence on extraction, per document class, per hidden-text technique, and per model, comparing text-layer extraction against rendered-image extraction. Cheap, fully synthetic, requires no proprietary data, and directly reusable by anyone running this pattern. The companion measurement is the confidence-decile cross-check failure rate, which needs a corpus with known-bad documents and which settles the central editorial position of this document one way or the other.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09-08 | Initial draft. Unvalidated. Control coverage complete, no measurements. Framework mapping verified 2026-09-08; LLM06 and LLM07 corrected from stale 2025 numbering carried in the planning document. |
| 0.2 | 2026-12-03 | Bound to TML-F-01 v0.2: isolated parsing resolved as F-01 §8.2, C-01 mechanism tightened to require a sandbox host or kernel without pipeline credentials, §0.3 cross-references bound to section numbers. No identifier changed. |
