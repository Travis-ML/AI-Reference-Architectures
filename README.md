# TravisML.ai Validated Architectures and Design Principles

Reference architectures and design principles for agentic and AI-augmented applications, written for enterprise security architects. Every document here takes a position, and every control in it carries a test with a pass criterion.

What sets this set apart is measurement. Numbers appear only when they come from a lab run with the load profile, component versions, and test corpus stated inline. Everything unmeasured is labeled as a target and paired with the protocol that would measure it.

**Status: everything here is a draft, and nothing is validated yet.** Nothing has been published. The identifiers are reserved, and they become permanent at first publication.

---

## Documents

### Standards

| ID | Document | Version | Status |
|---|---|---|---|
| TML-P | [Design Principles](TML-P-design-principles.md) | 0.1 | Draft. Nine principles (P-01 to P-09), each with a violation signature and a verification test |
| TML-F-01 | [Foundations](TML-F-01-foundations.md) | 0.3 | Draft. Shared substrate: four-zone trust model, identity and principal binding, gateway, policy and target impact, tool contracts, two-phase execution, retrieval authorization, isolated parsing, telemetry fields, validation model, degradation |
| TML-RA-01 | [Enterprise Coding Agent](TML-RA-01-enterprise-coding-agent.md) | 0.3 | Unvalidated. Rewritten vendor-agnostic; structural validation specified in BR-RA01, not yet run |
| TML-RA-02 | [Customer-Facing Support Assistant](TML-RA-02-customer-facing-support-assistant.md) | 0.2 | Unvalidated |
| TML-RA-03 | [Internal Knowledge Assistant](TML-RA-03-internal-knowledge-assistant.md) | 0.2 | Unvalidated |
| TML-RA-04 | [Document Processing Pipeline](TML-RA-04-document-processing-pipeline.md) | 0.2 | Unvalidated |
| TML-RA-05 | [Employee-Facing IT Service Desk Agent](TML-RA-05-it-service-desk-agent.md) | 0.2 | Unvalidated |
| TML-RA-06 | [Security Operations Agent](TML-RA-06-security-operations-agent.md) | 0.1 | Unvalidated |
| TML-RA-07 | [Analytical and Text-to-SQL Agent](TML-RA-07-analytical-agent.md) | 0.1 | Unvalidated |
| TML-RA-08 | [Computer-Use and Browser Agent](TML-RA-08-computer-use-browser-agent.md) | 0.1 | Unvalidated |
| TML-RA-09 | [Voice Agent](TML-RA-09-voice-agent.md) | 0.1 | Unvalidated |
| TML-RA-10 | [Communications Intelligence](TML-RA-10-communications-intelligence.md) | 0.1 | Unvalidated |
| TML-RA-11 | [Penetration Testing Agent](TML-RA-11-penetration-testing-agent.md) | 0.3 | Unvalidated. Runs on the consultant's laptop; isolation by VM |

### Planning (not TML artifacts, no identifiers)

| File | Purpose |
|---|---|
| [TML-project-brief.md](TML-project-brief.md) | Project purpose, conventions, roadmap. **Stale in places:** see "Known inconsistencies" below |
| [TML-RA-plan-next-four.md](TML-RA-plan-next-four.md) | Selection logic and skeleton for RA-02 to RA-05 |
| [TML-release-plan-five-architectures.md](TML-release-plan-five-architectures.md) | First release: what "Validated" means, highest-value test per architecture, work queue, open decisions |
| [TML-validation-plan.md](TML-validation-plan.md) | Lab work to earn "Validated (structural)" for each architecture |
| [lab/aws/TML-lab-aws-blueprint.md](lab/aws/TML-lab-aws-blueprint.md) | AWS environments for the validation plan: what runs in AWS versus the local lab, cell pattern, guardrails, spin-up and teardown |
| [TML-site-architectures-section-design.md](TML-site-architectures-section-design.md) | Design for the `/architectures/` section of travisml.ai |

---

## Repository layout

```
.
├── TML-P-*.md, TML-F-*.md, TML-RA-*.md   Standards
├── TML-*-plan*.md, TML-project-brief.md  Planning
├── lab/
│   ├── aws/                              AWS lab blueprint (test infrastructure only, never a validated component)
│   ├── build-records/                    Exact products and versions under test, per architecture
│   └── ra04-corpus/                      TML-RA04-SYN synthetic corpus: generator, verifier, published tarball, QA report
├── archive/                              Superseded drafts. Never cite these as a standard
└── .claude/skills/tml-agent-audit/       Audit skill that assesses a target against these standards
```

