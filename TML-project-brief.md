# TML Documentation Set: Project Brief

**Purpose of this file:** context document for continuing work on the TravisML.ai reference architecture and design principles set across sessions. Read this first.

---

## 1. What this project is

A published documentation set for TravisML.ai establishing reference validated architectures and design principles for agentic and AI-augmented applications.

It serves three purposes at once, and the tension between them drives most of the editorial decisions:

- **Credibility artifact.** Demonstrates depth to security buyers and to hiring committees.
- **Practice reference.** The document set used when running client engagements, so recommendations are consistent and citable.
- **Distribution.** Ungated, technically substantive, structured to be cited and retrieved. Funnels toward the existing gated whitepaper.

**Constraint that shapes everything:** nothing from client engagements can appear. Every architecture, configuration, and measurement must be reproducible from public sources or from the ol-sparky lab.

---

## 2. Current state

| Document | ID | Status |
|---|---|---|
| Design Principles | TML-P | Draft v0.1 complete, 9 principles |
| Foundations | TML-F-01 | Draft v0.3 (2027-01-01). Substrate additions from RA-06 to RA-10 proposed on top of v0.2 |
| Enterprise Coding Agent | TML-RA-01 | Draft v0.3, unvalidated. Vendor-agnostic rewrite done; build record BR-RA01 |
| Customer-Facing Support Assistant | TML-RA-02 | Draft v0.2, unvalidated |
| Internal Knowledge Assistant | TML-RA-03 | Draft v0.2, unvalidated |
| Document Processing Pipeline | TML-RA-04 | Draft v0.2, unvalidated. Synthetic corpus TML-RA04-SYN 1.0.0 built |
| Employee-Facing IT Service Desk Agent | TML-RA-05 | Draft v0.2, unvalidated |
| Security Operations Agent | TML-RA-06 | Draft v0.1 (2027-01-01), unvalidated |
| Analytical and Text-to-SQL Agent | TML-RA-07 | Draft v0.1 (2027-01-01), unvalidated |
| Computer-Use and Browser Agent | TML-RA-08 | Draft v0.1 (2027-01-01), unvalidated |
| Voice Agent | TML-RA-09 | Draft v0.1 (2027-01-01), unvalidated |
| Communications Intelligence | TML-RA-10 | Draft v0.1 (2027-01-01), unvalidated |
| Infrastructure Operations Agent | none | Archived. Takes the next free identifier if revived |
| Penetration Testing Agent | TML-RA-11 | Draft v0.3 (2026-12-03), unvalidated. Runs on the consultant's laptop |

Publication order is decoupled from numbering. RA-04 ships first because it is the pattern where the control plane argument is unavoidable and where GuardianAgent provides an implementation to point at. RA-03 ships second, because the authorization-aware retrieval failure is the one most likely to make a security reader forward the link.

---

## 3. Identifier scheme

| Prefix | Meaning |
|---|---|
| `TML-P-nn` | Individual design principle |
| `TML-F-nn` | Foundations document, shared substrate |
| `TML-RA-nn` | Reference architecture, one application pattern |
| `TML-O-nn` | Overlay, applied across patterns (regulated data, deployment context) |
| `TML-M-nn` | Methodology, how to apply the set |

Identifiers are permanent once published. Renumbering breaks citations and inbound links.

**Numbering rule (decided 2026-12-01):** new reference architectures take the next sequential number when they are created, so the series has no gaps. RA-06 to RA-10 stay with the Tier 2 candidates already listed in §6. TML-RA-11 is the Penetration Testing Agent. Nothing further is reserved ahead of drafting; the archived Infrastructure Operations Agent takes the next number if it is revived.

---

## 4. Conventions

**Writing.**
- No em-dashes anywhere. Use commas, colons, parentheses, or separate sentences.
- Opinionated, not vendor-neutral. Neutral reference architectures read as consultant filler; the point of view is the product.
- Avoid the pattern of posing a question and answering it with three bullets.

**Technical integrity.**
- Never publish a performance or reliability number without the conditions it was measured under. Load profile stated inline with every figure.
- Never publish an invented measurement. Unvalidated figures are labeled as targets with a measurement protocol attached.
- Every principle carries a violation signature and a verification test. A principle you cannot test is a slogan.
- Component versions recorded per architecture, because "validated" means validated at a stated version.

**Framework mapping.**
- OWASP Top 10 for Agentic Applications 2026 (ASI01 to ASI10) is the primary taxonomy for any pattern where the system plans, holds memory, or acts. Published December 9, 2025.
- OWASP Top 10 for LLM Applications 2026 (published August 4, 2026) is secondary, used for the model-as-component layer. Note the reordering: excessive agency moved to LLM03, system prompt leakage was renamed hidden context exposure at LLM08.
- OWASP MCP Top 10 applies at the tool connection layer.
- NIST AI RMF mapped at function level, maintained as a separate cross-reference, verified against the current publication before external release.

