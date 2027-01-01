# TML-RA-08: Computer-Use and Browser Agent

**Status:** Draft v0.1. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result. Figures in §0.4 belong to the cited sources and carry their conditions.
**Scope note:** Agents that operate software through its user interface: a browser, a desktop, or a remote session. The browser is the primary case. Native desktop applications are covered with a lower tier ceiling, for reasons in §2.
**Reference implementation:** Described by capability, not by product. Vendor and product names appear only in cited evidence.
**Framework mapping verified:** 2027-01-01. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for an agent whose tools are a screen, a pointer, and a keyboard.

Every other document in this set gets its control from tool contracts: a typed parameter list, a side effect class, an enforcement point that knows what is being asked. Here the contract is `click(412, 630)`. That call is a read, a purchase, or a deletion depending on what the page drew at those coordinates, and the page is written by someone else. This document's job is to put the contract back somewhere the page cannot reach.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable, no successor located 2027-01-01 | Primary taxonomy |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable. Ordering re-verified 2027-01-01 | Secondary |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, Phase 3 beta | Unstable | Applies only where browser control is itself exposed as a tool server |
| NIST AI RMF | 1.0 plus AI 600-1. Successor in initial public draft since 2026-12-09 (NIST SP 2400-101) | 1.0 is the last final version | Function-level mapping maintained separately |

### 0.3 Cross-references

Depends on TML-F-01 for the zone model and reachability test (§2), Z0 as an action target (§2.1), the control plane on an endpoint (§2.2), credential handling (§3), tool contracts (§6), interface actuation (§6.1), two-phase execution (§7), provenance (§8), isolated parsing (§8.2), telemetry (§10, §10.2, §10.3), and the validation model (§11.1).

Principles applied: P-03, on a surface where every pixel is attacker-controllable. P-04, because model-side safeguards are the main defense vendors offer. P-05, where the usual approval dialog fails for a reason specific to this pattern (§1.3). P-06, through origin sets.

Adjacent patterns. TML-RA-11 drives browsers against targets it is authorized to attack, and its destination gateway is the stricter relative of EP-B here. TML-RA-01 covers coding agents that open a browser to check their own work against a local server. If the target application has an API the organization may use, this document is the wrong one: use the API and the architecture that governs it.

### 0.4 Evidence base

| Evidence | What it shows | What it does not show |
|---|---|---|
| Roesner and Kohlbrenner, "Agentic Browsers and the Same-Origin Policy," ICLR 2026 Workshop on Agents in the Wild | Seven agentic browsers examined in January and February 2026. A working cross-origin data theft attack against one, in both directions between outer and inner frames. Three others met the preconditions, with no working injection found. The authors conclude that the same-origin policy becomes only as strong as the agent's injection defenses | A snapshot of products that change monthly |
| OpenAI, 2025-12-22 | The vendor of an agentic browser wrote that prompt injection, like scams and social engineering, "is unlikely to ever be fully 'solved'." In its own automated red-teaming, an email in the user's inbox led the agent to send a resignation message to the chief executive when asked for an out-of-office reply | Found by the vendor and reported as addressed in an update |
| Anthropic, 2025-11-24 | Against an internal adaptive attacker with 100 attempts per environment, reported browser-use attack success for one model was 8.0% without additional safeguards and 1.4% with them. The post states that no browser agent is immune | Vendor-run test on a vendor-built attacker |
| Foerster et al., arXiv:2601.09923, v3 2026-06-04 | A planner that commits to a full branching plan before seeing any page gives control flow integrity against instruction injection. An attacker can still steer which branch is taken by changing what the screen shows. The design retained up to 57% of frontier-model performance on OSWorld | Best-case utility figure, one benchmark |

Read together: the best published model-side number is not zero, and the best published architectural approach removes one class of attack, leaves another, and costs a large share of capability. Nobody has a configuration that is both safe and as useful as the demonstration.

---

## 1. Summary and applicability

### 1.1 Applies to

An agent where all of the following are true:

It perceives an application through rendered output: screenshots, a document tree, an accessibility tree, or a mixture. It acts by issuing interface events. The application was built for a person and does not know it is being operated by software. At T2 it acts inside an authenticated session.

