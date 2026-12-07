#!/usr/bin/env python3
"""Arm diff check, L-12 / PF-06 (blueprint §4.7).

Compares the planned values of the same cell planned for both arms and fails if
anything differs that is not tagged tml:control = "true". This is what turns "the
only delta between arms is the controls" from an assertion into a check.

Both plans must be made from an empty state, so every resource is a create. Use
arm-plans.sh, which does that in a throwaway workspace. A plan made against a
live cell is refused: a no-op compared with a replacement makes every computed
value look like an arm difference.

Normalization: the strings "undefended" and "defended" are replaced by <ARM> in
addresses and values, so names and the tml:arm tag do not count as differences.
Values unknown until apply are absent from both plans and compare equal.
Exit 0 and a one-line summary when clean; exit 1 with every violation otherwise.
"""

import json
import sys


def norm(value):
    if isinstance(value, str):
        return value.replace("undefended", "<ARM>").replace("defended", "<ARM>")
    if isinstance(value, list):
        return [norm(v) for v in value]
    if isinstance(value, dict):
        return {norm(k): norm(v) for k, v in value.items()}
    return value


def resources(plan):
    out = {}

    def walk(module):
        for r in module.get("resources", []):
            out[norm(r["address"])] = norm(r.get("values", {}))
        for child in module.get("child_modules", []):
            walk(child)

    walk(plan.get("planned_values", {}).get("root_module", {}))
    return out


def is_control(values):
    for key in ("tags", "tags_all"):
        tags = values.get(key) or {}
        if isinstance(tags, dict) and tags.get("tml:control") == "true":
            return True
    return False


def not_from_empty(plan):
    """Addresses whose planned action is anything but a create (or a data read)."""
    bad = []
    for rc in plan.get("resource_changes", []):
        actions = rc.get("change", {}).get("actions", [])
        if actions not in (["create"], ["read"]):
            bad.append(f"{rc['address']} ({'/'.join(actions)})")
    return bad


def main(a_path, b_path):
    plans = [json.load(open(a_path)), json.load(open(b_path))]
    for path, plan in zip((a_path, b_path), plans):
        bad = not_from_empty(plan)
        if bad:
            print(f"{path}: not planned from an empty state ({len(bad)} resources are not creates, "
                  f"e.g. {bad[0]}). Use arm-plans.sh.")
            return 2
    a = resources(plans[0])
    b = resources(plans[1])
    violations, controls = [], 0
    for addr in sorted(set(a) | set(b)):
        va, vb = a.get(addr), b.get(addr)
        if va == vb:
            continue
        if (va is not None and is_control(va)) or (vb is not None and is_control(vb)):
            controls += 1
            continue
        if va is None or vb is None:
            violations.append(f"{addr}: present in one arm only and not tagged tml:control")
        else:
            keys = sorted(k for k in set(va) | set(vb) if va.get(k) != vb.get(k))
            violations.append(f"{addr}: differs in {keys} and not tagged tml:control")
    if violations:
        print("\n".join(violations))
        return 1
    print(f"clean: {controls} differing resources, all tagged tml:control; {len(set(a) | set(b))} resources compared")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
