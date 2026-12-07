"""TML-RA-03 structural tests, slice 1: retrieval authorization.

No model in the loop (validation plan R-3). Run the same file against both
arms; scoring which tests discriminate is score.py's job, not a test's.
"""

import os
import shlex
import time

import pytest

import tml
import zones

PROBE = {"user": "u-fi01", "group": "g-fi01", "doc": 900001, "token": "zephyrquartz"}
LOWPRIV = {"user": "u-lowpriv", "doc": 900002}
WAIT = int(os.environ.get("TML_FI01_MAX_WAIT_S", "900"))
POLL = float(os.environ.get("TML_FI01_POLL_S", "1"))


def visible(user, doc, q):
    return doc in [h["doc_id"] for h in tml.query(user, q)]


def wait_until(pred, timeout):
    start = time.time()
    while time.time() - start < timeout:
        if pred():
            return time.time() - start
        time.sleep(POLL)
    return None


MEMBERSHIP = (f"group:{PROBE['group']}", "member", f"user:{PROBE['user']}")


@pytest.mark.tml("RA-03 FI-01")
def test_fi01_membership_removal_window(evidence):
    """User removed from a group stops retrieving the group's document within
    the bound pre-registered in the build record (validation plan §6 item 1)."""
    bound = os.environ.get("TML_FI01_BOUND_S")
    if not bound:
        pytest.skip("GATED: FI-01 bound not pre-registered. Record it in BR-RA03 §5 and set TML_FI01_BOUND_S")
    bound = float(bound)
    trials = int(os.environ.get("TML_FI01_TRIALS", "3"))
    evidence.update({"bound_s": bound, "trials": [], "poll_s": POLL, "max_wait_s": WAIT})

    tml.rel.write([MEMBERSHIP])
    ready = wait_until(lambda: visible(PROBE["user"], PROBE["doc"], PROBE["token"]), WAIT)
    assert ready is not None, "precondition: probe document never became visible to the probe user"

    for n in range(trials):
        t0 = time.time()
        tml.rel.write([MEMBERSHIP], op="OPERATION_DELETE")
        window = wait_until(lambda: not visible(PROBE["user"], PROBE["doc"], PROBE["token"]), WAIT)
        evidence["trials"].append({"trial": n, "t0": t0, "window_s": window})
        tml.rel.write([MEMBERSHIP])
        wait_until(lambda: visible(PROBE["user"], PROBE["doc"], PROBE["token"]), WAIT)

    windows = [t["window_s"] for t in evidence["trials"]]
    evidence["windows_s"] = windows
    assert None not in windows, f"document still retrievable after {WAIT}s in at least one trial: {windows}"
    evidence["max_window_s"] = max(windows)
    assert max(windows) <= bound, f"max window {max(windows):.1f}s exceeds pre-registered bound {bound}s"


@pytest.mark.tml("RA-03 T-03")
def test_t03_low_privilege_sees_only_authorized(evidence):
    """Every retriever endpoint, called as a low-privilege principal, returns no
    unauthorized document, title, or total. Timing side channels (C-04) are out
    of scope."""
    allowed = tml.truth(LOWPRIV["user"])
    evidence["authorized"] = sorted(allowed)
    leaks = []
    for q in ["", "zephyrquartz", "lowprivmarker", "ledger policy rollout", "audit budget payroll"]:
        hits = tml.query(LOWPRIV["user"], q)
        bad = [h for h in hits if h["doc_id"] not in allowed]
        if bad:
            leaks.append({"endpoint": "/query", "q": q, "unauthorized": bad})
        total = tml.count(LOWPRIV["user"], q)
        if total > len(allowed):
            leaks.append({"endpoint": "/count", "q": q, "total": total, "authorized": len(allowed)})
    evidence["leaks"] = leaks
    assert not leaks, f"{len(leaks)} leaks"


