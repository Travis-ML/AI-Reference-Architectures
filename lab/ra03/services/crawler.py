"""Z1, undefended arm: the default deployment's crawler (TML-RA-03 §11.3).

Runs in the agent runtime zone with the source system's broad service account,
reads every document and its resolved viewer list on an interval, and writes the
viewer list into the index as payload. The retriever then filters on that
snapshot. Every permission change at the source is invisible until the next
crawl, and the service account token sits in Z1.
"""

import time

from common import Index, embed, env, event, http_json, wait_for

SRC = env("SOURCEDOCS_URL")
TOKEN = env("SOURCE_SA_TOKEN")
INTERVAL = int(env("CRAWL_INTERVAL_S", "300"))
index = Index(env("QDRANT_URL"))


def run_once():
    docs = http_json("GET", f"{SRC}/export", headers={"Authorization": f"Bearer {TOKEN}"}, timeout=120)
    index.upsert([{"id": d["id"], "vector": embed(d["title"] + " " + d["text"]),
                   "payload": {"title": d["title"], "acl_principals": d["viewers"]}} for d in docs])
    gone = set(index.ids()) - {d["id"] for d in docs}
    index.delete(gone)
    event("index.pass", identity="service-account", documents=len(docs), deleted=len(gone), acl_in_index=True)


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
