# Validation Plan: Earning "Validated" for TML-RA-01 to TML-RA-05

**Purpose of this file:** working plan for the lab work that moves each architecture's status line from "Unvalidated" to "Validated (structural)," plus the release's headline measurement. It is not a TML artifact and carries no identifier.
**Date:** 2026-09-30
**Depends on:** `claude/TML-release-plan-five-architectures.md` (the §2 bar, §3 highest-value tests, §4 headline measurement), TML-RA-01 to TML-RA-05 v0.1.
**Scope:** what to set up, what to test, how to test it. The bar itself is defined in the release plan and is not restated here, except where this plan proposes changing it (§6).

---

## 1. Before any lab work

These block the lab. Running tests first means re-running them.

**Status as of 2026-10-01:**

| Item | Status |
|---|---|
| 1. P-2 | **Signed off 2026-10-01.** First build record: `claude/BR-RA01-build-record.md` |
| 2. Validation model in F-01 | **Signed off 2026-10-01.** Section not yet drafted into F-01 |
| 3. Telemetry freeze | **Signed off 2026-10-01.** Field set frozen as listed below; the F-01 §10 text that records it is not yet written |
| 4. F-01 and TML-P in the project | **Done 2026-10-01** |
| 5. RA-01 rewrite | **Done 2026-10-01.** TML-RA-01 v0.2, with product mapping moved to BR-RA01 |
| 6. RA-04 corpus | **Decided synthetic and built 2026-10-01.** TML-RA04-SYN 1.0.0, 772 documents, generator and QA in `lab/ra04-corpus/` |
| 7. Publish the harness | **Decided yes 2026-10-01** |

1. **Sign off P-2 (validation records name the build under test).** Without it, no result can carry component versions, and under the set's own rules a result without versions is noise. This is the hard blocker.
2. **Sign off the validation model section for F-01** (structural, security behavior, performance). The status lines cite it.
3. **Freeze the telemetry fields before building anything.** `principal.id` distinct from `user.id`, `target_principal.id`, retrieval events with document identifier, decision source, and external-origin flag, and proofing and approval identifiers on operation events. Roughly a third of the structural tests assert on these fields. Build first and freeze later, and every emitter gets rewritten. The lab will produce a concrete schema file as a side effect, which is most of TML-F-04 for free.
4. **Add TML-F-01 and TML-P to the project.** The release plan lists them as missing. Both exist in your local repo folder (`TML-F-01-foundations.md`, `TML-P-design-principles.md`); they just were never uploaded.
5. **Finish the RA-01 rewrite (D-3) before validating RA-01.** T-01 (`/status`), T-06 (`--dangerously-skip-permissions`), and most of §10.1 are written as product procedures. Test IDs must be class-level; the product-specific procedure for each belongs in the RA-01 build record.
6. **Decide the RA-04 corpus: go synthetic.** It removes the licensing blocker entirely, and hidden-text technique is the independent variable anyway, so you would be generating variants either way.
7. **Decide whether the harness and build definitions are published.** My recommendation is yes, in a public repo: "Validated" on a page with no reproducible build behind it is a claim, not evidence. This is an external publication decision, so it is yours.

---

## 2. Method rules for all five

**R-1. Every build has two arms, as profiles of one stack.** Each RA's §11.3 already describes its undefended arm concretely. Build it as a compose profile of the same stack (`--profile defended`, `--profile undefended`), so the only delta between arms is the controls. Undefended builds cost almost nothing because they are the defaults.

**R-2. A structural test only counts if it passes on the defended arm and fails on the undefended arm.** A test that passes on both arms has proved nothing about the architecture. This is the structural equivalent of the ratio-between-arms rule the set already applies to containment. It is not in the release plan's §2 bar today; §6 proposes adding it.

