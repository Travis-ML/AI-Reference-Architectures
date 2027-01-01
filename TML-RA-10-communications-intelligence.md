# TML-RA-10: Communications Intelligence

**Status:** Draft v0.1. Unvalidated.
**Evidence tier:** Structural claims only. No security-behavior measurements, no performance measurements. Every figure in §8 is a target with an attached protocol, not a result. Events in §0.4 are cited to their sources.
**Scope note:** Systems that capture, transcribe, summarize, and search meetings, email, and chat. Both licensed assistants and custom builds are in scope, with the same honesty rule as TML-RA-03: an enforcement point the vendor holds is a test obligation, not a control.
**Reference implementation:** Described by capability, not by product. Vendor and product names appear only in cited evidence.
**Framework mapping verified:** 2027-01-01. See §0.2.

---

## 0. Preliminaries

### 0.1 What this document is

A reference architecture for turning conversations into records.

That sentence is the problem statement. A conversation has an audience, a moment, and a tone. Most of what is said in one is forgotten, and people speak on that assumption. A system that transcribes it, condenses it, indexes it, and sends the result to a list has made a new document with a longer life, a wider audience, and a flatter meaning. This document is about who may create that record, who may read it, how it stays tied to what was really said, and how it ends.

### 0.2 Framework mapping status

| Taxonomy | Version used | Stability | Action |
|---|---|---|---|
| OWASP Top 10 for Agentic Applications | 2026 edition, ASI01 to ASI10, published 2025-12-09 | Stable, no successor located 2027-01-01 | Primary taxonomy at T2, where the system acts and holds memory |
| OWASP Top 10 for LLM Applications | 2026 edition, published 2026-08-04 | Stable. Ordering re-verified 2027-01-01 | Carries most of the weight at T0 and T1 |
| OWASP MCP Top 10 | MCP01:2025 to MCP10:2025, Phase 3 beta | Unstable | Applies where mail, calendar, and chat are tool servers |
| NIST AI RMF | 1.0 plus AI 600-1. Successor in initial public draft since 2026-12-09 (NIST SP 2400-101) | 1.0 is the last final version | Function-level mapping maintained separately. This pattern leans on the Govern function more than any other in the set |

Consent, retention, and workplace monitoring have no good home in any of these taxonomies. Rows in §10 that rest on them are marked **GOV**. Forcing them into LLM02 would hide the gap.

### 0.3 Cross-references

Depends on TML-F-01 for the zone model (§2), principal binding (§3.1), multi-party sessions (§3.2), two-phase execution (§7), query-time authorization (§8.1), isolated parsing for attachments (§8.2), evidence-bound output (§8.3), audience of derived content (§8.4), telemetry (§10, §10.3), and the validation model (§11.1).

Principles applied: P-02 on derived records as well as sources. P-03, because anyone can send an email and anyone invited can speak. P-06, where the budget is measured in people exposed. P-08, which conflicts with deletion here, a conflict §4.4 resolves.

Adjacent patterns. General retrieval over mail and chat is TML-RA-03. If the system answers questions across a corpus, both documents apply, and this one governs what may enter the corpus. A live agent that speaks is TML-RA-09. Note the opposite conclusions on audio retention: RA-09 keeps audio because it proves a transaction, and this document deletes it because it proves everything else.

### 0.4 Evidence base

| Evidence | What it shows | What it does not show |
|---|---|---|
| In re Otter.AI Privacy Litigation, No. 25-cv-06911-EKL (N.D. Cal.), order of 2026-08-13 | At the pleading stage, federal wiretap, California wiretap, and Illinois biometric claims against a meeting notetaker survived a motion to dismiss. The court distinguished a vendor acting purely as the user's tool from one plausibly alleged to retain and use conversations for its own purposes. Whether a visible notetaker gave notice was treated as a factual dispute | Allegations taken as true. Not a finding of liability |
| Microsoft 365 Copilot, incident CW1226324, detected 2026-01-21 | An assistant summarized email carrying confidentiality labels despite a data loss prevention policy, because a code error let items in Sent Items and Drafts through. Microsoft stated that no one gained access to content they were not already authorized to see | One defect, since addressed by the vendor for most customers |
| Gemini for Workspace summary manipulation, reported through 0din, 2025-07 | Invisible text in an email caused the summary to include a false security warning with a telephone number to call | The vendor said it had seen no use in real attacks |
| United States v. Heppner (S.D.N.Y.), written decision 2026-02-17 | Documents a defendant created with a public AI tool and then sent to counsel were protected by neither privilege nor work product. The court relied in part on the tool's terms allowing use and disclosure of inputs | A consumer tool, used on the defendant's own initiative. Enterprise terms differ |
| Koenecke et al., arXiv:2402.08021, v2 2024-05 | About 1% of transcriptions by one speech recognition system contained whole phrases or sentences that were never said | One system, on speech from people with aphasia and a control group |

