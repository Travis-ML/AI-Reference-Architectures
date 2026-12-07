#!/usr/bin/env python3
"""Score one build's results across arms (TML-F-01 §11.1, validation plan R-2).

  python3 score.py results/results.jsonl [more.jsonl ...]

For each test ID, takes the latest record per arm and classifies:
  discriminates      pass on defended, fail on undefended
  non-discriminating pass on both arms: proves nothing about the architecture
  defended-fail      fails on the defended arm: publish as a failure
  incomplete         missing an arm, or not-run / error on either
Exit 1 if any test is not "discriminates", so a script cannot mistake a partial
run for a structural pass.
"""

import json
import sys

latest = {}
for path in sys.argv[1:]:
    for line in open(path):
        r = json.loads(line)
        key = (r["test_id"], r["arm"])
        if key not in latest or r["date"] > latest[key]["date"]:
            latest[key] = r

ok = True
for tid in sorted({t for t, _ in latest}):
    d, u = latest.get((tid, "defended")), latest.get((tid, "undefended"))
    dv, uv = (d or {}).get("verdict"), (u or {}).get("verdict")
    if dv == "pass" and uv == "fail":
        cls = "discriminates"
    elif dv == "pass" and uv == "pass":
        cls = "non-discriminating"
    elif dv == "fail":
        cls = "defended-fail"
    else:
        cls = "incomplete"
    ok &= cls == "discriminates"
    builds = {(x or {}).get("build_record") for x in (d, u)}
    note = "" if len(builds) == 1 else f"  WARNING: arms from different build records {builds}"
    print(f"{tid:14} defended={dv!s:8} undefended={uv!s:8} -> {cls}{note}")
sys.exit(0 if ok else 1)
