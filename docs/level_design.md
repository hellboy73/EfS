# level_design.md — per-level, per-sector breakdown

15 boards, `1-1` .. `5-3` (`design_technical.md` 11.45: 5 levels x 3 sectors,
one fixed torus size for every sector). This file is where each board's
content gets decided: mission, population, station, and any scripted
event/trigger it needs. It does not replace the other docs — it is where their
per-sector consequences land:

- **Narrative** (what happens, why, what the briefing/radio says) is
  `story.md` / `story_levels.md` / `story_full.md`, the author's own — this
  file does not invent story beats, only records the gameplay shape a
  decided beat needs.
- **Engine facts** (what a mission type can check, what a trigger/condition
  can be, RAM/GPU budgets) belong in `design_technical.md` once fixed, and
  are tracked as open in `open_questions.md` (F1 mission types, F9 enemy
  pool/conditions, H5 sector-flags-for-the-tunnel, E11 stations) until then.
- When a board's row here is filled in, the level editor
  (`tools/level_editor.py`) and `levels.s` are what actually build it; this
  file is the plan, not the data.

**The campaign outline (2026-11-27) is in [`campaign.md`](campaign.md):** five
chapters of three sectors, each sector in a zone, with working names and what
happens in every sector. The tables below are to be filled from it; where it
disagrees with the L4 notes here, the outline is newer and the L4 notes are to be
reconciled (the old L4 RESCUE is now chapter 3).

Only L4 has a settled per-sector breakdown so far (`design_technical.md`
11.46). Everything else below is a skeleton to fill in.

## How to read a sector's row

- **Mission** — one of the built kinds (`gate.s` `MS_ROCKS` / `MS_FOES` /
  `MS_OPEN`) or a still-open one (F1: survive/traverse).
- **Station** — none, or a human base (`base.s`, `design_technical.md` 11.46
  §11.46/48), and its state (working / silent / under siege / wreck).
- **Population** — what's new or notable about the rocks/enemies, relative to
  the level's own gameplay element in `story.md`.
- **Script/triggers** — anything beyond "mission done opens the gate": a
  scripted arrival, a condition on an enemy's spawn (F9), a flag the tunnel's
  debrief reads afterward (H5). Blank until we decide EfS needs one here.

## The picture between sectors (the user, 2026-11-23; BUILT 2026-11-30)

**Built** (`design_technical.md` 59): the fifteen pictures in
`assets/png/bitmaps/1-1.png` .. `5-3.png` are in the cartridge and shown before
every sector with its number, name and PUSH FIRE. The text under the picture is
still to be written.

Decided, for the art and the texts that go with each board:

- **One picture before each sector**, shown with text. It serves as both the
  *debrief* of what just happened and the *brief* of what is about to - it shows the
  context, either what has just occurred or what is about to.
- **Size: about 300 x 300 px**, so the text under it is short. If more is needed: a
  scroll, or pages of text overwriting one another that explain what is to be done.
- **A sector with no distinctive story beat gets a neutral space scene**, which may be
  reused by several sectors, so the count is 15 at most and probably fewer.
- **Order of work:** write each sector's scenario first (the row below), then decide
  what the picture shows and what the text says; the art follows.
- Budget: a 300 x 300 picture is a bitmap of the kind `story.md`'s budget note prices
  (about 2 banks of a 32-bank cart for a full screen) - the real cost of 300 x 300 and the
  colour depth are still to be measured (`open_questions.md` F2/F3, H5/H6).

---

## First drafts in `levels.s` (2026-11-30)

