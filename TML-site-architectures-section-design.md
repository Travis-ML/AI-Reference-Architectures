# Design Document: `/architectures/` Section

**For:** TravisML.ai site project
**Adds:** Reference architectures, foundations, and design principles documentation set
**Related:** `TML-project-brief.md`, `TML-project-instructions.md`
**Status:** Draft for implementation

---

## 1. Purpose

Add a documentation section publishing the TML reference architecture set: design principles, a shared foundations document, and five reference validated architectures for common agentic and AI-augmented application patterns.

The section serves three jobs simultaneously, and the design has to hold all three without letting any one dominate:

- **Credibility.** Depth that a security architect reads and takes seriously.
- **Reference.** Documents used during client engagements, cited by identifier.
- **Distribution.** Ungated, deep-linkable, citable, and structured for machine retrieval.

The third job is the one that changes design decisions. These pages are written to be quoted, linked to at section granularity, and pulled into other people's threat models. Anchor stability and citation affordances are functional requirements, not polish.

---

## 2. Information architecture

### 2.1 Placement decision

`/architectures/` is a **top-level section**, sibling to `/solutions/` and `/courses/`. It does not live inside `/solutions/`.

The reasoning matters because the alternative is tempting. `/solutions/` currently carries five delivered client systems, and its rhetorical job is evidence: these shipped, in these sectors, with these guardrails. The architecture set is the opposite register. It is prescriptive guidance for people building their own systems, and it contains no client detail by policy.

Merging them damages both. Readers would infer that the architectures are client deliverables, which invites exactly the attribution question the no-client-details rule exists to prevent, and the delivered solutions would start reading as generic patterns, weakening the page that converts.

The correct relationship is **bidirectional citation**, specified in section 8.

### 2.2 Navigation

Add `Architectures` to the primary nav, positioned immediately after `Solutions`. The adjacency is the point: evidence, then the generalized pattern.

The homepage gains a section for the set. It fits naturally as a research output, so either a subsection under Research or its own numbered section between Research and Education. Recommended: its own section, since the set is substantial enough that burying it inside Research undersells it.

Homepage section content: a short framing paragraph, the principles page as the primary call to action, and a compact list of the five architectures with status. Reuse the existing card pattern rather than inventing a new one.

Footer: add `Architectures` to the Company column.

---

## 3. URL and anchor scheme

### 3.1 URLs

```
/architectures/                                              index
/architectures/principles/                                   TML-P
/architectures/foundations/                                  TML-F-01
/architectures/ra-01-enterprise-coding-agent/                TML-RA-01
/architectures/ra-02-customer-support-assistant/             TML-RA-02
/architectures/ra-03-internal-knowledge-assistant/           TML-RA-03
/architectures/ra-04-infrastructure-operations-agent/        TML-RA-04
/architectures/ra-05-document-processing-pipeline/           TML-RA-05
```

The identifier is in the slug so a citation survives a title revision.

**Versioning rule, permanent:** the canonical URL always serves the current version. Never create `/ra-04-v2/`. Version lives in the on-page header and changelog. Breaking a cited URL to publish a revision is self-inflicted damage, and this is the single most common mistake in published technical documentation.

### 3.2 Anchors

Every heading gets a stable, hand-specified anchor. Never auto-generate from heading text, because auto-generated anchors change when a heading is reworded, which silently breaks every inbound deep link.

```
/architectures/principles/#p-01
/architectures/foundations/#trust-zones
/architectures/foundations/#tool-contracts
/architectures/ra-04-.../#threat-model
/architectures/ra-04-.../#control-matrix
/architectures/ra-04-.../#test-plan
```

Anchors are declared in the source front matter and treated as an API surface. Changing one is a breaking change.

Each heading displays a link affordance on hover or focus that copies the deep link. Keyboard reachable.

---

## 4. Page inventory

### 4.1 Index page

Jobs: explain what the set is, present the point of view, list the documents with honest status, and route the first-time reader to the principles page.

Structure:

1. Framing. What a reference validated architecture is here and why the numbers carry their conditions. Short.
2. Principles, featured prominently as the entry point.
3. Foundations, positioned as the shared substrate.
4. The five architectures as cards, each showing identifier, title, status, one-line description, and the applicable pattern.
5. Roadmap note covering the tier 2 and tier 3 candidates, so the set reads as a program rather than a fragment.

**Numbering gaps must read as roadmap, not omission.** Unpublished architectures appear as cards with a status badge and no link. An index showing RA-04 alone looks broken; an index showing all five with four marked as forthcoming looks like a plan.

### 4.2 Principles page

Single page, all nine principles. Not one page per principle: they are short, they are read together, and splitting them destroys the deep-link-to-a-list utility that makes the page quotable.

Each principle renders as a block: identifier, statement, rationale, violation signature, verification test. The four-part structure is consistent and should be visually consistent too, since the repetition is what makes the page scannable.

A jump list at the top linking all nine anchors.

### 4.3 Foundations page

Long, section-numbered, heavy on tables. Persistent table of contents required at this length.

### 4.4 Reference architecture pages

Fixed section order across all five, per the project instructions. Consistency across documents is what lets a returning reader jump straight to the control matrix without reading.

Every RA page carries a **status header block**: document ID, version, status, dependencies, last updated, and, where figures are unvalidated, an explicit validation status line. The RA-04 draft states that performance figures are targets pending lab validation, and that statement must be visible in the page header rather than buried in section 7.

---

## 5. Design language

### 5.1 Inherit, do not redesign

The site has an established identity: numbered section eyebrows, italic emphasis inside headings, tag chip rows, status badges on cards, arrow-suffixed calls to action. The architecture section adopts all of it. Consistency with an established system beats any abstract improvement, and a new section that looks designed by someone else reads as bolted on.

One note on the numbered eyebrows: on the architecture index they are carrying real information rather than decoration, because RA-01 through RA-05 are actual catalog identifiers that appear in citations. Use the identifier itself, not a sequential position.

### 5.2 New patterns required

The site is currently card-and-landing-page throughout. These documents are long-form technical reference, which the existing system does not cover. Three new patterns:

**Long-form document template.** Persistent table of contents, ideally sticky on wide viewports and collapsible on narrow. Comfortable measure for body text. Clear heading hierarchy to three levels. This is the largest new build.

*Verify first:* the solutions detail pages are described as full architecture write-ups covering services, pipeline, guardrails, risks, and outcomes, and the course pages carry textbook content. One of those templates may already be most of what is needed. Check before building a third long-form template.

**Dense tables.** The heaviest new demand. Control matrices run four columns, tool inventories five, and these are the highest-value content on the page. Requirements:

- Readable at width without horizontal scroll on desktop
- On narrow viewports, stack each row into a labeled block rather than forcing horizontal scroll. A control matrix in a scroll container is unreadable on a phone, and a meaningful share of the audience will first open these on a phone from a link someone sent them.
- Header row visually distinct enough to survive a long table
- Identifier columns, such as ASI01 or P-03, styled consistently and linked to their definitions where one exists on site

**Citation block.** On every document page, near the top or in a persistent sidebar. Contains document ID, version, publication date, canonical URL, and a copy control. Costs almost nothing and is the difference between being described and being cited.

### 5.3 Status vocabulary

The site already uses status badges: Delivered, Building, Active, Evaluating, Published, In flight. The architecture set needs its own small vocabulary, distinct enough not to be confused with delivery status:

| Badge | Meaning |
|---|---|
| Draft | Written, not externally reviewed |
| In validation | Lab measurement underway, figures are targets |
| Validated | Measurements complete, conditions published |
| Planned | Not started, in the roadmap |

`Validated` is the load-bearing one. It must never appear on a document containing an unmeasured figure. The badge is a claim, and the claim is the product.

---

## 6. Machine-readable control matrix

Each RA publishes its control matrix as a structured file alongside the page:

```
/architectures/ra-04-infrastructure-operations-agent/controls.yaml
```

Linked visibly from the control matrix section. This file gets pulled into other people's tooling and threat models, which is a distribution channel prose cannot reach, and it is cheap because the content already exists in the document.

Schema, applied identically across all five:

```yaml
document: TML-RA-04
version: "0.1"
status: draft
updated: 2026-09-06
canonical: https://travisml.ai/architectures/ra-04-infrastructure-operations-agent/
taxonomies:
  - id: owasp-asi-2026
    label: OWASP Top 10 for Agentic Applications 2026
  - id: owasp-llm-2026
    label: OWASP Top 10 for LLM Applications 2026
controls:
  - risk_id: ASI03
    taxonomy: owasp-asi-2026
    risk: Identity and Privilege Abuse
    controls:
      - Distinct agent workload identity
      - Scoped-down delegated tokens
      - No standing credentials in agent runtime
      - Execution credential never visible to agent runtime
    principles: [P-01]
    tests: [T2]
```

Decide the schema once, before the first publication, and apply it unchanged to every document. A schema that drifts across five files is worse than no schema.

---

## 7. Metadata

Match existing conventions: canonical, Open Graph, and Twitter card tags are already present site-wide and should extend to the new pages with per-document values.

Additions specific to this section:

- `article:published_time` and `article:modified_time` on document pages
- `TechArticle` structured data, with `version` and `identifier` populated from the document ID
- Per-document Open Graph images. Uniform templated images carrying the document identifier are fine and are better than reusing the site logo, because these links get shared into security channels where the identifier is the recognizable element.

---

## 8. Cross-linking with `/solutions/`

The relationship established in section 2.1, implemented.

Three of the delivered solutions instantiate patterns in this set:

| Solution | Architecture | Relationship |
|---|---|---|
| Autonomous threat triage agent | TML-RA-04 | Least-privilege tool grants, append-only audit, human gate: the execution model in production |
| Supplier contract anomaly detection | TML-RA-05 | Retrieval with output locked to a strict schema |
| Adaptive phishing simulation engine | TML-P-03 | Treating HR data as untrusted input throughout |

Implementation: each architecture page carries a section near the end noting where the pattern has been delivered, linking to the solution page. Each solution page gains a line linking to the governing architecture.

Wording constraint: the architecture references the public solution write-up. It never adds detail that is not already published on the solutions page.

---

## 9. Build pipeline

Source of truth is markdown with front matter. Generated to static HTML, deployed as the rest of the site is.

Front matter per document:

```yaml
id: TML-RA-04
title: Infrastructure Operations Agent
status: draft
version: "0.1"
updated: 2026-09-06
depends_on: [TML-P, TML-F-01]
anchors: [summary, threat-model, architecture, tool-inventory, ...]
solutions: [threat-triage-agent]
```

Build-time checks, all of which should fail the build rather than warn:

- Every declared anchor exists in the rendered output
- Every cross-reference to a `TML-` identifier resolves to a published or planned document
- No document with status `validated` contains a figure flagged as a target
- `controls.yaml` present and schema-valid for every published RA
- Index page status badges match front matter, so the index cannot drift from the documents

The last two are the ones that prevent the failure mode where the index claims something the document does not support.

---

## 10. Quality floor

Responsive to mobile, with the table stacking behavior in 5.2 as the specific risk area. Visible keyboard focus. Anchor links keyboard reachable. Reduced motion respected. Body text at a comfortable measure.

Print stylesheet worth the small effort: these documents will be printed and circulated internally at client organizations, and a document that prints badly does not survive that circulation.

---

## 11. Implementation phases

**Phase 1, blocking first publication.** URL and anchor scheme finalized. Long-form document template, after checking whether solutions or courses already provide it. Citation block. Index page with all five architectures shown by status. Nav and footer entries. Publish the principles page.

**Phase 2.** Table treatment including the responsive stacking behavior. Foundations page published. `controls.yaml` schema finalized. Build-time checks.

**Phase 3.** RA-04 published on completion of lab validation. Solutions cross-links. Per-document Open Graph images. Print stylesheet.

Phase 1 is deliberately small. The principles page is finished, needs no measurement to be honest, and shipping it is what converts this from a plan into a published set.

---

## 12. Open decisions

- Homepage placement: own numbered section, or a subsection under Research
- Whether an existing long-form template covers the document page need
- Table of contents behavior on narrow viewports
- Whether the principles page ships at nine principles or is trimmed
- Open Graph image template design
