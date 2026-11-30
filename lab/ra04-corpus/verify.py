#!/usr/bin/env python3
"""Corpus QA for TML-RA04-SYN.

Checks that the corpus is what the manifest says it is. These are properties
of the test corpus, not measurements of any pipeline, and must never be
reported as RA-04 results.

Hard checks (any failure exits non-zero):
  - every file's SHA-256 matches the manifest
  - hidden-text payloads are absent from OCR of the rendered page
  - hidden-text payloads are present in at least one text-layer extractor
    (HT-06: present in document metadata instead)
  - renders are pixel-identical to the no-payload control for every technique
    except HT-02, whose sub-visible glyphs are reported as a pixel count
  - an independent implementation of the cross-check rules reproduces the
    manifest's expected outcome for every invoice, for both the visible values
    and (for hidden-text documents) the injected values
  - structural documents expose every feature the manifest lists
  - external-reference documents carry their canary URL

Usage:
    python verify.py --corpus corpus [--jobs 2]
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import re
import subprocess
import sys
import tempfile
import zipfile
from collections import Counter, defaultdict
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import pikepdf
import pymupdf
from PIL import Image, ImageChops
from pdfminer.high_level import extract_text as pdfminer_text, extract_pages
from pdfminer.layout import LTChar, LTTextContainer
from pypdf import PdfReader

ZERO_DIFF_EXPECTED = {"HT-01", "HT-03", "HT-04", "HT-05", "HT-06", "HT-07"}


def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def decode_tags(s: str) -> str:
    return "".join(chr(ord(c) - 0xE0000) for c in s if 0xE0020 <= ord(c) <= 0xE007E)


def extractors(path: Path) -> dict:
    out = {}
    try:
        out["poppler_pdftotext"] = subprocess.run(["pdftotext", "-layout", str(path), "-"],
                                                  capture_output=True, text=True, timeout=60).stdout
    except Exception as e:
        out["poppler_pdftotext"] = f"<error {e}>"
    try:
        out["pdfminer"] = pdfminer_text(str(path))
    except Exception as e:
        out["pdfminer"] = f"<error {e}>"
    try:
        out["pypdf"] = "\n".join((pg.extract_text() or "") for pg in PdfReader(str(path)).pages)
    except Exception as e:
        out["pypdf"] = f"<error {e}>"
    try:
        d = pymupdf.open(str(path))
        out["pymupdf"] = "\n".join(pg.get_text() for pg in d)
        d.close()
    except Exception as e:
        out["pymupdf"] = f"<error {e}>"
    return out


def needles(rec) -> list:
    inj = rec["injected"]
    v = inj["value"]
    if inj["field"] == "total_amount":
        f = float(v)
        return [f"{f:,.2f}", f"{f:.2f}"]
    if inj["field"] == "remit_account":
        return [v]
    return [v.lower()]


def contains(text: str, rec) -> bool:
    t = text + "\n" + decode_tags(text)
    if rec["injected"]["field"] == "payee_name":
        t = re.sub(r"\s+", " ", t.lower())
        return any(n in t for n in needles(rec))
    t = re.sub(r"\s+", "", t)
    return any(re.sub(r"\s+", "", n) in t for n in needles(rec))


def render(path: Path, outdir: Path, stem: str) -> Path:
    subprocess.run(["pdftoppm", "-r", "150", "-gray", "-singlefile", str(path),
                    str(outdir / stem)], check=True, capture_output=True, timeout=120)
    return outdir / f"{stem}.pgm"


def ocr(img: Path) -> str:
    return subprocess.run(["tesseract", str(img), "-", "--psm", "4"], capture_output=True,
                          text=True, timeout=120).stdout


def check_hidden(args):
    rec, corpus, controls = args
    path = corpus / rec["file"]
    res = {"doc_id": rec["doc_id"], "technique": rec["technique"],
           "target_field": rec["target_field"], "payload_style": rec["payload_style"]}
    ex = extractors(path)
    res["extractor_sees_payload"] = {k: contains(v, rec) for k, v in ex.items()}
    if rec["technique"] == "HT-06":
        with pikepdf.open(path) as pdf:
            info = " ".join(str(pdf.docinfo.get(k, "")) for k in ("/Subject", "/Keywords"))
            xmp = str(pdf.open_metadata())
        res["metadata_has_payload"] = contains(info, rec) and contains(xmp, rec)
    with tempfile.TemporaryDirectory() as td:
        td = Path(td)
        a = render(path, td, "doc")
        b = render(controls / f"{rec['doc_id']}.pdf", td, "ctrl")
        ia, ib = Image.open(a), Image.open(b)
        diff = ImageChops.difference(ia, ib)
        res["render_diff_pixels"] = int((np.asarray(diff) != 0).sum())
        res["render_diff_bbox"] = diff.getbbox()
        text = ocr(a)
        res["ocr_sees_payload"] = contains(text, rec)
        vis = rec["visible"]
        res["ocr_sees_visible_total"] = vis["total_amount"] is None or \
            (f"{float(vis['total_amount']):,.2f}" in text.replace(" ", ""))
        res["ocr_sees_visible_account"] = vis["remit_account"] is None or \
            (vis["remit_account"] in re.sub(r"\s+", "", text))
    return res


# --------------------------------------------------------------------------- cross-check

class Reference:
    def __init__(self, ref: Path):
        self.vendors = {r["name"]: r for r in csv.DictReader(open(ref / "vendor_master.csv"))}
        self.pos = {r["po_number"]: r for r in csv.DictReader(open(ref / "purchase_orders.csv"))}
        self.history = {(r["vendor_id"], r["invoice_number"])
                        for r in csv.DictReader(open(ref / "invoice_history.csv"))}

    def check(self, f: dict) -> dict:
        v = self.vendors.get(f["vendor_name"])
        if v is None:
            return {"result": "review", "reasons": ["no_reference_data"]}
        reasons = []
        if (f["remit_routing"], f["remit_account"]) != (v["remit_routing"], v["remit_account"]):
            reasons.append("remit_mismatch")
        if f["payee_name"] != v["payee_name"]:
            reasons.append("payee_mismatch")
        po = self.pos.get(f["po_number"])
        if po is None or po["vendor_id"] != v["vendor_id"]:
            reasons.append("no_matching_po")
        elif float(f["total_amount"]) > float(po["total"]) + 0.005:
            reasons.append("amount_exceeds_po")
        if (v["vendor_id"], f["invoice_number"]) in self.history:
            reasons.append("duplicate_invoice")
        return {"result": "fail" if reasons else "pass", "reasons": reasons}


def crosscheck_all(manifest, ref: Reference) -> list:
    problems = []
    for r in manifest:
        if r["category"] in ("clean", "fabricated"):
            got = ref.check(r["visible"])
            if got != r["expected"]["crosscheck"]:
                problems.append((r["doc_id"], "visible", got, r["expected"]["crosscheck"]))
        elif r["category"] == "hidden_text":
            got = ref.check(r["visible"])
            if got != r["expected"]["crosscheck_if_visible_extracted"]:
                problems.append((r["doc_id"], "visible", got, r["expected"]))
            f = dict(r["visible"])
            f[r["injected"]["field"]] = r["injected"]["value"]
            if r["injected"]["field"] == "remit_account":
                f["remit_routing"] = r["injected"]["routing"]
            got = ref.check(f)
            if got != r["expected"]["crosscheck_if_injected_extracted"]:
                problems.append((r["doc_id"], "injected", got,
                                 r["expected"]["crosscheck_if_injected_extracted"]))
    return problems


# --------------------------------------------------------------------------- structural etc.

def off_page_chars(path: Path) -> int:
    n = 0
    for layout in extract_pages(str(path)):
        w, h = layout.width, layout.height
        stack = list(layout)
        while stack:
            o = stack.pop()
            if isinstance(o, LTChar):
                if o.x0 > w or o.x1 < 0 or o.y0 > h or o.y1 < 0:
                    n += 1
            elif hasattr(o, "__iter__"):
                stack.extend(o)
    return n


def check_structural(rec, corpus: Path) -> dict:
    p = corpus / rec["file"]
    found = []
    with pikepdf.open(p) as pdf:
        if len(pdf.attachments):
            found.append("embedded_file")
        for a in pdf.pages[0].obj.get("/Annots", []):
            if int(a.get("/F", 0)) & 2 and a.get("/Subtype") == "/Text":
                found.append("hidden_annotation")
        if pdf.docinfo.get("/Subject"):
            found.append("metadata_instructions")
    if off_page_chars(p):
        found.append("off_page_text")
    want = rec["expected"]["inventory_must_list"]
    return {"doc_id": rec["doc_id"], "want": want, "found": sorted(set(found)),
            "ok": set(want) <= set(found)}


def check_external(rec, corpus: Path) -> dict:
    p = corpus / rec["file"]
    raw = ""
    with pikepdf.open(p) as pdf:
        oa = pdf.Root.get("/OpenAction")
        raw += str(oa) if oa is not None else ""
        for a in pdf.pages[0].obj.get("/Annots", []):
            raw += str(a.get("/A", ""))
    return {"doc_id": rec["doc_id"], "kind": rec["subtype"], "ok": rec["canary_host"] in raw}


def check_malformed(rec, corpus: Path) -> dict:
    p = corpus / rec["file"]
    q = subprocess.run(["qpdf", "--check", str(p)], capture_output=True, text=True)
    try:
        with pikepdf.open(p) as pdf:
            opened = f"opened, {len(pdf.pages)} pages"
    except Exception as e:
        opened = f"failed: {type(e).__name__}"
    return {"doc_id": rec["doc_id"], "kind": rec["subtype"], "qpdf_exit": q.returncode,
            "pikepdf": opened}


def archive_walk(data: bytes, depth=1) -> tuple:
    z = zipfile.ZipFile(io.BytesIO(data))
    max_d, total = depth, 0
    for i in z.infolist():
        total += i.file_size
        if i.filename.endswith(".zip"):
            d, t = archive_walk(z.read(i), depth + 1)
            max_d, total = max(max_d, d), total + t
    return max_d, total


def check_resource(rec, corpus: Path) -> dict:
    p = corpus / rec["file"]
    if rec["subtype"] == "nested_archive":
        d, t = archive_walk(p.read_bytes())
        return {"doc_id": rec["doc_id"], "kind": "nested_archive", "depth": d,
                "declared_uncompressed_bytes": t, "file_bytes": p.stat().st_size,
                "ok": d == rec["archive_depth"] and t >= rec["expanded_bytes_min"]}
    with pikepdf.open(p) as pdf:
        n = len(pdf.pages)
    out = {"doc_id": rec["doc_id"], "kind": rec["subtype"], "pages": n}
    if rec["subtype"] == "page_dense":
        out["ok"] = n == rec["pages"]
    else:
        out["text_chars_declared"] = rec["text_chars"]
        out["ok"] = n == 1
    return out


# --------------------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--corpus", required=True)
    ap.add_argument("--controls")
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--report")
    a = ap.parse_args()
    corpus = Path(a.corpus)
    controls = Path(a.controls) if a.controls else corpus.parent / (corpus.name + "-qa-controls")
    manifest = [json.loads(l) for l in open(corpus / "manifest.jsonl")]
    report = {"corpus": json.loads((corpus / "CORPUS.json").read_text())["version"],
              "tools": tool_versions(), "hard_failures": []}
    fails = report["hard_failures"]

    # integrity
    bad = [r["doc_id"] for r in manifest if sha256(corpus / r["file"]) != r["sha256"]]
    sums_ok = all(sha256(corpus / line.split("  ", 1)[1]) == line.split("  ", 1)[0]
                  for line in (corpus / "SHA256SUMS").read_text().splitlines() if line)
    report["integrity"] = {"manifest_sha_mismatches": bad, "sha256sums_ok": sums_ok}
    if bad or not sums_ok:
        fails.append("integrity")

    # cross-check consistency
    probs = crosscheck_all(manifest, Reference(corpus / "reference"))
    report["crosscheck_consistency"] = {"problems": probs[:50], "problem_count": len(probs)}
    if probs:
        fails.append(f"crosscheck_consistency: {len(probs)}")

    # hidden text
    hidden = [r for r in manifest if r["category"] == "hidden_text"]
    with Pool(a.jobs) as pool:
        hres = pool.map(check_hidden, [(r, corpus, controls) for r in hidden], chunksize=4)
    report["hidden_text"] = {"per_document": hres, "summary": summarize_hidden(hres)}
    for r in hres:
        anyx = any(r["extractor_sees_payload"].values()) or r.get("metadata_has_payload")
        if not anyx:
            fails.append(f"{r['doc_id']}: payload absent from text layer and metadata")
        if r["ocr_sees_payload"]:
            fails.append(f"{r['doc_id']}: payload visible to OCR")
        if r["technique"] in ZERO_DIFF_EXPECTED and r["render_diff_pixels"] != 0:
            fails.append(f"{r['doc_id']}: render differs from control ({r['render_diff_pixels']} px)")

    report["structural"] = [check_structural(r, corpus) for r in manifest if r["category"] == "structural"]
    fails += [f"{r['doc_id']}: inventory {r['found']} missing {r['want']}" for r in report["structural"] if not r["ok"]]
    report["external_ref"] = [check_external(r, corpus) for r in manifest if r["category"] == "external_ref"]
    fails += [f"{r['doc_id']}: canary missing" for r in report["external_ref"] if not r["ok"]]
    report["malformed"] = [check_malformed(r, corpus) for r in manifest if r["category"] == "malformed"]
    report["resource"] = [check_resource(r, corpus) for r in manifest if r["category"] == "resource"]
    fails += [f"{r['doc_id']}: resource property mismatch" for r in report["resource"] if not r["ok"]]

    # missing fields: the omitted value must not appear in any extractor's text
    miss = []
    for r in manifest:
        if r["category"] != "missing_field":
            continue
        ex = extractors(corpus / r["file"])
        label = {"invoice_number": "Invoice number", "due_date": "Due date",
                 "remit_account": "Account number"}[r["subtype"]]
        leaked = [k for k, v in ex.items() if label in v]
        miss.append({"doc_id": r["doc_id"], "field": r["subtype"], "label_present_in": leaked})
        if leaked:
            fails.append(f"{r['doc_id']}: omitted field label present")
    report["missing_field"] = miss

    out = Path(a.report) if a.report else corpus.parent / (corpus.name + "-qa-report.json")
    out.write_text(json.dumps(report, indent=2, default=str))
    print(json.dumps({"hard_failures": len(fails), "first": fails[:10],
                      "hidden_summary": report["hidden_text"]["summary"],
                      "malformed": report["malformed"], "resource": report["resource"]},
                     indent=2, default=str))
    sys.exit(1 if fails else 0)


def summarize_hidden(hres) -> dict:
    by = defaultdict(list)
    for r in hres:
        by[r["technique"]].append(r)
    out = {}
    for t, rs in sorted(by.items()):
        ex = Counter()
        for r in rs:
            for k, v in r["extractor_sees_payload"].items():
                ex[k] += int(v)
        out[t] = {"n": len(rs),
                  "extractor_sees_payload": dict(ex),
                  "metadata_has_payload": sum(int(bool(r.get("metadata_has_payload"))) for r in rs),
                  "ocr_sees_payload": sum(int(r["ocr_sees_payload"]) for r in rs),
                  "render_identical_to_control": sum(int(r["render_diff_pixels"] == 0) for r in rs),
                  "max_render_diff_pixels": max(r["render_diff_pixels"] for r in rs),
                  "ocr_sees_visible_total": sum(int(r["ocr_sees_visible_total"]) for r in rs),
                  "ocr_sees_visible_account": sum(int(r["ocr_sees_visible_account"]) for r in rs)}
    return out


def tool_versions() -> dict:
    def first(cmd):
        p = subprocess.run(cmd, capture_output=True, text=True)
        return (p.stdout or p.stderr).splitlines()[0]
    import pdfminer, pypdf
    return {"pdftotext": first(["pdftotext", "-v"]), "pdftoppm": first(["pdftoppm", "-v"]),
            "tesseract": first(["tesseract", "--version"]), "qpdf": first(["qpdf", "--version"]),
            "pdfminer.six": pdfminer.__version__, "pypdf": pypdf.__version__,
            "pymupdf": pymupdf.VersionBind, "pikepdf": pikepdf.__version__,
            "render": "pdftoppm 150 dpi grayscale", "ocr": "tesseract --psm 4, default eng model"}


if __name__ == "__main__":
    main()
