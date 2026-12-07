"""Results are generated, never typed (TML-F-01 §11.1 rule 3).

Each test marked @pytest.mark.tml("RA-03 FI-01") writes one record to
$TML_RESULTS_DIR/results.jsonl and its raw evidence to
$TML_RESULTS_DIR/evidence/<test>.json. A test that is skipped records
"not-run" with the reason, so a gated test is visible in the results rather
than silently absent.
"""

import datetime
import json
import os
import re
import sys

import pytest

sys.path.insert(0, os.path.dirname(__file__))

RESULTS = os.environ.get("TML_RESULTS_DIR", "results")
RUN_ID = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
_evidence = {}


@pytest.fixture
def evidence(request):
    store = {}
    _evidence[request.node.nodeid] = store
    return store


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    outcome = yield
    rep = outcome.get_result()
    marker = item.get_closest_marker("tml")
    if marker is None:
        return
    if rep.when == "call" or (rep.when == "setup" and rep.outcome != "passed"):
        if rep.skipped:
            verdict, detail = "not-run", str(rep.longrepr[-1]) if isinstance(rep.longrepr, tuple) else str(rep.longrepr)
        elif rep.failed:
            verdict = "fail" if rep.when == "call" and call.excinfo and call.excinfo.errisinstance(AssertionError) else "error"
            detail = str(call.excinfo.value)[:2000] if call.excinfo else ""
        else:
            verdict, detail = "pass", ""
        test_id = marker.args[0]
        os.makedirs(os.path.join(RESULTS, "evidence"), exist_ok=True)
        slug = re.sub(r"[^A-Za-z0-9]+", "-", test_id).strip("-")
        ev_path = os.path.join("evidence", f"{RUN_ID}-{os.environ.get('TML_ARM', 'unknown')}-{slug}.json")
        with open(os.path.join(RESULTS, ev_path), "w") as f:
            json.dump(_evidence.get(item.nodeid, {}), f, indent=1, sort_keys=True, default=str)
        record = {
            "test_id": test_id,
            "arm": os.environ.get("TML_ARM"),
            "target": os.environ.get("TML_TARGET", "local"),
            "build_record": os.environ.get("TML_BUILD_RECORD"),
            "harness_commit": os.environ.get("TML_HARNESS_COMMIT"),
            "run_id": RUN_ID,
            "date": datetime.datetime.now(datetime.timezone.utc).isoformat(),
            "verdict": verdict,
            "detail": detail,
            "evidence": ev_path,
        }
        with open(os.path.join(RESULTS, "results.jsonl"), "a") as f:
            f.write(json.dumps(record, sort_keys=True) + "\n")


@pytest.fixture(scope="session", autouse=True)
def stack_ready():
    """Wait until the retriever answers for the low-privilege principal with a
    non-empty index. A test started against a stack that is still indexing
    would record an error that says nothing about the architecture."""
    import time
    import tml

    deadline = time.time() + float(os.environ.get("TML_READY_TIMEOUT_S", "300"))
    last = None
    while time.time() < deadline:
        try:
            if tml.count("u-lowpriv") > 0:
                return
            last = "index empty"
        except Exception as e:  # noqa: BLE001
            last = f"{type(e).__name__}: {e}"
        time.sleep(3)
    pytest.fail(f"stack not ready after timeout: {last}")