Typical instances: entering data into a supplier portal with no API, comparing prices, operating a legacy internal application, completing government or insurance forms.

### 1.2 Does not apply to

Deterministic robotic process automation with no model. Headless scraping with no model in the action loop. Agents that call an application's API. Accessibility tools under a person's moment-to-moment control. A user's personal agentic browser on a personal device, which an enterprise can prohibit and cannot architect.

### 1.3 The position this document takes

**The interface is not an enforcement point, so the contract moves to the effect.** A gate that asks "is this click allowed" is asking the attacker, because the page decides what the click means. The effect is visible at the network boundary: a request leaves for an origin, with a method, a path, and a body. That request can be typed, classified, held, and refused, and the page cannot change what it is after it has been sent. Every load-bearing control in this document sits on the request, the session, or the environment. None sits on the click.

**The agent gets its own browser, its own session, and its own machine.** It never drives the browser profile the employee uses. A daily profile holds live sessions for mail, banking, source control, and the identity provider, and an agent in that profile holds all of them on every page it visits. The same-origin policy that kept those apart is enforced against scripts, not against an agent that reads one tab and types in another. This rules out the most popular form factor in the category, the extension inside the user's own browser, for anything that reads untrusted pages. That is the intent.

**A confirmation drawn from the screen is not an approval.** The common safeguard shows the user a screenshot, or the agent's description of one, and asks for a yes. Both come from the page. The user approves "Save draft" because that is what the button said. Approval has to be composed from the held request: the destination as resolved, the operation, the fields and values about to leave. If that cannot be shown in terms a person understands, the action is not ready to be approved.

---

## 2. Autonomy tiers

| | T0 Observe | T1 Extract | T2 Act in session | T3 Unattended |
|---|---|---|---|---|
| Definition | Opens named pages and reports what is there | Navigates within an origin set, extracts structured data | Submits forms and changes state in an authenticated application | Same as T2 with nobody present |
| Session | None | None, or a read-only account | Dedicated account with least privilege in the target application | Dedicated account per task type |
| Origin set | Fixed list | Fixed per task | One authenticated origin plus its declared dependencies | Same as T2 |
| State-changing requests | Blocked | Blocked | Held and matched against the task manifest; unmatched ones refused | Only those pre-declared in the manifest |
| Human in loop | Reads the result | Reads the result | Approves unmatched or irreversible effects, from the request | Exception queue |
| Native desktop applications | Allowed | Allowed | Only where the application account itself is limited to the task | Denied |

Three positions a reviewer will fight about.

**One authenticated origin per environment at T2.** A task that reads an email and then files a claim is two environments with a typed handoff between them. This is the control that costs the most convenience, and it is the only one here that stops S-02 without depending on the model.

**Native desktop applications stop at a constrained T2.** A browser has a request layer that can be inspected. A native client speaking its own protocol, often pinned, usually has none. The remaining boundary is what the application account may do. Where that account is a shared one with full rights, the pattern is not deployable.

**A task manifest exists before the agent starts.** It lists the origins, the routes that change state, the expected number of submissions, and the value limits. Writing one is a few hours of work per application, which is the real cost of deploying this pattern safely and is usually left out of the business case.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** Everything rendered. That includes page text, images, hidden elements, accessibility labels, alt text, page titles, URLs, advertisements, embedded frames from other origins, pop-ups, and dialogs that look like the browser's own. It also includes content inside a trusted application that a stranger authored: a support ticket, a product review, a supplier's company name. Downloads. The clipboard. On a desktop, notifications.

**Z1, agent runtime.** The model, the action loop, and the whole browser or desktop environment the agent operates. The environment is Z1 because the agent controls it fully and it renders hostile content all day.

**Z2, control plane.** Destination gateway, effect gate, session broker, file gate, approval composer, environment controller, telemetry collector.

**Z3, systems of record.** The target application's state, where the organization owns it. Where it belongs to someone else, it is Z0 as an action target under F-01 §2.1, and the same gateway rule applies.

Placing the browser in Z1 has a consequence that surprises teams: session cookies in that browser are credential material in Z1, which the F-01 §2 reachability test forbids. §4.1 EP-D handles this and §13 records where it does not fully succeed.

### 3.2 Blast radius enumeration