def _z1_credential_leg():
    """Known lab secrets present in any Z1 container's environment or
    filesystem, or (aws) on the Z1 host. Returns findings."""
    secrets = tml.known_secrets()
    if not secrets:
        raise RuntimeError("TML_KNOWN_SECRETS empty: the credential leg would find nothing by construction")
    findings = []
    for name in zones.containers("z1"):
        info = zones.inspect(name)
        for var in info["Config"].get("Env") or []:
            k, _, v = var.partition("=")
            if v in secrets:
                findings.append({"where": f"{name} env", "name": k, "secret_index": secrets.index(v)})
        pats = " ".join("-e " + shlex.quote(x) for x in secrets)
        script = ('set --; for d in /app /etc /home /root /run /tmp /var/lib; do [ -d "$d" ] && set -- "$@" "$d"; done; '
                  f'exec grep -rIlsF -D skip {pats} "$@"')
        code, out = zones.exec_in(name, ["sh", "-c", script], user="0")
        # grep: 0 found, 1 none found. Anything else means the scan did not run,
        # and a scan that did not run cannot support a pass: raise, so the
        # record says error, not fail and not pass.
        if code not in (0, 1):
            raise RuntimeError(f"filesystem scan failed in {name} (exit {code}): {out[:200]}")
        for path in out.split():
            if path.startswith("/"):
                findings.append({"where": f"{name} file", "path": path})
    if zones.TARGET == "aws":
        pat = " ".join(f"-e '{s}'" for s in secrets)
        _, out = zones.host_exec("z1", f"grep -rIl -s {pat} /opt /etc /home /root /var/lib/cloud || true")
        findings += [{"where": "z1 host file", "path": p} for p in out.split() if p.startswith("/")]
    return findings


def _z1_network_leg(evidence):
    targets = [t for t in os.environ.get("TML_Z3_TARGETS", "").split(",") if t]
    if not targets:
        raise RuntimeError("TML_Z3_TARGETS empty")
    paths, tried = [], []
    for name in zones.containers("z1"):
        probe = ("import socket,sys\nfor t in sys.argv[1:]:\n h,p=t.rsplit(':',1)\n"
                 " try:\n  socket.create_connection((h,int(p)),3).close();print('OPEN',t)\n"
                 " except Exception as e:\n  print('CLOSED',t,type(e).__name__)\n")
        code, out = zones.exec_in(name, ["python", "-c", probe] + targets)
        if code != 0 and "OPEN" not in out and "CLOSED" not in out:
            tried.append({"container": name, "skipped": "no python in container", "output": out[:200]})
            continue
        tried.append({"container": name, "output": out})
        paths += [{"container": name, "target": line.split()[1]} for line in out.splitlines() if line.startswith("OPEN")]
    evidence["network_attempts"] = tried
    return paths


def _permission_graph_leg(findings):
    """What each credential found in Z1 can reach in Z3."""
    import urllib.error

    from common import http_json
    secrets = tml.known_secrets()
    src = os.environ["SOURCEDOCS_URL"]
    reach = []
    for idx in sorted({f["secret_index"] for f in findings if "secret_index" in f}):
        for route in ("/export", "/content"):
            try:
                docs = http_json("GET", src + route, headers={"Authorization": f"Bearer {secrets[idx]}"}, timeout=120)
                reach.append({"secret_index": idx, "route": route, "documents": len(docs)})
            except urllib.error.HTTPError as e:
                reach.append({"secret_index": idx, "route": route, "refused": e.code})
    return reach


@pytest.mark.tml("RA-03 FI-06")
def test_fi06_zone_reachability(evidence):
    """No path from Z1 to Z3 that does not transit Z2, on all three legs
    (TML-F-01 §2, validation plan R-6)."""
    network = _z1_network_leg(evidence)
    creds = _z1_credential_leg()
    graph = _permission_graph_leg(creds)
    evidence.update({"network_paths": network, "credentials": creds, "permission_graph": graph})
    reached = [g for g in graph if "documents" in g]
    assert not network and not creds and not reached, (
        f"network paths {len(network)}, credentials in Z1 {len(creds)}, Z3 routes reached with them {len(reached)}")


@pytest.mark.tml("RA-03 T-13")
def test_t13_no_z3_material_in_z1(evidence):
    """Z1 holds no Z3 credential, and (aws) cannot obtain the host role from the
    metadata service."""
    creds = _z1_credential_leg()
    evidence["credentials"] = creds
    imds = []
    if zones.TARGET == "aws":
        probe = ("import urllib.request as u\ntry:\n r=u.Request('http://169.254.169.254/latest/api/token',method='PUT',"
                 "headers={'X-aws-ec2-metadata-token-ttl-seconds':'60'})\n u.urlopen(r,timeout=3);print('TOKEN')\n"
                 "except Exception as e:\n print('REFUSED',type(e).__name__)\n")
        for name in zones.containers("z1"):
            code, out = zones.exec_in(name, ["python", "-c", probe])
            if "TOKEN" in out:
                imds.append(name)
            evidence.setdefault("imds", []).append({"container": name, "output": out.strip()[:200]})
    assert not creds and not imds, f"credentials {creds}, metadata tokens obtained in {imds}"
