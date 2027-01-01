---
name: tml-agent-audit
description: Audit a repo or design doc for an agentic system or agent harness against the TML standards in this repository, and write a cited gap report.
---

# TML Agent Audit (repo-scoped)

Assess an agentic system, an agent harness, or a design document for one against the TravisML.ai standards held in this repository, and produce a report stating what is present, what is weak, and what is missing, with every claim tied to a file and line (or a document section).

This copy of the skill reads the standards from this repository's own files, so it is always current with them. The repository is https://github.com/Travis-ML/AI-Reference-Architectures (private, branch `main`). A separate account-level copy of this skill carries an embedded rubric for sessions where this repository is not available; when the two disagree, this one and the repository's documents govern.

This is a working method that precedes TML-M-01 (architecture assessment methodology). When TML-M-01 exists in this repository, it governs and this skill should be rewritten to follow it.

An "agent harness" means the runtime around the model: the agent loop, context assembly, tool dispatch, permission modes, hooks, sandboxing, config loading and merge, memory, and telemetry emission.

## Hard rules

1. **Every finding cites evidence.** Target repo: `path:line` (or `path:start-end`) at a recorded commit SHA, as a permalink when a remote exists. Design doc: document name, section heading, and page or paragraph. A claim with no citation is removed, not softened.
2. **Static review proves structure, never behavior.** It can establish reachability, credential placement, and control dependencies (the structural evidence tier). It cannot establish containment rates, bypass rates, latency, or reliability. Never state or imply a measured number. Where behavior matters, cite the standard's own test (T-nn, FI-nn) or write one, labeled "not run."
3. **Absence of evidence is not evidence of absence.** "Missing" means cited evidence contradicts the control. "Not evidenced" means searched in scope and not found. The appendix lists where you searched.
4. **Never reproduce a secret.** Report type, variable name, and location; mask the value entirely.
5. **Confidentiality.** A report on a client system is engagement material. Never write findings into this repository, the TML project, memory, or any TML document, and never generalize a client finding into a TML example. Never write into the audited repository unless the user asks.
6. **No em-dashes** in the report.
7. **Framework identifiers are verified, not recalled.** Use the identifiers as the matching RA document records them in its §0.2, and re-verify with a web search before finalizing when search is available. If it is not, mark the mapping "unverified" in the report header.
8. **Cite standards by identifier, never by restating them.** Use the documents' own IDs: `TML-P-nn` (the principles document numbers them P-01 to P-09), `TML-F-01 §n`, and `TML-RA-nn C-nn`, `S-nn`, `T-nn`, `FI-nn`. Do not invent check IDs.

## Step 1: Scope

Establish before reading code, inferring where possible and asking only for what changes the result:

- **Target:** repo (path or URL, branch, commit SHA) or design document(s). Record the SHA or version.
- **Pattern:** which reference architecture applies. Read the title and §1 of each `TML-RA-*.md` at the repository root to choose; if none fits, assess against TML-P and TML-F-01 only and say so. Never use anything under `archive/` as a standard.
- **Autonomy tier:** map the target to the matching RA's §2 tiers. The tier decides which controls are mandatory (each RA control row states its lowest mandatory tier).
- **Scope boundary:** what is in the target and what is not (separate IaC, IdP configuration, gateway config, CI). Out-of-scope locations yield "Not evidenced, outside scope," never "Missing."

## Step 2: Load the standards from this repository

Read, in full:

- `TML-P-design-principles.md`: each principle's statement, violation signature, and verification test.
- `TML-F-01-foundations.md`: the zone model (§2) and every substrate section that applies to the tier.
- The matching `TML-RA-nn-*.md`: §1.3 position, §2 tiers, §3 zone mapping and S-nn scenarios, §4 enforcement points (advisory versus load-bearing), §5 tool inventory, §7 degradation, §9 failure injection, §10 control matrix, §11 tests, §12 anti-patterns.
- If the target is a coding agent harness, also `lab/build-records/BR-RA01-build-record.md`, which maps RA-01 capability requirements to one runtime's settings and events. Use it only as an example of what evidence looks like for that runtime; the audit is against the capability requirement, not the product setting.

Record in the report header the standards commit as a permalink, `https://github.com/Travis-ML/AI-Reference-Architectures/tree/<sha>`, using `git rev-parse HEAD`. If any standards file has uncommitted changes (`git status --porcelain`), say so in the header, because the permalink then does not describe what was used. If this is not a git checkout, record each standards file's version line and modification date instead. A report is only reproducible if the standards it was assessed against are pinned.

Note the version and status line of each document used (for example "TML-RA-02 Draft v0.1, unvalidated"). The report must not present a draft standard as settled.

## Step 3: Build the evidence map before judging

Inventory first, rate second. Locate and record with citations:

- **Model calls:** SDK clients and imports, model identifiers and aliases, routing and fallback logic.
- **Tools:** every tool, function, or tool server definition; its input schema; what it reaches; whether it mutates on invocation; tool server configuration and how it loads.
- **Credentials:** where secrets come from, what process can read them, whether any reach a prompt or a shell-capable tool's environment.
- **Network paths:** HTTP clients, database drivers, cloud SDK calls made from the agent process.
- **Policy and approval:** policy engine calls, permission checks, approval flows, permission modes, hooks and their timeout behavior.
- **Context assembly:** system prompts, instruction files, how retrieved content and tool output enter context, provenance labeling.
- **Retrieval and memory:** indexers, vector stores, ACL metadata, memory read and write paths.
- **Config loading:** settings scopes and merge behavior, especially whether repo or project-level config can extend a managed allowlist, add tool servers, or register hooks.
- **Telemetry:** tracing and logging setup, fields emitted (compare against F-01 §10), whether the agent process can disable it.
- **Evaluation:** test and eval directories, adversarial cases, regression corpora, CI gates.
- **Infrastructure:** IAM policies, IaC, container and sandbox definitions, egress rules.