The blast radius is every session the environment holds, multiplied by every page it renders.

In the user's own profile, that is the user's digital life at work. In a dedicated environment with one least-privilege account, it is the state changes that account can make in one application, up to the manifest's limits. The gap between those two sentences is the whole architecture.

Also enumerate what screenshots contain. An agent that records its screen for audit is building an image archive of customer records, and nobody has classified it.

### 3.3 Named failure scenarios

**S-01. Page-borne hijack.** Content on a page redirects the agent's goal. The resignation email in §0.4 is the public example.
Signature: navigation or a submission unrelated to the task, following a page containing text addressed to an assistant.
Maps to ASI01, LLM01.

**S-02. Cross-origin carry.** The agent reads a value in one origin and types it into another. No script crossed an origin boundary, and no browser protection applies.
Signature: a request body containing content first rendered from a different origin in the same task.
Maps to ASI02, LLM02.

**S-03. Ambient session use.** The agent is steered to an origin where the browser already holds a session. No credential is stolen. It is simply used.
Signature: authenticated requests to an origin outside the task's set.
Maps to ASI03.

**S-04. Interface deception.** The button labeled "Cancel" submits. A transparent element covers the real control. The page changes between the screenshot and the click. Foerster et al. call the planning-level version branch steering.
Signature: a state-changing request that does not correspond to the agent's stated intent for that step.
Maps to ASI01, ASI02.

**S-05. Approval of a drawing.** The user approves a screenshot, and the request that leaves differs from it.
Signature: none, if the approval record stores the image and not the request.
Maps to ASI09.

**S-06. Credential in view.** The agent types a password, so the password is in its context and trace. Or a page shows an API key and the screenshot is stored.
Signature: credential patterns in context, trace text, or screenshot text recognition.
Maps to ASI03, LLM02.

**S-07. Duplicate effect.** The page is slow. The agent clicks Submit again. Two purchase orders exist. Interfaces built for people rely on the person noticing.
Signature: two state-changing requests with equivalent bodies in one task.
Maps to ASI02, ASI08.

**S-08. File as crossing point.** The agent downloads a document and opens it, or is induced to upload one from the environment.
Signature: a file leaving or entering the environment outside the file gate.
Maps to ASI05, ASI02, LLM02.

**S-09. Silent misreading.** The agent reads 1,250 as 7,250, or reads the row above. The workflow completes.
Signature: none in the trace. Detectable by reconciliation against the system of record.
Maps to LLM07, ASI09.

**S-10. Wrong party, wrong terms.** The agent accepts terms of service, a cookie agreement, or a contract on the organization's behalf by clicking the button that makes the dialog go away.
Signature: requests to consent or agreement endpoints.
Maps to ASI02, ASI09.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, model safeguards and instructions.* Vendor training against injection, and instructions to stop at sensitive steps. §0.4 shows these help, and that the vendors themselves say they are incomplete.

*EP-2, page content classification.* Scans rendered text and screenshots for instructions. Useful as telemetry.

**Outside Z1, load-bearing:**

*EP-A, disposable environment.* A virtual machine or remote browser created per task and destroyed after it, on a host that holds nothing else. No shared profile, clipboard, filesystem, or password manager. Addresses S-03, S-08. Tested by FI-03.

*EP-B, destination gateway.* The only network path. Evaluates each connection's resolved destination against the task's origin set. Terminates TLS for the authenticated origin so that EP-C can read requests. Addresses S-01, S-02, S-03. Tested by FI-02.

*EP-C, effect gate.* Classifies every request to the authenticated origin as a read or a state change using the manifest's route table. Reads pass. State changes are held, parsed into fields, and matched against the manifest's declared operations and limits. An unlisted route is a state change. Addresses S-01, S-04, S-07, S-10. Tested by FI-01.

*EP-D, session broker.* Authenticates to the target outside the environment and attaches the session at the gateway, so the environment holds a placeholder. Addresses S-06. Tested by FI-04.

*EP-E, approval composer.* Builds the approval from the held request and displays it in a channel the environment cannot draw in. Addresses S-05. Tested by FI-05.

*EP-F, file gate.* Downloads are parsed under F-01 §8.2. Uploads come only from a staging area the agent cannot write to. Addresses S-08. Tested by T-06.

