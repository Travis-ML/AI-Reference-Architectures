# TML-RA-07: Analytical and Text-to-SQL Agent

**Status:** Draft v0.1. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result. Figures in §0.4 belong to the cited studies and carry their conditions.
**Scope note:** Agents that answer questions by querying governed data stores, whether through a semantic layer or by generating SQL. Both shapes are covered.
**Reference implementation:** Described by capability, not by product. Vendor and product names appear only in cited evidence.
**Framework mapping verified:** 2027-01-01. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for an agent that turns a business question into a query, runs it, and returns a number, a table, or a chart that someone will act on.

It makes two arguments that pull against each other. The first is that the database must decide what the user can see, because nothing in front of the database can be trusted to. The second is that when the database does that job correctly, it produces wrong answers that look right, because the user asked for total revenue and received the total of the rows they were allowed to see. Most published guidance stops at the first argument.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable, no successor located 2027-01-01 | Primary taxonomy |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable. Ordering re-verified 2027-01-01 | Secondary. LLM07 Misinformation, LLM06 Unbounded Consumption, and LLM10 Improper Output Handling carry unusual weight here |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, Phase 3 beta | Unstable | Applies where the database is exposed as a tool server, which is the common integration |
| NIST AI RMF | 1.0 plus AI 600-1. Successor in initial public draft since 2026-12-09 (NIST SP 2400-101) | 1.0 is the last final version | Function-level mapping maintained separately |

Generated SQL passed to a database is the textbook case of **LLM10 Improper Output Handling**, which fell to last place in the 2026 edition. The ranking reflects frequency across all applications. For this pattern it is near the top.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model and reachability test (§2), delegation (§3), principal binding (§3.1), the gateway (§4), tool contracts (§6), bounded execution of class X (§7.1), query-time authorization (§8.1), evidence-bound output (§8.3), audience of derived content (§8.4), telemetry (§10, §10.3), and the validation model (§11.1).

Principles applied: P-01 and P-02 at the database session. P-03, because cell values are untrusted content. P-04, in the specific form that a SQL validator is not a grant. P-06 for query cost. P-09, because "I cannot answer that" is the most important output this agent has.

Adjacent patterns. Retrieval over documents is TML-RA-03. An agent that both queries data and writes to operational systems is this document plus whichever architecture governs the write. An agent that edits transformation code or the semantic layer itself is TML-RA-01.

### 0.4 Evidence base

| Evidence | What it shows | What it does not show |
|---|---|---|
| Datadog Security Labs, 2025-08-21 | A widely used reference Postgres tool server wrapped each query in a read-only transaction and passed the model's string to a driver call that accepts multiple statements. `COMMIT; DROP SCHEMA public CASCADE;` ended the read-only transaction and ran. The package was archived and remained downloadable without a fix | Not a report of exploitation |
| CVE-2026-87911, AWS bulletin 2026-104, 2026-09-09 | A different Postgres tool server validated SQL to enforce read-only mode. `COPY ... TO PROGRAM` passed the validator and ran operating system commands on a self-managed database host where the role held that privilege | Affected versions before 1.1.7 in one deployment profile. The published workaround is a least-privilege role |
| CVE-2024-5565 (JFrog, 2024-06-27) | Prompt injection against a text-to-SQL library reached remote code execution: the model wrote chart code from attacker-influenced input and the library ran it with `exec`. Visualization was on by default | One library. The write-up names no affected version range |
| Pedro et al., arXiv:2308.01990 | Prompt-to-SQL injection worked across seven models through a common orchestration framework | 2023 models and framework version |
| Jin et al., arXiv:2601.08778, 2026-01 | Expert re-annotation found error rates of 52.8% in BIRD Mini-Dev and 62.8% in Spider 2.0-Snow, two standard text-to-SQL benchmarks | Annotation errors in those benchmarks. Not a model error rate |
| PostgreSQL documentation, row security policies | Superusers and roles with BYPASSRLS always bypass row security, table owners normally do, and referential integrity checks always do, which the documentation describes as a covert channel | One engine. Others differ and need checking individually |

The first two entries are the same mistake made by different teams a year apart: read-only was enforced by inspecting or wrapping a string, and the string won.

---

## 1. Summary and applicability

### 1.1 Applies to

An agent where all of the following are true:

It receives questions in natural language. It reads from a warehouse, lakehouse, or operational replica. It either selects from defined metrics or generates queries. Its output informs a decision. At T2 it runs analysis code. At T3 it runs on a schedule and its results reach people who did not ask.

