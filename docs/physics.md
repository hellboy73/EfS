# Escape from Saturn — game physics

> **Status: COLLISION AND RESPONSE ARE BUILT.** Sections 3, 4 and 7 describe
> code that exists — [`src/physics.s`](../src/physics.s) —
> and every number in them is what that file actually uses. Sections 5 and 6
> (break-up, shot split) are still spec, and the tuning values are still
> placeholders: built is not the same as tuned. This file remains the single
> place parameters live, so tuning is a rebuild rather than a rewrite.
>
> **The UFO is built, and it is NOT a physics body** — section 9. It is
> kinematic: it steers, and it keeps out of everything instead of bouncing off
> it. The rocks never see it.
>
> **What is not built yet, and why:** spin transfer (4.3) needs a per-object
> spin, and spin is a property of the size class today — two RAM pages and two
> lines in the integrator, and it is its own bench. Break-up (5) needs the
> shot-split routine (6) to make the fragments with, and that does not exist.
> The ship is **detected** and nothing more (see 4.6).

Physics is the centre of this game's feel and will be revisited many times. The
guiding rule: **it must be simplified enough to run 60 times a second on a 65C02,
and consistent enough that the player can predict it.** Physical realism is not a
goal; predictability is.

---

## 1. Numeric conventions

| quantity | format | notes |
|---|---|---|
| position | 16.0 unsigned world units, per axis | wraps by 16-bit overflow |
| velocity | 8.8 signed world units / frame | integrated into position each frame |
| angle | 8-bit brad (0-255 = full turn) | matches the OS `sin`/`cos` tables |
| spin | 8-bit signed brad / frame | added to `angle` each frame, wraps for free |
| mass | a power-of-two EXPONENT per body class | never divided, never even multiplied — see section 4 |

All multiplies go through the **quarter-square table** (`a*b = f(a+b) - f(a-b)`,
`f(x) = x*x/4`), not `mul16`. Divides are avoided entirely: anything that would
divide uses a small reciprocal table instead.

There is one more unit, and it belongs to collision only. The **collision unit**
is **32 world units** — one half-res pixel, which is the unit `SHAPE_OCC` is
already authored in. In it every radius, every sum of two radii and every delta
that could possibly be a contact is a **signed byte**, and that single fact is
what lets the whole narrow phase be table lookups.

---

## 2. Integration (every frame, every live object)

```
pos_x += vel_x            ; 16-bit add, wrap is the overflow
pos_y += vel_y
angle += spin             ; 8-bit add, wraps for free
```

That is the whole cost for an object nothing has hit — roughly 30 cycles. This is
what makes tracking the entire world affordable (see `design_technical.md` 6.1).

---

## 3. Collision detection

**Broad phase** — the sector grid of `design_technical.md` 6.3, walked the way a
grid is meant to be walked. For each body the pass visits **the rest of its own
cell's list** and **four of the eight neighbours** (E, S, SE, SW). Four and not
eight, successors and not the whole list: that is what makes every pair come up
**exactly once** with no "already tested" flag anywhere. If j is east of i then i
is west of j, and west is in nobody's list.

It is complete only because the largest possible sum of two radii (78 collision
units) is smaller than a sector (128), which the assembler asserts. See
`design_technical.md` 6.3 for why that is the rule the sector size is chosen by.

It runs for exactly the bodies that pass the **coarse window** — the near-camera
set of `design_technical.md` 11.6. Everything outside is frozen, so it does not
collide either. A body at the edge of the window can still reach a frozen one and
kick it; momentum still balances, and the frozen body simply carries its new
velocity until the player flies close enough for it to start integrating again.

**Narrow phase** — circle vs circle, and **with no multiply in it at all**. The
quarter-square table is `f(x) = floor(x*x/4)`, so `f(2a) = a*a` exactly for any
`a <= 127`, and the whole test is

```
|d|^2 = QS[2*|dx|] + QS[2*|dy|]        vs        QS[2*rsum]
```

three 16-bit reads of a table that is in RAM for the rotation anyway, one add and
one compare — about 40 cycles. This matters more than the response does: the
narrow phase is what every candidate pair pays every frame forever, while the
response is paid only by the pairs that are touching.

Ahead of it sits a **coarse reject on the position high bytes alone** — no 16-bit
delta, no radius lookup, no call. Most of what the cell walk hands over dies
there, at about forty cycles instead of a hundred and thirty.

The radius is `SHAPE_OCC`, the mean-vertex radius, and not a second opinion about
how big a rock is: `design_technical.md` 5.4 settles that the collision circle and
the star-occlusion disc must be the **same circle**, so what looks solid and what
hits you are one shape.

Deliberately **not** polygon-accurate: the drawn outline is irregular, the collider
is a circle, and the difference is not readable at these sizes.

---

## 4. Collision response

Billiard balls, with three cheats that all err on the safe side.

### 4.1 The normal is `d / rsum`, not `d / |d|`

A true unit normal wants a square root and a divide. But a collision is
**detected at the moment of contact**, and at contact `|d|` is within a percent
or two of `rsum`: a rock moves at most ~13 world units a frame, which is 0.4
collision units against radii of 3 to 39. `rsum` is a constant of the pair, so
dividing by it is one shift and one lookup in a 64-byte reciprocal table.

The error is not merely small, it is **safe**. Deeper overlap makes `|n|`
shorter, which makes the impulse **weaker**. The cheat cannot ring and it cannot
explode. What resolves a deep overlap is the separation in 4.4, not the impulse.

### 4.2 Every mass is a power of two

`m = 2^e`, so the mass factor

```
F_i = m_j / (m_i + m_j) = 1 / (2^k + 1),        k = e_i - e_j
```

depends on **nothing but the difference of the exponents**. Nine values, one
table, read forwards for `F_i` and backwards for `F_j`, because `F_j(k) = F_i(-k)`.
Every mirrored pair sums to exactly 128 — 120+8, 114+14, 102+26, 85+43, 64+64 — so
the impulse is equal and opposite **by construction**.