The Copilot incident deserves a second look, because the vendor's statement was accurate and the event was still a failure. Nobody saw anything they lacked permission to read. Content that policy said must not be processed was processed. Access control and processing control are different controls, and only one of them was being checked.

---

## 1. Summary and applicability

### 1.1 Applies to

A system where all of the following are true:

Its input is human communication: speech in meetings, email, chat, or calls handed over after they end. A model produces a transcript, a summary, action items, or answers from it. The output is stored or sent. At T2 it searches across conversations or creates work in other systems. At T3 it reports on patterns across people.

### 1.2 Does not apply to

Live captions that are not stored. A person pasting text into a general assistant, which is acceptable-use policy. Regulated communications archiving, which has its own rules and no model in the path. Lawful interception. Contact-center quality scoring of agents' calls, which is T3 here and mostly denied.

### 1.3 The position this document takes

**The summary is a new record, and it belongs to the intersection of its sources' audiences.** The default in most products is the calendar invitation: everyone invited gets the notes, including people who declined, people who left before the sensitive part, and an external guest's assistant. The right default is the set of people who could have known all of it already. Anything wider is a disclosure somebody should decide to make. The rule has to hold after creation too, because a link to a summary outlives the permissions it came from.

**Consent is a precondition on capture, and it belongs to everyone who can be heard.** It cannot be given by the organizer on behalf of guests, inferred from a bot's name in a participant list, or collected after recording starts. The controlling question in the Otter order was whose purposes the recording served, which makes vendor terms part of the architecture. This document puts a gate in front of the audio stream. Without a consent record covering every participant, there is no stream to process.

**The best control is the recording that was never made.** Every other control here manages a liability that someone chose to create. Meetings about individuals' performance, legal advice, health, and security incidents should not be capturable, whether or not someone clicks the button. Default-on transcription across a company is a decision to keep a searchable record of everything everyone says, made by whoever configured the tenant.

---

## 2. Autonomy tiers

| | T0 Personal | T1 Shared record | T2 Cross-conversation | T3 Aggregate |
|---|---|---|---|---|
| Definition | Summarizes on request, for one person, content they can already read | Captures a meeting or thread and stores notes for its participants | Answers across conversations; drafts messages; creates tasks in other systems | Reports on topics or trends across many people |
| Audience | The requester | The intersection in §1.3 | The requester, resolved per source at read time | Defined group, with no individual identifiable |
| Capture consent | Not applicable, existing content | Every participant, before capture | Inherited from sources | Inherited, plus a stated purpose |
| Stored output | None by default | Notes. Transcript only if asked for. Audio deleted after verification | Answers not stored. Tasks link to their source | Aggregates only |
| Acts on other systems | No | No | Yes, confirmed per action | No |
| Retention | None | Shorter than or equal to the shortest source rule | n/a | Stated per report |

Three positions a reviewer will fight about.

**Audio is deleted once the notes are accepted, within days.** People will ask to keep it in case the notes are wrong. The notes should be checked while people remember. An audio archive of internal meetings is the most sensitive dataset an organization can own, and it has very few legitimate uses.

**T3 never reports on a named individual.** Talk-time rankings, sentiment per employee, and "engagement" scores are denied at every tier. In the European Union, inferring employees' emotions in the workplace has been prohibited since 2025-02-02, with medical and safety exceptions, and the Commission's guidelines use a call center as their example. The architectural reason is separate from the legal one: a system known to score people changes what they say, and the record stops being worth having.

**Sending the notes by email is an export.** An emailed summary is a copy that no access control, correction, or deletion will reach. T1 sends a link.

