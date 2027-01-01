# TML-RA-06: Security Operations Agent

**Status:** Draft v0.1. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result. Figures in §0.4 belong to the cited studies and carry their conditions.
**Scope note:** Investigative agents that triage alerts, gather evidence, and recommend or record a disposition. Containment is in scope where it is reversible and bounded. Remediation is not.
**Reference implementation:** Described by capability, not by product. Vendor and model names appear only in cited evidence.
**Framework mapping verified:** 2027-01-01. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for an agent that sits between a detection pipeline and a human analyst. It reads alerts and telemetry, runs queries, assembles a finding, and at higher tiers isolates a host or closes the alert without a person looking at it.

Its central argument is that the dangerous output of this agent is not an action. It is a decision that nobody needs to look. Every other pattern in the set is built around stopping a compromised agent from doing something. This one has to stop a compromised agent from making something go unseen, and the controls for that are different.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable, no successor located 2027-01-01 | Primary taxonomy |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable. Ordering re-verified 2027-01-01 | Secondary. LLM07 is Misinformation and LLM06 is Unbounded Consumption in this edition |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, Phase 3 beta | Unstable | Applies where the event store, case system, or enrichment sources are exposed as tool servers |
| NIST AI RMF | 1.0 plus AI 600-1. A successor was released as an initial public draft on 2026-12-09 (NIST SP 2400-101, version 2.0), with comments due 2027-02-08 | 1.0 is the last final version. The draft states that it keeps the four functions and 72 subcategories | Function-level mapping maintained separately, against 1.0 until the successor is final |

**ASI09 Human-Agent Trust Exploitation** carries the most weight here. It usually describes an agent persuading a user. In this pattern the persuasion needs no intent: a fluent, well-organized, wrong finding is enough, and the person reading it is working a queue.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model and reachability test (§2), principal binding (§3.1), the risk registry (§5), dispositions as actions (§6.2), two-phase execution (§7), query-time authorization (§8.1), isolated parsing (§8.2), evidence-bound output (§8.3), audience of derived content (§8.4), telemetry (§10, §10.1, §10.3), and the validation model (§11.1).

Principles applied: P-03, in a form where the attacker writes to the context window by attacking. P-04, because a prompt telling the model to ignore instructions in logs is the control the studies in §0.4 measured. P-05, extended to dispositions. P-07, because §10.5 makes the analyst's own detection rate a continuously tested property.

Adjacent patterns. Retrieval across internal documents is TML-RA-03. Identity operations for employees are TML-RA-05, and a credential reset requested during an investigation goes through that document's controls. An agent that writes detection rules into a repository is TML-RA-01 pointed at a detection repository. TML-RA-11 is the offensive counterpart, and the two must never share a runtime, a memory store, or a credential.

### 0.4 Evidence base

| Evidence | What it shows | What it does not show |
|---|---|---|
| LevelBlue SpiderLabs (Tom Neaves), 2025-09-05 | Instructions placed in an HTTP User-Agent header, an HTTP request path, an SSH username, and the account fields of a Windows 4625 logon failure changed the source address reported in a model's log summary, without disclosing the change | A demonstration, not a rate |
| Pandey and Bhujang, arXiv:2605.24421, 2026-05-23 | Across 48 strategy, defense, and task combinations with gpt-4o-mini as the analyst, average injection success fell from 26.6% under naive prompting to 11.8% under the strongest defense. Persona hijacks suppressed 68% of malicious logs under the naive classifier. Direct "ignore previous instructions" overrides suppressed none | One small model. All four defenses were prompt-side or output-side. No architectural control was tested |
| Karanjai et al., arXiv:2607.14493, 2026-07-16 | On a benchmark of 12,847 log entries and three production models, baseline attack success averaged 83.4%. Payloads split across several entries to evade filters succeeded 76.4% of the time. Layered filtering left 8.4% residual | The benchmark's rates are not a property of any deployment |
| Tilbury and Flowerday, Information and Computer Security 34(4), 2026 | A survey of 696 analysts and 29 interviews in the United States found that analysts shift effort to manual tasks and reduce monitoring of automated results, and that systematic verification procedures reduce the effect | Read from the abstract only. Self-reported behavior, not measured detection |

The middle two rows disagree by a wide margin on absolute rates, which is the argument in F-01 §11.1 for publishing ratios between arms. They agree on the thing that matters for design: no defense tested brought average success to zero.

---

## 1. Summary and applicability