**Document structure for every TML-RA:**
summary and applicability, autonomy tiers where relevant, threat model and trust boundaries, logical architecture, tool inventory with risk classification, validated component matrix, designed degradation table, performance envelope with load profile, reliability targets and failure injection plan, security control matrix, test plan with pass criteria, anti-patterns, open items.

---

## 5. Decisions already made

- Principles and architectures are separate artifact types. Principles are short, opinionated, stable. Architectures are long and versioned.
- Four-zone trust model (Z0 untrusted content, Z1 agent runtime, Z2 control plane, Z3 systems of record). Z1 never reaches Z3 directly. This is the structural spine of the whole set.
- Foundations carries the shared substrate so the five architectures do not each grow their own divergent version of it.
- Primary stack is AWS-centric (Bedrock, Cedar, DynamoDB, Step Functions, MCP gateway) with substitutions listed. This mirrors GuardianAgent's design.
- RedCell is named as the adversarial testing component in the foundations component matrix.
- Kill switch and human independence from the agent are hard requirements with dedicated test cases, not recommendations.
- Publish source as markdown, generate to the static site. Publish each architecture's control matrix as a downloadable YAML or JSON alongside the page.

---

## 6. Roadmap

### Tier 1, core set
Complete the original five: RA-01 coding agent, RA-02 customer-facing assistant, RA-03 internal RAG, RA-05 document processing pipeline.

### Tier 2, high-value additions

| Candidate | ID | Why |
|---|---|---|
| Security operations agent | RA-06 | Directly in the practice's domain. Distinct from RA-04: investigative rather than remediative, failure mode is missed detection plus analyst over-trust. Aligns with the GuardianAgent AI SOC direction. |
| Analytical / text-to-SQL agent | RA-07 | Very common, genuinely distinct threat model: query authorization, row and column level security, cost explosion, and silently wrong numbers driving business decisions. |
| Computer-use and browser agent | RA-08 | Fastest-growing pattern with the least mature security guidance. Distinct because the tool contract discipline in F-01 breaks down when the tool is "a screen." |
| Voice agent | RA-09 | Distinct latency and reliability constraints, telephony integration, weak audit surface. |
| Communications intelligence | RA-10 | Meeting, email, and chat summarization. Distinct governance problem: recording consent, retention, and cross-user data mixing. |
| Penetration testing agent | RA-11 | Drafted 2026-12-01. In the practice's domain, and the one pattern whose job is to cause the effects the others prevent: scope enforced at the network, hostile targets, evidence-backed findings. Also governs the set's own adversarial test harness. |

### Tier 3, cross-cutting

| Candidate | ID | Why |
|---|---|---|
| Multi-agent topologies | F-02 | Currently deferred out of RA-04, referred to ASI07 and ASI08. Needs its own treatment. |
| Evaluation and adversarial testing harness | F-03 | Deep dive on the F-01 §11 material. Natural companion to RedCell. |
| Telemetry schema specification | F-04 | The actual field spec from F-01 §10, publishable as a schema file. Highly citable, low authoring cost. |
| Regulated data overlay | O-01 | HIPAA, PCI, CJIS, FedRAMP applied across patterns rather than duplicated in each. |
| Architecture assessment methodology | M-01 | How to review an existing deployment against this set. Commercially the most important document in the roadmap, and the direct bridge to engagements. |

---

## 7. Open work queue

**Blocking publication of RA-04:**
- Lab measurement of the full performance envelope on ol-sparky, with corpus versioning
- Empirical injection containment rate across all Z0 source classes
- Component version numbers populated in the matrix
- NIST AI RMF subcategory mapping verified against current publication

**Editorial:**
- Decide whether the principles page ships at nine or is trimmed. P-08 and P-09 were flagged as the weakest candidates for a shortlist, though both earn their place inside the architectures.
- Index page listing all five architectures with explicit status, so numbering gaps read as a roadmap rather than missing pages
- Build pipeline from markdown source to the static site

**Structural:**
- Machine-readable control matrix format, decided once and applied to every architecture
- Stable anchor and URL scheme, decided before first publication since identifiers are permanent

---

## 8. Working notes

The differentiator of this set is measurement. Anyone can publish an architecture diagram with an OWASP mapping. Almost nobody publishes latency and containment figures with the load profile and test corpus attached, because almost nobody has hardware they control and a testing harness they built. That is the part to protect, and the reason no invented number can ever appear in these documents.