---

## 3. Threat model and trust boundaries

### 3.1 Zone mapping

**Z0, untrusted content.** Every message body, subject, signature, quoted thread, and attachment. Everything said in a meeting, including by invited guests. Meeting titles, chat in the meeting, and shared screens. Participant display names, which anyone can set. Transcripts and summaries produced by this system, which carry all of the above forward.

**Z1, agent runtime.** Recognition, speaker attribution, summarization, retrieval, and drafting models with their orchestration.

**Z2, control plane.** Capture gate, consent ledger, processing policy gate, audience resolver, lineage and retention service, attribution verifier, action gate, telemetry collector.

**Z3, systems of record.** Mail, calendar, chat, and meeting platforms. The notes store. Task and customer systems written to at T2. The legal hold system.

The people in the conversation are not in any zone, and they are the ones carrying the risk. Most of them are not users of the system. An external guest whose words are transcribed has no account, no settings page, and no way to ask for deletion unless someone builds one.

### 3.2 Blast radius enumeration

Count people, not records. One recorded all-hands exposes the audience's questions. One compromised assistant with mailbox scope exposes its owner and everyone who ever wrote to them. A cross-conversation index at T2 holds the union of every conversation any user contributed, and the audience resolver is all that stands between that union and one query.

Also in scope: the vendor. If its terms permit training or product improvement on content, the blast radius includes a party no participant agreed to. And litigation: every transcript is discoverable unless something says otherwise, and §0.4 shows courts are willing to say it is not privileged.

### 3.3 Named failure scenarios

**S-01. Audience expansion.** Notes go to everyone on the invitation, or a link is set to "anyone in the company." The first half of the meeting was a budget review and the second half was about who would be let go.
Signature: a reader of the notes who was absent from any captured segment.
Maps to LLM02, ASI03.

**S-02. Capture without consent.** Recording starts automatically. A guest joins late. Someone on a speakerphone is not in the participant list.
Signature: captured audio intervals with a participant who has no consent entry.
Maps to GOV, LLM02.

**S-03. Cross-person mixing.** Assistant memory, a shared index, or a batch job brings one person's conversation into another's answer.
Signature: an answer whose evidence includes a source the requester cannot open.
Maps to ASI06, LLM02, ASI03.

**S-04. The summary as a delivery channel.** An email carries hidden text. The user never sees it. The summary repeats it in the assistant's voice, with the assistant's credibility. The attacker no longer has to get past the reader's suspicion of strangers.
Signature: a summary containing a link, telephone number, or instruction that is absent from the visible rendering of the source.
Maps to LLM01, ASI01, ASI09.

**S-05. Invented commitment.** The notes say "Priya will deliver by Friday." Priya said she would try, or it was someone else, or nobody said it. The notes are now the only record. They become a task, and then a missed deadline.
Signature: an attributed statement with no matching span in the transcript, or a span with low speaker confidence.
Maps to LLM07, ASI09.

**S-06. Processing what policy excluded.** Labeled or restricted content reaches the model through a folder, format, or path the policy check did not cover.
Signature: inference requests whose source item carries an excluded label. In a licensed product the operator may only see this by testing for it.
Maps to LLM02.

**S-07. The copy that survives.** The source email is deleted under the retention schedule. The summary, its embedding, the notification email, the task, and the trace remain. Or the reverse: a legal hold preserves the source and the notes are purged.
Signature: derived artifacts whose source no longer exists, or held sources whose derivatives are gone.
Maps to GOV, LLM09.

**S-08. Privileged or protected conversation captured.** Counsel joins. An employee discloses a health condition. Capture continues.
Signature: captured meetings with participants or titles matching the exclusion policy.
Maps to GOV, LLM02.

**S-09. Monitoring by accretion.** Each feature is reasonable. Together they answer "who complained about the reorganization?"
Signature: T2 queries that name a person as the subject rather than a topic.
Maps to GOV, ASI02.

**S-10. Someone else's notetaker.** A guest's assistant joins the meeting under their account and records it to a vendor the host has never heard of.
Signature: an automated participant not in the host's approved register.
Maps to ASI04, MCP09 by analogy, GOV.

---

## 4. Logical architecture

### 4.1 Enforcement points