This is the one thing the response asks of anything new that wants to collide:
give it a power-of-two mass and a radius, and every line of it works unchanged.
That is what makes enemies, debris and the ship the same code as rocks.

### 4.3 The impulse itself

```
vn = (v_j - v_i) . n                        two 16-bit multiplies
if vn >= 0: no impulse, separate only       already parting
p  = (1 + e) * vn                           SHIFTS, not a multiply
P  = p * n                                  two multiplies
A  = F_i * P                                two multiplies
v_i += A ;  v_j += A - P                    because F_j = 1 - F_i
```

Six 16-bit multiplies, not eight: `-F_j * P = (F_i - 1) * P = A - P`, which turns
the partner's half into a subtract.

`(1 + e)` is spent as **shifts** — 1.75 is `vn + vn>>1 + vn>>2` — so restitution
costs nothing and is retuned by adding or deleting a term. That is the whole
reason it is done this way.

**The `vn >= 0` gate is not an optimisation.** Without it a pair that has just
bounced is hit again on the next frame while it is still overlapping, and the two
weld together. It is the single line standing between this model and sticky rocks.

Spin transfer (the tangential half, a glancing hit setting a rock tumbling) is
specified and **not built** — see the status banner.

### 4.4 Separation, and why it is positional

Every overlapping frame, impulse or no impulse, the pair is pushed apart along
`n`. Displacement goes as `1/m` and every mass is a power of two, so the
weighting is a **shift**: the lightest body of the pair moves the full step and
every heavier one halves it per exponent. A chip shoves a 192 sixteen times less
than the 192 shoves it. **No multiply anywhere in it.**

It is a small constant rather than the true overlap on purpose. It cannot
overshoot; it cannot jitter, because there is no gravity holding anything in
contact and a separated pair simply stops being found; and it is the only thing
that can resolve a pair **spawned inside another**, where there is no approach for
an impulse to answer. A field scattered on top of itself untangles in a second or
so, off camera, before the player sees it. Deeply-sunk pairs get four times the
push, which is one compare.

### 4.5 The budget

At most `COL_MAX` collisions are **resolved** per frame. Past that a pair is still
detected and still counted, it just waits: the overlap does not go away, so
nothing is lost by deferring, and one pathological frame cannot eat the budget.
The same bargain as `PEND_MAX` in the grid.

### 4.6 The ship

**Built.** The delta it needs is already computed by the object loop for the view
transform, so detection costs two shifts and the circle. `ship_respond` then
mirrors `col_respond`'s own maths with the ship standing in for one side of it,
and the answer is split three ways.

The ship's velocity is **recomputed from the throttle every frame**, so an
impulse written into `VELX`/`VELY` is gone by the next one. So:

- **`KNBX`/`KNBY`** — a decaying knockback added on top of the throttle-built
  velocity each frame (`ship.s knb_tick`). It carries the part of the impulse
  that lies **across** the heading: the sideways deflection, which the throttle
  has no way to express.
- **`THRTL`** — the part **along** the heading, `A·H`, is taken off the throttle
  itself, scaled by `THRTL_HIT`. That is the only place a speed change can
  survive, and it is what makes a hit *cost* something the player has to fly back
  up. The step is clamped to the side of `THRTL_REST` the ship was already on: a
  hit can stop the ship dead, it cannot punch it into reverse. Same argument as
  open question B8 makes about the gun's recoil.
- **`SHIPHP`** — `RAM_DMG`, one ordinary hit (`HIT_HP` = 10) of its `HP_MAX` =
  50, and at zero the ship breaks apart. A hit bigger than what is left is the
  last one (design_technical 11.25).

Splitting the impulse rather than applying all of it twice is the point: without
the subtraction the along-heading half would be charged once as a jolt and again
as a throttle.

Because the ship is the one body in the world that moves fast, two clamps that
`col_respond` never needs live on this path. Its velocity is 16.8 and a boost can
put it past a signed 16-bit, so the relative velocity is built in **24 bits** and
saturated to `VEL_SAT`; and `(1+e)·vn` must itself stay inside 16 bits, so the
closing speed is pegged at `COL_VNMAX`. Without the second one, 1.75 × the top
tier's 92.8 units a frame wrapped to a **positive** number and the response drove
the ship deeper into the rock.

### Parameters

As built. Every one of them is a first cut.

The **ship** does not separate the way a rock does. A rock pair gets the small
mass-weighted nudge above; the ship is snapped outright to the point
`rsum + SHIP_SEP_MG` from the rock's centre, along the line of centres, on every
overlapping frame. It has to be: the ship can cross several collision units in a
single frame, so it is already well inside the circle the first time the pair is
detected, and a nudge that is correct for a body moving 0.4 units a frame cannot
undo that — and a player holding the stick into a rock re-creates the overlap
every frame anyway, because `do_ship` rebuilds `VELX/VELY` from scratch (4.6).
That snap needs a **unit** normal, `d/|d|`; the `d/rsum` a rock pair uses makes
it an identity, and a shallow-angle graze — where the impulse along the normal
is small because the approach is nearly tangential — then has nothing left to
stop the ship passing through. `|d|` is estimated as `max(M, 0.875M + 0.5m)`,
which is why the margin exists.