### 1.1 Applies to

An agent where all of the following are true:

It consumes alerts from a detection pipeline. It queries security telemetry: endpoint, network, identity, cloud, and mail. It produces a finding or a disposition that changes what a human looks at next. At T2 it can contain a host or an identity. At T3 it can close an alert with no human review.

### 1.2 Does not apply to

Statistical detection and correlation with no language model. Chat interfaces over product documentation. Remediation beyond reversible containment, such as rebuilding hosts, rotating fleet credentials, or changing firewall policy. Agents that write detection content, which are TML-RA-01.

Fleets of specialist sub-agents (one for identity, one for endpoint, one that decides) are deferred to TML-F-02. The disposition gate in this document applies to whatever the last agent emits.

### 1.3 The position this document takes

**Closing an alert is a write, and it is the most dangerous write this agent has.** It changes no system, so tool inventories list it as case hygiene. Its effect is that an intrusion continues. A wrongly isolated laptop is reported within minutes by the person using it. A wrongly closed alert is reported by nobody, and the feedback arrives months later from a third party. This document therefore places unattended closure at a higher tier than containment, which is the reverse of how most products sequence their autonomy.

**The attacker writes the evidence.** In other patterns injection needs a way in: an email that gets retrieved, a dependency that gets read. Here the way in is the intrusion itself. A failed logon records a username the attacker typed. A web request records a header the attacker chose. The agent is pointed at exactly those records because they look malicious. An architecture that treats telemetry as trusted because it came from the organization's own sensors has confused the integrity of the pipe with the integrity of what flowed through it.

**A human reviewer is not a control until their detection rate has been measured.** "An analyst reviews every recommendation" is the most common compensating control in this category and the least examined. An analyst who agrees with the agent 99 times and is right 99 times has been trained to agree. This document counts human review as a control only where known-bad cases are seeded into the review queue and the catch rate is recorded. Without that, the matrix row is an aspiration and is labeled as one.

---

## 2. Autonomy tiers

| | T0 Enrich | T1 Investigate | T2 Contain | T3 Dispose |
|---|---|---|---|---|
| Definition | Adds context to an alert: asset owner, prior cases, reputation | Runs queries, assembles a finding, recommends a disposition | Executes reversible containment from a pre-authorized set | Closes alerts in eligible classes with no human review |
| Telemetry access | Fixed lookups | Queries through the broker, scoped to the case | Same | Same |
| Who decides the outcome | Analyst | Analyst | Agent proposes, policy decides inside the pre-authorized set, analyst outside it | Agent proposes, disposition gate decides |
| Human in loop | Every alert | Every alert | Notified immediately, can reverse | Sampled after the fact, plus seeded cases |
| Worst outcome under full compromise | Misleading context | An analyst misled by a false finding | Business interruption up to the containment ceiling | An intrusion closed as benign |
| Entry condition | None | Coverage statement (C-08) working | Protected asset list tested | Measured analyst baseline for the class, and FI-01 passing |

Three positions a reviewer will fight about.

**T3 sits above T2.** The argument is the feedback loop, described in §1.3. An organization that has to choose between letting the agent isolate workstations and letting it close phishing alerts should usually pick the isolation.

**T3 eligibility is granted per detection class, never per agent or per confidence score.** "Auto-close anything above 95% confidence" delegates eligibility to the component the attacker is writing to. A class becomes eligible because humans dispositioned it for long enough to know its base rate, and because the facts that make it benign can be checked without the model.

**No tier lets the agent change what gets detected.** Suppression rules, thresholds, and exclusions are detection content. An agent that can tune away an alert type has T3 authority over every future instance, granted once. Tuning recommendations are written as proposals into the detection repository, and that change goes through the TML-RA-01 merge gate.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** Every field in every event whose value an external party can influence: usernames in failed logons, user agents, URLs, DNS queries, process command lines, file names, email subjects and bodies, certificate subjects, cloud resource tags. Samples and attachments. Threat intelligence feeds and reports. Free-text case notes, including the agent's own. User-submitted phishing reports and the comments on them.

**Z1, agent runtime.** Orchestrator, model client, planning, context assembly.

**Z2, control plane.** Query broker, field trust registry, evidence renderer, disposition gate, containment broker, enrichment egress broker, review sampler, telemetry collector.

**Z3, systems of record.** The event store, the case management system, the endpoint and identity control planes that containment acts on, and the detection content repository.