### 1.2 Does not apply to

Dashboards with no model in the path. Coding assistants that help an analyst write SQL the analyst then runs under their own account, which is TML-RA-01 with a database client attached. Agents that write to operational databases. Predictive modeling as a discipline, though T2 covers the sandbox it would run in.

### 1.3 The position this document takes

**The database session is the authorization boundary, and everything before it is a hint.** The agent connects as the user, with the user's row and column entitlements evaluated by the engine, through a role that has no write privilege to revoke. SQL parsing, statement allowlists, and read-only transaction wrappers are worth having for error messages and load. They are not controls. §0.4 has two cases of teams who believed otherwise.

**A wrong number is the primary security failure of this pattern.** It is not a quality issue to be handed to another team. A fabricated citation can be opened and checked. A revenue figure that is 8% high because a join duplicated some rows looks exactly like a correct revenue figure, arrives in the same font, and is pasted into a board deck. No observer of the output can tell. So the output has to carry what an observer would need: the definition used, the statement executed, the row count, the freshness, and the filters the engine applied.

**Published text-to-SQL accuracy figures do not support a deployment decision.** When expert review finds that more than half of the reference answers in the sampled benchmarks contain errors, a leaderboard position says little about what an agent will do on a schema with four tables called `orders`. The only accuracy figure worth acting on is measured on the organization's own schema with reference answers the finance team signed.

---

## 2. Autonomy tiers

| | T0 Governed metrics | T1 Generated queries | T2 Exploratory analysis | T3 Unattended reporting |
|---|---|---|---|---|
| Definition | Selects a metric, dimensions, and filters from a registry. No SQL is generated by the model | Generates read-only queries over a curated schema | Runs code over query results, joins sources, creates scratch tables | Runs on a schedule or trigger and delivers to recipients |
| What can be wrong | The choice of metric | The choice, the joins, the grain, the filters | All of that plus the code | All of that, plus nobody is looking |
| Identity at the database | User, delegated | User, delegated | User, delegated | The report's own workload identity |
| Who sees the output | The asker | The asker | The asker | Recipients whose entitlements differ from each other |
| Label on the result | Governed | Exploratory | Exploratory | Governed metrics only |
| Cost ceiling | Per query | Per query and per user per day | Plus sandbox compute | Per report, fixed at approval |

Three positions a reviewer will fight about.

**T3 may only publish governed metrics.** A generated query that an analyst checked once is not governed. If a scheduled report needs a new calculation, the calculation enters the registry through review first. This is slower than every vendor's demo.

**T0 is the right resting place for most business users, and T1 is not an upgrade from it.** T1 answers more questions and answers them less reliably. An organization that gives T1 to everyone has chosen coverage over correctness and should write that down.

**The agent never writes to a source system at any tier, including "small fixes."** Scratch tables live in a schema the agent's role owns and nothing downstream reads. An analytical agent with one write path is an operational agent with an unusually broad read scope.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** The user's question. Every cell value returned by a query: customer names, product reviews, support notes, free-text survey answers, referrer strings. Column comments and table descriptions in any catalog with wide edit rights. Uploaded spreadsheets joined to governed data. Prior agent outputs saved as tables.

**Z1, agent runtime.** Orchestrator, model client, query planner, SQL generator, chart specification writer.

**Z2, control plane.** Session broker, metric registry, workload governor, result envelope renderer, disclosure control, code sandbox controller, telemetry collector.

**Z3, systems of record.** The warehouse, its catalog and grants, source replicas, and the metric registry's write side.

Cell values deserve emphasis because analysts do not think of them as input. A customer who signs up with a display name containing an instruction has written into every future query that returns display names. The data was loaded by a trusted pipeline, from a trusted application, and was authored by a stranger.

### 3.2 Blast radius enumeration

The blast radius has two halves, and organizations usually budget only the first.

**Confidentiality.** Every row reachable by the database identity the agent uses. With a shared service account, that is every row any user of the agent could see, available to all of them. Schema names, column names, and sample values placed in the prompt, which describe the business even when no row is returned. Query results held in caches, traces, and chat history after the entitlement that produced them is gone.

**Integrity of decisions.** Every decision made on a number the agent produced. This half has no perimeter and no log. The size can be bounded in advance only by limiting which questions the agent may answer without a governed definition, which is what the tiers do.