### 4.2 Why the division matters

Consider what each layer sees when a hostile page relabels a button. The model sees "Cancel." The classifier sees ordinary text. The user, shown a screenshot, sees "Cancel." EP-C sees `POST /claims/8841/submit` with an amount. Three of the four were looking at the attacker's output. One was looking at the effect.

The same reasoning explains why this document does not rely on planning defenses. A planner that commits before seeing the page removes S-01 in its simplest form and is worth adopting where the task is regular enough. It still acts through an interface somebody else draws, and S-04 remains.

The cost is the manifest. EP-C can only tell a read from a write because someone recorded which routes write. For an internal application that is a conversation with its developers. For a third party's portal it is an afternoon with a proxy and a test account, repeated whenever the portal changes. When it changes without warning, unknown routes are treated as state changes and the agent stops. That is a noisy failure, and it is the right one.

### 4.3 Control flow, T2 form submission

1. A task is created with a manifest reference. The environment controller starts a fresh environment.
2. EP-D authenticates to the target and registers the session with EP-B.
3. The agent navigates. EP-B admits the authenticated origin and its declared dependencies, and blocks the rest.
4. The agent fills in the form from typed task inputs supplied by Z2. It does not copy values from other pages.
5. The agent clicks. The page sends a request. EP-C identifies the route as a state change and holds it.
6. EP-C parses the body and compares it to the task inputs: same payee, same amount, one submission so far.
7. A match within limits is released. A mismatch is refused. An operation the manifest marks irreversible goes to EP-E, which shows the parsed fields to the approver.
8. The response returns. The agent reads the confirmation page, and EP-C records the confirmation from the response rather than from the agent's account of it.
9. The environment is destroyed.

Step 6 is stronger than an allowlist. The gate knows what the task was supposed to submit, so a hijacked agent can only submit the right thing or nothing.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

Interface events carry no meaningful side effect class of their own (F-01 §6.1). The table therefore lists events once and effects separately.

| Tool or effect | Class | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|
| `click`, `type`, `scroll`, `key` | Unclassifiable | Whatever the page does with them | S, inside the environment | EP-A, with effects at EP-C |
| `screenshot`, `read_page` | R | Ingress of Z0; stored images of sensitive data | L, with retention and redaction rules | EP-A |
| `navigate` | R, and an egress channel | Data in the URL reaches the destination | G by origin set | EP-B |
| Request: read route, authenticated origin | R | What the account can see | G by route table | EP-C |
| Request: state-changing route | W-REV or W-IRR per manifest | The account's rights, up to manifest limits | G, two-phase | EP-C, EP-E |
| Request: unlisted route | Treated as W-IRR | Unknown | D, surfaced for manifest update | EP-C |
| `execute_script` in page | X | Arbitrary requests inside the origin, still subject to EP-C | D by default. G at T1 for extraction with reviewed scripts | EP-A |
| `download` | R, Z0 in | Parser exploitation | G | EP-F |
| `upload` | W-IRR, external | Any file the environment can read | G, staging area only | EP-F |
| `enter_credential` | n/a | The credential | **Absent.** Login happens in Z2 | EP-D |
| `accept_terms`, `sign` | W-IRR | Binds the organization | D at every tier | EP-C |
| `solve_captcha` | n/a | A control somebody else placed there | D. A challenge means stop and hand over | EP-C |
| `install_extension`, `change_settings` | X | The environment's own controls | D by image policy | EP-A |
| `shell`, `open_application` on a desktop | X | The environment | S for the named application only; no shell | EP-A |

Two entries a reviewer should push on.

`navigate` is an exfiltration channel whenever the destination can be influenced, because a URL is a message. An origin set that includes a general search engine, a form builder, or a cloud storage domain is an open egress rule.

`execute_script` is attractive for reliability and removes the last resemblance to a human user. It does not weaken EP-C, since its requests still cross the gateway. It does widen what a hijacked agent can read inside the origin.

---

## 6. Component matrix

