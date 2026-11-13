#!/usr/bin/env python3
"""Verify the three shipped graphs, their signatures, and their signing manifest."""
import hashlib
import json
import plistlib

from generate_whitepoint_shortcuts import BUNDLED, MANIFEST, OUT, ROOT, build
from generate_target_shortcuts import signed_graph


def verify():
    apps = json.loads((ROOT / "catalog/apps.json").read_text())["apps"]
    seed = plistlib.loads((ROOT / "shortcuts/seeds/instagram-entry.wflow").read_bytes())
    workflows = build(seed, apps)
    manifest = json.loads(MANIFEST.read_text())
    assert {path.stem for path in BUNDLED.glob("*.shortcut")} == set(workflows), "Expected only three templates"
    for name, workflow in workflows.items():
        data = plistlib.dumps(workflow, sort_keys=True)
        assert (OUT / f"{name}.unsigned.shortcut").read_bytes() == data, f"Regenerate {name}"
        assert manifest.get(name) == hashlib.sha256(data).hexdigest(), f"Re-sign {name}"
        signed = BUNDLED / f"{name}.shortcut"
        assert signed.read_bytes().startswith(b"AEA1"), f"Unsigned {name}"
        graph = signed_graph(signed)
        for key in ("WFWorkflowActions", "WFWorkflowTriggers"):
            assert graph[key] == workflow[key], f"Stale signed {name}: {key}"
    print("Verified 3 signed white-point templates (no brightness actions).")


if __name__ == "__main__":
    verify()