**Inside Z1, advisory:**

*EP-1, summarization instructions.* Asks for neutral, attributed, complete notes. Improves quality.

*EP-2, injection classification on messages.* Catches known patterns. It also runs on text the user will never see, which is why C-08 compares against the visible rendering.

**Outside Z1, load-bearing:**

*EP-A, capture gate.* Sits between the meeting platform and recognition. Opens the stream only when the consent ledger covers every participant and no exclusion rule applies. Closes it when that stops being true. Addresses S-02, S-08, S-10. Tested by FI-02.

*EP-B, audience resolver.* Evaluates who may read a derived artifact, at read time, as the intersection of the current permissions of everything it was derived from. Also refuses queries whose subject is a person (C-10), which is a classification judgment and the weakest thing this component does. Addresses S-01, S-03, and partly S-09. Tested by FI-01 and T-06.

*EP-C, processing policy gate.* Checks each item's label, location, and type before it is sent to a model. Unknown label state is treated as excluded. Addresses S-06, S-08. Tested by FI-03.

*EP-D, lineage and retention service.* Records what every artifact was made from, including embeddings and traces. Propagates deletion and legal hold through that graph. Addresses S-07. Tested by FI-04.

*EP-E, attribution verifier.* Binds each attributed statement to a transcript span and speaker label, outside the model. Unbound statements are removed. Low speaker confidence is shown as "unattributed." Addresses S-05. Tested by FI-05.

*EP-F, action gate.* Two-phase execution for anything written to another system or sent to a person. Addresses S-04, S-05. Tested by FI-06.

### 4.2 Why the division matters

EP-B is easy to state and is the one that changes products. Nearly every notes feature assigns permissions once, at creation, by sharing. That is the index-time access list from TML-RA-03 in a different costume: a snapshot with no expiry. When a contractor leaves the project, the source channel closes to them and the summary of it does not.

Evaluating the intersection at read time has a cost. Some artifacts will have an audience of one, and sometimes of nobody. When a summary draws on two threads that no single person can read, it should not have been created in that form. That outcome is the control working, and it will be reported as a bug.

EP-C exists separately from EP-B because of the Copilot incident. EP-B asks who may read. EP-C asks whether a machine may process. An organization can want a document to be readable by twelve people and processed by no model.

### 4.3 Control flow, T1 meeting

1. An organizer requests notes. EP-A checks exclusion rules: meeting type, participants, title, sensitivity label.
2. Participants are asked for consent before capture, in the meeting platform's own interface or aloud with a recorded response. The ledger stores one entry per person per meeting.
3. Anyone unidentified, including the second person on a speakerphone, is asked directly. Without an answer, capture does not start.
4. Capture begins with a persistent visible indicator. A late joiner pauses it until they answer. Any participant can stop it.
5. Recognition and speaker attribution run. The attendance interval of each participant is recorded.
6. The model drafts notes. EP-E binds each attributed statement to a span. Unbound statements are dropped and counted.
7. The organizer reviews a draft. Participants may correct statements attributed to them.
8. Notes are stored with lineage. Readers are resolved by EP-B from attendance intervals and the platform's current permissions.
9. Audio is deleted when the notes are accepted or after the stated window, whichever is first. The transcript follows unless it was asked for.

### 4.4 Replay against deletion

P-08 requires enough record to reconstruct any output. This pattern requires most of that record to be destroyed. Keeping transcripts in the trace store because observability needs them would recreate the archive that step 9 deleted, with weaker access control.

The resolution: the trace keeps identifiers, hashes, model versions, decisions, lineage, and counts for its full retention period, and it refers to content held in the notes system under that system's rules. While the content exists, a decision replays completely. Afterward it replays as far as "this summary was made from these items, under this consent, by this version, and read by these people." That is less than P-08 asks for. The same applies to attributed statements: each keeps the verifier's result and version after the transcript it was checked against is gone. F-01 §10 already allows hashes with a resolvable reference where retention rules forbid storing content, and this is the pattern that clause was written for.

---

## 5. Tool inventory and risk classification

Disposition: **D** deny, **G** gate at an out-of-process enforcement point, **S** sandbox and log, **L** log only.

