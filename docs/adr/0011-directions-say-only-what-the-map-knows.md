# ADR 0011 — Directions say only what the map knows

- **Status:** Accepted, not implemented yet (#297, #300)
- **Date:** 2026-12-24

## Context

A student already sees their timetable in SINU. What no system of the university answers is where a
class is, how to get there, and when to leave. KApp holds both halves of that answer, the timetable
and the campus map, so joining them is what makes it worth opening.

The obvious way to do it is a line on the plan from the entrance to the door, as Mappedin does. The
map's data does not allow it today. Counted in the seeds on 2026-12-24:

- None of the 71 teaching rooms of Edificio Central has a place on its floor. Its floors draw 126
  spaces of type `OTHER`, and 123 of them are still called "Sin identificar".
- Of its nine floors, only P1 has an outline, doors and corridors.
- Every floor's accessibility is `UNKNOWN`.

What it does know, for every one of those rooms, is the building, its street address, the floor and
the wing.

## Decision

**Directions are a list of steps built from what is known, and they say how precise they are.**

- `GET /api/map/directions` answers steps, not a path: walk to the building, enter, take a stair or a
  lift, find the room. Each step is data. The clients write the sentence.
- The answer carries its `precision`: `ROOM`, `WING`, `FLOOR` or `BUILDING`. A client shows it.
- A stair or a lift is named only when the same `verticalCode` stands on both floors.
- Walking time between buildings is an estimate from their footprints, and is labelled as one.
- "Without stairs" answers `UNKNOWN` until somebody has checked. It is never assumed.
- **Rooms are matched to the plan by people**, in the portal's "Ubicar salones" (#299). No script
  guesses which rectangle is room 405.

## Consequences

- It is useful now, for every room in the inventory, and it improves as rooms are matched, with no
  release of the apps.
- There is no line on the plan. That needs doors, walkable corridors and outlines on every floor. The
  contract can add a path to a step later without breaking a client.
- The screen admits what it does not know. That is less impressive than a line, and it does not send
  anybody to the wrong door.

## Alternatives considered

- **A route computed over the empty space between rooms.** The plans have no outlines, so that space
  runs out of the building, and the destination has no place on the plan anyway.
- **Placing rooms by a numbering pattern.** Nothing in the data confirms one, and a wrong room is
  worse than an unknown one.
- **Waiting until every floor is surveyed.** It would keep the most useful thing KApp can say behind
  months of drawing.