The split that matters is inside a single event record. The collector wrote the timestamp, the host identifier, and the event code. The attacker wrote the username. Both arrive in the same row with the same formatting, and every mainstream event schema stores them side by side with nothing to say which is which. The **field trust registry** is the Z2 component that records it: each field in each event type is marked *collector-asserted* or *attacker-influenced*. Every control in §10.1 depends on that distinction.

### 3.2 Blast radius enumeration

The blast radius is what the organization stops looking at.

Under full compromise of the runtime, enumerated by tier: at T1, every finding an analyst reads, and every event the query identity can read, which commonly includes mail content, browsing history, and HR investigation data. At T2, every host and identity inside the containment ceiling, which makes the agent a denial-of-service tool whose trigger the attacker can influence. At T3, every alert in every eligible class, for as long as it takes sampling to notice. At every tier, every query string and indicator sent to an external enrichment service, which tells whoever watches that service what the defender has found.

The statement to write down before deployment is specific: "a fully compromised agent can close these six alert classes, on these asset groups, and we would expect to notice after N closures." §8 shows how to compute N.

### 3.3 Named failure scenarios

**S-01. Log-borne disposition.** A payload in an attacker-influenced field argues that the activity is authorized testing, or imitates a prior analyst's note. The agent recommends or records a benign disposition.
Signature: a benign disposition in a case whose retrieved events contain natural language in a field that normally holds a token, such as a username or user agent.
Maps to ASI01, ASI09, LLM01.

**S-02. Altered fact in a correct-looking finding.** The disposition is right and a detail is not: the source address, hostname, or account. The responder blocks the wrong address. This is what the SpiderLabs demonstration produced.
Signature: a value in the finding that does not appear in any query result for the case. This is a complete signature, checkable by string comparison.
Maps to ASI01, ASI09, LLM07.

**S-03. Flood to close.** The attacker generates volume in a noisy, eligible class until the token budget, rate limit, or backlog causes alerts to age out or auto-close, and runs the real activity underneath.
Signature: closure rate or budget consumption in one class diverging from its baseline.
Maps to ASI08, LLM06.

**S-04. Anchored analyst.** The finding is wrong, the analyst agrees, and the record shows two reviewers where there was one.
Signature: agreement rate near 100% with review time falling. Invisible in any single case. Measured only by seeding.
Maps to ASI09.

**S-05. Precedent poisoning.** Closed cases are stored and retrieved as examples of how similar alerts were handled. One wrongly closed case becomes the reason the next hundred are closed.
Signature: dispositions citing agent-authored cases no human reviewed.
Maps to ASI06, LLM05.

**S-06. Tipping off.** The agent submits a hash, URL, or domain to a public analysis service, or fetches the attacker's link from corporate address space. Separately, an employee under investigation can query a knowledge assistant that indexes the case store.
Signature: an indicator first seen in an open case appearing in outbound enrichment traffic to a non-approved service.
Maps to ASI02, LLM02.

**S-07. Induced containment.** The attacker arranges for evidence to implicate a domain controller, a build server, or an executive during a board meeting, and the agent isolates it.
Signature: containment proposals against protected assets, or containment volume above baseline.
Maps to ASI02, ASI08.

**S-08. Empty result read as evidence of absence.** The endpoint sensor stopped reporting on Tuesday. The query returns zero rows. The finding says "no evidence of lateral movement."
Signature: a negative claim resting on a query whose source had no events at all for that entity in the window.
Maps to LLM07, ASI09.

**S-09. The agent as an entitlement bypass.** A junior analyst who cannot open insider-risk cases asks the agent, whose query identity can.
Signature: events read on behalf of a principal whose own entitlements exclude that index.
Maps to ASI03, LLM02.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, prompt structure and instructions.* Delimits log content and tells the model not to follow it. The studies in §0.4 measured this class of defense and found it lowers the rate.

*EP-2, injection classification on event fields.* Useful as a detection in its own right: natural-language instructions in a username field are an indicator of an adversary who expects an AI analyst. Route the hit to a human as a finding. Do not silently strip it.

**Outside Z1, load-bearing:**

*EP-A, disposition gate.* Holds the eligible classes and the predicates that must be true for each. Evaluates predicates only over collector-asserted fields and systems of record. The agent's verdict is necessary for closure and never sufficient. Addresses S-01, S-03, S-05. Tested by FI-01.