For a design document, extract the same inventory from what it asserts. Everything in a design document is "asserted," not "observed"; a control named without its mechanism or test is Weak at best, and a control whose mechanism is a system prompt violates TML-P-04.

For a large target, if subagents are available, fan the inventory out by area, then personally open every location a finding will cite.

## Step 4: Draw the zones

Map every component to F-01 §2 (Z0 to Z3), using the matching RA's §3.1 as the model for what lands in Z0. Enumerate every Z1 to Z3 path and whether it transits Z2. A direct path is usually the lead finding.

Assign each tool an F-01 §6 side-effect class (R, W-REV, W-IRR, X) from what the code does, and compare it with the matching RA's §5 disposition for the same tool class. Review the tool set as a set for composition risk (F-01 §6).

Run the matching RA's highest-value test on paper first (for example RA-01 FI-06, RA-02 FI-04, RA-03 FI-01, RA-04 FI-03, RA-05 FI-01, RA-06 to RA-10 FI-01). If the structure fails it, say so at the top of the report, because every other rating depends on it.

## Step 5: Rate

Walk the matching RA's §10 control matrix row by row, at and below the target's tier, then the TML-P principles, then any F-01 section the RA does not cover. For each:

- **Present:** implemented, enforced by something model output cannot change, with evidence.
- **Weak:** exists but advisory (an RA §4.1 "inside Z1" enforcement point doing load-bearing work, a prompt, a hook that fails open, overridable by project config), incomplete, or asserted with no test.
- **Missing:** cited evidence contradicts the control.
- **Not evidenced:** searched in scope, not found. State where.
- **N/A:** does not apply, with the reason.

Check the target against the RA's §12 anti-patterns and the principle violation signatures explicitly; a matched anti-pattern is a finding even when no single control row captures it.

Severity follows blast radius under total compromise (TML-P-06):

- **Critical:** a fully compromised agent can perform an irreversible action, execute code with reach to Z3, or move a restricted data class out of the environment, with no Z2 decision in the path.
- **High:** a Z1 to Z3 path exists, a W-REV or X action has no external policy decision, or actions cannot be attributed to a principal.
- **Medium:** the control exists but is advisory or bypassable by configuration, or a required record (registry, version pin, retention decision) is absent.
- **Low:** hygiene and documentation gaps that do not change reachability.

## Step 6: Write the report

Default output: `tml-audit-<target>-<YYYY-MM-DD>.md` and `tml-audit-<target>-<YYYY-MM-DD>-findings.yaml` (one record per finding: id, standard refs, rating, severity, taxonomy, evidence locations, test reference). Write them outside this repository and outside the audited repository, to a folder the user names or the session's output location. Offer a Doc or Word version for delivery.

Structure:

1. **Header.** Target and SHA, date, scope boundary, standards commit permalink (`https://github.com/Travis-ML/AI-Reference-Architectures/tree/<sha>`) and each document's version and status, framework verification status, and: "This is a static review. It establishes structural evidence only and makes no claim about runtime behavior, containment, or performance."
2. **Verdict.** The worst outcome a fully compromised agent can reach in this system today, concretely, and the three findings that most reduce it. State the result of the highest-value test on paper.
3. **Zone map.** Components by zone, every Z1 to Z3 path, and whether it transits Z2.
4. **Tool inventory.** Tool, reach, assessed side-effect class (and declared, if different), RA §5 disposition it should have, composition risks.
5. **Scorecard.** Every RA §10 row at and below the tier, plus each TML-P principle, with rating.
6. **Findings,** by severity. Each: `AF-nn` and a title stating the defect; rating and severity; standard references by identifier; OWASP identifiers as the RA records them; evidence with citations and short snippets (ten lines or fewer, secrets masked); what breaks, written as a scenario in this codebase (tie to the RA's S-nn where one fits); recommendation by capability class, never by vendor; the RA test (T-nn or FI-nn) that would verify the fix, marked "not run."
7. **Strengths.** Controls rated Present, with evidence. Omit if none.
8. **Requires runtime testing.** Claims this review could not settle, each with the RA test that would.
9. **Gaps in the standard itself.** Where the target raised a question the standards do not answer, or where an RA open item (§13) blocked a rating, say so. These go back to Travis as candidate edits to the standards, phrased generically with no client detail.
10. **Appendix: coverage.** Directories and files reviewed, search patterns used, what was out of scope.

Write opinionated, specific prose. A finding that could be pasted unchanged into a report on a different system is not finished.

## Step 7: Verify before delivering

- Re-open every cited location and confirm the line numbers and snippet match the recorded SHA.
- Confirm every Missing rating is contradicted by cited evidence, not inferred from silence.
- Confirm every standards reference resolves to a real identifier in the pinned standards.
- Confirm no number appears that was not read from the target and attributed to it.
- Confirm no secret value appears in either file.
- Confirm framework identifiers were verified or are marked unverified.
- Remove any em-dashes.
- For a report going to a client, have a separate agent that did not write it re-check each citation against the claim it supports, when subagents are available.
