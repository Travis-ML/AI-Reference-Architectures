"""TML lab stopper: nightly stop, time-to-live reaper, and budget brake.

Invoked three ways:
  {"mode": "nightly"}   from the nightly schedule. Stops every running instance
                        tagged tml:cell, except those whose tml:keep-running tag
                        equals today's UTC date (YYYY-MM-DD).
  {"mode": "reaper"}    from the reaper schedule. Stops running instances whose
                        tml:expires (RFC 3339) is in the past, and reports every
                        cell with expired resources. It never deletes anything:
                        deletion is terraform destroy, run by a person, so state
                        and reality do not diverge.
  SNS message           from the budget topic. Brake: stops every running
                        tml:cell instance, keep-running or not, and sets the
                        /tml/brake parameter to "on". Every cell root refuses to
                        apply while the brake is on. Destroy still works.

Stopping is reversible. Nothing here terminates, deletes, or detaches anything.
"""

import datetime as dt
import json
import os

import boto3

ec2 = boto3.client("ec2")
ssm = boto3.client("ssm")
sns = boto3.client("sns")

TOPIC = os.environ["ALERT_TOPIC_ARN"]
BRAKE_PARAM = os.environ["BRAKE_PARAMETER"]


def _tags(instance):
    return {t["Key"]: t["Value"] for t in instance.get("Tags", [])}


def _running_lab_instances():
    paginator = ec2.get_paginator("describe_instances")
    pages = paginator.paginate(
        Filters=[
            {"Name": "tag-key", "Values": ["tml:cell"]},
            {"Name": "instance-state-name", "Values": ["running", "pending"]},
        ]
    )
    for page in pages:
        for reservation in page["Reservations"]:
            for instance in reservation["Instances"]:
                yield instance


def _stop(ids, reason):
    if ids:
        ec2.stop_instances(InstanceIds=ids)
    sns.publish(
        TopicArn=TOPIC,
        Subject=f"TML lab: {reason}"[:100],
        Message=json.dumps({"reason": reason, "stopped": ids}, indent=2),
    )


def nightly():
    today = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%d")
    to_stop, kept = [], []
    for inst in _running_lab_instances():
        if _tags(inst).get("tml:keep-running") == today:
            kept.append(inst["InstanceId"])
        else:
            to_stop.append(inst["InstanceId"])
    if to_stop or kept:
        _stop(to_stop, f"nightly stop ({len(kept)} kept running by tml:keep-running={today})")


def reaper():
    now = dt.datetime.now(dt.timezone.utc)
    expired, cells = [], set()
    for inst in _running_lab_instances():
        tags = _tags(inst)
        raw = tags.get("tml:expires")
        try:
            when = dt.datetime.fromisoformat(raw.replace("Z", "+00:00")) if raw else None
        except ValueError:
            when = None
        if when is None or when < now:
            expired.append(inst["InstanceId"])
            cells.add(tags.get("tml:cell", "?"))
    if expired:
        _stop(expired, f"expired or unparseable tml:expires in cells {sorted(cells)}; run terraform destroy")


def brake(message):
    ids = [i["InstanceId"] for i in _running_lab_instances()]
    ssm.put_parameter(Name=BRAKE_PARAM, Value="on", Type="String", Overwrite=True)
    _stop(ids, "BUDGET BRAKE: all lab instances stopped, applies refused until /tml/brake is set to off")


def handler(event, context):
    if isinstance(event, dict) and "Records" in event:
        for record in event["Records"]:
            brake(record.get("Sns", {}).get("Message", ""))
        return {"mode": "brake"}
    mode = (event or {}).get("mode")
    if mode == "nightly":
        nightly()
    elif mode == "reaper":
        reaper()
    else:
        raise ValueError(f"unknown mode {mode!r}")
    return {"mode": mode}
