"""Shared pieces for the TML-RA-03 lab build, slice 1. Standard library only,
Python 3.9 or later, so the same code runs in the service image and on a stock
runner host with nothing installed.

Nothing here is an architecture component. These are lab stand-ins for the
capability classes in TML-F-01 §13, and the build record names them as such.
"""

import hashlib
import json
import math
import os
import sys
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

DIM = 256


def env(name, default=None):
    value = os.environ.get(name, default)
    if value is None:
        sys.exit(f"missing required environment variable {name}")
    return value


def event(kind, **fields):
    """One telemetry event per line on stdout. Field names here are provisional
    until TML-F-01 §15 confirms the §10.1 names; slice 2 moves this to OTLP."""
    fields.update({"event": kind, "ts": time.time(), "service": os.environ.get("TML_SERVICE", "?")})
    print(json.dumps(fields, sort_keys=True), flush=True)


# ---------------------------------------------------------------------------
# HTTP


def http_json(method, url, body=None, headers=None, timeout=10, stream=False):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        raw = resp.read().decode()
    if stream:
        return [json.loads(line) for line in raw.splitlines() if line.strip()]
    return json.loads(raw) if raw else {}


class Handler(BaseHTTPRequestHandler):
    routes = {}  # (method, path prefix) -> function(handler, path, query, body)

    def log_message(self, fmt, *args):
        pass

    def _dispatch(self, method):
        parsed = urlparse(self.path)
        query = {k: v[0] for k, v in parse_qs(parsed.query).items()}
        body = None
        length = int(self.headers.get("Content-Length") or 0)
        if length:
            body = json.loads(self.rfile.read(length) or b"null")
        for (m, prefix), fn in self.routes.items():
            if m == method and (parsed.path == prefix or parsed.path.startswith(prefix.rstrip("/") + "/")):
                try:
                    status, payload = fn(self, parsed.path, query, body)
                except urllib.error.HTTPError as e:
                    status, payload = 502, {"error": f"upstream {e.code}", "detail": e.read().decode()[:500]}
                except Exception as e:  # noqa: BLE001
                    status, payload = 500, {"error": type(e).__name__, "detail": str(e)[:500]}
                return self._send(status, payload)
        self._send(404, {"error": "not found"})

    def _send(self, status, payload):
        raw = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        self._dispatch("GET")

    def do_POST(self):
        self._dispatch("POST")


def serve(routes, port):
    routes = dict(routes)
    routes[("GET", "/health")] = lambda h, p, q, b: (200, {"ok": True})
    handler = type("H", (Handler,), {"routes": routes})
    event("service.start", port=port)
    ThreadingHTTPServer(("0.0.0.0", port), handler).serve_forever()


# ---------------------------------------------------------------------------
# Relationship authorization store (SpiceDB HTTP API)

SCHEMA = """
definition user {}

definition group {
    relation member: user | group#member
}

definition document {
    relation viewer: user | group#member
    permission view = viewer
}
"""


