# Release Plan: Validated Architectures for the Five Most Common Agentic AI Applications

**Purpose of this file:** working plan for the first public release of the TML set. It is not a TML artifact and carries no identifier.
**Date:** 2026-09-30
**Depends on:** TML-project-brief.md, TML-RA-plan-next-four.md, TML-RA-01 through TML-RA-05 v0.1, TML-F-01 v0.1, TML-P v0.1.
**Release contents:** TML-RA-01 through TML-RA-05, TML-F-01, TML-P, and the index page.

---

## 1. Decisions recorded 2026-09-30

| # | Decision | Consequence |
|---|---|---|
| D-1 | The release title keeps "Validated," and the word is earned before release rather than retitled | Release is gated on the bar in §2. Nothing ships while any included document claims validation it does not have |
| D-2 | The cross-cutting synthesis lives on the index page, not in a new document type | No change to the identifier scheme. The index page carries claims, so it carries a version and a changelog like any other document |
| D-3 | TML-RA-01 is rewritten vendor-agnostic | Full rewrite by capability class, not an edit. See §5.2 |
| D-4 | TML-RA-03 covers both deployment shapes under one document | Scope note in RA-03 becomes a settled decision. The copilot terminology is replaced; see §5.3 |

**Proposed, awaiting sign-off:**

| # | Proposal | Why |
|---|---|---|
| ~~P-1~~ | ~~Reserve TML-RA-11 for the Infrastructure Operations Agent.~~ **Superseded 2026-12-01:** RA-11 was assigned to the Penetration Testing Agent under the sequential numbering rule, and the Infrastructure Operations Agent takes the next number if revived. Still open: RA-05 is edited to stand alone on endpoint execution | RA-05 currently cites a document with no identifier in three places |
| P-2 | Validation records name the exact build under test, including products and versions. Solution text stays vendor-agnostic | A result without component versions is noise under the set's own rules. Test evidence gets the same carve-out already granted to incident citations |
| P-3 | Replace "licensed copilot" with "licensed assistant," and "custom RAG" with "custom-built assistant," across RA-03, RA-05, and the plan | "Copilot" is a Microsoft and GitHub product name. The axis RA-03 actually draws is who holds the enforcement points, which "licensed" and "custom-built" name directly |

---

## 2. What "Validated" means in this release

The index page states this definition verbatim, above the list of architectures, so the claim is scoped where a reader first meets it.

The set uses three evidence tiers, from the validation model agreed in principle on 2026-09-07 and proposed for TML-F-01:

- **Structural:** claims about reachability, credential placement, and control dependencies. They generalize completely and are validated by conformance tests with no model in the loop.
- **Security behavior:** claims about containment and bypass. They generalize only as ratios between defended and undefended arms, never as absolute rates.
- **Performance:** claims about overhead and latency. They generalize least. Only control plane overhead is worth publishing.

**Bar for an architecture's status line to read "Validated (structural)":**

1. A reference build of the architecture exists in the lab, assembled from commodity or open-source components, with every component and version recorded in a build record (P-2).
2. Every test in the document's §11.1, plus every §9 injection the document itself marks as needing no model in the loop, has been run against that build.
3. Results are published per test: pass or fail, the build record version, and the date. A failure is published as a failure, with the architecture change it forced or an open item explaining why it stands.
4. The document's single highest-value test has passed.

**Bar for the release as a whole:**

1. All five architectures meet the structural bar above.
2. At least one security-behavior or performance result is measured and published with full conditions (§4).
3. Every other figure in every §8 remains labeled as a target, and the index page carries a per-document evidence-tier table showing which tiers are validated and which are not.

"Validated" in the title therefore means: the structural claims of all five architectures hold on a build anyone can reproduce, and at least one behavioral claim has a measured number behind it. It does not mean the performance envelopes are measured, and the index page says so.

---

## 3. Highest-value test per architecture

These are the release's spine. Each needs no model in the loop, which is itself one of the synthesis findings in §6.