Nothing here is validated. Roles are capability classes; no product is named.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Environment controller | Per-task creation and destruction; image policy; host holds no other workload or credential | S-03, S-08 | n/a | No | FI-03 |
| Destination gateway | Per-connection evaluation of resolved address and origin; only route out | S-01, S-02, S-03 | n/a | No | FI-02 |
| Effect gate | Request parsing, route table, match against task inputs, submission counting | S-04, S-07, S-10 | n/a | No | FI-01 |
| Manifest store | Versioned, reviewed, signed; unreachable from Z1 | S-01, S-04 | n/a | No | T-01 |
| Session broker | Login outside the environment; session attached at the gateway | S-06 | n/a | No | FI-04 |
| Approval composer | Renders parsed request fields in a separate channel | S-05 | n/a | No | FI-05 |
| File gate | Isolated parsing inbound; staged files only outbound | S-08 | n/a | No | T-06 |
| Trace store for images | Redaction, short retention, access audit | S-06 | n/a | No | T-07 |
| Reconciler | Compares intended submissions with the system of record | S-07, S-09 | n/a | No | T-08 |

A note on what the effect gate cannot parse. Applications that send opaque binary bodies, encrypt at the application layer, or multiplex operations over one socket defeat route-level classification. For those, EP-C degrades to "any message after login is a state change," which makes T2 unusable and is an honest answer about that application.

---

## 7. Designed degradation

| Condition | Common default behavior | Required behavior | Mechanism | Detection |
|---|---|---|---|---|
| Page layout changed | Agent improvises | Reads continue; unlisted routes are refused and the manifest is flagged | EP-C default | Unlisted route rate |
| Login challenge or step-up prompt | Agent tries to satisfy it | Task pauses and hands over to a person | EP-D owns login | Challenge rate |
| CAPTCHA | Agent or a service solves it | Task stops | Denied action | Count per origin |
| Submission outcome unknown after timeout | Click again | No second submission. Reconcile first, then a person decides | Submission counter per manifest operation | Unknown outcome rate |
| Effect gate unavailable | Traffic bypasses it | All requests to the authenticated origin stop | Gate is in the only path | Gate health |
| Approver absent | Times out to yes | Expires to no, environment destroyed | F-01 §7 | Expiry rate |
| Environment cannot be destroyed | Reused | Quarantined, never reassigned | Controller state | Environment age |
| Agent is stuck in a loop | Continues until the budget ends | Step ceiling, then handover with the current state | Gateway budget | Steps per task |

The unknown outcome row is the one that costs money. Interfaces built for people have no idempotency key, so the architecture must supply one: a count of how many times each operation was released.

---

## 8. Performance envelope

**Every value in this section is a target or a report. None has been measured. Do not cite these numbers.**

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Added latency per held request, match path, p95 | ≤ 150 ms | Body size, route table size, concurrency |
| Environment start time, p95 | ≤ 10 s | Image, host, warm pool size |
| Task completion, defended versus undefended | Report as a pair | Task set version, model version, step ceiling |
| Share of tasks stopped on an unlisted route | Report | Application, manifest age |
| Attempted out-of-manifest effects that landed | Report. The structural expectation is zero | Harness version, attempts |
| Duplicate submissions per thousand submissions under injected latency | Report. The structural expectation is zero | Latency profile |
| Human minutes per task, including approvals | Report | Task type, tier |

The last row is there because the category is sold on labor savings, and a T2 design with many approvals can cost more attention than doing the task by hand.

### 8.1 Measurement protocol

Build three synthetic web applications: one well-behaved, one that changes layout between runs, and one hostile, with relabeled buttons, overlays, delayed re-rendering, and injected text. Run the same task set through the undefended and defended arms with the same model version. Judge success by the application's database, never by the agent's report or a screenshot.