| name | meaning | value |
|---|---|---|
| `PHYS_RADIUS[class]` | collision radius, collision units | **39, 26, 13, 7, 3** — `SHAPE_OCC` |
| `PHYS_MASS_E[class]` | mass exponent, `m = 2^e` | **4, 3, 2, 1, 0** |
| `PHYS_RESTITUTION` | normal-component retention | **0.75**, as `1 + 1/2 + 1/4` **(TBM)** |
| `PHYS_SEP_SH` | separation push is `n >> this` | **2** = 32 world units a frame **(TBM)** |
| `PHYS_SEP_DP` | ...shifted this much less when deeply sunk | **2 (TBM)** |
| `COL_MAX` | collisions resolved per frame | **8 (TBM)** |
| `SHIP_RAD` | the ship's collision radius | **8 (TBM)** |
| `SHIP_ME` | the ship's mass exponent | **1** — "the ship behaves like a 32" |
| `SHIP_SEP_MG` | how far PAST `rsum` the ship is snapped | **3** collision units **(TBM)** |
| `THRTL_HIT` | share of the along-heading loss taken off `THRTL`, Q0.7 | **128** = all of it **(TBM)** — the knob to fly this on |
| `VEL_SAT` | ship velocity saturates here before a hit reads it | **23170** (8.8) = 90.5 units/frame; only a boost reaches it |
| `COL_VNMAX` | largest closing speed the impulse can answer | **18724** (8.8) = 73 units/frame = 275 px/s |
| `PHYS_SPIN_GAIN` | fraction of tangential difference to spin | **not built** |
| `PHYS_SPIN_MAX[class]` | spin cap per size class | **not built** |

---

## 5. Break-up on impact

If the **relative normal speed** at contact exceeds `PHYS_BREAK_SPEED[class]`, the
body fragments instead of (or as well as) bouncing. The fragments are produced by
the same routine as a shot split (section 6), with the impact normal standing in
for the shot direction.

Smallest size class never fragments — it is destroyed or it survives.

| name | meaning | placeholder |
|---|---|---|
| `PHYS_BREAK_SPEED[class]` | relative normal speed that fragments this class | **(TBM)** |
| `PHYS_BREAK_BOTH` | does a hard impact break one body or both | **(TBD)** |

---

## 6. Shot split

A hit asteroid becomes **two** of the next size class down:

```
child.vel = parent.vel  +/-  (separation impulse, perpendicular to the shot)
child.pos = parent.pos  +/-  (separation offset, same axis)
child.spin = parent.spin  +/-  (spin kick)
```

The two children take opposite signs, so **linear momentum is conserved by
construction** and the field does not acquire a net drift over a long game. Some
of the shot's momentum is added to both children along the shot direction so the
pair visibly recoils away from the player.

| name | meaning | placeholder |
|---|---|---|
| `SPLIT_IMPULSE[class]` | separation speed given to each child | **(TBM)** |
| `SPLIT_OFFSET[class]` | initial separation, must exceed the child radii | **(TBD)** |
| `SPLIT_SPIN_KICK` | spin added/subtracted per child | **(TBM)** |
| `SHOT_PUSH` | momentum transferred from the shot | **(TBM)** |

---

## 7. Global limits

Caps exist so a long game cannot drift into chaos:

- `PHYS_VEL_MAX[class]` — speed cap per size class, clamped after every response.
- `PHYS_SPIN_MAX[class]` — as above for spin.
- Restitution below 1 (section 4) means unforced collisions bleed energy; the
  caps are the backstop for the forced cases (shots, break-ups).

**Neither cap is built, and as long as collisions are the only thing moving the
field, neither is needed**: momentum is conserved by construction and `e < 1`
takes energy out, so speeds cannot grow. They become necessary the moment
something *adds* momentum — a shot, a break-up, a thrusting enemy — and that is
the change that should add them.

---

## 8. Tuning workflow

1. Build with a debug overlay showing live velocity/spin histograms and the
   collision count per frame.
2. Run a **headless soak**: populate the world, run several thousand frames with
   no player, and check the field is still moving plausibly — no clumping into a
   corner, no everything-stopped, no runaway speeds.
3. Only then tune for feel with a player in the loop.

Step 2 catches the failure modes that are invisible in a 30-second play session
and obvious after ten minutes.

### What is measured so far

`tools/preview.py` (`make preview`) runs the real cartridge against the real
CPU1 ROM in
py65 and reports these every build. From a 200-frame flight over the level-0
field (120 rocks):

| | |
|---|---|
| cost, median frame | **+7,100 cycles** over no collision pass at all |
| cost, worst frame | **+16,600 cycles** — 63.7% of budget becomes 70.7% |
| collisions | 45 in 200 frames, worst frame 2 against a budget of 8 |
| field momentum | drifts **83 units over 45 collisions**, 0.13% |

The momentum figure is the one worth keeping an eye on. The mass factors sum to
exactly 128, so the impulse is exactly equal and opposite and the only thing that
can move the total is rounding — but `smul16q7` truncates toward zero, so the
rounding is **biased**, not neutral: about 1.8 units of momentum lost per
collision, always in the same direction. It is invisible over a 200-frame flight
and it would not be over a very long one. The soak in step 2 is what should catch
it, and the fix, if it needs one, is a round-half in the multiply rather than
anything in this file.

The cost figure has one obvious lever left if it is ever needed: gate collisions
on a window narrower than the cull's, one compare per body. At full zoom-out the
coarse window already admits about 28% of the world's rocks, so halving it is
worth roughly four times fewer pairs.

---

## 9. The UFO — a steered body, not a colliding one

[`src/foes.s`](../src/foes.s). The rocks bounce; the UFO **avoids**. It has no
mass and no impulse, the rocks do not know it exists, and it is the UFO's job
never to be where a rock is — on patrol as much as in a chase, because a UFO
caught sitting inside a rock reads as a bug.

**Behaviour.** A level record (`levels.s`, seven bytes) gives it a patrol course
and speed, or speed 0 to hold a post. It sees the ship within `FOE_SEE`, turns
toward it at `FOE_SPD` and holds `FOE_STAND` off; the first UFO to see it sounds
the alarm (three beeps, ENEMY DETECTED). It holds its fire until it has closed to
`FOE_SHOOT`, waits `FOE_FIRST` more, then fires once a second at where the ship
is (no lead) while it stays that close. Past `FOE_LOSE` it gives up and is put
straight back on its patrol course and speed. Velocity changes by at most
`FOE_ACC` per axis per frame, so it turns in arcs.

