"""Z2, defended arm: indexing with a scoped identity.

Reads content with the indexing token (no permission data), writes vectors with
no ACL payload, and removes points for documents that no longer exist at the
source. Authorization happens at query time, never from the index.
"""

import time

from common import Index, embed, env, event, http_json, wait_for

SRC = env("SOURCEDOCS_URL")
TOKEN = env("SOURCE_INDEXER_TOKEN")
INTERVAL = int(env("INDEX_INTERVAL_S", "30"))
index = Index(env("QDRANT_URL"))


def run_once():
    docs = http_json("GET", f"{SRC}/content", headers={"Authorization": f"Bearer {TOKEN}"}, timeout=60)
    index.upsert([{"id": d["id"], "vector": embed(d["title"] + " " + d["text"]),
                   "payload": {"title": d["title"]}} for d in docs])
    gone = set(index.ids()) - {d["id"] for d in docs}
    index.delete(gone)
    event("index.pass", identity="indexer", documents=len(docs), deleted=len(gone), acl_in_index=False)


if __name__ == "__main__":
    wait_for(SRC + "/health", "source documents")
    wait_for(env("QDRANT_URL") + "/healthz", "vector index")
    index.ensure()
    while True:
        try:
            run_once()
        except Exception as e:  # noqa: BLE001
            event("index.error", error=str(e)[:300])
        time.sleep(INTERVAL)
