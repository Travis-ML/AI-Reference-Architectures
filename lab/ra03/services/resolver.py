"""Z2: retrieval authorization resolver (TML-F-01 §8.1).

Answers "which documents may this principal view, right now" against the
relationship store at query time, with a configurable consistency mode. The
mode is the knob that turns TML-RA-03 C-01's staleness window into a measured
number: minimize_latency may serve a cached revision, fully_consistent may not.
"""

from common import Rel, env, event, serve

rel = Rel(env("SPICEDB_URL"), env("SPICEDB_KEY"))
MODE = env("RESOLVER_CONSISTENCY", "minimize_latency")


def authorized(h, path, q, body):
    principal = q.get("principal")
    if not principal:
        return 400, {"error": "principal required"}
    ids = rel.lookup_resources(principal, MODE)
    event("authz.resolve", principal=principal, consistency=MODE, authorized_count=len(ids))
    return 200, {"principal": principal, "consistency": MODE, "documents": [int(i) for i in ids]}


if __name__ == "__main__":
    serve({("GET", "/authorized"): authorized}, int(env("PORT", "8081")))
