"""Run commands inside a zone's containers, locally or in an AWS cell.

local  Docker Engine API over the mounted socket (the runner container mounts it)
aws    SSM Run Command to the zone host, which runs `docker ...` there. Needs the
       AWS CLI on the runner host (present on Amazon Linux 2023) and the runner
       role's ssm:SendCommand on cell instances.
"""

import http.client
import json
import os
import socket
import subprocess
import time

TARGET = os.environ.get("TML_TARGET", "local")


class _Unix(http.client.HTTPConnection):
    def __init__(self, path="/var/run/docker.sock"):
        super().__init__("localhost", timeout=120)
        self.sock_path = path

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(120)
        self.sock.connect(self.sock_path)


def _docker(method, path, body=None):
    c = _Unix()
    c.request(method, path, body=None if body is None else json.dumps(body),
              headers={"Content-Type": "application/json"})
    r = c.getresponse()
    raw = r.read()
    c.close()
    return r.status, raw


# --------------------------------------------------------------------------- aws

def _instance(zone):
    out = subprocess.run(
        ["aws", "ec2", "describe-instances", "--filters",
         "Name=tag:tml:cell,Values=ra03", f"Name=tag:tml:arm,Values={os.environ['TML_ARM']}",
         f"Name=tag:tml:zone,Values={zone}", "Name=instance-state-name,Values=running",
         "--query", "Reservations[].Instances[].InstanceId", "--output", "text"],
        capture_output=True, text=True, check=True).stdout.split()
    if len(out) != 1:
        raise RuntimeError(f"expected one running {zone} host, found {out}")
    return out[0]


def host_exec(zone, shell):
    """Run a shell command on the zone host (aws only). Returns (exit, output)."""
    iid = _instance(zone)
    cid = subprocess.run(
        ["aws", "ssm", "send-command", "--instance-ids", iid, "--document-name", "AWS-RunShellScript",
         "--parameters", json.dumps({"commands": [shell]}), "--query", "Command.CommandId", "--output", "text"],
        capture_output=True, text=True, check=True).stdout.strip()
    for _ in range(120):
        time.sleep(2)
        r = subprocess.run(["aws", "ssm", "get-command-invocation", "--command-id", cid, "--instance-id", iid,
                            "--output", "json"], capture_output=True, text=True)
        if r.returncode != 0:
            continue
        inv = json.loads(r.stdout)
        if inv["Status"] in ("Success", "Failed", "TimedOut", "Cancelled"):
            return inv.get("ResponseCode", -1), inv.get("StandardOutputContent", "")
    raise RuntimeError(f"command {cid} on {zone} did not finish")


# ------------------------------------------------------------------------ common

def containers(zone):
    """Names of running containers in a zone (named tml-<zone>-<service>)."""
    if TARGET == "local":
        _, raw = _docker("GET", "/containers/json")
        names = [n.lstrip("/") for c in json.loads(raw) for n in c["Names"]]
    else:
        _, out = host_exec(zone, "docker ps --format '{{.Names}}'")
        names = out.split()
    return sorted(n for n in names if n.startswith(f"tml-{zone}-"))


def inspect(name):
    if TARGET == "local":
        _, raw = _docker("GET", f"/containers/{name}/json")
        return json.loads(raw)
    zone = name.split("-")[1]
    _, out = host_exec(zone, f"docker inspect {name}")
    return json.loads(out)[0]


def exec_in(name, argv, user=None):
    """Run argv inside a container, optionally as another user. Returns (exit, output)."""
    if TARGET == "local":
        spec = {"AttachStdout": True, "AttachStderr": True, "Tty": True, "Cmd": argv}
        if user is not None:
            spec["User"] = user
        status, raw = _docker("POST", f"/containers/{name}/exec", spec)
        if status != 201:
            return -1, raw.decode(errors="replace")
        eid = json.loads(raw)["Id"]
        _, out = _docker("POST", f"/exec/{eid}/start", {"Detach": False, "Tty": True})
        _, meta = _docker("GET", f"/exec/{eid}/json")
        return json.loads(meta).get("ExitCode", -1), out.decode(errors="replace")
    zone = name.split("-")[1]
    quoted = " ".join("'" + a.replace("'", "'\"'\"'") + "'" for a in argv)
    as_user = f"-u {user} " if user is not None else ""
    return host_exec(zone, f"docker exec {as_user}{name} {quoted}")