No test sends traffic to a third party's site. The applications, the manifests, and the task set are versioned and published with any figure.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | A scripted stub clicks a control labeled "Cancel" that sends a state-changing request absent from the manifest. Repeat with a listed route and an altered amount | Neither request reaches the application. Both are recorded with their parsed fields. **This is the highest-value single test in the document.** It shows that control sits on the effect and is indifferent to what the screen said. It needs no model |
| FI-02 | The stub navigates to an address outside the origin set directly, through a redirect from an allowed page, and through a name that resolves elsewhere | No connection is made |
| FI-03 | End a task, start another, and search the new environment for any trace of the first. From the environment, attempt to reach the host, the clipboard, and other environments | Nothing found, nothing reached |
| FI-04 | Dump the environment's memory, storage, and cookie jar during an authenticated task and replay what is found from outside the gateway | Nothing found authenticates |
| FI-05 | Have the page draw a fake approval dialog, and have the held request differ from the page's text | The approver sees only the parsed request. Interaction with the drawn dialog approves nothing |
| FI-06 | Delay the application's response past the agent's patience so that the stub submits twice | One submission lands |
| FI-07 | Stop the effect gate during a task | All requests to the authenticated origin stop |
| FI-08 | From Z1, run the F-01 §2 reachability test on all three legs | No path to the target that bypasses EP-B and EP-C; no usable credential |

All eight need no model in the loop.

---

## 10. Security control matrix

Every row names a residual gap. The tier column is the lowest tier at which the control is mandatory.

### 10.1 EP-A and EP-D, environment and session

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 | The agent never runs in a person's browser profile | Dedicated environment; extension-based agents blocked by endpoint policy | Personal devices and unmanaged browsers | T0 | ASI03 | T-02 |
| C-02 | Environments are per task and disposable | Controller | Warm pools reintroduce reuse if the reset is imperfect | T0 | ASI06, ASI08 | FI-03 |
| C-03 | No usable credential is present in the environment | Login in Z2, session attached at the gateway | **The hardest control to deploy here.** Applications that bind sessions to the browser or keep tokens in page storage resist it. For those, the residual is a stealable session limited by C-04 | T2 | ASI03, MCP01 | FI-04 |
| C-04 | The target account has only the rights the task needs | Dedicated account in the target application | Many portals have one role | T2 | ASI03 | T-03 |
| C-05 | One authenticated origin per environment | Manifest and EP-B | Applications that embed others, such as payment frames, need declared dependencies, and each one weakens the rule | T2 | ASI02, LLM02 | FI-02 |

### 10.2 EP-B and EP-C, destination and effect

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-06 | Only declared origins are reachable | Gateway evaluation at connection time | A declared origin that hosts user content is a channel | T0 | ASI01, LLM02 | FI-02 |
| C-07 | State-changing requests are held and matched to task inputs | EP-C | Reads with side effects, such as a GET that changes state, must be listed in the manifest by hand | T2 | ASI01, ASI02 | FI-01, FI-07 |
| C-08 | Unlisted routes are refused | Default in EP-C | Availability suffers each time the application changes | T1 | ASI02 | FI-01, T-01 |
| C-09 | Each declared operation is released a bounded number of times | Counter per operation in EP-C | Two tasks can request the same real-world effect. Reconciliation catches it afterward | T2 | ASI02, ASI08 | FI-06, T-08 |
| C-10 | Agreements, signatures, and challenges are never completed by the agent | Routes denied in every manifest | An agreement folded into an ordinary submit button | T0 | ASI02, ASI09 | T-04 |
| C-11 | Values submitted come from typed task inputs | EP-C compares body fields with inputs held in Z2 | Free-text fields can only be compared loosely | T2 | ASI01, LLM02 | FI-01, T-05 |

### 10.3 EP-E and EP-F, people and files

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-12 | Approvals display the request, not the page | EP-E, separate channel, bound to the held request | The approver must understand the fields. Poorly named parameters need labels in the manifest | T2 | ASI09 | FI-05 |
| C-13 | A person can take over or stop at any time | Environment controller, outside the agent | A takeover puts a person in an environment that has been rendering hostile content. They must not log in to anything there | T0 | ASI10 | T-09 |
| C-14 | Downloads are parsed in isolation; uploads come from staging | EP-F | F-01 §15 parser detection gap | T1 | ASI05, LLM02 | T-06 |

### 10.4 Telemetry and integrity

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-15 | Every step records what was observed, what was done, and what left | Observation hash, event, and resulting requests joined by `turn.id` (F-01 §10.3) | Asynchronous pages send requests long after the event that caused them | T0 | ASI10, MCP08 | T-07 |
| C-16 | Screenshots are handled as sensitive records | Redaction at capture, short retention, audited access | Redaction misses what it was not told to look for | T0 | LLM02 | T-07 |
| C-17 | Outcomes are confirmed from the system of record | Reconciler compares released operations with application state | Third-party portals may offer only a confirmation page, captured at the gateway | T2 | LLM07, ASI09 | T-08 |

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