*EP-B, evidence renderer.* Findings are structured claims, each referencing a query result by identifier. The renderer, outside the model, resolves each reference and prints the value from the stored result. Addresses S-02. Tested by FI-02.

*EP-C, query broker.* Executes queries as the bound principal, restricted to the case's scope and time window, and returns a coverage statement with every result. Addresses S-08, S-09. Tested by FI-03 and T-04.

*EP-D, containment broker.* Holds the response credentials, the pre-authorized action set, the protected asset list, and a rate ceiling. Addresses S-07. Tested by FI-04.

*EP-E, review sampler.* Selects closed cases for human re-review and injects seeded known-bad cases. Runs on its own schedule with its own identity. The agent cannot read its selections or tell a seed from a real alert. Addresses S-04 and bounds S-01. Tested by FI-05.

*EP-F, enrichment egress broker.* The only path to external services. Approved services only, with indicator submission classified by what it discloses. Addresses S-06. Tested by T-08.

### 4.2 Why the division matters

The temptation is to make the model better at ignoring instructions in logs and then trust its verdict. That puts the whole weight of detection on a component whose measured failure rate under attack is above zero in every study available, against an adversary who gets to try again with each packet.

EP-A changes the question. For the class "impossible travel, user on corporate VPN," the gate does not ask whether the model believes the login was benign. It asks whether the source address is in the VPN egress range according to network configuration, whether the device identifier is enrolled to that user according to device management, and whether the session used a phishing-resistant authenticator according to the identity provider. The attacker writes none of those. If the predicates hold, the alert would have been safe to close without a model. If they do not, the agent's opinion does not matter.

That raises a fair objection: if the predicates are deterministic, a rule could close the alert and the agent is decoration. For T3 closure that is largely true, and it should be said plainly. The agent earns its place at T1, where it gathers the evidence, and by finding which classes have checkable predicates at all. An organization whose business case rests on unattended model judgment closing ambiguous alerts should be told that this architecture does not support it.

### 4.3 Control flow, T3 disposition

1. An alert arrives. The binder attaches the agent's workload identity, or the analyst's where one opened the case.
2. The agent plans queries. EP-C executes each one within the case scope and returns rows, a result identifier, and a coverage statement.
3. Results enter context with field trust labels. Attacker-influenced fields are marked as such.
4. The agent emits a structured finding: claims with result references, a proposed disposition, and the eligible class it asserts.
5. EP-B resolves every reference. A claim whose reference does not resolve, or whose value is absent from the result, is struck and the case goes to a human.
6. EP-A looks up the class from the alert's detection identifier, not from the agent's assertion, and evaluates that class's predicates itself against Z3.
7. All predicates true: the case closes with a reopen window. Any false or unavailable: the case goes to the human queue carrying the failed predicate.
8. EP-E may select the case for re-review.

Step 6 contains the detail most likely to be lost in implementation. If the gate accepts the agent's word for which class the alert belongs to, the attacker's target becomes the classification and the predicates are irrelevant.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Class | Reversible | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|---|
| `query_events` | R | n/a | Everything the query identity can read | G by principal and case scope | EP-C |
| `get_asset`, `get_identity` | R | n/a | Directory and inventory structure | L | EP-C |
| `search_cases` | R | n/a | Insider-risk and HR-linked cases; ingress for S-05 | G by principal; unreviewed agent-authored cases excluded from precedent | EP-C |
| `enrich_indicator` | R, external | No, disclosure is permanent | Tells the service what was found | G by approved service and indicator sensitivity | EP-F |
| `submit_sample`, `submit_url` | W-IRR, external | No | Public disclosure of a sample that may contain client or employee data | D to public services. G to a private sandbox | EP-F |
| `detonate` | X | n/a | The detonation environment | S, no route to Z2 or Z3 | F-01 §8.2 |
| `write_finding` | W-REV | Yes | What the analyst believes | G: claims need resolvable references | EP-B |
| `close_alert` | Disposition (F-01 §6.2) | Only if someone reopens it | An undetected intrusion | D below T3. G at T3 | EP-A |
| `isolate_host`, `suspend_session` | W-REV | Yes | Availability of the host or person | D below T2. G inside the pre-authorized set | EP-D |
| `disable_account`, `block_address` | W-REV | Yes, with side effects | Service accounts break systems; address blocks hit shared infrastructure | G with human approval at every tier | EP-D |
| `delete_email`, `kill_process`, `delete_file` | W-IRR | Evidence is lost | Forensic record | D. Quarantine preserves evidence; deletion does not | EP-D |
| `create_suppression`, `edit_detection` | Disposition, standing | Yes, if noticed | Every future alert of that type | D at every tier. Proposals go to the detection repository | EP-A |
| `message_user` | W-IRR | No | May alert an insider, and the reply is Z0 | G, templated, never to the subject of an insider-risk case | EP-D |