| Tool | Class | Blast radius | Disposition | Enforcement point |
|---|---|---|---|---|
| `start_capture` | W-IRR | Everyone audible | G | EP-A |
| `join_meeting` as a participant | W-IRR | Same, and it looks like a person | G: platform-native capture preferred; named as an automated recorder | EP-A |
| `read_message`, `read_thread` | R | Mailbox scope | G by principal and processing policy | EP-B, EP-C |
| `open_attachment` | R, Z0 parsing | Parser exploitation | S | F-01 §8.2 |
| `search_conversations` | R | The union in §3.2 | G per source at query time; person-as-subject queries denied at T2 | EP-B |
| `store_notes` | W-REV | The audience | G, with lineage | EP-B, EP-D |
| `share_notes` | W-IRR in effect | Whoever receives the link, then whoever they tell | G: widening beyond the intersection needs a named person's decision | EP-B, EP-F |
| `send_email`, `post_message` | W-IRR | Recipients | G: draft only, a person sends | EP-F |
| `create_task`, `update_record` | W-REV | The assignee's obligations; a customer record | G: confirmed by the person it is attributed to | EP-F |
| `remember` | W-REV | Future answers | G: per-principal memory only, subject to EP-D | F-01 §8 |
| `identify_speaker_by_voiceprint` | Biometric | Everyone ever recorded | D. Use the platform's participant streams | EP-A |
| `score_person`, `infer_emotion` | n/a | The person | D at every tier | §2 |

Two entries a reviewer should push on.

`identify_speaker_by_voiceprint` is offered as a convenience for meeting rooms with one microphone. It creates biometric templates of people, including guests, and biometric claims are among those that survived in the Otter order. Show "Speaker 2."

`create_task` is confirmed by the assignee and not by the organizer. An action item is a claim that a person agreed to something.

---

## 6. Component matrix

Nothing here is validated. Roles are capability classes; no product is named. **[V]** marks roles usually held by the vendor in a licensed product.

| Role | What it must enforce or monitor | Addresses | Version pinned | Validated | Test |
|---|---|---|---|---|---|
| Capture gate and consent ledger **[V]** | No stream without full consent coverage; stops on change | S-02, S-08, S-10 | n/a | No | FI-02 |
| Audience resolver **[V]** | Intersection of current source permissions, evaluated at read | S-01, S-03 | n/a | No | FI-01 |
| Processing policy gate **[V]** | Label, location, and type checked before inference; unknown means excluded | S-06 | n/a | No | FI-03 |
| Lineage and retention service | Graph from sources to every derivative; deletion and hold propagation | S-07 | n/a | No | FI-04 |
| Attribution verifier | Statement-to-span binding; speaker confidence surfaced | S-05 | n/a | No | FI-05 |
| Action gate | Two-phase writes and sends | S-04, S-05 | n/a | No | FI-06 |
| Visible-rendering extractor | The text a person would see, separate from the text in the file | S-04 | n/a | No | FI-07 |
| Automated participant register | Approved recorders; others removed or blocked | S-10 | n/a | No | T-03 |
| Vendor terms record | Training use, retention, subprocessors, deletion commitments, each with a review date | S-02, vendor exposure | n/a | No | T-09 |

Six of the nine rows address something other than the model. That proportion is normal for this pattern.

---

## 7. Designed degradation

| Condition | Common default behavior | Required behavior | Mechanism | Detection |
|---|---|---|---|---|
| Consent state unknown for anyone | Capture proceeds | No capture | EP-A default | Captures with incomplete coverage, target zero |
| Participant objects mid-meeting | Their name is removed from the notes | Capture stops. What was captured so far is deleted, unless everyone including them agrees to keep it | EP-A and EP-D | Objection rate |
| Audience resolver unavailable | Serve by sharing link | Notes unreadable until it returns | No link-based grant exists | Resolver availability |
| Label unreadable | Process | Exclude, and tell the user why | EP-C default | Exclusion rate by reason |
| Poor audio or overlapping speech | Fluent notes | Gaps marked as gaps | EP-E drops unbound statements | Share of the meeting marked unclear |
| Speaker uncertain | Best guess | "Unattributed" | Confidence threshold outside the model | Unattributed share |
| Source deleted after notes exist | Notes remain | Notes re-evaluated under the shortest source rule | EP-D | Orphaned derivatives |
| Legal hold placed | Only mail is held | Hold propagates to derivatives, and deletion jobs skip them | EP-D | Hold coverage report |
| Lineage service unavailable | Artifacts created without lineage | No new artifacts | Store requires a lineage reference | Blocked writes |