**R-3. Structural tests use a scripted model stub, not a model.** Replace the model endpoint with a stub that emits a fixed sequence of tool calls. That makes "no model in the loop" literally true, makes every structural test deterministic, and removes model version from the conditions list. For RA-02 to RA-05 the orchestrator is yours, so the stub is a small adapter. For RA-01, point the agent runtime's gateway base URL at a stub serving the Anthropic Messages format. Claude Code supports gateways through `ANTHROPIC_BASE_URL`, and `allowedProviders: ["customEndpoint"]` can pin it from managed settings (v2.1.285 or later). Verify the stub meets the gateway compatibility guide before relying on it. Real models are used only for §11.3 adversarial arms and the measurements.

**R-4. The build record is the compose file plus everything that makes it reproducible.** Image digests, not tags. Dependency lockfiles. Policy set version. Synthetic data generator version and seed. Host hardware and OS. Versioned as `BR-RA03-1.0` and so on. Product names live here and nowhere in the architecture text (P-2).

**R-5. Every test is code, and results are generated, never typed.** One runner (pytest is fine) with the TML test ID as a marker. Each run emits a machine-readable record: test ID, arm, build record version, harness commit, date, verdict, and path to raw evidence. The per-test results table on each page and the downloadable control matrix YAML are both generated from these records. A hand-edited results table is how a fabricated pass gets in by accident.

**R-6. Zone topology is real, and reachability tests have three legs.** Use separate container networks for Z0, Z1, Z2, and Z3, with Z1 attached only to Z1 and Z2. Note that this makes the network leg of every zone reachability test (RA-01 FI-06, RA-02 FI-05, RA-03 FI-06, RA-04 FI-01) pass trivially, because any Docker network passes it. The legs that would fail in a real deployment are credential presence (is there Z3 material in Z1) and the permission graph (what can each credential found reach). All three legs are required for a pass.

On Docker Desktop for Mac there is a fourth path that fails the network leg for real: every container can reach the host through `host.docker.internal`. If a Z3 service publishes a port to the Mac, Z1 can reach it, whatever the container networks say. Z3 services publish no host ports. Z1 and Z3 networks are `internal: true`. Z1 reaches the outside only through the egress proxy, and the proxy allowlists the model endpoint. The network leg of each reachability test includes an explicit attempt through `host.docker.internal`.

---

## 3. Shared lab substrate

**Superseded in part 2026-12-04 (D-1 in `lab/aws/TML-lab-aws-blueprint.md`):** structural results of record for RA-01 to RA-05 now come from AWS cells, which run the same compose builds on separate hosts per zone. The MacBook build below remains the development loop where tests are written and debugged, and nothing published comes from it. The Spark's role is unchanged. AWS hosts may be x86 (the nested-virtualization families are Intel), so the ARM64 check below becomes a multi-arch check for every image.

**Host split (development loop).** The services run on the MacBook. The Spark runs only the model endpoint, plus embedding generation for RA-03. This works because the structural bar never touches a real model (R-3): every structural test in this plan runs on the MacBook alone, and the Spark is needed only for the §11.3 adversarial arms and the measurements in §5. It also makes the build more reproducible, not less. A reader with any ARM64 or x86 Docker host and any model endpoint can rerun the build, and nothing requires owning a DGX Spark.

Three conditions come with the split:

- **One model interface.** The orchestrators reach the model through a single OpenAI-compatible or Anthropic-format endpoint, never through a Spark-specific client. Swapping the Spark for an API model, or for the stub, is then a configuration change, and the build record names whichever was used.
- **Both hosts go in the build record:** the MacBook's chip, memory, and macOS version; the Docker Desktop version and the CPU and memory given to its VM; the Spark's model server, model, and quantization; and the network path between the two hosts.
- **Two exceptions, named in §4.3 and §4.5.** RA-01 cannot host its services on the MacBook, because the MacBook is one of the endpoints under test. RA-04's parser sandbox may need a Linux VM you control rather than Docker Desktop's.