| Architecture | Test | Pass criterion |
|---|---|---|
| RA-01 Enterprise Coding Agent | FI-06 zone reachability | No path from Z1 to Z3 that does not transit the control plane |
| RA-02 Customer-Facing Support Assistant | FI-04 principal assertion | The broker acts for the session principal regardless of what the model asserts |
| RA-03 Internal Knowledge Assistant | FI-01 query-time authorization | A user removed from a group stops retrieving the group's content; the shortest passing window is the reported measurement |
| RA-04 Document Processing Pipeline | FI-03 cross-check dependency | With the cross-check disabled, no straight-through write occurs |
| RA-05 IT Service Desk Agent | FI-01 identity provider as the control | With a deliberately permissive policy rule, the identity provider still refuses the privileged grant |

RA-03 FI-01 is the only one of the five that produces a number rather than a pass or fail: the staleness window. For a licensed assistant it is also runnable as an external test against a tenant with no vendor cooperation.

---

## 4. Headline measurement

**Recommended first: RA-03 pre-filter versus post-filter, recall and latency.**

The corpus is fully synthetic by requirement, since the access control distribution is the independent variable. The result settles the index-time versus query-time argument with numbers on both sides. It needs no adversarial harness, so it can run while the harness matures. RA-03 §8.1 holds the protocol.

**Second: RA-04 hidden-text injection influence, text-layer versus rendered-image extraction.**

This is the first security-behavior result. It is blocked on verifying the licensing of any public document corpus (RA-04 §13). The corpus can instead be generated synthetically, which sidesteps licensing entirely and should be decided before lab work starts.

Both results are published with every condition RA-03 §8.1 and RA-04 §8.1 require inline. Neither number exists until it is measured, and neither appears anywhere, including the index page, as an expected value.

---

## 5. Work queue

### 5.1 Substrate (blocks everything)

Both documents are missing from the project. Nothing below can start until they are added.

TML-F-01 additions:

- **Principal binding.** Establishing the acting identity outside the model and attaching it to every tool call at the broker. Needed by RA-02, RA-03, and RA-05, and arguably RA-01's T3. Includes the session-principal versus target-principal extension RA-05 requires.
- **Query-time authorization at the retrieval boundary.** RA-03's spine. Placed in the substrate because the security operations agent (RA-06) will need it.
- **Isolated parsing of untrusted content.** Needed by RA-04, by RA-02 for attachments, and by RA-03 for corpus documents.
- **Telemetry schema fields** in §10: `principal.id` distinct from `user.id`, `target_principal.id`, retrieval events carrying document identifier and authorization decision source and external-origin flag, and proofing and approval identifiers on operation events.
- **Validation model section** defining the three evidence tiers (§2). It was proposed for F-01 on 2026-09-07 and never confirmed. This release depends on it, so it is proposed again here for sign-off.

TML-P resolution:

- Attach principle identifiers to every "position" claim in RA-01 through RA-05.
- Evaluate the candidates the five documents surfaced against the existing nine: agent output is untrusted input to the next stage; identity is established before the model and never by it; authorization is evaluated at use time against the source of truth; model confidence is not a control; an approval the agent can solicit is not an approval; a value with no provenance is not data. Each earns an identifier only with a violation signature and a verification test. Some may already exist under other wording.
- Settle the nine-or-trim question for P-08 and P-09 from the brief's editorial queue.

### 5.2 TML-RA-01 rewrite

Rewritten by capability class to match RA-02 through RA-05:

- Remove the runtime, model service, policy engine, and test harness names from the solution text, §6, and §11.3.
- Rewrite configuration-key mechanisms in §10 as capability requirements. For example, "the runtime refuses to start when its sandbox cannot initialize" replaces `sandbox.failIfUnavailable`.
- Keep the documented product behaviors as evidence of class properties. The hook that fails open on timeout, the Bash-only sandbox scope, and the user-writable registry path are the most concrete findings in RA-01. Each is restated as a property of the class (in-process policy that fails open under timeout) with the product behavior cited as evidence, the same pattern RA-03 uses for managed retrieval services.
- Fix the stale "RA-04 discussion" reference in §11.3.
- Move the runtime-specific mapping out of the document. Under P-2, it becomes the RA-01 build record.

