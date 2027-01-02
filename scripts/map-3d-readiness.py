#!/usr/bin/env python3
"""What each floor of the map's seed still lacks before it could be raised in 3D: rooms, walls and corridors told apart.

    python3 scripts/map-3d-readiness.py

A floor is ready when its walls around are traced (`outline`), its corridors have an area (spaces of type CORRIDOR),
every listed space has a shape and a known type, and every drawn room has a door.
"""

import glob
import json
import os

SEEDS = os.path.join(os.path.dirname(__file__), "..", "app/backend/microservices/map-service/src/main/resources/db/seed/map")
# Spaces one does not walk into through a door.
NO_DOOR = {"CORRIDOR", "STAIRS", "ELEVATOR", "TERRACE", "ENTRANCE"}


def floor_report(floor):
    spaces = floor.get("spaces", [])
    drawn = [s for s in spaces if len(s.get("shape") or []) >= 3]
    rooms = [s for s in drawn if s.get("typeCode") not in NO_DOOR]
    return {
        "spaces": len(spaces),
        "undrawn": len(spaces) - len(drawn),
        "unknown": sum(1 for s in drawn if s.get("typeCode") == "OTHER"),
        "no_door": sum(1 for s in rooms if not s.get("doors")),
        "walls": bool(floor.get("outline")),
        "corridor_areas": sum(1 for s in drawn if s.get("typeCode") == "CORRIDOR"),
        "corridor_lines": len(floor.get("corridors") or []),
    }


def ready(report):
    return (report["spaces"] > 0 and report["walls"] and report["corridor_areas"] > 0
            and not (report["undrawn"] or report["unknown"] or report["no_door"]))


def main():
    total = done = 0
    print("floor        spaces undrawn unknown no-door walls corridor-areas corridor-lines")
    for path in sorted(glob.glob(os.path.join(SEEDS, "*.json"))):
        with open(path, encoding="utf-8") as file:
            building = json.load(file)
        for floor in building.get("floors", []):
            r = floor_report(floor)
            total += 1
            done += ready(r)
            print(f"{building['code']:5} {floor['code']:5} {r['spaces']:6} {r['undrawn']:7} {r['unknown']:7} {r['no_door']:7} "
                  f"{'yes' if r['walls'] else 'no':5} {r['corridor_areas']:14} {r['corridor_lines']:14}")
    print(f"{done} of {total} floors ready")


if __name__ == "__main__":
    main()