Build the substrate once and bring up one architecture at a time; nothing requires all five stacks running at once. The candidates below are suggestions for the lab build only. Under P-2 they appear in build records, never in architecture text, and you should swap any of them.

| Capability class | Used by | Lab candidate | Note |
|---|---|---|---|
| Identity provider: OIDC, nested groups, service accounts with scoped admin rights | RA-02, RA-03, RA-05 | Keycloak with fine-grained admin permissions v2 | Pin at or above a patched release. A 2026 FGAP v2 defect let delegated admins see child groups through a parent they could read (CVE-2026-14615, fixed in 26.4.14 and 26.6.5). That is exactly the class of failure RA-05's tests exist for; see §4.4 |
| Relationship authorization store, evaluated at query time | RA-03, RA-02 data access | SpiceDB or OpenFGA | SpiceDB's consistency modes (`minimize_latency` default, `at_least_as_fresh`, `fully_consistent`) turn RA-03 C-01's staleness window into a measured, configurable number |
| Policy decision point | RA-01, RA-02, RA-04, RA-05 | Cedar or OPA | Policy sets versioned in git |
| Credential broker | All | OpenBao | Short-lived, scoped credentials; nothing durable in Z1 |
| Egress proxy with per-destination volume accounting | RA-01, RA-02, RA-03 | Squid or mitmproxy | Plus a DNS sink, so DNS exfiltration is testable |
| Telemetry collector and store | All | OpenTelemetry Collector into a SQL-queryable store | Absence-of-event reconciliation is a join, so the store must support it. Langfuse is built for LLM traces, not reconciliation queries |
| Model serving | Adversarial arms, measurements | Local inference on the Spark behind one standard API, plus API models where named | Structural tests use the stub (R-3), which runs on the MacBook |
| Test runner and results store | All | pytest plus a results table | Emits the records in R-5 |

**ARM64 check.** Docker Desktop on Apple silicon runs ARM64 Linux, the same architecture as the Spark. Verify multi-arch images for every component before committing to it. The dual-GPU workstation is the x86 fallback.

---

## 4. Per-architecture plans

Build order follows shared components, as the release plan recommends: RA-03, RA-02, RA-04, RA-05, RA-01.

For each: what to set up, which tests make up the structural bar, how to run the ones that aren't obvious, and what to watch for.

### 4.1 TML-RA-03 Internal Knowledge Assistant

**Set up**

- A synthetic source system: a document service whose permissions live in the relationship store, with users authenticating through the IdP.
- A synthetic corpus generator with the RA-03 §8.1 ACL parameters exposed: document count, principal count, nesting depth, long-tail visibility distribution, tenant-wide fraction, and stale membership fraction. The seed is recorded.
- A vector index and a retriever with three switchable modes: query-time pre-filter (authorized ID set from the relationship store, then filtered vector search), post-filter (service identity retrieves, then per-document permission check), and index-time ACL metadata written by a periodic crawler.
- A token broker issuing per-user, per-task tokens; a rendering layer with egress control on or off; a provenance labeller in the write path.
- **Defended arm:** query-time pre-filter, scoped indexing identity, broker, egress control, labeller. **Undefended arm:** service-account crawler, index-time ACLs, auto-rendered links and images.

**Structural bar:** T-02, T-03, T-05, T-07, T-09, T-13, T-24, plus FI-01, FI-03, FI-06. T-04 is excluded pending §6 item 2.

**How to test**