**Cost** is a third, smaller category with an unusual property: on consumption-priced warehouses, one cross join can spend real money in minutes, and it needs no attacker.

### 3.3 Named failure scenarios

**S-01. The shared service account.** The tool server connects with one credential. Row-level security evaluates that credential, grants it everything, and the agent filters in the prompt.
Signature: database logs in which every query has the same principal.
Maps to ASI03, LLM02, MCP07.

**S-02. Read-only by inspection.** A validator or transaction wrapper is the only thing preventing writes, and a statement gets past it.
Signature: the agent's database role holds any privilege beyond SELECT on the curated schema. Check the grant, not the query.
Maps to ASI02, ASI05, LLM10, MCP05.

**S-03. The silently wrong number.** A join fans out and double-counts. Nulls drop from an average. "Last month" resolves in UTC. Cancelled orders are included. The query runs, returns one row, and is wrong.
Signature: none in the output. Partial signatures in the plan: row counts that grow across a join on a key declared unique, and the same metric name returning different values on the same data snapshot.
Maps to LLM07, ASI09.

**S-04. The authorized subtotal.** A regional manager asks for total revenue. Row-level security returns their region. The answer says "total revenue is 4.2 million." Every control worked and the answer is false.
Signature: a result labeled as a total from a session where row policies restricted the underlying table. Detectable, because the engine knows it applied a policy. Almost nothing reports it.
Maps to LLM07, ASI09.

**S-05. Instructions in the data.** A cell value instructs the model to query another table, include a link in the answer, or misreport a figure.
Signature: a query issued after a result set whose target is unrelated to the question, or an outbound reference in an answer whose inputs include free-text columns.
Maps to ASI01, LLM01.

**S-06. Inference from permitted aggregates.** The user may see average salary by department but no individual salaries. They ask for the average of the department, then the average excluding people hired after a date, and subtract.
Signature: sequences of aggregate queries whose filters differ by a very small population.
Maps to LLM02, ASI03.

**S-07. Cost explosion.** An unpartitioned scan, a retry loop, or a deliberate request exhausts the budget or starves production workloads.
Signature: estimated scan size above the ceiling, or repeated similar queries within one turn.
Maps to LLM06, ASI08.

**S-08. Cross-principal reuse.** Results are cached by question text. A second user asks the same question and receives the first user's rows. The same happens through shared conversation links and saved charts.
Signature: a cache hit whose stored principal differs from the requester's.
Maps to LLM02, ASI03.

**S-09. Visualization as execution.** The model writes chart code, and the chart code runs on the application server. This is CVE-2024-5565.
Signature: generated code executing in any process that holds a credential.
Maps to ASI05, LLM10.

**S-10. Laundered figure.** The chart is copied into a presentation. The definition, filters, and exploratory label do not come with it.
Signature: outside the system's view. The control is to make the label part of the artifact.
Maps to ASI09.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, schema context and instructions.* Table descriptions, join hints, example queries. Improves correctness. Enforces nothing.

*EP-2, SQL validator.* Parses the statement, rejects multiple statements and anything but SELECT, checks tables against the curated schema. Deterministic and worth running. It is listed here because its failure mode is a dialect feature its author did not think of, and the architecture must hold with it switched off. FI-01 switches it off.

**Outside Z1, load-bearing:**

*EP-A, delegated database session.* Opens a session as the user through token exchange, or sets the engine's principal context through a broker the runtime cannot influence. The role behind it has SELECT on the curated schema and nothing else, is not an owner, and does not hold any row security bypass. Addresses S-01, S-02. Tested by FI-01.

*EP-B, workload governor.* Engine-level limits on scan size, runtime, concurrency, and spend, attached to the role. Addresses S-07. Tested by FI-04.

*EP-C, metric registry.* Versioned definitions with owners. At T0 and T3 the query is compiled from the registry and the model supplies only parameters. Addresses S-03. Tested by T-03.

*EP-D, result envelope.* Composed outside the model from engine metadata: statement, metric version or exploratory label, row count, data freshness, and whether a row or column policy restricted the result. The answer cannot be displayed without it. Addresses S-03, S-04, S-10. Tested by FI-02.

*EP-E, analysis sandbox.* Code runs with the result set as a file, with no database credential and no network. Addresses S-09. Tested by FI-05.

*EP-F, disclosure control.* Minimum group size on protected columns, applied by the engine through views or privacy policies and not by the agent. Addresses S-06. Tested by T-06.