---

## Identifiers

| Prefix | Meaning |
|---|---|
| `TML-P-nn` | Design principle |
| `TML-F-nn` | Foundations document, shared substrate |
| `TML-RA-nn` | Reference architecture, one application pattern |
| `TML-O-nn` | Overlay, applied across patterns |
| `TML-M-nn` | Methodology |

Once a document publishes, its identifier is permanent. A published document is never renumbered. Inside an architecture, controls (`C-nn`), named failure scenarios (`S-nn`), tests (`T-nn`), and failure injections (`FI-nn`) are local to that document and are cited with the document ID, for example `TML-RA-03 FI-01`.

Assigned but not yet written: F-02 to F-04, O-01, M-01. New reference architectures take the next sequential number when they are created, so the series has no gaps (decided 2026-12-01). TML-RA-11 is the Penetration Testing Agent. The archived Infrastructure Operations Agent has no identifier and takes the next number if it is revived; release plan P-1 is superseded.

---

## What "Validated" means

Each claim falls into one of three evidence tiers, and only the first generalizes fully:

- **Structural:** reachability, credential placement, control dependencies. Validated by conformance tests with no model in the loop.
- **Security behavior:** containment and bypass. Reported only as ratios between defended and undefended arms, never as absolute rates.
- **Performance:** overhead and latency. Generalizes least.

An architecture's status line reads "Validated (structural)" only when a reference build exists with every component and version recorded in a build record, every structural test has been run against it with results published per test, and its single highest-value test has passed. The full bar is in the release plan, §2.

---

## Writing conventions

- **Never invent a measurement.** Unmeasured values are targets, labeled as targets, with a protocol.
- **Never publish a number without its conditions.** Load profile, component versions, and corpus version go inline.
- **Architecture text is vendor-agnostic.** Components are described by capability class: what they enforce or monitor, what they address, and how they are tested. Exact products and versions belong in build records under `lab/build-records/`. Vendor names appear in architecture text only as cited evidence.
- **Verify framework identifiers before citing them.** Use OWASP Agentic (ASI) as the primary taxonomy, OWASP LLM for the model-as-component layer, and OWASP MCP at the tool connection layer. NIST AI RMF is mapped at function level as a separate cross-reference. Each RA records its verification date in §0.2.
- **No client details, ever.** Everything must be reproducible from public sources or the lab.
- **No em-dashes.**

---

## Auditing a system against these standards

`.claude/skills/tml-agent-audit/` audits an agent harness, an agentic application repo, or a design document against TML-P, TML-F-01, and the matching TML-RA. It produces a cited gap report and a YAML findings file. In a Claude Code session with this repository available, ask it to audit a target. The skill reads the standards from this repository and records this repository's commit SHA in the report header, so every report is pinned to the version of the standards it was assessed against.

The audit is a static review. It establishes structural evidence only and makes no claim about runtime behavior, containment, or performance. It is a working method that precedes TML-M-01. When M-01 exists, M-01 governs.

**Audit reports on client systems never belong in this repository.** `.gitignore` excludes `tml-audit-*` files as a backstop. If the standards themselves fail to answer a question an audit raises, bring the gap back as a generic edit to the standard, with no client detail.

---

## Lab

The reference builds run on a home lab: the model on a DGX Spark (`ol-sparky`), supporting services on a MacBook. Build records name every component and version under test. A result without its build record attached is not published.

The RA-04 corpus (`lab/ra04-corpus/`) is fully synthetic and reproducible byte for byte from its seed. See its [README](lab/ra04-corpus/README.md) for contents, ground truth, and QA results. The QA figures describe the corpus, not any pipeline, and must not be cited as RA-04 results.

---

## Known inconsistencies

These are tracked here until they are fixed in the documents themselves:

- **The project brief is stale** on three decisions: RA-04 is now the Document Processing Pipeline (decided 2026-09-08), solution text no longer names an AWS primary stack, and in-house tools are no longer named in the F-01 component matrix. TML-F-01 §13 was corrected in v0.2; the brief has not been.
- **The archived Infrastructure Operations Agent** still carries `TML-RA-04` in its own header. It is excluded from the first release, and RA-05 still refers to it by name in several places (release plan P-1).
- **Planning documents reference `claude/` paths** (for example `claude/TML-release-plan-five-architectures.md`). Those are paths in the claude.ai project. In this repository the same files are at the root.

---

## Source of truth

These documents are also mirrored in a claude.ai project, last synced into this repository on 2026-11-30. Edit in one place and propagate to the other, or the two will drift.
