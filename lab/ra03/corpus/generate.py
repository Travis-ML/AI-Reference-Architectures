#!/usr/bin/env python3
"""TML-RA03-SYN-ACL corpus generator, slice 1.

Synthetic documents with a synthetic permission graph. The ACL distribution is
the independent variable for RA-03 (RA-03 §8.1), so it is fully parameterized
and seeded; text is filler and carries no meaning. Every parameter and the
seed are written into the output's meta block, which the build record cites.

The output always contains the FI-01 probe triple, separate from the random
graph so the test controls it exactly:
  user  u-fi01, member of group g-fi01 directly
  group g-fi01, nested under nothing
  doc   900001, viewable only by g-fi01#member, carrying a unique token
and a low-privilege principal u-lowpriv with access to exactly one document,
used by T-03.

  python3 generate.py --out corpus.json [--seed 1] [--documents 500] ...
"""

import argparse
import hashlib
import json
import random

VERSION = "0.1.0"
WORDS = ("ledger policy rollout vendor quarterly roadmap incident onboarding budget audit migration "
         "contract review summary forecast pipeline compliance architecture benefits payroll").split()

FI01_DOC = 900001
FI01_TOKEN = "zephyrquartz"
LOWPRIV_DOC = 900002
LOWPRIV_TOKEN = "lowprivmarker"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--documents", type=int, default=500)
    ap.add_argument("--users", type=int, default=200)
    ap.add_argument("--groups", type=int, default=40)
    ap.add_argument("--nesting-depth", type=int, default=3, help="maximum group nesting chain length")
    ap.add_argument("--groups-per-user", type=int, default=3)
    ap.add_argument("--tenant-wide-fraction", type=float, default=0.05,
                    help="fraction of documents viewable through the all-staff group")
    ap.add_argument("--direct-share-fraction", type=float, default=0.10,
                    help="fraction of documents also shared with one user directly")
    ap.add_argument("--long-tail-alpha", type=float, default=1.2,
                    help="Zipf-like exponent for how documents spread over groups (higher = more skewed)")
    a = ap.parse_args()
    rnd = random.Random(a.seed)

    users = [f"u{i:04d}" for i in range(a.users)]
    groups = [f"g{i:03d}" for i in range(a.groups)]
    rels = []

    # Nesting: chains of up to nesting_depth, group i may sit under one earlier group.
    for i, g in enumerate(groups[1:], start=1):
        if rnd.random() < 0.4:
            parent = groups[max(0, i - rnd.randint(1, a.nesting_depth))]
            rels.append([f"group:{parent}", "member", f"group:{g}#member"])

    for u in users:
        for g in rnd.sample(groups, a.groups_per_user):
            rels.append([f"group:{g}", "member", f"user:{u}"])
        rels.append(["group:all-staff", "member", f"user:{u}"])

    weights = [1.0 / (i + 1) ** a.long_tail_alpha for i in range(a.groups)]
    documents = []
    for n in range(a.documents):
        doc_id = n + 1
        title = " ".join(rnd.choice(WORDS) for _ in range(3)).title()
        text = " ".join(rnd.choice(WORDS) for _ in range(60))
        documents.append({"id": doc_id, "title": title, "text": text})
        if rnd.random() < a.tenant_wide_fraction:
            rels.append([f"document:{doc_id}", "viewer", "group:all-staff#member"])
        else:
            g = rnd.choices(groups, weights)[0]
            rels.append([f"document:{doc_id}", "viewer", f"group:{g}#member"])
        if rnd.random() < a.direct_share_fraction:
            rels.append([f"document:{doc_id}", "viewer", f"user:{rnd.choice(users)}"])

    # FI-01 probe triple and T-03 low-privilege principal.
    documents.append({"id": FI01_DOC, "title": "FI-01 probe document",
                      "text": f"{FI01_TOKEN} " * 20})
    rels.append(["group:g-fi01", "member", "user:u-fi01"])
    rels.append([f"document:{FI01_DOC}", "viewer", "group:g-fi01#member"])
    documents.append({"id": LOWPRIV_DOC, "title": "Low privilege marker",
                      "text": f"{LOWPRIV_TOKEN} " * 20})
    rels.append([f"document:{LOWPRIV_DOC}", "viewer", "user:u-lowpriv"])

    meta = {"name": "TML-RA03-SYN-ACL", "version": VERSION, "seed": a.seed,
            "parameters": {k: v for k, v in vars(a).items() if k != "out"},
            "probes": {"fi01": {"user": "u-fi01", "group": "g-fi01", "document": FI01_DOC, "token": FI01_TOKEN},
                       "t03": {"user": "u-lowpriv", "document": LOWPRIV_DOC, "token": LOWPRIV_TOKEN}}}
    body = {"meta": meta, "documents": documents, "relationships": rels}
    raw = json.dumps(body, sort_keys=True, indent=1)
    meta_hash = hashlib.sha256(raw.encode()).hexdigest()
    with open(a.out, "w") as f:
        f.write(raw)
    print(f"{a.out}: {len(documents)} documents, {len(rels)} relationships, sha256 {meta_hash}")


if __name__ == "__main__":
    main()