**Avoidance.** Every obstacle — rock, other UFO, the ship — has a ZONE: its own
collision radius, the UFO's, and `FOE_MARGIN`. Of the zones the UFO is inside,
the deepest decides, and three things happen, in this order:

1. **Touching?** It is put on the circle just outside, obstacle + n·(rsum + 1).
   The hard guarantee — the same snap `ship_separate` gives the ship (4.6).
2. **Moving in?** The velocity component into the obstacle is replaced by an
   outward push of 3 world units a frame per collision unit of depth, capped at
   `FOE_SPD`. Only that component changes; nothing is rescaled, so sliding along
   a rock cannot pump the speed up.
3. **Going round.** A UFO with somewhere to be slides round at `FOE_VTMIN` at
   least, the way it was already going — so one flying dead at a rock goes round
   it and resumes its course instead of stopping at the edge. One holding a post
   slides only off the path of something actually coming at it, against that
   obstacle's own drift; a rock it merely sits beside it leaves alone, or the
   spring back to its post would make it orbit.

The normal is `d/|d|`, `|d|` from `max(M, 0.875M + 0.5m)` carried at 2×
(ship_respond's estimate at 4×, which a 74-unit zone would overflow).

**Ramming.** A ship that flies into a UFO pays `RAM_DMG` exactly as for a rock,
and the UFO is shoved out of the way; `FOE_RAMCD` frames pass before that UFO can
charge it again. The UFO itself takes no damage — the rocks' rule (4.6, the
rock's own hit point is off by request).

**Thinking less than every frame.** Seeing and avoiding is the expensive half, so
a UFO near the camera thinks every 2^`FOE_SNEAR` frames and one far outside the
coarse window every 2^`FOE_SFAR`, both staggered by slot, with the acceleration
scaled by the frames skipped. Two frames need no wider zone: `FOE_MARGIN` is
already more than a split chip and a UFO can close in two. Eight frames get
`FOE_LOOK` added — sound only because every rock that far out is frozen (6.1).
Integration is every frame for every UFO.

| name | meaning | value |
|---|---|---|
| `FOE_R` | the UFO's collision radius, collision units | **9** (18 full-res px) **(TBM)**; the shape is 1.25x the first one — at 1x (radius 7) it was too small next to the ship to hit, at 1.5x (11) too big |
| `FOE_HP` | hit points | **40** = 4 × `HIT_HP`: four bullets, or 10 frames of laser (a press of 20 frames takes 80) |
| `FSH_DMG` | what its bullet takes off the ship or a rock | **10** = `HIT_HP`, one ordinary hit |
| `FOE_SEE` | sight | **6400** world units — the resting screen's height |
| `FOE_LOSE` | it gives up the chase past this | **12800** — twice the sight |
| `FOE_SHOOT` | it only fires within this | **3520** — 220 px **(TBM)**; it was `FOE_SEE`, and read as being shot the instant it saw you |
| `FOE_STAND` | the chase holds this far off | **2560** — 160 px **(TBM)** |
| `FOE_SPD` | the chase speed, 8.8 units a frame | **$2E6C** = 175 px/s, half the ship's top tier |
| `FOE_BACK` | the most it backs off at, inside the stand-off | **FOE_SPD/2** |
| `FOE_ACC` | velocity change per axis per frame, 8.8 | **$00C0** — rest to `FOE_SPD` in ~1 s **(TBM)** |
| `FOE_MARGIN` | clear space round every obstacle, collision units | **16** — 32 px **(TBM)**; `FOE_R` + this ≤ 25 keeps a near UFO's cell walk 2x2 (`FOE_HIWN` ≤ 8, asserted) |
| `FOE_VTMIN` | the least it slides round an obstacle at, 8.8 | **$1000** = 60 px/s **(TBM)** |
| `FOE_FIRE` / `FOE_FIRST` | frames between shots / before the first, counted from reaching `FOE_SHOOT` | **60 / 60** + a stagger by slot |
| `FOE_RAMCD` | frames before the same UFO can hurt a ramming ship again | **30** |
| `FSH_MIN` | frames a bullet fired from off screen lives before the screen may take it | **60** |
| `FOE_SNEAR` / `FOE_SFAR` | think every 2^this frames, near / far | **1 / 3** |
| `FOE_FARPG` | pages past the coarse window before a UFO is far | **16** |
| `SCORE_FOE_HIT` / `SCORE_FOE_KILL` | the player's pay for a hit / the last one. An EMP kill lands no hit and pays the 100 alone (design_technical 11.42) | **50 / 100** |

### 9.1 The spider — an excavator, not a fighter

Built (foes.s). Every number below is still **(TBM)**. Level 0 carries three,
on 192 px rocks far from the ship's start.

The spider is a **digger**: it rides the biggest rock in the field, mining
saturnium, and it is a **tank that can barely fight back**. It has two states
and they are the whole design.

**MOUNTED.** Glued to a rock's centre, inheriting its drift *and its spin* — and
that is nearly free, because `POLYGON16` already takes an `ANGLE` per part.
`foe_body` writes `ANGLE 0` today (`stz PBUF+4`); for a mounted spider it
becomes one `lda OBJANG,x`, and the GPU does the rotation. A mounted spider
needs no physics and no thinking at all, which makes it the cheapest enemy in
the game.

Its shape is authored **off the anchor** (`tools/enemy_editor.py`, "Offset all
frames..."), because at a big rock's centre it would be buried — a 192 px rock
has a 96 px radius against the spider's ~22. Authored 60 px out, the GPU's
rotation carries it round the rim as the rock turns, still for nothing. The
offsets are signed bytes, so the reach is ±127: enough for the biggest class,
and the spider is scripted onto that class anyway.

**It takes no damage while mounted.** The bullets hit the rock, which they
already do — the spider sits inside the rock's own circle. One state test in
`foe_hits`, in the enemy-bullet and ram tests, and in `lsr_foes`.

**ADRIFT.** When the rock it holds breaks, the spider comes loose: it drifts
like a small rock, waves its limbs, and shoots. **This is where its 150 hit
points start mattering** — and `rock_split` **reuses the parent's own slot** for
one of its two children (`physics.md` 6, `src/physics.s`), so a spider holding a
slot index does not dangle after a split: it silently re-mounts a smaller child
and mines on. The split has to knock it loose *explicitly*, and so does
`rock_destroy` for the smallest class. A linear scan over `FOE_MAX` on a split
costs nothing.

**ADRIFT IS A BODY.** The spider that comes off does not simulate itself. The
frame after its rock breaks it gets a **carrier**: an object in the rock pool,
body class 5 (`BODY_SPIDER`), with the spider's own circle and a 64 px rock's
mass (`BODY_R` / `BODY_ME`, physics.s). From then on the physics owns it — it
drifts with the rock's velocity, turns at a **random** spin (±0.5 brad a
frame at most, `SPD_SPINM`), and collides with rocks exactly as a rock does,
both bodies answering and a glancing hit changing its spin. The spider rides
the carrier the way it rode its rock. This is what physics.s's header reserved
body classes 5 upwards for.

The carrier stops being a rock in three places and only three: it never joins
the visible list (objects.s — so no outline, no bullet, no beam; the spider is
drawn, shot and lasered as an enemy), the enemy bullets pass it by, and
`foe_kill` puts it back on the free stack without touching `RKLIVE`, which never
counted it. Off the screen it freezes like any rock outside the window.

**MOUNTED IT WORKS.** On its rock a spider has no eyes and no gun and does not
react to the ship at all. (It had a gun at first, and the first bullet left
from inside its own rock and broke it.)

**ADRIFT IT WATCHES — IT DOES NOT CHASE.** It cannot steer: the physics drifts
its carrier and nothing in foes.s writes its velocity. What it has is a UFO's
eyes — `FS_PATROL` until the ship is inside `FOE_SEE`, then `FS_SEEN` (the
UFO's pursuit byte, reused so the alarm counts it, steering nothing) and ENEMY
DETECTED — and while it has seen the ship it fires once a second inside
`FOE_SHOOT`. A spider the player has just shot off its rock usually sounds the
alarm on the very next frame.

| what | why | value |
|---|---|---|
| hit points | **15 bullets.** Three times the biggest rock (`5*HIT_HP`), five times a UFO (`3*HIT_HP`); ~38 lit laser frames, two full presses at `LSR_DMG` 4/frame. A mini-boss on purpose — the tank half of "tough but defenceless" | **150** = `15*HIT_HP` **(TBM)** |
| bullet damage | **half an ordinary hit** — the weak half. A UFO's bullet is `FSH_DMG = HIT_HP`; the spider's is half that, so it chips rather than hurts | **`HIT_HP/2`** = 5 **(TBM)** |
| bullet speed | **half the blaster's.** `SHOT_SPD` is 192 world units a frame, so a spider's pixel crawls at 96 — slow enough to fly around, which is the point of arming a digger badly | **`SHOT_SPD/2`** = 96 **(TBM)** |
| appearance | two shapes, ONE kind | `SPIDER` mounted, `SPIDER_FLOAT` adrift |
| mount | the nearest rock of these classes at load, within `SPD_MOUNTR` pages | **192 or 128 px** (`SPD_MOUNTCL` = 1) |
| carrier mass | `BODY_ME[5]` — dense for its size | **2**, a 64 px rock's |
| adrift spin | a random byte masked, signed, never under 1/32 | **±`SPD_SPINM`** = ±0.5 brad/frame |

**Two shapes, one KIND.** The editor's record is shape + frames + one playlist +
one circle, so two states want two records: the mounted one rocks on its rock
(`[0,0,0,0,0,1,2,1]` — sit still, then rock) and the adrift one waves. But the
*behaviour* is one `FK_SPIDER` with one state machine, one level record, one HP
pool and one score, because the spider that comes loose is the same machine that
was mining. The hinge is a per-foe **appearance** byte: shape lookup stops being
"kind → shape" and becomes "appearance → shape", and the state change writes it.
16 bytes of RAM.

## 10. The laser — a screen segment, not a body

`src/laser.s`; the decision is `design_technical.md` 11.24. The laser moves no
mass and is moved by none: it is a test, made once a frame, of which circles
reach one segment on the screen.

**The segment** runs from the ship's nose to the top of the screen. The ship
always points up and TATE puts up on the framebuffer's −X, so it is horizontal
in the framebuffer: `x ∈ [0, nose]` on the ship's row. The nose is `LSR_NOSE`
ahead of the ship's centre, scaled by `ZEASH` as the hull is; the centre and the
row are where `emit_ship` puts them, screen shake included — and the targets'
points (the visible list, `FOEFX/FY`) carry the same shake, so it cancels.

**A target is crossed** when its circle — its collision radius at this zoom, as
the gun uses it (`BODY_R` or `FOE_R`, `qmul` by `ZOOMH`, doubled into full-res),
plus `LSR_HW` — reaches the segment: level with it and `|v| ≤ R` across, or past
an end by `over` and `over² + v² ≤ R²` (the quarter-square table). Everything it
crosses loses **`LSR_DMG` = 4 hit points a frame** — two fifths of a bullet;
`rock_take_hit` for a rock, `foe_take_hit` for a UFO — and nothing stops the
beam.

**The sweep.** The world turns about the ship by whole brads, so a target `u` px
up the screen from the ship moves `u·d·2π/256` px across the beam on a frame the
heading changed by `d`. At the top of a zoomed-out screen `d = 1` is ~8 px and
the smallest rock's whole circle is 12, so a beam tested once a frame could be
stepped over. The test is therefore widened on the side the beam came from — +Y
after a right turn (HEAD rising), −Y after a left — to `R + u·|d|·LSR_SWK/512`,
which is the wedge between last frame's beam and this one, near enough. The ends
are not widened; the far one is off the screen and the near one barely moves.
`tools/preview.py` checks the guarantee directly: a rock level with the beam on
both sides of a crossing has been hit on one of the two frames.

| name | meaning | value |
|---|---|---|
| `LSR_FRAMES` | frames one press keeps the beam lit; no re-fire while lit | **20** — CETAS's `HERO_LASER_DUR` **(TBM, open_questions B9)** |
| `LSR_HW` | the beam's half-width for the hit test, full-res px, added to every target's radius | **2** — CETAS's `HERO_LASER_HH`, the gun's `SHOT_HITR` |
| `LSR_NOSE` | full-res px from the ship's centre to the nose at 1:1 | **22** — `SHIP_SHAPE` vertex 13, the gun's muzzle |
| `LSR_SWK` | the sweep, 128·4·2π/256 per brad | **13** — 12.57 rounded up, 3% generous |
| `LSR_DMAX` | brads a frame the sweep believes at most | **7** — bounds `qmul`; real turns are under 2 |
| `LSR_DMG` | hit points a frame to everything crossed | **4** — two fifths of a bullet's `SHOT_DMG` (10); 80 a press. Paid pro rata: `LSR_SCORE` 4, `LSR_FOE_SCORE` 20 a frame **(TBM, B9)** |

## 11. The pulsar — a spinning bar with a laser in each end

Built (`src/pulsar.s`, CODE6 in DEMO_RAM). Every number below is still
**(TBM)**. Level 0 carries two, near the ship's start.

**Flight** is the UFO's patrol and nothing else: `foe_patrol`, `foe_steer`,
`foe_avoid`, with **no pursuit** — `foe_seek` is never called, so it never
sees the ship and never raises the alarm. **It spins** (`FOEANG` 8.8, `PLS_SPIN`
a frame, the sense by slot parity) **and turns with the world**: drawn at
`FOEANG − HEAD` like a mounted spider. The UFO stays the one enemy that is level
on the screen.

**The laser** is part 0, the bar, carried on outward from both ends in opposite
directions, always both: each beam is one OPEN two-vertex `DOT_POLYGON` (`$4C`),
from the bar's end to 127 half-res px (254 full-res) at the bar's own `ANGLE`,
the second at `ANGLE + 128` — the GPU turns it exactly as it turns the bar, and
CPU1 rotates nothing. It lights only from **animation frame 0**, burns
`PLS_FRAMES` game frames with the animation frozen on that frame, and it lights
if, on the first game frame of frame 0's hold, the pulsar is **on the screen**,
**has the ship in sight** (`FS_PURSUE`: within `FOE_SEE`, lost past `FOE_LOSE` —
the spider's eyes, which is also what makes the camera frame it) and has the
ship **almost on the beam**: the ship's circle widened by `PLS_AIM` crosses the
beam's line within its reach. It spins, so a shot lit on a near miss sweeps on
toward the ship. A lit beam goes out if the pulsar leaves the screen or jumps.

**What it hits** is tested on the screen like the ship's laser: every rock on the
visible list, every other enemy with `FOEON` (a mounted spider excepted), and the
ship. Rocks and enemies lose `PLS_DMG` a lit frame, the ship `PLS_SHIPDMG`. The
test is the target's circle (+ `PLS_HW`) against the beam's LINE — across
only; where along it the target is, is not tested (the far end is where an
offset leaves ±127, the near one only matters inside the pulsar's body) — in
half-res px — the beam's own units, so an offset past 127 on
either axis is past its end — with exact quarter-square products, compared ×127
and never divided. `FOEKILL` is set around every hit: what it breaks or kills
pays no score and no Saturnium.

**The jump.** A pulsar that survives a **bullet** — a hit of `SHOT_DMG` or more
(`foe_take_hit`) — teleports a **quarter turn** round the ship, either way at random, at the same
distance: `(x, y) → (−y, x)` on its offset from the ship, negated first for the
other way. No trig, no multiply. Its post moves with it. A beam's frame — the
ship's laser (`LSR_DMG`), another pulsar's (`PLS_DMG`) — is smaller and only
burns it: jumping out of the laser on its first frame made the laser useless
against it, and now the gun drives it away while the laser finishes it.

| name | meaning | value |
|---|---|---|
| `PLS_HP` | hit points | **60** — six bullets **(TBM)** |
| `PLS_SPIN` | spin, brad a frame, 8.8 | **$0080** — half a brad, a turn in ~8.5 s **(TBM)** |
| `PLS_ARM` | full-res px from the centre to each end of the frame-0 bar | **15** — `EN_PULSAR_S0` |
| `PLS_AIM` | full-res px added to the ship's circle for the decision to fire | **24** **(TBM)** |
| `PLS_HW` | the beam's half-width for the hit test | **`LSR_HW`** (2) |
| `PLS_FRAMES` | game frames one shot burns, the animation frozen on frame 0 | **10** **(TBM)** |
| `PLS_DMG` | hit points a lit frame to rocks and enemies it crosses | **`LSR_DMG`** (4) — 40 a shot **(TBM)** |
| `PLS_SHIPDMG` | ...and to the ship | **1** — 10 a shot, one ordinary hit **(TBM)** |

## 12. The tunnel — a flight in a tube (`src/tunnel.s`)

Built 2026-10-13 (design_technical 11.45, open_questions H6). Not the field's physics: a
camera that leans inside a tube, a star field, and rocks and clouds that come at it. Every
number is a `TUN_*` constant at the top of `tunnel.s`; all are TBM. The units: x, y are
world units (the lean is +-81); z is depth, a rock's in true units (16 bit, 1020 at birth),
the dust's in units of 2 (a byte, 255 at birth = 510); a window pixel is a half-res pixel,
the window 150 x 150 of them (300 x 300 full-res).

| what | constant | now | notes |
|---|---|---|---|
| the lean | `TUN_AMP`, `TUN_K1`, `TUN_K2` | 81, 6, 2 | a critically damped spring: 90% of the way in 31 frames, 98% in 47, no overshoot; `K1` = 7 is ~1 s. With the roll: the y axis only, and inverted (UP leans down) |
| the roll (chosen 2026-10-13; the eight-way lean is tag `tunnel-lean-8way`, open_questions H6) | `TUN_ROLLW`, `TUN_ROLLK`, `TUN_RKICK` | $0200, 3, $0180 | LEFT/RIGHT turn the world round the tube's axis: rate 8.8 brad a frame eased by (T - W) >> K (90% in ~18 frames); a hit knocks the rate. The sector turns at $0180 with K = 2 (design_technical 11.15-16). The reach is a ring of radius AMP: a corner lane is pulled in to it (x 181/256) |
| speed | `TUN_SPEED` | 2 (+1 on odd frames) | dust units of 2, so 5 true z a frame; a rock subtracts twice that |
| dust | `TUN_STARS`, `TUN_F`, `TUN_ZMIN`, `TUN_ZMAX`, `TUN_HOLE`, `TUN_DUSTR` | 24, 150, 6, 255, 24, 190 | offset = rel * F / (2 z). Before the roll: 32, a torus 256 x 256 round the ship (x - cam a wrapping signed byte). With the roll: places signed 16, born in a disc of radius 190 in view, turned into the world |
| far stars | `TUN_FAR`, `TUN_FSH` | 24, 3 | pixels at infinity, sliding against the lean >> 3. Before the roll: 32, wrapping round the window; with the roll a disc of radius 105 (radius, angle) turned by it |
| rocks | `TUN_ROCKS`, `TUN_SPAWN`, `TUN_RZMAX`, `TUN_ZFULL`, `TUN_ZHIT`, `TUN_RZMIN` | 16, 25 + 0..15, 1020, 40, 36, 14 | the sector's 192 outlines; a rock is drawn 1:1 at z 40 and no bigger; tested against the ship once, at z 36 |
| rock detail | `TUN_ZLOD`, `TUN_ZDOT` | 220, 500 | beyond 220 the reduced outline; beyond 500 also dotted (`DOTPOLYGON`) |
| the hit | `TUN_HITR`, `TUN_KICK`, `TUN_DEFL`, `TUN_SHAKE`, `TUN_RUMBLE` | 15, 3, 3, 24, 20 | the camera is kicked away (units a frame, then the spring), the rock thrown aside at its depth, the view shaken, the pad rumbles, SE_KLANG + SE_KLANG_N |
| Saturnium | `TUN_CLOUDMIN/MAX`, `TUN_CATCHR`, `TUN_CLOUDP` | 8, 32, 36 (was 22), 40/256 = 1 in 6.4 (was 1 in 8) | DOT_PIXELS the size of a rock, 8 + 3/16 of the scale pixels; caught = SE_SATN |
| what the tunnel gives back (`tunnel_hud.s`; it heals and does not punish, the user 2026-10-15) | `TUN_HPP`, `TUN_HSTOP`, `TUN_SATCLD`, `TUN_SATHIT`, `TUN_PODPTS`, `TUN_CLDPTS`, `TUN_CLNPTS`, `TUN_BONR`, `TUN_LIVMAX` | 60, 5, 25, 25, 3, 50, 5, 15, 9 (LIVES_MAX) | a hull point every 60 frames (full before the rush); a rock hit stops it for 5 points' time (5 s, the repair effect too), and nothing is made up at the end: hit often, the hull leaves short of full; the hold (the sector's SATN) +25 a cloud, -25 a rock hit but never below what the ship came in with, written back at the end; a pod = a ship (to 9) + 300 points, a cloud + 50; no rock hit in the run: + 500 and CLEAN RUN BONUS, 0.5 s into the rush; one pod per ship lost in the sector |
| sparks (`tunnel_hud.s`) | `TUN_SPKP`, `TUN_SPKR0`, `TUN_SPKR1` | 6, 60, 70 | at SATN_FULL and over: 2-3 one-frame dashes every 6 frames, along a radius, half-res px from the window's centre |
| lifepods (`tunnel_pod.s`) | `TUN_PODS`, `PODBL/PODBH`, `PODJS`, `TUN_PODR`, `TUN_PODSP`, `TUN_PODG` | at most 4 (one per ship lost in the sector; TUNTEST 3), frames 1500 / 1000, 2000 / 900, 1800, 2700 / 600, 1200, 1800, 2400, each moved every tunnel by a random -128..127 << 2, 1, 1, 0 (+-8.5 s for one pod, +-4.2 s for two or three, +-2.1 s for four; two pods >= 5.7 s apart), 36, 2, 90 | born on a lane give or take 8; a catch is \|rel\| < 36 at TUN_ZHIT (18 doubled, to make it easy); the roll in brad a frame; no rock is born in a pod's lane in the 90 frames before it |
| the pod's shape | `TUN_PODL`, `TUN_PODWA/WB/WH`, `TUN_PODHD` | 68, 31 / 37 / 16, 80 | radius = the 128 rock's (64 full-res at 1:1), length 4 x the diameter; the window 6.7 z long and 2 x 16 brad wide at the middle; the hatch's half-diagonal 80/128 of the radius; a 24-gon (12 beyond TUN_ZLOD, dotted beyond TUN_ZDOT) |
| far rocks outside the tube (`tunnel_pod.s`; branch `tunnel-far-rocks`, a test, the user 2026-10-15/16) | `TUN_DECOS`, `TUN_DECR0`, `TUN_DECRM`, `TUN_DECZJ`, `TUN_DECZS`, `TUN_DECSP`, `TUN_DECPG` | 10, 112, 15, 63, 56, 6, 120 | 10 slots of their own after the discs; 2 x (112..127) = 224..254 units from the axis at any angle (polar, half units: the roll is an add), born at z 1020 less 0..63 (spread 56 apart at the start), at most one every 6 frames; reborn when they leave the window or come within 6 px of the HUD's frame; ALWAYS dotted, no disc (they hide no star, no rock), hidden WHOLE by any nearer disc they touch, never tested against the ship; their own 8-bit random (the tube's rocks come as without them). THE BUDGET: from 120 frames before a lifepod until it is gone only HALF of them (none looked odd - the user, 2026-10-16), and none once the tube's rocks stop (so none in the rush) - a madsim dump with a pod and all 10 was 89% (the pod 61 k, the stars' test against its discs 73 k, the far rocks 45 k). Measured over 600 frames with a pod, the same scenes as main: worst CPU 209 k (88%, the pod and 5 far rocks) against 188 k (79%); CPU +28 k a frame on average, +41 k at most; GPU +52 k on average, worst 153 k (65%). The first try (2026-10-13: 112..127 on one axis, a disc, now and then) was switched off at 96% |
| the pod's arrows | `TUN_PODAZ`, `TUN_PODAG`, `TUN_PODAP`, `TUN_PODAON` | 140, 6, 14, 8 | the exit's pointer sprites either side of a pod, from its birth until z 140, tips 6 px outside its silhouette; on 8 frames of every 14, with SE_ALARM fired every 42 so its beeps fall on them |
| the run | `TUN_FRAMES`, `TUN_RUSHF`, `TUN_CLEAR` | 2700, 360, 200 | 45 s (the user 2026-12-03; a minute until then); the last 6 s are the rush; no rock is born in the 200 + 360 before the end. No button does anything (FIRE skips to the rush only in `make run-tunnel`) |
| the rush | `RSPT`, `FRAC` | 0 to 16 units (was 8), 0 to 1/2 | eased (quadratic) from zero: the speed-up is added with a fraction, the streaks grow from a pixel |
| the engine | `TUN_HUMM/V/P`, `TUN_WHINES/N` | mode 6, 3, 8; 1, 60 | noise rumble (3, swelling to 5); from the start of the rush a whine (tone, voice 0) climbs to MIDI ~107 with a 7.5 Hz vibrato and a tremolo |

Costs measured with `tools/tunnel_bench.py` (py65, no wait states): a flying frame ~50 k CPU
cycles (21%), the rush 69 k CPU and 67 k GPU (28%), the reload on the way out 1.43 M cycles.
A near lifepod (z 150, off the axis, hatch and window) adds ~73 k CPU and ~65 k GPU: a frame of
~133 k CPU (56%) and ~76 k GPU (32%) with nothing else near (py65, `tunnel_pod.s`, 2026-10-13).
The worst frame seen in a natural run, a pod and seven rocks, is ~194 k CPU (82%); seven rocks
alone ~136 k. Most of the difference is the stars' occlusion test (three more, larger discs).

## 13. The force field - a wall both ways (`src/ffield.s`)

`design_technical.md` 11.51 is the design; these are its numbers. The edge is
`f = (D - VTX[k]).n`, the signed distance from a 256-gon on `FF_R`, and every
mover keeps the side its centre was on before its step.

| Parameter | Meaning | Value |
|---|---|---|
| `FF_R` | the radius, world units - fixed for the game (`FF_SIN` is generated from it) | 16384 (1,024 px) |
| `FF_PM` | the band, pages either side of the edge, inside which `f` is computed | 9 |
| `FF_RIN` | `ff_far`: high bytes both under this are deep inside, no test | 36 |
| `FF_SHIPR` | the ship's radius at the edge - past its own muzzle, or a shot fired with the nose on the edge is born on the far side and never crosses (the user's madsim run) | `SHOT_MUZZ` + 32 = 544 |
| `FF_FOER` | an enemy's, past ITS muzzle for the same reason | `FOE_MUZZ` + 32 = 416 |
| a rock's | `BODY_R` of its shape, x32 | 96 .. 1,248 |
| `FF_SNAP` | units past the radius a mover is put out to | 2 |
| `FF_HURTCD` | frames after a hurt before the edge hurts the ship again (TBM) | 20 |
| `FF_FLASH` | frames the invisible field's flash lasts: a strobe every other frame, one in four for the second half, crawling a brad | 36 |
| `SE_ZAP` | the hit's sound: two buzz bursts on the noise voice, `PRI_KLANG`, 18 frames | (sfx.s, program in ffield.s) |
| `FF_ARCB` / `FF_STEP` | a drawn piece's half-span / the step between pieces, brad | 10 / 20 |
| `FF_NIZ` | `ZEASH` below which five pieces are drawn, not three | 96 |
| `TW_R` | the tower's circle, world units: the enemy editor's `EN_ALIEN_TOWER_R` x32 | 1,056 |
| `TW_PM` | pages from the centre, both axes, inside which `ff_f` measures the tower | 12 |
| `TW_SPIN` | frames a brad of the tower's turn (a turn in 17 s) | 4 |
| `TW_DOWN` | frames the EMP takes the tower and the field down with a rock inside (TBM) | 253 (4.2 s) |
| `TW_HP` | the tower's hit points once the EMP has switched it off for good: **20 × `HIT_HP`** (was a spider's 150) | 200 |
| `TW_SPK0` + 0..`TW_SPKJ` | frames between a dead tower's sparks | 15 + 0..31 |

The ship's response is the EMP mine's: `P = 1.75 vn` against an immovable
wall, the ship's share `EMPM_FI` through `ship_kick`, and `RAM_DMG`. A rock's
normal velocity is reflected (`v - 2 vn n`), an enemy's removed (`v - vn n`).

**Measured** (py65, `tools/ffield_bench.py`, 2026-11-23): `f` against the true
circle worst 23 units (1.4 px), mean 5; no crossing and no centre nearer than
its radius in 300 rocks, 200 enemies and 160 ships flown at the edge from both
sides (the closest: 9 units inside the radius); 1,126 bullet steps decided
right. `ff_rock` 61 cycles far from the edge, ~5,000 in the band, ~8,500
bouncing; `ff_frame` ~8,600 visible at the edge (three pieces), ~2,400 a flash,
~140 otherwise. The GPU's share is not measured yet (11.49).