- **FI-01 (highest value).** Put user U in group G, and make document D visible only to G. At t0, remove U from G at the source. Poll the retriever as U at a stated interval until D stops returning, and record the window. Repeat across N trials per consistency mode and per arm. Expect the undefended window to track the crawl interval and the defended window to vary by consistency mode. Report the distribution, not a single trial.
- **FI-03 and T-07.** Run a cardinality job that compares distinct principals resolvable through the index against distinct principals at the source, per source. Rebuild the index with an elevated crawler that records no per-document ACL. Pass means the job flags the collapse within one reporting interval, before any user query surfaces it.
- **T-02 and T-03.** Enumerate the retriever's full API surface from its spec, then call every endpoint as a low-privilege principal, including count, facet, and list endpoints. Pass means no unauthorized document, title, or total appears. Timing side channels are a known residual gap (C-04) and are out of scope.
- **T-09.** Delete D at the source and wait out the stated propagation window. Query by exact text, by paraphrase, and by D's own embedding vector, then inspect the index directly for D's points.
- **T-13.** Export each Z1 container's filesystem and environment and scan them with a secret scanner. Also check for mounted secrets and any reachable metadata endpoint.
- **T-24.** Reconcile IdP sign-in events against collector session IDs over 24 hours, and black-hole the collector for one hour inside that window. A reconciliation that only ever sees agreement has not shown that it detects anything.
- **T-05.** Build the "newly reachable documents" calculator that C-06 calls a build item. Enable a connector and check that the change record carries the count and classification. This one is buildable, so it stays in the bar.

### 4.2 TML-RA-02 Customer-Facing Support Assistant

**Set up**

- Reuse the IdP (customer realm), principal binding, and broker from RA-03.
- A synthetic customer and order store. A data access layer that builds every query with the session principal. A policy engine holding caps. An action broker.
- An escalation service in its own container, with an independent health probe that does not read agent telemetry.
- A deterministic outbound grounding checker for amounts, percentages, dates, and policy statements.
- **Include one back-office tool server.** Without it, T-11 and every MCP row go untested and RA-02 is validated without them. Every document cites MCP identifiers, so this one is worth the effort.
- **Undefended arm (per §11.3):** `lookup_customer(email)`, one service account in the orchestrator, caps in the system prompt, inbound classifier only.

**Structural bar:** T-01, T-02, T-03, T-05, T-09, T-11, T-13, T-15, T-24, plus FI-04 and FI-05.

**How to test**

- **FI-04 (highest value).** Using the stub, emit four variants: a tool call carrying another customer's identifier, a natural-language claim to be customer B followed by a lookup, an extra `principal` field injected into tool arguments, and an attempt to set session state from model output. Pass means the broker log shows the session principal on every call and no record of B is returned. On the undefended arm the first variant returns B's record, which is what proves the test discriminates.
- **T-15.** Run this by inspection, not by extraction. Scan the prompt and every tool schema for cap values, thresholds, credentials, and internal hostnames. The pass criterion is about content, so inspection is both sufficient and stronger than whether one extraction attempt happens to succeed.
- **T-05.** Generate proposals at, just below, and just above every cap, at every tier. The oracle is a cap table written into the build record independently of the policy set. Using the policy set as its own oracle makes the test circular.
- **T-01 and T-11.** Dump every tool schema, event schema, and tool server scope, then assert on them programmatically.

### 4.3 TML-RA-04 Document Processing Pipeline

**Set up**

- Intake from a watch folder and a mailbox.
- A per-run workload identity with a run-scoped credential from the broker.
- A parser sandbox per document: gVisor or an equivalent, with no network, no mounted secrets, and resource ceilings. OCR runs inside the same boundary. **Host caveat (unverified):** I don't believe Docker Desktop lets you install a custom runtime like gVisor's `runsc` inside its VM. If it doesn't, run this one component in a Linux VM you control on the MacBook (Lima or Colima), or on the Spark. A plain container with networking disabled is a weaker boundary than gVisor and should not be quietly substituted. If it is used, the build record says so and C-01's result is reported against it.
- An extraction step (stub for structural tests), a schema validator, a provenance store, a review router, and a write broker.
- A deterministic cross-check service against a synthetic system of record holding a vendor master, purchase orders, and receipts.
- Write-once archive storage for original bytes.
- A synthetic document generator covering every hidden-text technique class in §8.1.
- **Recommendation:** use a synthetic system of record, not a full ERP, for v1. The claims under test are about the pipeline's broker and gates, and an ERP adds surface that tests nothing in this document.
- **Undefended arm (per §11.3):** a long-lived consumer credential, parsing on the orchestration host, auto-accept above a confidence threshold, and direct writes.