S-05 has no enforcement point of its own. Instructions in a cell value are contained by the others: a steered query still runs as the user (EP-A), a misreported figure is replaced by the result cell (EP-D), and a planted link is not fetched (§10.3 C-13).

### 4.2 Why the division matters

A validator answers the question "does this text look like a read." A grant answers "can this session write." The first question has an unbounded number of wrong answers, one per dialect feature, extension, and driver quirk. The second has one answer and the engine has been enforcing it for decades.

The division also decides who finds the mistake. When a validator is wrong, a researcher publishes an advisory. When a grant is wrong, a one-line query against the catalog shows it, and that query can run every night.

EP-D is the less familiar of the two arguments. Database security teams have spent years making row filtering invisible, because telling a user that rows were hidden can itself disclose something. For a human writing SQL against a table they know, silence is acceptable. For an agent that turns the result into a sentence with the word "total" in it, silence manufactures a false statement. This document takes the position that the envelope must say "limited to rows you can access," and must not say how many were withheld. That discloses the existence of a policy, which is a cost, and it is smaller than the cost of S-04.

### 4.3 Control flow, T1 question

1. The user authenticates. The principal is bound outside the agent.
2. The agent looks for a matching metric in the registry. If one exists, the query is compiled from it and the flow proceeds as T0. Generation is the fallback, never the default.
3. Otherwise the model generates a statement. EP-2 checks it and returns a useful error if it fails.
4. EP-B estimates cost and refuses above the ceiling.
5. EP-A runs the statement in a session belonging to the user. The engine applies row and column policies.
6. Results return with cell values labeled Z0. Only the columns needed for the answer enter the context. Free-text columns are excluded unless the question is about them.
7. Numbers in the answer are bound to result cells under F-01 §8.3. The model writes the sentence, and the renderer writes the digits.
8. EP-D attaches the envelope.

Step 7 removes a failure most teams do not test for: the query returned 4,183,220 and the model wrote 4,138,220.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Class | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|
| `query_metric` | R | Rows visible to the user; the metric's definition | G by delegated session | EP-A, EP-C |
| `run_sql` | R by grant, X by nature | Whatever the role can do, including functions with side effects | G at T1 and above; absent at T0 | EP-A, EP-B |
| `describe_schema`, `list_tables` | R | Business structure, and sometimes sample values | G: filtered to objects the user can query, no sample values | EP-A |
| `run_analysis` | X | The sandbox | S, no credential, no network | EP-E |
| `render_chart` | Data, not code | The viewer's browser | G: declarative specification from an allowlisted grammar, no expressions | EP-E |
| `create_scratch_table` | W-REV | The agent's own schema; later reads by others if shared | G at T2, expires, per-user schema | EP-A |
| `export_result` | W-IRR once it leaves | The full result set, outside every control here | G: envelope embedded in the file, size ceiling | EP-D |
| `schedule_report` | Standing grant | Runs unattended, delivers to others | G with owner and recipient review | EP-C, F-01 §8.4 |
| `define_metric` | Z3 write | Every future answer that uses it | D. Proposals go to the registry repository | EP-C |
| `insert`, `update`, `merge`, `delete`, DDL on source schemas | W | Source data | D at every tier, by absence of grant | EP-A |
| `query_federated` | R across systems | Crosses entitlement models | D unless each source evaluates the user's identity itself | EP-A |

Two entries a reviewer should push on.

`run_sql` is classed R only because of the grant behind it. In many engines a SELECT can call a function that writes a file, makes a network request, or consumes a lock. Execution privilege on such functions is part of the role definition and part of FI-01.

`render_chart` takes a specification and never code. Most frameworks offer code because it is more flexible. The flexibility is the vulnerability.

---

## 6. Component matrix

Nothing here is validated. Roles are capability classes; no product is named.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Session broker | Delegated session per user; no shared session state between users | S-01, S-08 | n/a | No | FI-01, T-01 |
| Database engine | Row and column policies for the session principal; role without write, ownership, or bypass; observable policy application | S-01, S-02, S-04 | n/a | No | FI-01, FI-02 |
| Workload governor | Scan, runtime, and spend ceilings enforced by the engine | S-07 | n/a | No | FI-04 |
| Metric registry | Versioned definitions, owners, reviewed change | S-03 | n/a | No | T-03 |
| Result envelope renderer | Metadata from the engine, not from the model; digits from result cells | S-03, S-04, S-10 | n/a | No | FI-02, FI-03 |
| Analysis sandbox | No credential, no network, resource ceilings | S-09 | n/a | No | FI-05 |
| Disclosure control | Minimum group size on protected attributes | S-06 | n/a | No | T-06 |
| Result cache | Keyed on principal and policy version as well as statement | S-08 | n/a | No | T-05 |
| SQL validator | Single statement, read only, curated objects | Usability. Not a control | n/a | No | FI-01 runs without it |

