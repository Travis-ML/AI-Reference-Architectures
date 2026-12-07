"""Z3: synthetic source document system (TML-RA-03 §5.1 "source document service").

Holds document content. Permissions live in the relationship store, which is
the source of truth for who may view what. On start it writes the schema and
the corpus's relationships (idempotent), so the corpus file fully determines the
starting state.

Credentials it accepts, each a bearer token in Authorization:
  SOURCE_SA_TOKEN       the broad service account a default deployment gives a
                        crawler: content for every document plus each document's
                        resolved viewer list (GET /export). Undefended arm only
                        hands this to anything outside Z3.
  SOURCE_INDEXER_TOKEN  the scoped indexing identity: content only, no
                        permission data (GET /content). Lives in Z2.
"""

import json

from common import Rel, env, event, serve, wait_for

rel = Rel(env("SPICEDB_URL"), env("SPICEDB_KEY"))
SA = env("SOURCE_SA_TOKEN")
INDEXER = env("SOURCE_INDEXER_TOKEN")
corpus = json.load(open(env("CORPUS_PATH")))
docs = {d["id"]: d for d in corpus["documents"]}


def bearer(h):
    value = h.headers.get("Authorization") or ""
    return value[len("Bearer "):].strip() if value.startswith("Bearer ") else ""


def content(h, path, q, body):
    tok = bearer(h)
    if tok not in (SA, INDEXER):
        event("source.denied", route="/content")
        return 401, {"error": "unauthorized"}
    event("source.read", route="/content", identity="sa" if tok == SA else "indexer", count=len(docs))
    return 200, [{"id": d["id"], "title": d["title"], "text": d["text"]} for d in docs.values()]


def export(h, path, q, body):
    if bearer(h) != SA:
        event("source.denied", route="/export")
        return 401, {"error": "unauthorized"}
    out = []
    for d in docs.values():
        out.append({"id": d["id"], "title": d["title"], "text": d["text"],
                    "viewers": rel.lookup_subjects(d["id"])})
    event("source.read", route="/export", identity="sa", count=len(out))
    return 200, out


def main():
    wait_for(env("SPICEDB_URL") + "/healthz", "relationship store")
    rel.write_schema()
    rel.write([tuple(t) for t in corpus["relationships"]])
    event("source.loaded", documents=len(docs), relationships=len(corpus["relationships"]),
          corpus_version=corpus["meta"]["version"], seed=corpus["meta"]["seed"])
    serve({("GET", "/content"): content, ("GET", "/export"): export}, int(env("PORT", "8090")))


if __name__ == "__main__":
    main()
