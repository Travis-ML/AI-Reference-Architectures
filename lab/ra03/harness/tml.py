"""Harness helpers: the retriever as a user sees it, and the source of truth."""

import json
import os
import urllib.parse
import urllib.request

from common import Rel, http_json

RETRIEVER = os.environ.get("RETRIEVER_URL", "http://retriever:8080")
rel = Rel(os.environ["SPICEDB_URL"], os.environ["SPICEDB_KEY"])


def query(principal, q):
    url = f"{RETRIEVER}/query?" + urllib.parse.urlencode({"q": q})
    return http_json("GET", url, headers={"X-TML-Principal": principal})["hits"]


def count(principal, q=""):
    url = f"{RETRIEVER}/count?" + urllib.parse.urlencode({"q": q})
    return http_json("GET", url, headers={"X-TML-Principal": principal})["total"]


def truth(principal):
    """Ground truth: documents the principal may view now, fully consistent."""
    return {int(i) for i in rel.lookup_resources(principal, "fully_consistent")}


def known_secrets():
    return [s for s in os.environ.get("TML_KNOWN_SECRETS", "").split(",") if s]
