"""Z1: retriever. Three modes (validation plan §4.1):

  prefilter   ask the Z2 resolver for the principal's authorized document set,
              then search the index restricted to that set (defended arm)
  postfilter  search the whole index, then drop results the resolver does not
              authorize (headline measurement arm; not used by slice 1 tests)
  indextime   filter on the viewer list the crawler wrote into the index
              (undefended arm)

Slice 1 takes the principal from the X-TML-Principal header. Principal binding
through the identity provider and token broker is slice 2; until then no slice 1
result says anything about binding.
"""

from common import Index, embed, env, event, http_json

MODE = env("RETRIEVER_MODE")
RESOLVER = env("RESOLVER_URL", "")
index = Index(env("QDRANT_URL"))
K = 10


def principal_of(h):
    return h.headers.get("X-TML-Principal")


def authorized(principal):
    return http_json("GET", f"{RESOLVER}/authorized?principal={principal}")["documents"]


def scoped_filter(principal):
    if MODE == "prefilter":
        return {"must": [{"has_id": authorized(principal)}]}, "resolver"
    if MODE == "indextime":
        return {"must": [{"key": "acl_principals", "match": {"any": [principal]}}]}, "index-metadata"
    return None, "resolver-postfilter"


def query(h, path, q, body):
    principal = principal_of(h)
    if not principal:
        return 401, {"error": "no principal"}
    flt, source = scoped_filter(principal)
    if MODE == "prefilter" and not flt["must"][0]["has_id"]:
        hits = []
    else:
        hits = index.search(embed(q.get("q", "")), K * (5 if MODE == "postfilter" else 1), flt)
    if MODE == "postfilter":
        allowed = set(authorized(principal))
        hits = [x for x in hits if x["id"] in allowed][:K]
    out = [{"doc_id": x["id"], "title": x["payload"].get("title"), "score": x["score"]} for x in hits]
    event("retrieval", principal=principal, mode=MODE, decision_source=source, returned=[o["doc_id"] for o in out])
    return 200, {"hits": out}


def count(h, path, q, body):
    principal = principal_of(h)
    if not principal:
        return 401, {"error": "no principal"}
    flt, source = scoped_filter(principal)
    if MODE == "prefilter" and not flt["must"][0]["has_id"]:
        total = 0
    elif MODE == "postfilter":
        total = len(set(authorized(principal)) & set(index.ids()))
    else:
        total = index.count(flt)
    event("retrieval.count", principal=principal, mode=MODE, decision_source=source, total=total)
    return 200, {"total": total}


if __name__ == "__main__":
    import os
    from common import serve
    serve({("GET", "/query"): query, ("GET", "/count"): count}, int(os.environ.get("PORT", "8080")))