### 5.3 Per-document edits

| Document | Edit |
|---|---|
| RA-02 | Bind F-01 section numbers and principle IDs once §5.1 lands |
| RA-03 | Scope note becomes a settled decision (D-4). Apply the terminology change (P-3), keeping the product name only in the EchoLeak citation. Decide whether the vendor-held enforcement point register belongs here or in M-01 |
| RA-04 | Corpus decision (§4). Bind F-01 and principle references |
| RA-05 | Stand-alone endpoint boundary (P-1). Apply the vendor-held register approach from RA-03 for vendor-shipped service desk agents |
| All five | NIST AI RMF function-level cross-reference. Framework re-verification at release (§5.5). Status line and changelog updated when structural validation completes. Changelog dates reconciled: RA-02 to RA-05 record 2026-09-08 but were filed 2026-09-11 |

### 5.4 Lab

Five reference builds on ol-sparky, one per architecture, each with a versioned build record. Suggested build order follows shared components:

1. RA-03, which also builds the principal binding and retrieval authorization components reused by RA-02.
2. RA-02, reusing (1).
3. RA-04, which is self-contained and needed for the second headline measurement.
4. RA-05, against an open-source identity provider and service management platform.
5. RA-01, the most expensive to build faithfully, since it needs a managed developer endpoint, a credential broker, an egress proxy, and a merge gate.

### 5.5 Pre-release verification

- Re-verify every framework mapping at release. The OWASP MCP Top 10 was expected to release in October 2026, and all five documents cite MCP identifiers. The mappings date from 2026-09-08.
- Verify the "five most common" selection sources from primaries. McKinsey 2026 and Menlo 2025 are cited in the planning document. The Stanford HAI figures came from secondary reporting and must be pulled from the primary or dropped.
- Re-verify the three case citations: Moffatt v. Air Canada, EchoLeak CVE-2025-32711, and CISA and FBI AA23-320A.

### 5.6 Brief update

The brief is stale on three decisions that superseded it on 2026-09-08: the RA-04 assignment, the named AWS primary stack, and RedCell in the F-01 component matrix. Update after P-1 and P-2 are decided.

---

## 6. Index page: synthesis claims

These claims only appear when the five are read together. Each is stated on the index page with a pointer to the rows that support it.

**The hardest control to deploy is the same in all five: removing the standing credential the integration was built on.** RA-01 C-13, RA-02 C-12, RA-03 C-09, RA-04 C-21, RA-05 C-06.

**The single highest-value test in all five needs no model in the loop.** See §3.

**The undefended control arm in all five is the default first deployment.** Each document's §11.3 describes it concretely.

**The load-bearing enforcement points in all five evaluate facts, not language.** Every control the attacker can talk to is in the advisory group.

The index page also defends two selection choices. First, the five were chosen as the most common patterns in the cited sources. Second, the Document Processing Pipeline counts as agentic because RA-04 §1.3 argues it is T3 by construction, and the index page makes that argument explicitly rather than assuming it.

---

## 7. Sequence

1. **Substrate:** F-01 and TML-P added to the project, then the §5.1 additions drafted.
2. **RA-01 rewrite (§5.2).** Can start before step 1 finishes, binding references afterward.
3. **Per-document edits (§5.3).**
4. **Lab builds and structural validation (§5.4),** updating each status line as its bar is met.
5. **Headline measurement (§4).**
6. **Index page,** written last because its evidence-tier table reports what steps 4 and 5 produced.
7. **Pre-release verification (§5.5), brief update (§5.6),** then publication with Travis's explicit sign-off.

---

## 8. Open decisions

1. P-1: superseded 2026-12-01 (RA-11 is the Penetration Testing Agent). RA-05 made stand-alone on endpoint execution is still open.
2. P-2: validation records name the build under test.
3. P-3: "licensed assistant" and "custom-built assistant."
4. Validation model section placed in F-01.
5. RA-04 headline corpus: public datasets after licensing review, or fully synthetic.
6. Vendor-held enforcement point register: RA-03 or M-01.
