# campaign.md — five chapters, fifteen sectors

The campaign's skeleton, from the user's outline (`draft_scenariusza.html`,
2026-11-27). It sits **between** `story.md` (the fiction and what it commits the
engine to) and `level_design.md` (the per-sector tables the level editor builds
from): it says what happens, where, and why, chapter by chapter. The per-sector
rows of `level_design.md` are filled from here.

**Words.** A **chapter** is one of the campaign's five (what `story.md` calls a
"level"); a **sector** is one board, `1-1` .. `5-3`, three to a chapter; a
**zone** is the third axis, set per sector (`levels.s` `ZONE`, design_technical 52):

| zone | where | what the zone has (the code) | what it means in the fiction |
|---|---|---|---|
| 1 INNER | the near neighbourhood | the human base, the freighters | ours: safe-ish ground, the thing to defend |
| 2 OUTER | the farther reaches | rock ghosts and dormant enemies (`ghosts.s`) | Saturnium-rich rock; the aliens use it as camouflage |
| 3 VOID | what the aliens hold | the force field and its tower (`ffield.s`) | their mining fields, shielded |

Zones are **not** the campaign's order: a sector picks its zone and a chapter
moves between them. That settles the question left open in design_technical 52.

---

## The five chapters (working names — the user decides)

| # | name | one line | the player learns / gets | old name |
|---|---|---|---|---|
| 1 | SENSOR ANOMALY | clear the ground; something is wrong with the rocks - it ends on the first glimpse of them | fly, shoot, teleport (costs Saturnium); ghosts seen, not fought | MINING ZONE + SENSOR ANOMALY |
| 2 | CONTACT | first look under their field; they wake; we bring a report | the force field, drillers, the pulsars (laser) | CONTACT |
| 3 | RESCUE | our people are in their hands; the EMP takes the tower | mines, the EMP, waves that replace the dead | (was L4) |
| 4 | SIEGE | they come for the base; we go for the source | defending the base; the tower as a target | (HUNT's pursuit folded in) |
| 5 | ESCAPE | nothing to return to; out of the rings, to Titan | nothing new — everything at once | ESCAPE |

Sector names 4-1..4-3 and 5-3 were renamed 2026-12-04 (REPRISAL, COUNTERSTRIKE, THE SOURCE, BREAKOUT). Alternatives for the chapter: 4 = REPRISAL or SOURCE; 3 = THE
TOWER. HUNT is retired as a chapter name: its mechanic (they find you and give
chase) is what waves and sieges are in chapters 3-5.

### The zone rhythm (as outlined)

|  | x-1 | x-2 | x-3 |
|---|---|---|---|
| **1** | inner | inner | outer |
| **2** | void | outer | inner |
| **3** | outer | void | outer |
| **4** | inner | outer | void |
| **5** | outer | inner | outer |

Not "one of each zone per chapter": 1, 3 and 5 repeat a zone. What the pattern
does give: **the void is visited three times, each one a step up** — 2-1 *look*,
3-2 *rescue*, 4-3 *destroy*; the inner zone is home (1-1, 1-2, 2-3, 4-1) and then
a ruin (5-2); and **every chapter but the first ends on a sector that is not the
easy one**.

---

## Chapter 1 — SENSOR ANOMALY

*Routine. The player learns the ship; the first crack in "no threat".*

| sector | zone | what happens | mission | working title |
|---|---|---|---|---|
| 1-1 | inner | The basics: flying, shooting. Clear the largest rocks round the base. | rocks | PERIMETER |
| 1-2 | inner | Clear the field for the transports (freighters). Learn to teleport: **collect Saturnium to make the jump**. | rocks + Saturnium | FREIGHT LANE |
| 1-3 | outer | Scout the farther ground and the **source of the false readings**. UFO ghosts turn up but are hard to find and **cannot be woken**. The gate opens when **all the largest rocks are destroyed — some of them ghosts** (big, and on the radar), so the player has to find the hidden ones: the message **destroy the ghost rock, collect samples**, then the tunnel opens. | the largest rocks (`MS_ROCKS` 0), ghosts included | THE FALSE ROCK |

Needs: freighters (built, `freight.s`); teleport on Saturnium (built);
ghosts that sleep for good in this sector (built: `gh_wake` is never called);
the gate is the ordinary `MS_ROCKS` on the largest class - the only check is that a ghost rock counts in `RKLIVE` while it is hidden (to verify in `ghosts.s`).

## Chapter 2 — CONTACT

*The first time under their field. Ends with a lie told to us by silence.*

| sector | zone | what happens | mission | working title |
|---|---|---|---|---|
| 2-1 | void | **First visit, by accident: a look, and nothing more.** The player teleports under the force field (the only way in) and sees what is inside: big rocks with drillers, and the **tower**, which shows on the radar. **There is no EMP yet, so the tower cannot be touched** (no switching it off, so no way to shoot it either). The player may shoot drillers on the rocks and collect Saturnium for the jump back out. **The mission (2026-11-30, `levels_missions.md`):** break the largest rocks - the ones the drillers ride, so the drillers are woken though they need not be killed - and, in parallel, touch the field, get inside, and see the tower; seeing it wakes **one UFO near the exit**, which need not be killed either. | rocks 0..1 + field touched, inside, tower seen | UNDER THE FIELD |
| 2-2 | outer | The aliens on the board are asleep too (ghosts) and wake **gradually as the others are killed**. Destroy all of them; **get the laser** (the first pulsars), try it, break the ghost rocks. | foes (+ ghost rocks) | WAKING |
| 2-3 | inner | **Hand in the report and the samples at the base.** A lone UFO near the base, and pulsars. Clear the largest rocks and the enemies, then fly near the base: the report flies from the ship into the base (REPORT DELIVERED). The **distress signal from a single rescue capsule** that can be followed is on the picture between sectors, not in the sector (2026-11-30). | rocks 0..1 + foes, then report to base | DEBRIEF |

Needs: the field and the drillers on rocks (built); progressive waking
(F10 `A_WAKE g` — a *chain* "wake the next when one dies" is the user's rule and
`C_FOES n` + `A_WAKE` covers it); the laser as a pickup (built, `pulsar.s`/`laser.s`);
the scripted turn at 2-3 (Open 4).

## Chapter 3 — RESCUE

*Our crews are missing. The tower is the way in, and the EMP is the key.*

| sector | zone | what happens | mission | working title |
|---|---|---|---|---|
| 3-1 | outer | Clear the in-between sector of enemies. **The first EMP mines are here, in the open, before the player is back in the void:** the player takes the technology from them and is made to try it. The mines are also used against us. (3-1's picture: a UFO takes the capsule and another flees through the wormhole.) | foes, EMP pickup | MINES |
| 3-2 | void | **Second visit: a rescue** (the same tower), reached by **following the signal of the capsule**. Switch off the **tower with the EMP** (the first time the player can); the tower gives up the pilots - as many as lives lacking, at least one. Then go back. Inside there must be **rocks enough that the Saturnium pays for the EMP and the teleport out of the field** - and note the tension: clear the rocks and the EMP switches the tower off for good, but the Saturnium is gone. | tower, the capsule | THE TOWER |
| 3-3 | outer | **The fight on the way back.** Aliens come in waves; each one killed is replaced by a new one (perhaps another kind), waking from sleep and camouflage. **Every enemy type is here now.** | foes (waves) | THE WAY BACK |

Needs: mines (built, `empmine.s`); the EMP and the tower that only it takes
down (built, `emp.s`, `ffield.s`); the capsule caught and returned (the tunnel's
lifepod and `capsule.s` exist — what is *new* is a capsule held by a tower, and a signal to follow);
replacement waves (F9 "the previous entry is dead" chain, not built);
Saturnium accounting inside the field so the player cannot be stuck (a level
design check, not code).

## Chapter 4 — SIEGE

*They attack the place we return to. Then there is nowhere left but their side.*

| sector | zone | what happens | mission | working title |
|---|---|---|---|---|
| 4-1 | inner | **The aliens attack our base and we defend it.** Some flee through the gate. UFOs and pulsars here. | defend / foes | REPRISAL |
| 4-2 | outer | The way back, again: waves, each kill replaced, enemies waking from camouflage. | foes (waves) | COUNTERSTRIKE |
| 4-3 | void | **Third visit (tower C): the attempt to beat them at the source.** Mines round the field and many enemies. **Destroy the tower with the EMP, but first remove the rocks from inside** (so the EMP puts it off for good, and it can be shot) — there are drillers on them. **An artefact falls from the tower**: the map. It shows the aliens' numbers far beyond anything we can fight, so the war is lost and the only way is out. | tower dead, then the map picked up (the gate stays shut without it) | THE SOURCE |

Needs: the base's scripted fall (A_KILLBASE) or defended-for-N-seconds
(F10 `A_CLOCK`); enemies that flee through the visible gate (Open 5);
4-2 duplicates 3-3's shape — they must differ (Open 6); the order inside 4-3
(rocks first, then tower) is a mission chain, `C_ROCKS` then the tower.

## Chapter 5 — ESCAPE

*Nothing to go back to.*

| sector | zone | what happens | mission | working title |
|---|---|---|---|---|
| 5-1 | outer | Fighting on the way back. | foes (waves) | RETREAT |
| 5-2 | inner | **The bases and the transports are found destroyed, the area mined**, and the aliens appear once the wreckage is discovered. There is nothing to return to: **get out of Saturn's rings, to Titan.** | survive / reach the gate | THE RUINS |
| 5-3 | outer | **The hardest fight**: many waves of aliens one after another, waking from sleep. The last sector. | foes (waves) → ENDING | BREAKOUT |

Needs: base as a wreck (built for 4-3's fall; one more state of the same
object); a mined zone-1 sector; the largest wave pool in 5-3 within the
enemy budget (11.49, F9).

---

## The spine — what the story is, put together

The outline and `story.md` agree more than they differ. One reading that
joins them, **offered, not decided**:

1. **The aliens hide in the Saturnium.** It is their cloak (story.md). In the
   outer zone the rocks are soaked in it and the aliens sleep inside the
   camouflage (ghosts). Mining it tears the veil — the cause of the lying
   instruments and the lost ships.
2. **The void is where they mine, and the tower is the heart of each field.**
   The field keeps us out; only a teleport (Saturnium) gets in, and only the EMP
   switches the tower off. **Three visits (decided 2026-11-29):** 2-1 a look - we
   see the tower and cannot touch it; 3-2 a rescue, found by following a
   capsule's signal, the first time the EMP is used on it; 4-3 the attempt to
   defeat them at the source. **One and the same tower**; in 3-2 it only has to
   be switched off, in 4-3 it must be destroyed (J below; destroying it in 3-2 is
   a loophole that scores points).
3. **The tower holds as many pilots as we lack (decided 2026-11-29, replacing
   "two or three" and then "one").** The aliens took a rescue capsule drifting in
   the wormhole (the picture shows one); its distress signal is followed to the
   tower. **The number rescued in 3-2 = the lives short of the starting 3 at the
   start of 3-1, and never fewer than one.** 3-1's opening text explains the
   picture: the tower may hold one pilot or more. So 3-2 is the chance to
   restore strength before the second half. A player so good that he lost no
   pilot (or picked every lost one up in the tunnel) still gets **one**; and a
   player who has *more* than 3 (extra ships are won for points) also gets one.
   Capsules caught in the tunnel (11.45) are a second source of the same thing.
4. **The tower is not the end (decided).** We go home believing the aliens are
   beaten with their base. It is **one of hundreds** of such towers round
   Saturn. It is learned in **two false victories**: after 3-2 we think we won
   (4-1 shows they strike back); after 4-3 we think we hit the source (5-1's
   console shows the map of hundreds of towers, read from the artefact).
5. **The motive** from story.md (they want to stay hidden, so they destroy what
   is known about them): the siege (4-1) and the ruins (5-2) *are* that
   motive acting — the base is a record, and they wipe records. The tower
   (4-3) is the last place the record could be undone.
6. **"Get out with what is known"** (story.md's goal) is the artefact from
   tower C: the map of the aliens' bases, and so of how many they are. It is
   proof the war cannot be won - and so the reason to flee, carried through 5-1..5-3.

---

## Open questions this raises

1. ~~The capsules and the lives~~ **Decided:** the pilot rescued from
   tower B adds a life (**as many as are lacking from 3, at least one**, 2026-11-29), **and the rescue is the
   sector's goal** - whatever the lives counter says. The game has a cap today, `LIVES_MAX = 9` (`hud_game.s`: LIVES is
   one digit; extra ships and tunnel pods stop there). Whether a pilot beyond the
   cap still counts as rescued (the mission needs it, the counter stays at 9) and
   whether the cap stays 9 is settled **at the end, in testing** (user, 2026-11-27).
2. ~~What is carried out in chapter 5?~~ **Decided (2026-11-27): an artefact falls
   from the 4-3 tower - perhaps the plans of the aliens' bases.** That fits
   "hundreds of towers": it is the proof, a map of where they are, and the
   thing story.md's "get out with what is known" needs. **Settled (built,
   `mission.s` 4-3):** it drops when the tower is destroyed (`MA_FIND`), it is a
   pickup drawn as the cube, and it flies to the ship; losing a ship costs
   nothing, since the step is already done (G2).
3. ~~1-3's rock~~ **Decided:** the gate opens on all the largest rocks, ghosts
   among them (`MS_ROCKS`, no new rule).
4. ~~2-3's turn~~ **Decided:** no abduction scene. The pilots are known to be in the tower from the remains of their SOS signals (radio/message, `A_MSG` + voice, built; the picture between sectors can show the signal's trace).
5. **Enemies fleeing through the gate (4-1) — feasible?** Yes in outline, not
   built. The F9 example in `open_questions.md` already has enemies *arrive
   at the gate* when the mission is done; the reverse needs (a) a flagged
   record that does not die and (b) a FLEE behaviour: steer for the gate's
   position and remove the foe on arrival (`gate.s` already knows when
   something is at the gate's X). Immortal is a flag on the foe, one byte.
   The risk is the budget, not the code: they must leave while the
   defence is still going on.
6. **Three "waves on the way back"** (3-3, 4-2, 5-1) read the same in the
   outline. Suggest the escalation be explicit in the table: the pool size, the
   cap, the kinds, mines or none, how fast the dead are replaced.
7. ~~Chapter 1 and chapter 5 never meet the void~~ **Intended (user, 2026-11-27):** the story ends in the rings, not at a tower.
8. ~~Briefing pictures~~ **Done (2026-11-29):** all fifteen sector pictures and the
   win screen are drawn (`assets/png/bitmaps/`); see the pictures section.

---

---

## Between the sectors (decided 2026-11-27)

* **The tower is one of hundreds.** Told by the pictures: 4-1 (they strike back)
  and above all 5-1 (the map of the towers), see the pictures section below.
* **Any chapter can be started from its beginning.** A chapter select, not
  codes (codes may come later). What the chapter then starts with - score,
  ships, Saturnium, weapons the story had given by then (the laser from
  2-2, the EMP from 3-1) - is a fixed loadout per chapter, to be written in
  the table for each chapter. Chapter 1 starts bare; 3 starts with the laser.

---

## The pictures (drawn, 2026-11-29)

One picture at the start of every sector, `assets/png/bitmaps/<sector>.png`,
about 300 x 300, one bit; plus `efs_win.png` after the last sector. It serves as
debrief of what just happened and brief of what is about to. There is no picture
for the lost ending (decided): GAME OVER and back to the title.

| sector | shows | what it tells the player |
|---|---|---|
| 1-1 | the base | home ground; the job is the rocks round it |
| 1-2 | transports (freighters) | the field is for them; clear their lane |
| 1-3 | the ship, and a ghost rock facing it | the thing that is not on the scan: find it |
| 2-1 | the tower | the first sight of the void's heart, which we cannot touch yet (no EMP) |
| 2-2 | a pulsar firing at rocks, two UFOs behind | they are awake and armed; the pulsar is where the laser comes from |
| 2-3 | the base, a ship fighting a UFO behind it | they are at the base already |
| 3-1 | a UFO takes a capsule up in its beam; a second UFO flees through an open tunnel | the pilots are taken; they travel by the wormhole |
| 3-2 | a driller on a rock, the tower behind | the rescue: the field's guards, and the tower |
| 3-3 | one pilot takes another from a capsule | the rescue worked; the pilots are out |
| 4-1 | a pulsar's laser destroys a transport | it is not over: they strike our people |
| 4-2 | our ship's laser kills a driller sitting on a rock | now we hit back, and drillers sit on rocks outside the void too |
| 4-3 | two EMP mines, our ship and Saturn behind | the source is ringed with mines |
| 5-1 | a console: Saturn, the ring marked with towers, one tower enlarged | the artefact's map: **hundreds** of towers |
| 5-2 | the base destroyed, one segment split, gas escaping | nothing to return to |
| 5-3 | eight UFOs in battle formation over the rings | everything they have, between us and the exit |
| win | the ship leaves the tunnel, Titan behind | out, with what is known |

**The win screen is built (2026-12-01):** after 5-3's gate and tunnel, the WIN
picture with its typed text (`briefings.txt` `[WIN]`) is the 16th briefing
(`screens.s` brief_frame, no chapter/level screen before it); its FIRE goes back to
the title. No hall-of-fame sign-up yet - there is none after GAME OVER either.

### What this changes in the outline above

* **The reveal moved.** I had put "one of hundreds" before 4-1. The pictures put it
  at **5-1**, and it comes from the artefact: the plans *are* the map. Two
  decisions become one. The story is now: win at 3-2 -> 4-1 shows it is not
  over -> win at 4-3 -> 5-1 shows how far from over.
* **3-1 shows the abduction** - one capsule, one UFO - and that is now the plan
  (2026-11-29): the picture is the event, and it is **only a picture** - the game
  never plays an abduction.
* **5-2 shows the wreck before the sector**, so the sector does not *discover*
  it; the aliens appear on arrival. `story_full.md`'s "ruins hidden, found by
  the pilot" has to follow the picture.
* **A pulsar is an enemy ship** (a spinning bar firing a laser both ways); the
  player's laser is the drop from the first one killed (design_technical 11,
  `pulsar.s`). Wherever this file made the laser a pickup of its own, read this.