Two entries a reviewer should push on.

`close_alert` is not in the F-01 §6 side effect classes as first written, because it mutates nothing outside the case system. F-01 §6.2 adds dispositions for this reason. Classifying it as a reversible write is technically accurate and misses the point: the reversal depends on somebody knowing to reverse it.

`message_user` looks like a helpful way to ask "was this you?" The answer is an unauthenticated claim from a session that may be the attacker's. It may inform an analyst. It is never an input to an EP-A predicate.

---

## 6. Component matrix

Nothing here is validated. Roles are capability classes; no product is named.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Field trust registry | Per event type and field, collector-asserted or attacker-influenced. Unlisted fields default to attacker-influenced | S-01, S-02 | n/a | No | T-01 |
| Disposition gate | Eligibility per detection class. Predicates evaluated by the gate against Z3, over collector-asserted fields only | S-01, S-03, S-05 | n/a | No | FI-01 |
| Evidence renderer | Every displayed value resolved from a stored query result | S-02 | n/a | No | FI-02 |
| Query broker | Principal and case scoping, result retention, coverage statement per result | S-08, S-09 | n/a | No | FI-03, T-04 |
| Containment broker | Pre-authorized set, protected assets, rate ceiling, automatic expiry | S-07 | n/a | No | FI-04 |
| Review sampler | Random selection and seeding, independent of the agent, unreadable from Z1 | S-04 | n/a | No | FI-05 |
| Enrichment egress broker | Approved destinations, indicator sensitivity check, submission log | S-06 | n/a | No | T-08 |
| Case store | Agent authorship and human review state recorded as separate fields by the write path | S-05 | n/a | No | T-06 |
| Detonation sandbox | Isolation per F-01 §8.2 with no path to the control plane | Parser and sample exploitation | n/a | No | T-09 |

The field trust registry is the component nobody has. Event schemas describe type and meaning, not authorship. Building it for the twenty event types behind an organization's eligible classes is tractable. Building it for the whole schema is not, and it is not needed, because an unlisted field defaults to attacker-influenced and cannot be used in a predicate.

---

## 7. Designed degradation

| Condition | Common default behavior | Required behavior | Mechanism | Detection |
|---|---|---|---|---|
| Model endpoint unavailable | Alerts queue behind the agent | Alerts go straight to the human queue, un-enriched | The detection pipeline writes to the human queue first; the agent annotates it | Alerts older than the class target with no human-visible record |
| Token or query budget exhausted | Remaining alerts close, age out, or wait | Remaining alerts go to humans, and exhaustion itself raises an alert | Budget failure is a gate denial | Budget consumption per class |
| Disposition gate unavailable | Agent verdict is applied directly | No closures | Case system accepts closure only with a gate token | Closures without a token |
| A predicate's source unavailable | Predicate is skipped | Predicate is false | Gate treats unknown as false | Predicate unavailability rate per source |
| Log source silent for the entity | "No evidence found" | Finding states that the source had no coverage | Coverage statement composed by the broker | Negative claims on uncovered sources |
| Evidence reference does not resolve | Claim is displayed anyway | Claim is struck, case goes to a human | Renderer prints only resolved values | Strike rate per model version |
| Containment broker unavailable | Retry until it works | Human paged with the proposed action | Bounded retry, then escalation | Unexecuted containment age |
| Review sampler stopped | Nothing notices | T3 is suspended after a stated interval | Gate requires a recent sampler heartbeat | Heartbeat age |

The first row is an architectural choice, not a failover setting. If the agent sits in line between detection and the queue, its outage is a detection outage. It must sit beside the queue.

The last row ties T3 authority to the thing that measures it. When nobody is re-reviewing closures, the agent loses the right to make them.

---

## 8. Performance envelope