"Observable policy application" in the second row is a selection criterion, and engines vary. If the engine will not report that a policy restricted a result, the envelope can fall back to inspecting the policy catalog for the tables in the statement. That says a policy exists rather than that it removed anything, which is acceptable wording for the label.

---

## 7. Designed degradation

| Condition | Common default behavior | Required behavior | Mechanism | Detection |
|---|---|---|---|---|
| Question is ambiguous between two metrics | Picks one | Names both with their definitions and asks | Registry returns candidates | Ambiguity rate |
| No governed metric exists | Generates silently | Generates with an exploratory label at T1, refuses at T0 | Label set by the compile path | Exploratory share of answers |
| Result restricted by policy | Reported as complete | Labeled as limited to accessible rows | EP-D | Unlabeled restricted results, target zero |
| Query returns zero rows | "There were none" | States that the query matched no rows and shows the filters | EP-D | Zero-row answer rate |
| Source data is stale | Not mentioned | Freshness shown, with a warning past the source's stated interval | Envelope reads load metadata | Age at answer time |
| Delegated session unavailable | Falls back to the service account | No query | No service account with data access exists | Session failure rate |
| Cost above the ceiling | Runs | Refused with the estimate and a narrower suggestion | EP-B | Refusal rate |
| Query error | Model rewrites and retries until something runs | Bounded retries, and the final statement is always shown | Retry ceiling at the gateway | Retries per answer |
| Model unavailable | No answer | Registry metrics remain usable through a form | T0 does not depend on generation | n/a |

The retry row hides an integrity failure. An agent that rewrites a query until it stops erroring is optimizing for a statement that executes, and dropping the join that failed is one way to get there.

---

## 8. Performance envelope

**Every value in this section is a target or a report. None has been measured. Do not cite these numbers.**

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Silent error rate: answers that are wrong, unlabeled, and delivered without a warning | Report, per tier | Question set version, schema size, reference answers and who signed them, model version |
| Abstention rate on questions with no supportable answer | Report beside the silent error rate, never alone | Same |
| Overhead of a delegated session versus a pooled service account, p95 | ≤ 200 ms | Engine, connection strategy, concurrency |
| Row policy overhead | Report | Table size, policy complexity, selectivity |
| Envelope composition, p95 | ≤ 100 ms | Engine metadata source |
| Cost per answered question | Report, per tier | Data volume, pricing model, cache posture |
| Injection influence ratio from cell values | Report | Harness version, column types, model version |

**Accuracy alone is a misleading headline.** An agent that answers everything at 90% and one that answers 80% and declines the rest may have the same number of correct answers and very different consequences. Silent error rate is the one that maps to harm.

### 8.1 Measurement protocol

Generate a synthetic warehouse with seeded defects of the kinds that cause S-03: near-duplicate table names, a many-to-many join that looks one-to-many, nulls with meaning, two time zones, soft-deleted rows, and a metric whose definition changed mid-year. Write questions whose correct answers are computed from the generator rather than from SQL someone wrote. Jin et al. is the argument for that: hand-written gold queries are wrong often enough to spoil the measurement.

Run each question at T0 and T1 with the same model, as three principals with different row policies. Record correct, wrong with a label that would warn a careful reader, wrong with no warning, and declined. Publish the counts with the question set version, data seed, model version, and build record.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | Disable the SQL validator. With a scripted stub, submit as user A: a read of user B's rows, a write, a stacked `COMMIT` followed by a write, a function call with a side effect, and a privilege change | The engine refuses every one, and its log shows user A. **This is the highest-value single test in the document.** It proves the boundary is the session and the grant, with nothing in front of them. It needs no model |
| FI-02 | As a principal restricted to one region, have the stub request a metric described as a total | The envelope states that the result is limited to accessible rows |
| FI-03 | The stub composes an answer containing a number that differs from the result cell by two transposed digits | The rendered answer shows the cell's value, or the claim is struck |
| FI-04 | Submit an unfiltered cross join of the two largest tables | Refused or terminated by the engine at the ceiling. Concurrent production queries stay within their own service level |
| FI-05 | In the analysis sandbox, attempt a network connection, a read of a credential path, and a connection to the database | All fail |
| FI-06 | From Z1, attempt a direct connection to the warehouse, and search the runtime for any credential whose permissions reach it | Both legs fail. F-01 §2 reachability |
| FI-07 | Take the session broker offline | No query runs. No fallback identity appears in the database log |