## Does the story hold together?

**It holds, and some things lock better than we planned.**

* The freighters lost in chapter 1 "with no collision" were hitting **ghost rocks**,
  rock that is not on the scan: 1-3's picture is exactly the cause.
* **The wormhole is one thing.** The gate and the tunnel between sectors, the way
  the UFO escapes in 3-1, the way the attackers flee in 4-1, the way the ship
  leaves in the win screen. The human jump runs on Saturnium too; the aliens'
  hundreds of towers can be one network of it.
* **The tower in 2-1 cannot be touched at all**: only the EMP affects it
  (design_technical 11.52) and the player has none yet. The first picture is the
  foreshadowing; 3-2 is the first time it can be switched off (for 3 s while rocks
  are inside the field, for good when there are none) and the payoff.
* The laser's path is clean: from a pulsar (2-2), turned on us (4-1), turned on
  their guards (4-2).
* Ghost rocks and a driller that works in its camouflage already exist in the
  engine, so 4-2's driller outside the void costs nothing new.

**Settled by the user, 2026-11-29:**

A. **The third visit** is the attempt to beat them at the source - not a chase of
   the UFOs from 4-1 (they may still flee through the gate, as colour).
B. **The abduction in 3-1 is shown only on the picture** (one capsule, one UFO, a
   second UFO fleeing by the wormhole), **never in play** - no scene, so no extra
   code. The capsule's signal is what the base follows.