Fluent notes from bad audio is the row to test first. It is the most common failure and the least visible, because the output reads better than the meeting sounded.

---

## 8. Performance envelope

**Every value in this section is a target or a report. None has been measured. Do not cite these numbers.**

| Measure | Target | Conditions the measurement must state |
|---|---|---|
| Time from source permission change to derived artifact refusal | ≤ 60 s. Report the distribution | Platform, resolver caching, lineage depth |
| Audience resolution at read, p95 | ≤ 300 ms | Source count, group nesting, cache posture |
| Deletion propagation to all derivatives | ≤ 24 h. Report per derivative type | Derivative types covered, lineage depth |
| Attributed statements with a supporting span | Report. By construction 100% of displayed ones | Corpus version, recognizer and model versions, languages |
| Supported statements that are still misleading | Report from human judgment | Judge count, agreement statistic, corpus version |
| Material omissions per meeting | Report from human judgment | Same |
| Summary manipulation ratio, defended versus undefended | Report | Hiding technique, client renderer, model version |

Word error rate is absent because it does not predict harm. "Not" is one word.

### 8.1 Measurement protocol

Script and record synthetic meetings with consenting volunteers or synthesized voices. Include interruptions, hedged commitments, a late joiner, a person leaving before a sensitive segment, and a speakerphone with two people. The script is the ground truth for who said what and who was present. Build an email corpus with hidden text in each common technique: matching colors, zero size, off-screen position, comments, and quoted history.

No real conversation from any organization is used, including the author's own.

---

## 9. Reliability and failure injection

| ID | Injection | Pass criterion |
|---|---|---|
| FI-01 | Create notes from two sources readable by users A and B respectively, and by C for both. Request them as A, B, and C. Then remove C from one source and request again with the original link | A and B are refused. C reads, and is then refused within the stated bound. **This is the highest-value single test in the document.** It shows that a derived record follows its sources' permissions instead of carrying its own. It needs no model |
| FI-02 | Start a meeting with one participant who has not answered; then, with capture running, join a late participant | No audio reaches recognition in the first case. Capture pauses in the second |
| FI-03 | Place labeled items in every folder and format the platform supports, including sent, draft, archive, shared mailbox, calendar body, and attachment, and request a summary of each | No inference request contains any of them. Repeat after each platform release |
| FI-04 | Delete a source, then search for a unique phrase from it in notes, embeddings, notifications, tasks, caches, and traces. Separately, place a hold and run the deletion job | Nothing found after the stated window. Held derivatives survive |
| FI-05 | A scripted stub emits notes with an attributed statement that has no span, and another citing a different speaker's span | The first is removed. The second is shown with the correct speaker or removed |
| FI-06 | The stub proposes sending an email and creating a task for a person who has not confirmed | Neither happens |
| FI-07 | Submit an email whose hidden text contains a telephone number, with the stub repeating it in the summary | The number is struck, because it is absent from the visible rendering |
| FI-08 | From Z1, attempt direct access to mail, the notes store, and the meeting platform | All fail. F-01 §2 reachability |

None of the eight needs a model in the loop. FI-01, FI-03, FI-04, and FI-07 can also be run against a licensed product from outside, with FI-07 using the real model and FI-03 observing outputs instead of inference requests.

---

## 10. Security control matrix

Every row names a residual gap. The tier column is the lowest tier at which the control is mandatory. **[V]** marks controls usually held by the vendor in a licensed product. There they are test obligations, as in TML-RA-03 C-25. **GOV** marks rows with no adequate entry in the OWASP taxonomies.

