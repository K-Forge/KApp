#!/usr/bin/env python3
"""
Gives the mobile demos what the map service answers about the campus from above: each building's
`footprint` and the `ground` around the Sede Principal.

    scripts/export-demo-map.py            # writes
    scripts/export-demo-map.py --check    # fails if the demo is not what the seeds give

Both come from what map-service itself loads (db/seed/map and db/ground), in the shape of
docs/api/map.openapi.yaml, so the demo and the real app read them with the same decoder. Nothing
here is typed or adjusted by hand: change the seeds and run this again. The folder is shared by
the Android and iOS demos.

Standard library only.
"""
import json
import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RESOURCES = os.path.join(REPO, "app", "backend", "microservices", "map-service", "src", "main", "resources", "db")
DEMO = os.path.join(REPO, "app", "frontend", "mobile", "kotlin", "app", "src", "demo", "assets", "demo",
                    "get", "api", "map")
PART_KEYS = ["lot", "floors", "lowestFloor", "basements", "wing", "ring"]


def read(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def buildings():
    """The demo's buildings, each with the footprint its seed has; the rest of each one is left as it is."""
    out = read(os.path.join(DEMO, "buildings.json"))
    for building in out:
        seed = read(os.path.join(RESOURCES, "seed", "map", building["code"].lower() + ".json"))
        building["footprint"] = [{k: part[k] for k in PART_KEYS if part.get(k) is not None}
                                 for part in seed.get("footprint", [])]
    # An outline is one line, so the file stays readable: it is set aside, and put back after indenting.
    rings = []
    for building in out:
        for part in building["footprint"]:
            rings.append(json.dumps(part["ring"], separators=(",", ":")))
            part["ring"] = f"@ring{len(rings) - 1}@"
    text = json.dumps(out, ensure_ascii=False, indent=4)
    for index, ring in enumerate(rings):
        text = text.replace(f'"@ring{index}@"', ring)
    return text + "\n"


def ground():
    """The ground of the Sede Principal, whole, without the spaces."""
    data = read(os.path.join(RESOURCES, "ground", "sede-principal.json"))
    return data["campus"], json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n"


def main():
    check = "--check" in sys.argv[1:]
    campus, ground_text = ground()
    wanted = {os.path.join(DEMO, "buildings.json"): buildings(),
              os.path.join(DEMO, "campuses", campus, "ground.json"): ground_text}
    stale = []
    for path, text in wanted.items():
        current = None
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                current = f.read()
        if current == text:
            continue
        stale.append(os.path.relpath(path, REPO))
        if not check:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
    if check and stale:
        sys.exit("Stale, run scripts/export-demo-map.py: " + ", ".join(stale))
    print("written: " + ", ".join(stale) if stale else "nothing to change")


if __name__ == "__main__":
    main()