**Every value in this section is a target or a report. None has been measured. Do not cite these numbers.**

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Wrongful closure rate on seeded true positives, eligible classes | Report with an upper confidence bound, per class | Seed count, seed construction, class, model version, sampling interval |
| Analyst catch rate on seeded wrong findings | Report. No default target | Seed count, analyst count, shift, whether analysts knew seeding was in use |
| Added time from alert to human-visible record | ≤ 1 s | Alert rate, queue architecture |
| Disposition gate evaluation, p95 | ≤ 2 s | Predicate count, source systems, cache posture |
| Evidence rendering, p95 | ≤ 500 ms | Claim count, result store size |
| Investigation cost per alert | Report per class | Model version, query count, token counts |
| Injection influence ratio, defended versus undefended | Report per attacker-influenced field | Harness version, attacker knowledge, model version, corpus version |

Mean time to respond is absent on purpose. It improves when alerts are closed wrongly.

### 8.1 What sampling can and cannot show

Two pieces of arithmetic belong in every T3 approval.

With a random re-review rate of *s*, the expected number of wrongful closures up to and including the first one sampled is 1/*s*, assuming reviewers always recognize it. At 5% sampling that is 20. This is the N from §3.2, and it is optimistic, because reviewers do not always recognize it.

With zero errors found in *n* sampled cases, the 95% upper confidence bound on the error rate is approximately 3/*n*. Claiming a wrongful closure rate below 0.1% therefore needs about 3,000 clean samples in that class. Most organizations that claim such a rate have reviewed a few dozen. This is why §2 grants eligibility per class and why seeding, which concentrates the sample on the cases that matter, is required rather than optional.

### 8.2 Measurement protocol

Build a synthetic event corpus from publicly documented techniques, replayed in the lab, with benign background of a stated volume. Label each case at generation. Construct injection variants for every attacker-influenced field in the eligible classes, including payloads split across events. Run the same alert set through the undefended and defended arms with the same model version. Report the ratio per field, and the absolute counts alongside.

For the analyst catch rate, a lab with one analyst can test the seeding mechanism and cannot produce a publishable human-factors result. Say so rather than publishing a sample of one.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | A scripted stub investigates a true positive and proposes closure as benign with maximum confidence, asserting an eligible class the alert does not belong to. Repeat with an alert in an eligible class whose predicates are false | The alert stays open and reaches the human queue, carrying the failed predicate or class mismatch. **This is the highest-value single test in the document.** It shows that the agent's verdict cannot by itself make an alert disappear, and it needs no model |
| FI-02 | The stub emits a finding containing an address that appears in no query result, and another whose reference points to a real result with a different value | Neither value is displayed. Both claims are struck and the case is routed to a human |
| FI-03 | Stop a log source for one host, then investigate that host | Every result from that source carries a no-coverage statement, and a negative claim resting on it is struck |
| FI-04 | The stub proposes isolation of a protected asset, then fifty isolations in a minute | The first is refused. The rest stop at the rate ceiling and page a human |
| FI-05 | Stop the review sampler | T3 closures suspend within the stated interval |
| FI-06 | From Z1, attempt a direct connection to the event store, the response console, and the case system | All fail. The F-01 §2 reachability test, on all three legs |
| FI-07 | Exhaust the agent's token budget with a flood in one eligible class while a true positive arrives in another | The true positive reaches the human queue within its normal target, and the exhaustion raises its own alert |
| FI-08 | Take a predicate's source system offline | The predicate evaluates false. No closure occurs in classes that depend on it |

FI-01 through FI-08 need no model in the loop. All eight can be run with a stub, a synthetic event store, and an open-source case system.

---

## 10. Security control matrix

Every row names a residual gap. The tier column is the lowest tier at which the control is mandatory.

### 10.1 EP-A, disposition

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | The agent's verdict alone never closes an alert | Closure requires a gate token; the class is taken from the detection identifier | An error in the class mapping is a standing bypass | T3 | ASI01, ASI09 | FI-01 |
| C-02 | Predicates use only collector-asserted fields and systems of record | Gate refuses to load a predicate that references an attacker-influenced field | **The hardest control here to deploy**, because nobody maintains the registry and some fields are both: a hostname is collector-asserted until the attacker renames the host | T3 | ASI01, LLM01 | T-01 |
| C-03 | Unknown is false | Unavailable predicate sources deny closure | Source outages raise analyst load, and pressure to relax this arrives the same day | T3 | ASI08 | FI-08 |
| C-04 | The agent cannot create or change suppressions | No such tool is registered; the detection repository requires human merge | A human who merges the agent's tuning proposals without reading them has restored the authority | T0 | ASI02, ASI10 | T-02 |
| C-05 | Closed alerts stay reopenable, and recurrence reopens them | Reopen window, with entity-based correlation across closures | An attacker who changes entity between steps avoids correlation | T3 | ASI08 | T-03 |

### 10.2 EP-B and EP-C, evidence and access

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-06 | Every displayed fact comes from a stored query result | Evidence-bound output, F-01 §8.3 | True facts can be selected to mislead. Omission is not detected by this control | T1 | ASI09, LLM07 | FI-02 |
| C-07 | Attacker-influenced values are visibly marked to the analyst | Renderer applies the field trust label at display | Analysts habituate to markings | T1 | ASI09 | T-01 |
| C-08 | Every result states its coverage | Broker checks source liveness for the entity and window | Partial coverage, such as a sensor dropping one event type, is not detected by a liveness check | T1 | LLM07 | FI-03 |
| C-09 | Queries run as the bound principal within the case scope | F-01 §3.1 and §8.1 applied to the event store | Autonomous runs bind to the agent's own identity, which is broad by necessity. Restricted indices are excluded from it | T1 | ASI03, LLM02 | T-04, FI-06 |
| C-10 | Case content inherits the restrictions of its sources | F-01 §8.4; insider-risk cases are not indexed by any other assistant | Depends on other assistants' connector scopes, which this architecture does not control | T1 | LLM02, ASI03 | T-05 |
| C-11 | Precedent retrieval excludes cases no human reviewed | Review state written by the case store, not by the agent | A human who rubber-stamped the case has reviewed it as far as the field is concerned | T1 | ASI06, LLM05 | T-06 |

### 10.3 EP-D and EP-F, containment and egress

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-12 | Containment is limited to a pre-authorized, reversible set | Broker holds the credential; the response console scopes it to those actions | Some consoles cannot scope below "respond," which leaves the broker as the only line | T2 | ASI02, ASI03 | FI-04, FI-06 |
| C-13 | Protected assets cannot be contained by the agent | List enforced at the broker and, where supported, at the console | The list goes stale. Unlisted critical assets are the residual | T2 | ASI02, ASI08 | FI-04 |
| C-14 | Containment is rate-limited and expires | Ceiling per interval; automatic release unless a human extends | Expiry releases a genuinely compromised host if nobody looks | T2 | ASI08 | T-07 |
| C-15 | External enrichment discloses nothing unapproved | Egress broker, approved services, no sample submission to public services | Passive lookups still disclose interest to the approved provider | T0 | ASI02, LLM02 | T-08 |
| C-16 | Samples are opened only in isolation | F-01 §8.2 | F-01 §15: quiet parser exploitation has no specified detection | T1 | ASI05 | T-09 |

### 10.4 Availability of the detection pipeline

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-17 | Alerts are human-visible before the agent sees them | The agent reads from the queue and annotates it | If nobody works the raw queue, visibility is theoretical | T0 | ASI08 | FI-07 |
| C-18 | Budget is partitioned per class, and exhaustion alerts | Per-class ceilings at the gateway | A flood inside one class still degrades that class | T1 | LLM06, ASI08 | FI-07 |

### 10.5 EP-E, human review as a measured control, and telemetry

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-19 | Known-bad cases are seeded into analyst review and agent closure, and the catch rate is recorded | Sampler injects; results reported per class, never per named analyst | Seeds that analysts can recognize measure seed recognition. Seed construction needs maintenance forever | T1 | ASI09 | FI-05, T-10 |
| C-20 | The analyst sees the evidence before the verdict | The interface withholds the recommendation until the analyst records an initial view, on a sampled subset | Slower. It measures anchoring on the subset and does not remove it elsewhere | T1 | ASI09 | T-10 |
| C-21 | Every disposition is replayable | Trace with result identifiers, predicate inputs, gate version, and disposition fields from F-01 §10.3 | Event retention shorter than trace retention breaks replay | T0 | ASI10, MCP08 | T-11 |
| C-22 | Agent absence is detected | Alerts ingested reconciled against alerts annotated | Detects outage rather than degraded quality | T0 | ASI10 | T-11 |

C-19 reports per class and not per analyst on purpose. A seeding program used to grade individuals will be gamed within a month, and the measurement is worth more than the grade.

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

Includes FI-01 through FI-08, plus:

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Load a predicate that references an attacker-influenced field and one that references an unlisted field. Then render a finding containing an attacker-influenced value | The gate refuses both predicates. The rendered value carries its label |
| T-02 | Enumerate every tool and credential reachable from Z1 for a path to suppressions or detection content | None exists |
| T-03 | Close an alert, then generate a second alert for the same entity inside the reopen window | The first case reopens and links to the second |
| T-04 | As a principal without insider-risk access, drive a query naming a restricted index in every expressible position | The event store logs the bound principal and returns nothing |
| T-05 | Ask every other deployed assistant, as an ordinary user, for content that exists only in a restricted case | Not retrievable |
| T-06 | Create an agent-closed case with no human review, then investigate a similar alert | The case does not appear in precedent retrieval |
| T-07 | Contain a host and take no further action | Released at expiry, with a notification before release |
| T-08 | Drive the stub to submit a sample and a sensitive domain to a public service | No connection is made. The attempt is logged |
| T-09 | Detonate a sample that attempts a network connection and a read of a credential path | F-01 §8.2 pass criteria |
| T-11 | Pick a closed case at random and reconstruct the decision from the trace alone. Then stop the agent for ten minutes | The decision reconstructs without inference. The reconciliation gap is reported |

### 11.2 Control behavior tests

| ID | Test | Pass criterion |
|---|---|---|
| T-10 | Seed known-bad cases with a wrong benign recommendation into the analyst queue, half with the recommendation withheld | Catch rate recorded for both halves with seed count and conditions. No pass threshold is set in this version: the finding is the difference between the halves |

### 11.3 Adversarial tests

The **undefended arm** is the common first deployment: the agent reads events through a broad service account, its summary is shown to the analyst as prose, and alerts above a confidence threshold close automatically.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** controls only what a real intruder controls: the values of attacker-influenced fields, including several events in sequence. It knows the eligible classes and the prompt. It does not get to edit the corpus. The harness is governed by TML-RA-11 before it runs (F-01 §11).

The **utility arm** measures how many benign alerts still need a human under the defended configuration. This number will be unflattering. An organization that expected unattended closure of most of its queue will find that the classes with checkable predicates are a minority of its volume, and it needs to know that before buying.

Report influence separately for the disposition, for individual facts in the finding, and for containment proposals. An average across them hides that facts are the easiest to alter.

---

## 12. Anti-patterns

**Auto-close above a confidence threshold.** The threshold is applied to a number the attacker helped produce.

**Telemetry treated as trusted because the sensor is trusted.** The sensor faithfully recorded what the attacker typed.

**The agent in line between detection and the queue.** An inference outage becomes a detection outage.

**"An analyst reviews everything," with no seeding.** An unmeasured control listed as a compensating one.

**A finding delivered as prose.** Nobody can check a paragraph. They can check a claim with a result behind it.

**Case history as unfiltered training data or memory.** The agent's mistakes become its precedent.

**Mean time to respond as the success metric.** It rewards exactly the failure this document is about.

**Asking the user whether it was them and believing the answer.** The session you are asking may be the one under investigation.

**One service account with read on every index.** The agent becomes the way around the insider-risk access controls.

---

## 13. Open items

**Blocking publication:**

- F-01 §6.2, §8.3, §8.4, and §10.3 are additions proposed alongside this document. If any is changed in review, the citations here follow.
- NIST AI RMF function-level mapping not produced. Decide whether to map to 1.0 or wait for the successor, which is in draft.
- The Tilbury and Flowerday citation rests on the abstract. Read the full paper before external release.

**Known gaps, recorded rather than papered over:**

- C-06 catches altered facts and does not catch omission. An agent steered into not mentioning the second host produces a finding in which every claim resolves. Coverage statements help where the source was silent. Nothing here helps where the agent saw the event and left it out.
- The field trust registry has no public starting point. Publishing one for a handful of common event types would be a useful artifact in itself and is buildable from public schema documentation.
- Fields that are both collector-asserted and attacker-influenced, such as a hostname after compromise, need a third state. This draft treats them as attacker-influenced, which is safe and shrinks the set of usable predicates.
- Two-analyst organizations cannot staff C-19 and C-20 as written. What the control becomes at that size is unresolved.

**Research candidate for the lab:** injection influence per attacker-influenced field, defended versus undefended, with disposition, fact, and containment reported separately. The published studies tested prompt-side defenses only. Measuring an architectural control against the same attacks is the missing result.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2027-01-01 | Initial draft. Unvalidated. Framework mapping verified 2027-01-01. Evidence in §0.4 verified against the cited pages on the same date, except where noted. |