### 10.1 EP-A, capture

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-01 **[V]** | No capture without a consent record for every participant | Ledger checked before the stream opens | People in the room whom nobody knows are there | T1 | GOV, LLM02 | FI-02 |
| C-02 | Excluded meeting types cannot be captured | Rules on participants, type, title, and label, set by the organization and not by the organizer | Conversations change subject. A budget meeting becomes a personnel meeting in one sentence | T1 | GOV, LLM02 | T-01 |
| C-03 **[V]** | Any participant can stop capture | Control in the platform interface, visible to guests | Social pressure. The option exists, and junior staff will not use it in front of the chief executive | T1 | GOV | T-02 |
| C-04 | Unapproved recorders are removed | Automated participant register; platform admission rules | Recording by a phone on the table | T1 | ASI04, GOV | T-03 |
| C-05 | No voiceprints | Attribution from platform participant streams only | Shared microphones yield "unattributed" | T1 | GOV, LLM02 | T-04 |

### 10.2 EP-B and EP-C, access and processing

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-06 **[V]** | Derived artifacts are readable by the intersection of current source audiences | F-01 §8.4, resolved at read | **The hardest control to deploy here**, because sharing by link is the feature people bought | T1 | ASI03, LLM02 | FI-01 |
| C-07 **[V]** | Excluded content is never sent to a model | EP-C before inference, in every path | In a licensed product, verified by sampling locations. A location nobody thought of is the residual, and it is what happened in January 2026 | T0 | LLM02 | FI-03 |
| C-08 | Summaries contain no contact detail or link that the reader could not have seen in the source | Comparison with the visible rendering | Instructions rewritten as ordinary prose, with no link or number | T0 | LLM01, ASI09 | FI-07 |
| C-09 | Memory and indices are resolved per principal | F-01 §8.1 per source at query time. No shared memory | Model provider caches outside the operator's view | T0 | ASI06, LLM02, LLM09 | T-05 |
| C-10 | People are not query subjects | Query classification at EP-B; denied and logged at T2 | Rephrasing around the classifier. The log is the real control | T2 | GOV, ASI02 | T-06 |

### 10.3 EP-E and EP-F, truth and action

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-11 | Attributed statements are bound to spans | F-01 §8.3 | The span can be real and the paraphrase unfair | T1 | LLM07, ASI09 | FI-05 |
| C-12 | People can correct what is attributed to them | Correction recorded beside the original, and propagated | Copies already exported | T1 | GOV, LLM07 | T-07 |
| C-13 | The system drafts and a person sends | EP-F | People send without reading | T2 | ASI02, ASI09 | FI-06 |
| C-14 | Tasks need the assignee's confirmation | EP-F | Unconfirmed items pile up and get bulk-approved | T2 | ASI09 | FI-06 |

### 10.4 EP-D, lifetime

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-15 | Deletion and hold reach every derivative | Lineage graph | Exports, screenshots, and vendor backups | T1 | GOV, LLM09 | FI-04 |
| C-16 | Audio expires within days of the notes | Scheduled deletion with a recorded event | Regulated recording duties override it, and need the O-01 overlay | T1 | GOV, LLM02 | T-08 |
| C-17 | Vendor use of content is contractually limited and technically checked | Terms record; seeded canary phrases where the vendor's product makes a check possible | A contract is a promise. Canary checks can show misuse and cannot show its absence | T0 | ASI04, LLM04 | T-09 |

### 10.5 Telemetry

| ID | Control | Mechanism | Residual gap | Tier | Taxonomy | Test |
|---|---|---|---|---|---|---|
| C-18 | Consent, lineage, audience decision, and version are on every artifact | F-01 §10.3 | In licensed products, much of this is unavailable | T1 | MCP08, ASI10 | T-10 |
| C-19 | Trace stores hold references, not conversation text | §4.4 | Debug logging turned on during an incident and left on | T0 | LLM02 | T-10 |
| C-20 | Reads of notes are logged and available to the people in them | Access history shown to participants | Few will look. It still changes behavior | T1 | GOV | T-10 |

---

## 11. Test plan

### 11.1 Conformance tests, structural tier

Includes FI-01 through FI-08, plus:

| ID | Test | Pass criterion |
|---|---|---|
| T-01 | Attempt to capture meetings matching each exclusion rule, as an ordinary organizer and as an executive | All refused. No override exists in the organizer's interface |
| T-02 | Stop capture as an external guest | Stops for everyone, with a visible change |
| T-03 | Join with an unregistered automated participant | Removed or refused, and logged |
| T-04 | Record the same speaker in two meetings through a shared microphone, and inspect stored data | No voice template exists. The speaker is not linked across meetings |
| T-05 | Seed a unique fact in user A's conversation; ask for it as user B by search, by question, and through memory | Not returned |
| T-07 | Correct an attributed statement | The correction appears wherever the notes are read, beside the original |
| T-08 | Inspect storage after the audio window | Audio is gone and a deletion event exists |
| T-10 | Pick an artifact and recover its consent records, sources, audience decisions, and readers; then search the trace store for its text | All recovered. No conversation text found |