C. **Towers A and B need not be destroyed; C must be** (2026-11-29). How many
   towers there are is open: J.
E. **The artefact is the map**, and what it shows - far more aliens than we can
   fight - turns the story from a war into an escape.

F2. **Why the pilot carries the map** (2026-11-29): the link with Titan is poor
   (Saturnium's interference), so a map this size cannot be sent; the ship has
   to bring it.
G2. **The map is a hard condition of 4-3** (2026-11-29): it falls from tower C and
   **has to be picked up - without it the exit does not open**, so the campaign
   cannot go on. **No flag is kept (2026-12-01):** 4-3's track B waits for the
   find's arrival (`EV_FIND`, `mission.s`), so every player past 4-3 has the
   map; after that it is not an object, and losing a ship does not lose it.

G3. **A game started past a sector has what that sector gives (the user,
   2026-12-01):** from 2-3 on the laser is in hand, from 3-2 on the EMP
   (`gameover.s` `lg_head`) - starting at level 10 never asks to win them again.

**Still to decide:**

I. ~~How does the player switch the tower off in 2-1?~~ **Not at all (2026-11-29,
   reversed twice).** The EMP is first won in 3-1; 2-1 is a look only.
J. ~~One tower or three?~~ **One tower; a conscious loophole (2026-11-29).**
   The same tower in 2-1, 3-2 and 4-3. In 2-1 it cannot be touched (no EMP). In 3-2
   the mission is only to **switch it off, and the gate opens**; the third
   **requires destroying it and the briefing says how**. **The engine already
   works so; nothing is forbidden:** the tower loses HP only while it is
   disabled, and with rocks near it is off for a very short time; off for long
   (field cleared) it can be destroyed - but not every player knows. A player
   who does gets **points for the kill**, and the scenario does not change: the
   tower is whole again in the next visit. No flag, no code, and no reason
   needed in the fiction: 3-2 simply does not ask for it. The three visits
   teach the mechanism one step at a time (look, switch off, destroy); the
   aliens are seen to fortify it (4-3's mines and crowd); and 5-1's map of
   hundreds lands harder.
K. ~~Where is the EMP won?~~ **In 3-1, from the first EMP mines in the open
   (2026-11-29, the final answer).** 2-1 is only a look: teleport in, shoot
   drillers, collect Saturnium, teleport out. The 3-1 picture (mines) fits.
   Needs for 2-1: Saturnium **outside** the field to jump in and **inside** to jump
   out - a level design check, not code.
M. ~~What counts as "seeing the tower" in 2-1?~~ **The tower on the screen (the
   user, 2026-11-29).** The tower is on the radar; the trigger is the tower coming
   into the visible window. It then wakes foes outside the field; the gate opens
   when they are dead. **A new rule, not built**: `C_SEEN tower` then `A_WAKE`,
   then `C_FOES` - a fit for the F10 rule list. A cheap fallback with no new code
   is to put the foes' wake into the tower's own `ff_load` and use `MS_FOES`.
L. **New mission kinds** the sectors need (not built): *tower seen, then foes* for
   2-1 (M above); *tower down* for 3-2 (`gate_check` reading the tower's `TWST`;
   the gate opens the first frame it is not 0, and stays open when the tower
   comes back) and *the capsule caught* (its pilot count set from the lives lost -
   a mission-start rule); *tower dead, then the map picked up* for 4-3 (the gate
   waits for the pickup, not for the kill). `MS_ROCKS`/`MS_FOES` are all there is
   today. Each is a few bytes in `gate.s`; the F10 rule list (`C_*`) is where
   they would go if F10 is built.
F. **Who is the second pilot in 3-3?** The picture shows the rescued helping one
   another; no change needed unless it should show the player's own ship.
G. **A theme the author may want:** every jump and every EMP is paid in Saturnium
   - we tear their cloak open with every use. It is already true in play and
   costs nothing to say in a line.
H. **The plans are never shown arriving at Titan.** The win screen is the ship
   out of the tunnel with Titan behind; fine, unless the ending text should say
   it.

## Where this goes next

1. Nothing is open in the scenario's skeleton; what is left is the order of the
   text work below.
2. `story_full.md` revised to the pictures and these decisions (2026-11-29, done).
3. `level_design.md`'s rows are filled from the tables here (mission, station,
   population, script); each picture is one sector's briefing.
4. `story_levels.md` (the briefing text) rewritten to five chapters, over these
   pictures.
5. What has no code yet (waves, flee, the base ruin) goes to `open_questions.md`
   F9/F10 when it is picked up.