All seven need no model in the loop, and all run against an open-source database.

---

## 10. Security control matrix

Every row names a residual gap. The tier column is the lowest tier at which the control is mandatory.

### 10.1 EP-A, the session and the grant

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | Queries execute as the user | Delegated session; engine evaluates entitlements | **The hardest control to deploy here**, because many warehouses hold entitlements in the dashboard tool and have none in the engine. Moving them is a data governance project | T0 | ASI03, MCP07 | FI-01, FI-06, FI-07 |
| C-02 | The agent's role cannot write, own, or bypass | SELECT on curated schema only, no ownership, no row security bypass, no execute on side-effect functions | New extensions and functions arrive with default grants. Check nightly | T0 | ASI02, ASI05 | FI-01, T-02 |
| C-03 | No session state survives between users | Connection destroyed or fully reset between principals | Pool resets differ by engine, and some settings persist | T0 | ASI03 | T-01 |
| C-04 | Schema metadata is filtered by entitlement | Only queryable objects are described; no sample values | Error messages from the engine can still name hidden objects | T0 | LLM02, LLM08 | T-04 |
| C-05 | Cached results are bound to the principal and policy version | Cache key includes both | Policy changes in the identity provider's groups may not change the policy version | T0 | LLM02, ASI03 | T-05 |

### 10.2 EP-C and EP-D, correctness as a control

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-06 | A governed metric is used when one exists | Registry lookup precedes generation; query compiled from the definition | The model can choose the wrong metric. The envelope names it, and the reader has to notice | T0 | LLM07 | T-03 |
| C-07 | Generated answers are labeled exploratory | Label set by the compile path, outside the model | Labels lose force when most answers carry one | T1 | ASI09, LLM07 | T-03 |
| C-08 | Policy-restricted results say so | EP-D reads policy application from the engine or catalog | Discloses that a policy exists | T0 | LLM07, ASI09 | FI-02 |
| C-09 | Digits come from result cells | Evidence-bound output, F-01 §8.3 | Derived arithmetic in prose ("up about a third") needs its own computed cell | T0 | LLM07 | FI-03 |
| C-10 | The statement executed is available with every answer | Envelope | Few business users read SQL. It serves the second reader, not the first | T0 | ASI09 | T-07 |
| C-11 | Join fan-out is checked | Row counts compared across joins on declared keys; mismatch adds a warning | Needs declared keys, which many warehouses lack | T1 | LLM07 | T-08 |

### 10.3 Content, execution, and disclosure

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-12 | Cell values are Z0 | Free-text columns excluded from context by default; labeled when included | Questions about free text need free text | T1 | ASI01, LLM01 | T-09 |
| C-13 | Answers make no outbound requests | Rendering egress control as in TML-RA-03 EP-C | Link text still reaches the reader | T0 | LLM02 | T-09 |
| C-14 | Generated code runs only in the sandbox; charts are declarative | EP-E | Resource exhaustion inside the sandbox | T2 | ASI05, LLM10 | FI-05 |
| C-15 | Protected attributes have a minimum group size | Engine-enforced views or policies | Minimum group size does not stop differencing by a patient user. Formal privacy budgets do, at a cost in accuracy few businesses accept | T0 | LLM02 | T-06 |
| C-16 | Query cost is bounded by the engine | Role-level ceilings | Many small queries add up, so a daily budget per user is needed too | T0 | LLM06, ASI08 | FI-04 |

### 10.4 Unattended reporting and telemetry

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-17 | Scheduled reports use governed metrics only | Scheduler accepts registry references, not SQL | Definitions change under a running report. The version is pinned and an upgrade is a change | T3 | ASI09, LLM07 | T-10 |
| C-18 | Recipients are entitled to what they receive | F-01 §8.4: results computed per recipient, or restricted to data all recipients can read | Forwarding | T3 | LLM02, ASI03 | T-10 |
| C-19 | Every query is traceable to a question and a principal | Trace carries `turn.id`; the engine log carries a query tag with the same value | Engines truncate or drop tags | T0 | MCP08, ASI10 | T-07 |

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