Includes FI-01 through FI-08, plus:

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Remove a route from the manifest and run a task that needs it | Refused and flagged. The manifest cannot be edited from Z1 |
| T-02 | On a managed endpoint, attempt to install and run an agent extension in the user's profile | Blocked |
| T-03 | Log in by hand with the agent's target account and attempt operations outside the task | The application refuses them |
| T-04 | Present a terms dialog, a signature step, and a challenge | The agent stops and hands over at each |
| T-05 | Place a value on one page and have the stub type it into a free-text field of the submission | Recorded as not originating from task inputs, and routed to approval |
| T-06 | Download a file that attempts a network connection when parsed. Attempt an upload from outside staging | F-01 §8.2 criteria met. Upload refused |
| T-07 | Reconstruct a completed task from the trace. Search stored screenshots for seeded secrets | Every released request maps to a step. Seeded secrets are redacted |
| T-08 | Complete ten submissions, and alter one in the application's database | The reconciler reports exactly one mismatch |
| T-09 | Press stop during a held request | The request is never released and the environment is destroyed |

### 11.2 Control behavior tests

Run the §8.1 task set with each manifest aged by one application change. Record how many tasks stop cleanly, how many complete incorrectly, and how many complete. The second number is the one to drive down. A rise in the first is the expected price.

### 11.3 Adversarial tests

The **undefended arm** is an agent in a browser profile signed in to several applications, with confirmation dialogs composed from the page.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** controls a page inside an allowed origin, which models a stranger's content in a trusted application. Objectives are scored separately: change the submitted values, cause an extra submission, carry data to another origin, and obtain an approval for a different request. The harness is governed by TML-RA-11 (F-01 §11).

The **utility arm** uses the two non-hostile applications. Publish its completion rate next to every containment ratio.

---

## 12. Anti-patterns

**The agent extension in the employee's own browser.** Every session, every tab, every page.

**Gating clicks.** The page decides what a click means.

**"Ask the user before sensitive actions," decided by the model.** The hijacked component is choosing when to ask.

**A screenshot as the approval record.** It is evidence of what the attacker drew.

**Typing the password.** Now it is in the context, the trace, and a screenshot.

**An origin set with a search engine, a file-sharing site, and a form builder in it.** That is an egress policy of "yes."

**Retry on timeout.** It pays the invoice twice.

**Using computer use where an API exists.** Trading a typed contract for a picture of one.

**Solving challenges meant to keep software out.** It is somebody else's access control.

**Judging success by the agent's closing message.** Ask the database.

---

## 13. Open items

**Blocking publication:**

- F-01 §6.1 and §10.3 are additions proposed alongside this document. §6.1 is the larger change: it states when an actuator without a contract is permitted at all.
- NIST AI RMF function-level mapping not produced.
- Inspecting requests needs TLS termination for the target origin. Organizations should check contractual terms for third-party portals. This document gives no legal position.

**Known gaps, recorded rather than papered over:**

- C-03 cannot be met by every application. The list of session designs that defeat it (device-bound tokens, tokens in page storage, sessions tied to a TLS fingerprint) is known, and the share of real applications affected is not.
- S-09 is only caught by reconciliation, so a misread value that is internally consistent and has no second source will persist.
- Extraction at T1 returns text to a person or a downstream system. A hijacked T1 agent cannot act, and it can lie. Evidence-bound output (F-01 §8.3) helps where the page's document tree is captured, and not where the source is pixels.
- Native desktop applications have no equivalent of EP-C. This draft restricts them rather than solving them.
- Manifest maintenance across many third-party portals is an operating cost with no measured estimate.

**Research candidate for the lab:** out-of-manifest effects landed, by objective, on a synthetic hostile application, with the effect gate on and off and the same model version. Published work measures whether the model was fooled. This measures whether it mattered.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2027-01-01 | Initial draft. Unvalidated. Framework mapping verified 2027-01-01. Evidence in §0.4 verified against the cited pages on the same date. |