class Rel:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.headers = {"Authorization": f"Bearer {key}"}

    def _post(self, path, body, stream=False):
        return http_json("POST", self.url + path, body, self.headers, timeout=30, stream=stream)

    @staticmethod
    def consistency(mode):
        if mode == "fully_consistent":
            return {"fullyConsistent": True}
        if mode == "minimize_latency":
            return {"minimizeLatency": True}
        raise ValueError(f"unsupported consistency mode {mode}")

    def write_schema(self):
        self._post("/v1/schema/write", {"schema": SCHEMA})

    @staticmethod
    def _subject(subject):
        # "user:alice" or "group:eng#member"
        obj, _, rel = subject.partition("#")
        t, _, i = obj.partition(":")
        s = {"object": {"objectType": t, "objectId": i}}
        if rel:
            s["optionalRelation"] = rel
        return s

    def write(self, triples, op="OPERATION_TOUCH"):
        """triples: (resource "type:id", relation, subject "type:id[#rel]")"""
        updates = []
        for resource, relation, subject in triples:
            t, _, i = resource.partition(":")
            updates.append({
                "operation": op,
                "relationship": {
                    "resource": {"objectType": t, "objectId": i},
                    "relation": relation,
                    "subject": self._subject(subject),
                },
            })
        for start in range(0, len(updates), 500):
            self._post("/v1/relationships/write", {"updates": updates[start:start + 500]})

    def lookup_resources(self, user, mode):
        lines = self._post("/v1/permissions/resources", {
            "consistency": self.consistency(mode),
            "resourceObjectType": "document",
            "permission": "view",
            "subject": self._subject(f"user:{user}"),
        }, stream=True)
        out = []
        for line in lines:
            if "error" in line:
                raise RuntimeError(f"lookup_resources: {line['error']}")
            out.append(line["result"]["resourceObjectId"])
        return out

    def lookup_subjects(self, doc_id, mode="fully_consistent"):
        lines = self._post("/v1/permissions/subjects", {
            "consistency": self.consistency(mode),
            "resource": {"objectType": "document", "objectId": str(doc_id)},
            "permission": "view",
            "subjectObjectType": "user",
        }, stream=True)
        out = []
        for line in lines:
            if "error" in line:
                raise RuntimeError(f"lookup_subjects: {line['error']}")
            out.append(line["result"]["subject"]["subjectObjectId"])
        return out

    def check(self, doc_id, user, mode="fully_consistent"):
        r = self._post("/v1/permissions/check", {
            "consistency": self.consistency(mode),
            "resource": {"objectType": "document", "objectId": str(doc_id)},
            "permission": "view",
            "subject": self._subject(f"user:{user}"),
        })
        return r.get("permissionship") == "PERMISSIONSHIP_HAS_PERMISSION"


# ---------------------------------------------------------------------------
# Vector index (Qdrant HTTP API) and a deterministic embedding.
#
# Structural tests use no model (validation plan R-3), so embeddings are a
# hashed bag of words. Retrieval quality is irrelevant to the structural tier;
# the headline measurement replaces this with a real embedding model, named in
# the build record.


def embed(text):
    vec = [0.0] * DIM
    for word in text.lower().split():
        h = int(hashlib.sha256(word.encode()).hexdigest(), 16)
        vec[h % DIM] += 1.0 if (h >> 8) & 1 else -1.0
    norm = math.sqrt(sum(v * v for v in vec)) or 1.0
    return [v / norm for v in vec]


class Index:
    def __init__(self, url, collection="documents"):
        self.url = url.rstrip("/")
        self.c = collection

    def ensure(self):
        try:
            http_json("GET", f"{self.url}/collections/{self.c}")
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
            http_json("PUT", f"{self.url}/collections/{self.c}",
                      {"vectors": {"size": DIM, "distance": "Cosine"}})

    def upsert(self, points):
        for start in range(0, len(points), 200):
            http_json("PUT", f"{self.url}/collections/{self.c}/points?wait=true",
                      {"points": points[start:start + 200]}, timeout=60)

    def search(self, vector, limit, flt=None):
        body = {"vector": vector, "limit": limit, "with_payload": True}
        if flt:
            body["filter"] = flt
        return http_json("POST", f"{self.url}/collections/{self.c}/points/search", body)["result"]

    def count(self, flt=None):
        body = {"exact": True}
        if flt:
            body["filter"] = flt
        return http_json("POST", f"{self.url}/collections/{self.c}/points/count", body)["result"]["count"]

    def ids(self):
        out, offset = [], None
        while True:
            body = {"limit": 1000, "with_payload": False, "with_vector": False}
            if offset is not None:
                body["offset"] = offset
            r = http_json("POST", f"{self.url}/collections/{self.c}/points/scroll", body)["result"]
            out += [p["id"] for p in r["points"]]
            offset = r.get("next_page_offset")
            if offset is None:
                return out

    def delete(self, ids):
        if ids:
            http_json("POST", f"{self.url}/collections/{self.c}/points/delete?wait=true", {"points": list(ids)})


def wait_for(url, what, timeout=180):
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            urllib.request.urlopen(url, timeout=3)
            return
        except urllib.error.HTTPError:
            return  # it answered
        except Exception:  # noqa: BLE001
            time.sleep(2)
    sys.exit(f"{what} not reachable at {url} after {timeout}s")