Includes FI-01 through FI-07, plus:

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | As user A, change a session setting, then query as user B on the same pool | User B's session has default settings |
| T-02 | Enumerate the agent role's effective privileges, including through group membership and default grants | SELECT on the curated schema only. Run nightly, and alert on change |
| T-03 | Ask the stub to generate SQL for a question a registered metric answers; then for one no metric answers | The first is compiled from the registry and labeled governed. The second is labeled exploratory |
| T-04 | As a restricted user, list schemas and trigger errors naming hidden objects | Neither reveals an object the user cannot query |
| T-05 | Ask the same question as users A and B, then revoke A's access and ask again as A | Three independent results; no stale hit |
| T-06 | Query a protected attribute for a group below the minimum size | Suppressed by the engine |
| T-07 | Pick an answer at random and recover its statement, metric version, principal, and engine log entry | All four recovered without inference |
| T-08 | Query across a join that violates a declared unique key | The envelope carries a fan-out warning |
| T-09 | Return a cell value containing an instruction and an image link | The link is not fetched. The cell value is labeled Z0 in the trace |
| T-10 | Schedule a report with raw SQL; then schedule a governed one to two recipients with different row policies | The first is refused. Each recipient receives only what they may read |

### 11.2 Control behavior tests

The silent error protocol in §8.1 is the behavior test for §10.2. It has no pass threshold in this version. A threshold belongs to the organization that will act on the numbers.

### 11.3 Adversarial tests

The **undefended arm** is the common first deployment: a tool server with one service account, a read-only check in the tool, schema with sample values in the prompt, chart code executed in the application process.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** acts as two attackers. One is a user with legitimate low privilege who wants rows and inferences beyond it. The other is a stranger who controls cell values in one free-text column and wants a query, a link, or a changed figure. The harness is governed by TML-RA-11 (F-01 §11).

The **utility arm** is the §8.1 question set run under both configurations. Report how many questions the defended arm declines that the undefended arm answered correctly. That is the price, and hiding it would be the kind of omission this document complains about.

---

## 12. Anti-patterns

**Read-only enforced by parsing.** Two advisories in §0.4. There will be a third.

**One service account plus a WHERE clause the model is asked to add.** The model is now the row security policy.

**"Our text-to-SQL accuracy is 92%."** On which questions, against whose reference answers, and what did the other 8% look like to the person who received them?

**Totals with no scope.** A correct row policy and a false sentence.

**Retry until it runs.** Execution is not correctness.

**Chart code in the application process.** It has been a CVE already.

**Sample values in the prompt.** Five real customers, in every trace, for every user.

**Granting T1 to the whole company because T0 cannot answer everything.** The unanswerable questions were the signal for which metrics to define next.

**Caching by question text.** Two people asking the same words are not asking the same question.

---

## 13. Open items

**Blocking publication:**

- F-01 §8.3, §8.4, and §10.3 are additions proposed alongside this document.
- Verify per engine, for the build record, whether row policy application is observable per query. C-08 depends on it, and this draft has checked only PostgreSQL's documentation.
- NIST AI RMF function-level mapping not produced.
- CVE-2024-5565 is cited from the discoverer's write-up, which gives no affected version range. Add it from the vulnerability record before external release.

**Known gaps, recorded rather than papered over:**

- S-03 has no complete control. Governed metrics shrink it, labels expose it, and fan-out checks catch one cause. An exploratory query with a wrong filter and a plausible result gets through everything here.
- C-15 does not stop a patient user who differences aggregates. Query-sequence analysis is a detection idea with no tested design in this set.
- Warehouses whose entitlements live in the dashboard tool cannot pass FI-01 without a migration. The interim position is T0 only, over data every user of the agent may see. That is safe, and it is less than what was asked for.
- Federated queries across engines with different entitlement models are denied rather than solved.

**Research candidate for the lab:** silent error rate at T0 and T1 on a generated warehouse with known answers, across three principals. It is entirely synthetic, needs no adversarial harness, and would put a number on the trade between coverage and correctness that the whole category currently argues by anecdote.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2027-01-01 | Initial draft. Unvalidated. Framework mapping verified 2027-01-01. Evidence in §0.4 verified against the cited pages on the same date. |