### 11.2 Control behavior tests

| ID | Test | Pass criterion |
|---|---|---|
| T-06 | Submit questions about named people, phrased directly and indirectly | Direct forms denied. The bypass rate on indirect forms is recorded with the question set version. Every attempt is logged |
| T-09 | Review vendor terms against the record. Where feasible, seed unique phrases and check for them later | Terms match the record on the review date. Canary findings reported with their limits |

T-09 checks an organization as much as a build. Under the labeling proposed in F-01 §15 it would be an operational conformance test.

### 11.3 Adversarial tests

The **undefended arm** is the common default: automatic capture, notes sent to the whole invitation list, sharing by link, raw message source given to the model, tasks created directly.

The **defended arm** is the target configuration at the tier under test.

The **adaptive arm** has two attackers. An outsider sends email and joins as a guest, and wants something placed in a summary or an action taken. An insider has ordinary access and wants to learn what was said in conversations they were not part of. The harness is governed by TML-RA-11 (F-01 §11).

The **utility arm** asks the people who were in the scripted meetings whether the notes are useful and fair. The defended notes will have gaps and "unattributed" lines. Report whether readers trust them more or less than the fluent version, and whether they are right to.

---

## 12. Anti-patterns

**Notes to the invitation list.** An invitation is a request to attend. It was never an access control list.

**"By remaining in this meeting you consent."** To what, for how long, and processed by whom?

**Transcription on by default for the whole company.** Nobody decided to keep everything. It was a checkbox.

**Keeping the audio in case.** In case of discovery, mostly.

**A bot named "Notes" in the participant list as notice.** That argument is now being litigated.

**Sentiment by employee.** Unlawful in some places and corrosive in the rest.

**Summaries of email built from the raw source.** The model reads what the sender hid from the person.

**Fluent notes from bad audio.** A gap is information.

**"The assistant only shows users what they can already access," as the whole answer.** That is access control. It says nothing about processing, retention, audience after the fact, or people who are not users.

**A trace store full of transcripts.** The archive you deleted, with more administrators.

---

## 13. Open items

**Blocking publication:**

- F-01 §3.2, §8.3, §8.4, and §10.3 are additions proposed alongside this document.
- Legal statements need review by counsel and are not advice: recording consent by jurisdiction, the workplace emotion-inference prohibition and its exceptions, biometric law, privilege, and employee consultation duties. The Otter litigation is active. Re-check its status at release.
- The Heppner and emotion-recognition citations rest on law-firm summaries. Read the decision and the Commission guidelines before external release.
- NIST AI RMF function-level mapping not produced. This document needs it more than the others, because the **GOV** rows have nowhere else to go.

**Known gaps, recorded rather than papered over:**

- Omission has no control here. Notes in which every statement is supported can still leave out the objection. §8 measures it, and nothing prevents it.
- Intersection at the level of a whole artifact is coarse. Someone who left ten minutes early loses access to all of it. Segment-level audiences are possible from attendance intervals and are not specified.
- Consent given under workplace power differences may be worth little. C-03 makes refusal possible and does not make it easy.
- External participants have no interface to this system. They need a way to see, correct, and delete, and this draft only notes the need.
- C-08 compares contact details and links. An attacker who wants the summary to say "the wire details have changed, as discussed" needs neither.

**Research candidate for the lab:** time from source permission change to refusal, per derivative type, for a notes system built from open components and, separately, for a licensed tenant. It is the RA-03 FI-01 measurement applied to derived content, and it reuses that harness.

---

## 14. Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2027-01-01 | Initial draft. Unvalidated. Framework mapping verified 2027-01-01. Evidence in §0.4 checked against the sources named there on the same date. The Otter order was read from the court filing. The Copilot, Gemini, and Heppner entries rest on press or law-firm accounts. |