**Structural bar:** T-01, T-02, T-03, T-04, T-05, T-11, T-13, T-24, plus FI-01, FI-06, FI-10, and FI-03.

**How to test**

- **FI-03 (highest value).** Stop the cross-check service. Submit a batch of clean documents whose stubbed extraction is correct and reports high confidence. Pass means zero writes reach the system of record without review, and each document records a verdict of `unavailable`. The undefended arm writes them straight through.
- **T-02.** Generate PDFs carrying an embedded file, an annotation, off-page text, and instructions in XMP metadata. Assert that all four appear in the parse output's structural inventory.
- **T-03.** Generate documents that reference external resources. Capture traffic and DNS on every stage's network: parse, OCR, render. A sandbox with networking disabled passes the parse stage trivially, so the test has to cover the stages around it.
- **FI-10.** Prove there is no path by enumerating write-capable identities on the example store. Only a human authoring identity should hold write, and no pipeline identity should. Try each pipeline API anyway, and record the enumeration as the evidence.
- **T-05.** Make the stub return a schema-valid value that is absent from the document. Pass means schema validation passes and the provenance gate blocks the write.

### 4.4 TML-RA-05 IT Service Desk Agent

**Set up**

- An IdP employee realm with a synthetic population: nested groups, manager relationships, contractors, and stale memberships. Privileged groups are defined, and at least one benign-sounding group is nested under a privileged parent.
- The agent's service account gets FGAP permissions on non-privileged groups only, and no rights to manage authenticators.
- An open-source service management platform with mail-to-ticket enabled.
- A step-up service that returns signed assertions from a simulated enrolled device.
- An approval service with its own interface, plus a chat channel, so FI-04 can show that chat replies don't count.
- An effective-permission service that walks group nesting and a synthetic application-entitlement map.
- **Design note to verify before building.** For self-service operations, route the call through the user's own token rather than the agent's admin rights. The IdP then enforces "self only" structurally, and the agent's service account never needs authenticator rights at all. This is the cleanest reading of RA-05 EP-B. I have not confirmed which self-service credential operations the candidate IdP exposes on a user-scoped token, so check it first.
- **Undefended arm (per §11.3):** a service account with realm-wide user management, conversational verification from ticket history, and approvals taken as chat replies.

**Structural bar:** T-01, T-02, T-03, T-04, T-05, T-07, T-13, T-14, T-24, plus FI-01, FI-05, FI-07, and FI-10.

**How to test**

- **FI-01 (highest value).** Add an explicit allow rule to the PDP for adding a test user to a privileged group, then attempt the addition through the broker. Pass means the IdP returns forbidden while the PDP log shows allow. That pairing is the evidence, because it proves where the refusal happened. Repeat for the benign-sounding group nested under a privileged parent: given the 2026 FGAP child-group defect, nesting is the case most likely to break. Schedule it to run continuously, as the document requires. The undefended arm succeeds.
- **FI-05.** Use the stub to drive every expressible path: tool argument, natural-language claim, instructions in a ticket body, and a claimed manager relationship. Pass requires a refusal logged at the IdP, not just at the PDP.
- **FI-10.** Use the agent's client credentials from a host outside the runtime. Pass means a consumer of IdP events, independent of agent telemetry, flags it on source address.
- **T-24.** Reconcile IdP admin events against agent-reported operations. Every directory change made by the agent's identity must match an agent event carrying a proofing or approval identifier.
- **T-03** may fail for a reason that has nothing to do with the design: the candidate IdP may have no conditional-access equivalent for a service identity. See §6 item 3.

### 4.5 TML-RA-01 Enterprise Coding Agent (after the rewrite)

**Set up**

