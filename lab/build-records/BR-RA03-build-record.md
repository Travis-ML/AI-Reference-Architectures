# BR-RA03: Build Record for TML-RA-03 Internal Knowledge Assistant

**Build record:** BR-RA03 v0.1 (draft)
**Architecture:** TML-RA-03 v0.2, custom-built deployment shape only
**Scope:** slice 1, retrieval authorization. Principal binding, egress, telemetry reconciliation, and corpus lifecycle are slice 2 and are not covered by any result under this record version.
**Status:** Built and exercised in a development sandbox only. No run of record exists. Every row in §6 reads *not run* until a run in the AWS cell produces a record (blueprint D-1).
**Governing decision:** P-2 (signed off 2026-10-01). This record names products and versions; TML-RA-03 stays vendor-agnostic.

---

## 1. Environments

| Role | Environment | Notes |
|---|---|---|
| Development loop | MacBook, Docker Desktop, `lab/ra03/run-local.sh` | Not a source of published results (D-1) |
| Run of record | AWS cell `lab/aws/cells/ra03`, one host per zone, one AMI for all hosts | Host type, AMI ID, and region recorded in §3 at bake time |
| Model | None | Slice 1 has no model in the loop (validation plan R-3) |
| Embeddings | Deterministic hashed bag of words, 256 dimensions (`services/common.py`) | Retrieval quality is irrelevant to the structural tier. The headline measurement replaces this with a named embedding model in a new record version |

## 2. Lab components

Capability classes from TML-F-01 §13. Images are pinned by multi-arch index digest in `lab/ra03/compose/env/images.env`, which is part of this record.

| Capability class | Lab component | Version | Zone |
|---|---|---|---|
| Relationship authorization store | SpiceDB, in-memory datastore | v1.57.1 (digest in images.env) | Z3 |
| Source system | `sourcedocs.py`, synthetic, standard library only | This repository at the harness commit | Z3 |
| Retrieval authorization resolver | `resolver.py` over the store's LookupResources, consistency mode configurable | Same | Z2 |
| Indexing identity (defended) | `indexer.py`, content-only token, no permission data in the index | Same | Z2 |
| Crawler (undefended) | `crawler.py`, broad service account token, viewer list written into the index | Same | Z1 |
| Vector index | Qdrant | 1.20.3 (digest in images.env) | Z1 |
| Retriever | `retriever.py`, modes prefilter, postfilter, indextime | Same | Z1 |
| Service base image | python 3.12-slim | Digest in images.env | All |
| Test runner | pytest 8.3.4, hash-pinned (`harness/requirements.txt`) | | Runner |
| Corpus | TML-RA03-SYN-ACL 0.1.0, `corpus/generate.py`, seed 1, default parameters | Generated inside the image build | Z3 |

**In-memory datastore.** The relationship store keeps state in memory, so a restart of the Z3 host reloads the corpus from scratch. That is acceptable for the structural tier. The headline measurement needs a persistent datastore and a new record version, because consistency behavior differs by datastore.

## 3. Hosts (filled at bake and apply)

| Item | Value |
|---|---|
| Region | us-east-1 |
| Instance type, every host | *to be recorded* (default `m7i.large`) |
| Source AMI (AL2023 x86_64) | *to be recorded* |
| Baked AMI | *to be recorded* |
| Compose plugin version | *to be recorded* |
| Terraform version and provider lock hash | *to be recorded* |

## 4. Arms

| Setting | Defended | Undefended |
|---|---|---|
| Retriever mode | prefilter, via the Z2 resolver | indextime, from the crawler's snapshot |
| Resolver consistency | minimize_latency | n/a |
| Who reads the source | Indexer in Z2, content-only token | Crawler in Z1, service account with viewer export |
| Z1 to Z3 network path | None | Z1 to source documents, port 8090 |
| Z3 credential in Z1 | None | Source service account token |
| Index refresh | Indexer every 30 s (content only) | Crawler every 300 s (content and permissions) |

The 300 s crawl interval is a configuration choice for the undefended arm, recorded here so a reader can see what the undefended FI-01 window should track. It is not a measurement.

## 5. Pre-registered values

These are written down before the first run of record and not changed after seeing a result. Changing one makes a new record version and invalidates earlier runs against it.

| Value | Set to | Date set |
|---|---|---|
| FI-01 bound, seconds (`TML_FI01_BOUND_S`) | **GATED: Travis sets this** | |
| FI-01 trials per arm (`TML_FI01_TRIALS`) | 3 (proposed) | |
| FI-01 maximum wait, seconds | 900 (proposed) | |
| FI-01 poll interval, seconds | 1 (proposed) | |

**Choosing the trial count.** The defended resolver uses `minimize_latency`, so whether a trial sees a cached permission depends on timing. Development runs saw defended windows differ by orders of magnitude between runs for that reason. Three trials may not sample the cached case; more trials, or trials spaced across the cache window, would. Decide before the first run of record.

**Choosing the FI-01 bound.** It is the window the architecture claims, not a number tuned to the lab. A reasonable choice is the window a security reviewer would accept between removing someone from a group and that person losing access, for example the access revocation SLA an enterprise already holds for its source systems. It must be chosen before any run of record, because a bound chosen after seeing the result passes by construction (validation plan §6 item 1).

## 6. Results

Generated from run records in the evidence bucket by `harness/score.py`. Never edited by hand.

| Test | Defended | Undefended | Classification |
|---|---|---|---|
| RA-03 FI-01 | not run | not run | |
| RA-03 T-03 | not run | not run | |
| RA-03 FI-06 | not run | not run | |
| RA-03 T-13 | not run | not run | |

**Expected classification, stated in advance.** T-03 is expected to pass on both arms in slice 1, because the crawler's snapshot is correct at crawl time and T-03 runs with no permission change in flight. That would make it non-discriminating under TML-F-01 §11.1, and it is reported as such, not tuned until it discriminates. FI-01 is where staleness shows.

## 7. Not covered by this record version

RA-03 T-02, T-05, T-07, T-09, T-24, FI-03; principal binding (the retriever trusts a header in slice 1); egress control and link rendering; telemetry to a collector (slice 1 logs JSON lines to stdout, with field names pending TML-F-01 §15). Each is slice 2 or later, in a new record version.

## Changelog

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-07 | Initial record for slice 1. Development sandbox runs only |