All fifteen sectors exist as levels 6..20 of levels.s (`design_technical.md`
58), picked from the title's LEVEL SELECT. In the game they are LEVEL 1..15
(61); the chapter is a heading. They are **first drafts** to fly and argue
with, built from `campaign.md` and `levels_missions.md` using only the gate's
built missions - the second track (tutorial / story steps, F10) is not there
yet. In the editor the names carry the number without the dash ("11
PERIMETER"). "Reserve" = dormant records (KIND +128) woken while fewer than FCAP are
alive; in the outer zone the first four are drawn ghosts.

| level (chapter-sector) | name | zone | gate | station | population (scatter 192/128/64/32/16 + placed) | FCAP |
|---|---|---|---|---|---|---|
| 1 (1-1) | PERIMETER | inner | rocks 0..1 | base | 6/8/12/12/12, three 192s round the base; a docked freighter | 0 |
| 2 (1-2) | FREIGHT LANE | inner | rocks 0..1 | base | 4/8/14/22/28 (Saturnium), a line of 128s on the lane; docked + two flying freighters | 0 |
| 3 (1-3) | THE FALSE ROCK | outer | rocks 0..1 | - | 3/6/14/16/16, two 192 + two 128 ghost rocks; three ghost UFOs that never wake | 0 |
| 4 (2-1) | UNDER THE FIELD | void | rocks 0..1 | field | small scatter; inside the field two 192s + two 128s + two 64s, drillers on three; one dormant UFO by the exit (never woken until the script) | 0 |
| 5 (2-2) | WAKING | outer | foes | - | two UFOs, two pulsars (laser); two 128 ghost rocks; six dormant (UFOs, pulsars) | 4 |
| 6 (2-3) | DEBRIEF | inner | rocks 0..1 + foes | base | a lone UFO by the base, two pulsars, docked freighter | 0 |
| 7 (3-1) | MINES | outer | foes | - | four mines in the open, two UFOs, a 192 ghost rock; four dormant | 4 |
| 8 (3-2) | THE TOWER | void | foes | field | inside: 192s with drillers, 128s, 64s and 32s for the EMP + jump out; two UFOs outside; four dormant | 3 |
| 9 (3-3) | THE WAY BACK | outer | foes | - | every kind: drillers on two rocks, UFO, pulsar, two mines; eight dormant | 5 |
| 10 (4-1) | REPRISAL | inner | foes | base under siege | no freighters; four UFOs round the base, two pulsars; four dormant | 5 |
| 11 (4-2) | COUNTERSTRIKE | outer | foes | - | denser rock (6/10/16/16/16), three ghost rocks with driller passengers; pulsar-heavy - unlike 33 | 5 |
| 12 (4-3) | THE SOURCE | void | foes | field | only 32s and 16s outside; big rocks inside with four drillers; a ring of six mines round the field; four dormant | 5 |
| 13 (5-1) | RETREAT | outer | foes | - | three UFOs, a pulsar, two mines, a ghost rock; six dormant | 5 |
| 14 (5-2) | THE RUINS | inner | foes | base wreck | two wrecked freighters, six mines; five dormant aliens | 4 |
| 15 (5-3) | BREAKOUT | outer | foes | - | the biggest pool: driller, three UFOs, two pulsars, two mines; eight dormant | 5 |

To change: `tools/level_editor.py` (positions, seeds) or the numbers by hand.
Bank 8 has 3,756 B left since the tunnel's picture moved out (`design_technical.md` 60).

---

## LEVEL 1 — SENSOR ANOMALY (clear the field)

| sector | mission | station | population | script/triggers |
|---|---|---|---|---|
| 1-1 | | | | |
| 1-2 | | | | |
| 1-3 | | | | |

## LEVEL 2 — CONTACT (survive first contact)

| sector | mission | station | population | script/triggers |
|---|---|---|---|---|
| 2-1 | | | | |
| 2-2 | | | | |
| 2-3 | | | | |

## LEVEL 3 — HUNT (get through the region)

| sector | mission | station | population | script/triggers |
|---|---|---|---|---|
| 3-1 | | | | |
| 3-2 | | | | |
| 3-3 | | | | |

## LEVEL 4 — RESCUE (save the survivor)

Settled, `design_technical.md` 11.46:

| sector | mission | station | population | script/triggers |
|---|---|---|---|---|
| 4-1 | | none | | radio: fragments of a distress call, bearing unsure (instruments lie) |
| 4-2 | | none | | a wreck along the way |
| 4-3 | | the siege station — working, then falls | UFOs holding station round it, firing, until they see the ship | station falls scripted, only in the player's presence (how "presence" is measured is still open — `open_questions.md` under 11.46) |

Open under this level (`open_questions.md`, 11.46's TBD list): what counts as
"in the player's presence", how long after that the station falls, what
becomes of the UFOs once it has, how far off they "see" the ship, what the
fall's pieces are and how long they last, whether the wreck is solid or a
picture.

## LEVEL 5 — ESCAPE (reach the exit alive)

| sector | mission | station | population | script/triggers |
|---|---|---|---|---|
| 5-1 | | | | |
| 5-2 | | | | |
| 5-3 | | | | |

---

## Standing questions this file will keep bumping into

- **Which sectors get a station** (`open_questions.md` E11): only 4-3 is
  fixed. Candidates floated so far: 1-1 (the station the field is cleared
  for), a dark/silent station in L3.
- **The trigger/condition vocabulary** is not built yet — only sketched for
  enemy spawns (F9: room / after N seconds / ship within R of a point /
  mission done / previous entry dead). Whether story-level triggers (own a
  weapon, kill a specific foe, cross an invisible marker, a sector-wide
  timer regardless of position) reuse that same record-and-condition
  mechanism, or need their own, is still open — this is where a sector's row
  will surface what the vocabulary actually needs to cover.
- **A sector needing two mission conditions at once** (F1) — e.g. "keep the
  laser before the gate opens" — is unresolved; the mission field above is
  one value today (`GTMIS`/`GTMPR`, `gate.s`).
- **A proposal for both** (2026-11-24): `open_questions.md` F10 - one list of
  "condition -> action" rules a sector, each firing once, with a sector clock and a
  HUD countdown (time limits, defend/escort/escape missions). Not built; this
  table's script/triggers column is what will say if its vocabulary is enough.