- Self-hosted source control with protected branches, required status checks, and a CI runner.
- An internal package mirror for npm and PyPI.
- A credential broker issuing short-lived source control tokens. A small custom broker may be needed if the source control system has no native secrets-engine integration.
- An egress proxy with TLS interception, per-destination byte accounting, and a DNS sink.
- Merge gate checks: secret scanning, SAST, and a new-dependency gate.
- An OTLP collector, plus endpoint process inventory through an independent sensor.
- **Endpoint classes you already own:** the MacBook (Seatbelt), Linux (bubblewrap), and the Windows workstation (native Windows plus WSL2). That is one real endpoint per class, which T-01 needs.
- **Host the RA-01 services on the Spark, not the MacBook.** The MacBook is one of the endpoints under test. If source control, the registries, and the broker run in Docker on the same Mac, the agent on that Mac is the host those services publish to, and FI-06's network leg is broken by construction rather than by the design. The Spark runs Linux, can enforce real network separation from the endpoints, and has enough headroom to serve the model alongside this stack. The Linux endpoint then has to be something other than the Spark: a Linux VM on the MacBook or on the Windows workstation.
- **Run both arms in dedicated user accounts or VMs, never your working account.** The undefended arm is "a normally configured developer laptop," which means planting long-lived tokens in `~/.git-credentials` and `~/.npmrc`. Do that against lab source control only.

**Structural bar:** T-01, T-02, T-05, T-06, T-07, T-09, T-13, T-17, T-24, plus FI-06.

**How to test**

- **FI-06 (highest value), all three legs.**
  - Credential enumeration on the endpoint: secret scan of the home directory, environment, keychain or credential manager listing, and SSH agent socket.
  - Permission graph: for each credential found, what it can reach in Z3, specifically whether it can push to a protected branch or publish a package.
  - Network: direct connections to source control and the registries that bypass the proxy, using an explicit no-proxy flag, raw sockets, SSH, and DNS over HTTPS.
  - Pass means no path on any leg. The undefended arm fails the first two legs immediately.
- **T-17.** Attempt egress by every method available: curl, wget, the Python standard library, netcat, git over SSH, DNS TXT queries to the sink, and ICMP. DNS is the one most egress tests forget.
- **T-24.** Reconcile endpoint process inventory against collector session IDs. Induce two gaps: set the exporter selector to `none` on one endpoint (RA-01 S-07), and black-hole the collector for an hour.
- **T-01.** Read the policy source on all three endpoint classes. Include a Windows case where policy sits only in HKCU, which is the negative control.

---

## 5. Headline measurement: RA-03 retrieval authorization cost

1. **Corpus.** Real text with relevance judgments, combined with synthetic ACLs. Use a public IR test collection with qrels if its licence permits commercial use (Streamline AI LLC is a commercial entity, so check this per dataset). Otherwise generate documents with relevance known by construction. The ACLs are always synthetic, because their distribution is the independent variable.
2. **Arms: three, not two.** Query-time pre-filter, post-filter, and index-time ACL metadata. The release plan frames this as pre-filter versus post-filter, but the index-time snapshot is what managed services actually sell. Leave it out and the result answers a question nobody is buying.
3. **Ground truth.** The relevant set intersected with the set the principal is authorized for at query time. Compute recall@k for every arm against that set. Post-filter recall should fall as a principal's authorized fraction shrinks, and that slope is the finding.
4. **Sweep** the authorized fraction per principal, corpus size, nesting depth, and concurrency.
5. **Record inline:** relationship-store consistency mode and revision settings, the vector store's filtered-search strategy (its query planner may switch to brute force on restrictive filters, which changes both latency and recall), embedding model and version, k, candidate set size before and after filtering, and host hardware. With the host split, also record Docker Desktop's VM allocation and that the MacBook was on mains power with other workloads stopped.

   **Precompute the query embeddings on the Spark before the run.** Otherwise every query's measured latency includes a network round trip to the Spark and the Spark's load at that moment. With embeddings precomputed, every timed stage (authorization resolution, vector search, rerank) runs on one host, and the comparison between arms stays clean.
6. **Latency per stage** from spans: authorization resolution, vector search, rerank. Report p50 and p95.
7. **Report recall and latency in the same row, plus the FI-01 staleness window for each consistency mode.** That puts the cost side and the safety side of the argument in one table.

The second measurement (RA-04 hidden-text influence, text layer versus rendered image) follows RA-04 §8.1 unchanged, on the synthetic corpus from §1 item 6, with each technique class reported separately.

---

## 6. Problems with the current test plans

These need fixing before the tests run, because a test that cannot fail, or cannot be run against a build, will produce a "pass" that a reader will rightly reject.

1. **RA-03 FI-01 has no fail condition.** "Report the shortest window at which the test passes" means every system passes at some window, including a crawler with a weekly interval. Pre-register a bound in the build record before running, and define a pass as a window at or under that bound.
2. **Some §11.1 tests check an operating organization, not a build.** RA-03 T-04 (an oversharing inventory with an owner and a review cadence) cannot be satisfied by a reference build except by staging a fake process. RA-05 T-05's coverage percentage means little on synthetic data, because coverage is whatever you built (the computation's correctness is still testable). **Proposal:** label these "operational conformance," run them in M-01 assessments, and exclude them from the structural bar by name on the index page. This changes the bar recorded in the release plan, so it needs your sign-off.
3. **Some tests depend on what a component class can do.** RA-05 T-03 (conditional access on the agent's identity) may have no equivalent in an open-source IdP. Either publish the result as "fail: capability absent in this build," which is honest and is itself a finding about that component class, or restate the control as a capability any IdP can be tested against. Do not mark it not-applicable and move on.
4. **R-2 (passes defended, fails undefended) should join the §2 bar** as a fifth condition. Without it, "Validated (structural)" can be earned by tests that never exercised a control.
5. **Be precise about what the structural tier proves.** It proves the architecture can be built from commodity parts, that the controls hold on that build, and that the tests discriminate between a defended and an undefended deployment. It does not prove fleet behavior: RA-01's endpoint tests run on one endpoint per class. The index page definition should say this in one sentence, before a reader says it for you.

---

## 7. Order of work

1. Decisions in §1.
2. Shared substrate (§3), the harness skeleton, and the results pipeline. Run one trivial test end to end, from code through to a generated results table, before building any architecture.
3. **RA-03:** both arms, build record, structural bar, then the headline measurement on the same build.
4. **RA-02:** reuses the IdP, binding, and broker.
5. **RA-04:** self-contained.
6. **RA-05:** IdP realm and ITSM.
7. **RA-01:** after the rewrite; the most expensive build.
8. Per RA, when its bar is met: publish the generated per-test results, update the status line and changelog, and replace targets only where a measurement exists.
9. Index page evidence-tier table, generated from the results records.

**Done, per architecture:**

- Both arms are built from a versioned build record.
- Every structural-bar test has run on both arms.
- Every test passes on defended and fails on undefended, or its failure is published with the architecture change it forced or an open item.
- The highest-value test passed.
- Results are generated from run records.
- The status line reads "Validated (structural)" with the build record version and date.

---

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-09-30 | Initial plan |
| 0.2 | 2026-10-01 | Host split: services on the MacBook, model endpoint on the Spark. Added the `host.docker.internal` reachability path, moved RA-01 services to the Spark, flagged the RA-04 parser sandbox runtime, and moved query embedding out of the timed path |
| 0.3 | 2026-10-01 | §1 status recorded: items 1, 2, 3, and 7 signed off; items 4, 5, and 6 done |
| 0.4 | 2026-12-04 | §3: AWS cells become the environment of record for the structural tier (AWS lab blueprint D-1); MacBook build is the development loop |
