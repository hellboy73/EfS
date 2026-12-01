; =============================================================================
; levels.s - the opening state of every level: how many rocks of each size the
; field is scattered with, the rocks and enemies placed by hand on top of that
; scatter, and where the ship starts. Split out of main.s for the same reason
; shapes.s was - so the level editor (tools/level_editor.py) has one file to
; read and write, and so the content of a level can be argued with without
; reading the flight code around it.
;
; design_technical.md 9 calls this a level's MISSION PLAN and lists what one
; eventually has to carry: world size, initial population, size-class mix, the
; enemy roster, physics overrides and the music. What is here is the population
; half of that - the part load_level can actually act on. The rest is added to
; these same per-level tables as the code that reads it is built.
; =============================================================================
; HOW A FIELD IS BUILT (load_level, main.s)
;
; Two passes, in this order, filling object slots from 0 upwards:
;
;   1. THE SCATTER. LVL_N192..LVL_N16 say how many rocks of each size class the
;      level wants; load_level drops exactly that many at random positions over
;      the whole torus. A 16-bit world coordinate is uniform by construction, so
;      "random position" is two random bytes per axis and nothing else - there
;      is no world boundary to keep away from and no rejection loop.
;
;      This replaced SHAPE_PICK, an eight-ticket table in main.s that gave the
;      size mix only IN EXPECTATION: ask for 120 rocks and you got roughly 15 of
;      the biggest, not 15. A count per class is what a level actually wants to
;      state, and it is also the number a designer can reason about ("four of
;      the 192s is a maze, twelve is a wall").
;
;   2. THE PLACED ROCKS. LVL_ROCKN records of six bytes each, appended after the
;      scatter, at exact world positions - the set-pieces: a cluster guarding a
;      route, a ring, a corridor of chips. These are the ones the editor lets
;      you drag.
;
; Lx_SEED is the LFSR state the scatter starts from, so the random half is
; random in SHAPE but not in OUTCOME: the same level lays out the same field on
; every run, and an unlucky arrangement can be reproduced, looked at, and then
; rerolled by changing this one word rather than by reseeding the whole program.
; The editor previews the exact field a seed produces - it runs main.s's own
; prng, in load_level's own order - so a reroll is judged before it is saved,
; not after it is flown.
;
; Velocity and spin are NOT per rock and are not here: they come from AST_VEL /
; AST_SPIN / AST_PHASE in main.s, indexed by size class and by the object slot,
; exactly as they did when the whole field was random. A level says WHAT and
; WHERE; how a 192 drifts is a property of 192s.
; =============================================================================
; HOW THIS FILE IS SHAPED, AND WHY
;
; The generated block is in two halves. The FIRST is a set of Lx_ CONSTANTS -
; one per level per number. The SECOND is the LVL_ tables load_level actually
; indexes, and not one cell in them is a literal: every one is a constant from
; the first half. So the two halves cannot drift apart, and a number edited by
; hand in the first half is the number the game gets.
;
; Two things are then DERIVED rather than stated, because a stated count is a
; count that can go stale:
;
;   Lx_ROCKN / Lx_FOEN  the length of that level's block divided by the record
;                       size. Add or delete a record by hand and the count
;                       follows; there is nothing to remember to update.
;   Lx_TOTAL            the five scatter counts plus Lx_ROCKN - the level's
;                       whole rock population, which the .assert at the bottom
;                       of the block checks against NOBJ. Asking for more rocks
;                       than there are object slots is an ASSEMBLY ERROR naming
;                       the level, not a run-time surprise.
; =============================================================================
; ENEMIES
;
; LVL_FOEN records of SEVEN bytes, read once by foes.s load_foes:
;
;   XL, XH, YL, YH   the world position, 16-bit per axis
;   KIND             0 = the UFO, 1 = the spider, 2 = the pulsar, 3 = the EMP
;                    mine (empmine.s), 4 = a FREIGHTER (freight.s) - not an
;                    enemy and not in an enemy slot: HEADING 0 north / 128
;                    south, SPEED 0 docked. A kind nothing knows is not loaded.
;                    +128 = DORMANT, a GHOST (ghosts.s): kinds 0..3 only, at most
;                    GH_MAX a level, and only in the OUTER zone (ZONE 2) - it
;                    waits as a picture until woken, then flies HEADING /
;                    SPEED; anywhere else it loads awake
;   HEADING          the patrol course, brad, the ship's own convention - 0 flies
;                    toward -Y, "up" in the editor, and 64 toward +X. Unread by
;                    a mine, which never turns to a heading - HEADING and SPEED
;                    are 0 in its records, as a UFO holding its post writes them
;   SPEED            the patrol speed, in PIXELS A SECOND at 1:1, 0..175; 0 is a
;                    UFO that holds its post - and the ONLY value a mine
;                    understands, since it never patrols at all. load_foes turns
;                    it into 8.8 world units a frame (x68, which is
;                    16/60.317*256 to 0.2%)
;
; It was five bytes (position and kind) while nothing flew an enemy. The two
; new ones are what a patrol is: the UFO keeps this course and speed until it
; sees the ship, and it is put back on them the moment it loses it again - see
; foes.s. 175 px/s is the pursuit speed, half the ship's top tier, and no patrol
; is meant to be faster than a chase; the editor clamps to it.
; =============================================================================
; Hand edits are fine anywhere in this file. Everything between the GENERATED
; markers below is also what tools/level_editor.py reads, and what it rewrites
; -- whole, not patched -- on every Save; the editor is the easy way to move a
; rock or reroll a seed, but the numbers are just numbers, so editing them by
; hand and running `make` works exactly as it always did.
; =============================================================================
; WHERE IT LIVES, AND HOW IT IS READ
;
; Every table below is in LEVELS - ROM bank LVL_BANK (cart.cfg, ROM8) - and is
; read straight out of the $8000-$9FFF window, never copied to RAM: a sector
; loads once, so the cartridge's wait states are not felt, and the level count
; is bounded by the bank (8 KB) and not by the 391 bytes DEMO_RAM had left
; when the tables lived in CODE6. A LABEL HERE IS ITS WINDOW ADDRESS.
;
; The code that reads them is the LOADER (loader.s, segment LDCODE), and since
; 2026-11-22 it lives in THIS bank and runs in the window itself - so it reads
; these tables with no lv_open / lv_close (both gone, with LVSAVE). Its one rule
; is the one the old lv_open bracket had: while it runs the window shows ROM, so
; it may WRITE the RAM under the window but never READ it (`sta GTON`, never
; `inc GTON`); anything that reads that RAM is called through WCALL. A per-frame
; reader keeps its own RAM copy, taken once at load - gate.s GTMIS / GTMPR are
; the mission's.
;
; A pointer read from a table (LVL_ROCKLO/HI, LVL_FOELO/HI) is a window address
; and is followed the same way.
; =============================================================================
LVL_BANK    = LDR_BANK          ; cart.cfg: the LEVELS segment's bank - the
                                ;   loader's own, by design (loader.s)

        .segment "LEVELS"

; === GENERATED (tools/level_editor.py) - rewritten whole on Save =============
NLEVELS     = 21

; Level names. A comment, not a table - no level has anything to print them
; on yet, and a string per level is ROM with nothing to spend it on. The editor
; reads and rewrites these lines, so keep the format.
;   NAME 0 "MINING ZONE"
;   NAME 1 "SECTOR ZERO"
;   NAME 2 "FORCE FIELD TEST"
;   NAME 3 "GHOST TEST"
;   NAME 4 "WRECK TEST"
;   NAME 5 "SIEGE TEST"
;   NAME 6 "11 PERIMETER"
;   NAME 7 "12 FREIGHT LANE"
;   NAME 8 "13 THE FALSE ROCK"
;   NAME 9 "21 UNDER THE FIELD"
;   NAME 10 "22 WAKING"
;   NAME 11 "23 DEBRIEF"
;   NAME 12 "31 MINES"
;   NAME 13 "32 THE TOWER"
;   NAME 14 "33 THE WAY BACK"
;   NAME 15 "41 SIEGE"
;   NAME 16 "42 OPEN GROUND"
;   NAME 17 "43 GROUND ZERO"
;   NAME 18 "51 RETREAT"
;   NAME 19 "52 THE RUINS"
;   NAME 20 "53 THE RINGS"

; -----------------------------------------------------------------------------
; What each level asks for. THIS is the source: the tables further down are
; built out of these constants, and the .assert at the bottom of the block sums
; each level out of them and checks it against main.s's NOBJ - so a count
; changed here by hand is picked up everywhere, including by the assembler,
; which will refuse to build a level that cannot fit in the object slots.
;
;   Nx    how many rocks of that size class the scatter drops (see the header)
;   SEED  the LFSR word the scatter starts from - any nonzero value
;   SHX   where the ship starts, world 16-bit; SHHD its heading in brad, 0 = +Y
;   MISN  what opens the exit gate (gate.s): 0 = the rocks of classes 0..MPAR
;         are all gone (MPAR 0 = the 192s), 1 = every enemy is dead, 2 = open
;         from the start
;   GTX   where the gate stands, world 16-bit - fixed, it never moves
;   BASE_ON  whether this sector has a human base (base.s): 0 = none, 1 =
;         built
;   BASE_X   where it stands, world 16-bit - fixed, it never moves; unread
;         while BASE_ON is 0
;   FF_ON    whether this sector has the force field (ffield.s): 0 = none,
;         1 = there - never with the base (the wall slots, slots.s)
;   FF_X     its centre, world 16-bit; the radius is ffield.s's FF_R, fixed
;   FF_VIS   1 = drawn, 0 = invisible (flashed where it is hit)
;   ZONE     where the sector is, and so which code the wall slots load
;         (slots.s): 1 = INNER, the near neighbourhood - the human base may
;         be there; 2 = OUTER, the farther reaches - the GHOSTS: a rock's
;         TYPE +128 is a ghost rock, a foe's KIND +128 a dormant one, and
;         anywhere else they load as ordinary ones; 3 = VOID, the aliens' own
;         sectors - the force field may be there
;   FCAP     the enemy cap (ghosts.s, the RESERVE): while fewer than this
;         are alive, one held enemy wakes about once a second - a ghost,
;         or a dormant record (KIND +128) left in ROM. 0 = never
; -----------------------------------------------------------------------------
; level 0 - "MINING ZONE"
L0_N192     = 15
L0_N128     = 15
L0_N64      = 30
L0_N32      = 30
L0_N16      = 30
L0_SEED     = $3CA5
L0_SHX      = $8000
L0_SHY      = $8000
L0_SHHD     = 0
L0_MISN     = 0
L0_MPAR     = 0
L0_GTX      = $B046
L0_GTY      = $5130
L0_BASE_ON  = 1
L0_BASE_X   = $8000
L0_BASE_Y   = $5800
L0_FF_ON    = 0
L0_FF_X     = $8000
L0_FF_Y     = $8000
L0_FF_VIS   = 1
L0_ZONE     = 1
L0_FCAP     = 0

; level 1 - "SECTOR ZERO"
L1_N192     = 8
L1_N128     = 8
L1_N64      = 15
L1_N32      = 15
L1_N16      = 15
L1_SEED     = $3CA5
L1_SHX      = $8000
L1_SHY      = $8000
L1_SHHD     = 0
L1_MISN     = 3
L1_MPAR     = 0
L1_GTX      = $B046
L1_GTY      = $5130
L1_BASE_ON  = 0
L1_BASE_X   = $8000
L1_BASE_Y   = $5800
L1_FF_ON    = 0
L1_FF_X     = $8000
L1_FF_Y     = $8000
L1_FF_VIS   = 1
L1_ZONE     = 1
L1_FCAP     = 0

; level 2 - "FORCE FIELD TEST"
L2_N192     = 0
L2_N128     = 0
L2_N64      = 0
L2_N32      = 0
L2_N16      = 0
L2_SEED     = $5A17
L2_SHX      = $8000
L2_SHY      = $3000
L2_SHHD     = 128
L2_MISN     = 2
L2_MPAR     = 0
L2_GTX      = $8000
L2_GTY      = $1000
L2_BASE_ON  = 0
L2_BASE_X   = $8000
L2_BASE_Y   = $5800
L2_FF_ON    = 1
L2_FF_X     = $8000
L2_FF_Y     = $8000
L2_FF_VIS   = 1
L2_ZONE     = 3
L2_FCAP     = 0

; level 3 - "GHOST TEST"
L3_N192     = 0
L3_N128     = 2
L3_N64      = 6
L3_N32      = 8
L3_N16      = 8
L3_SEED     = $6B21
L3_SHX      = $8000
L3_SHY      = $8000
L3_SHHD     = 0
L3_MISN     = 2
L3_MPAR     = 0
L3_GTX      = $8000
L3_GTY      = $1800
L3_BASE_ON  = 0
L3_BASE_X   = $8000
L3_BASE_Y   = $5800
L3_FF_ON    = 0
L3_FF_X     = $8000
L3_FF_Y     = $8000
L3_FF_VIS   = 1
L3_ZONE     = 2
L3_FCAP     = 3

; level 4 - "WRECK TEST"
L4_N192     = 0
L4_N128     = 2
L4_N64      = 4
L4_N32      = 6
L4_N16      = 6
L4_SEED     = $2D19
L4_SHX      = $8000
L4_SHY      = $8000
L4_SHHD     = 0
L4_MISN     = 2
L4_MPAR     = 0
L4_GTX      = $8000
L4_GTY      = $B000
L4_BASE_ON  = 2
L4_BASE_X   = $8000
L4_BASE_Y   = $5800
L4_FF_ON    = 0
L4_FF_X     = $8000
L4_FF_Y     = $8000
L4_FF_VIS   = 1
L4_ZONE     = 1
L4_FCAP     = 0

; level 5 - "SIEGE TEST"
L5_N192     = 0
L5_N128     = 2
L5_N64      = 4
L5_N32      = 6
L5_N16      = 6
L5_SEED     = $4E3B
L5_SHX      = $8000
L5_SHY      = $A800
L5_SHHD     = 0
L5_MISN     = 1
L5_MPAR     = 0
L5_GTX      = $8000
L5_GTY      = $D000
L5_BASE_ON  = 3
L5_BASE_X   = $8000
L5_BASE_Y   = $5800
L5_FF_ON    = 0
L5_FF_X     = $8000
L5_FF_Y     = $8000
L5_FF_VIS   = 1
L5_ZONE     = 1
L5_FCAP     = 0

; level 6 - "11 PERIMETER"
L6_N192     = 6
L6_N128     = 8
L6_N64      = 12
L6_N32      = 12
L6_N16      = 12
L6_SEED     = $1A11
L6_SHX      = $8000
L6_SHY      = $8000
L6_SHHD     = 0
L6_MISN     = 0
L6_MPAR     = 1
L6_GTX      = $8000
L6_GTY      = $C000
L6_BASE_ON  = 1
L6_BASE_X   = $8000
L6_BASE_Y   = $5800
L6_FF_ON    = 0
L6_FF_X     = $8000
L6_FF_Y     = $8000
L6_FF_VIS   = 1
L6_ZONE     = 1
L6_FCAP     = 0

; level 7 - "12 FREIGHT LANE"
L7_N192     = 4
L7_N128     = 8
L7_N64      = 14
L7_N32      = 22
L7_N16      = 28
L7_SEED     = $2B12
L7_SHX      = $8000
L7_SHY      = $8000
L7_SHHD     = 0
L7_MISN     = 0
L7_MPAR     = 1
L7_GTX      = $4000
L7_GTY      = $C000
L7_BASE_ON  = 1
L7_BASE_X   = $8000
L7_BASE_Y   = $5800
L7_FF_ON    = 0
L7_FF_X     = $8000
L7_FF_Y     = $8000
L7_FF_VIS   = 1
L7_ZONE     = 1
L7_FCAP     = 0

; level 8 - "13 THE FALSE ROCK"
L8_N192     = 3
L8_N128     = 6
L8_N64      = 14
L8_N32      = 16
L8_N16      = 16
L8_SEED     = $3C13
L8_SHX      = $8000
L8_SHY      = $8000
L8_SHHD     = 0
L8_MISN     = 0
L8_MPAR     = 1
L8_GTX      = $8000
L8_GTY      = $2000
L8_BASE_ON  = 0
L8_BASE_X   = $8000
L8_BASE_Y   = $5800
L8_FF_ON    = 0
L8_FF_X     = $8000
L8_FF_Y     = $8000
L8_FF_VIS   = 1
L8_ZONE     = 2
L8_FCAP     = 0

; level 9 - "21 UNDER THE FIELD"
L9_N192     = 0
L9_N128     = 0
L9_N64      = 6
L9_N32      = 12
L9_N16      = 16
L9_SEED     = $4D21
L9_SHX      = $8000
L9_SHY      = $2C00
L9_SHHD     = 128
L9_MISN     = 0
L9_MPAR     = 1
L9_GTX      = $E000
L9_GTY      = $E000
L9_BASE_ON  = 0
L9_BASE_X   = $8000
L9_BASE_Y   = $5800
L9_FF_ON    = 1
L9_FF_X     = $8000
L9_FF_Y     = $8000
L9_FF_VIS   = 1
L9_ZONE     = 3
L9_FCAP     = 0

; level 10 - "22 WAKING"
L10_N192    = 4
L10_N128    = 6
L10_N64     = 12
L10_N32     = 14
L10_N16     = 14
L10_SEED    = $5E22
L10_SHX     = $8000
L10_SHY     = $8000
L10_SHHD    = 0
L10_MISN    = 1
L10_MPAR    = 0
L10_GTX     = $8000
L10_GTY     = $D000
L10_BASE_ON = 0
L10_BASE_X  = $8000
L10_BASE_Y  = $5800
L10_FF_ON   = 0
L10_FF_X    = $8000
L10_FF_Y    = $8000
L10_FF_VIS  = 1
L10_ZONE    = 2
L10_FCAP    = 4

; level 11 - "23 DEBRIEF"
L11_N192    = 4
L11_N128    = 6
L11_N64     = 10
L11_N32     = 12
L11_N16     = 14
L11_SEED    = $6F23
L11_SHX     = $8000
L11_SHY     = $8000
L11_SHHD    = 0
L11_MISN    = 3
L11_MPAR    = 1
L11_GTX     = $8000
L11_GTY     = $C800
L11_BASE_ON = 1
L11_BASE_X  = $8000
L11_BASE_Y  = $5800
L11_FF_ON   = 0
L11_FF_X    = $8000
L11_FF_Y    = $8000
L11_FF_VIS  = 1
L11_ZONE    = 1
L11_FCAP    = 0

; level 12 - "31 MINES"
L12_N192    = 4
L12_N128    = 6
L12_N64     = 12
L12_N32     = 12
L12_N16     = 12
L12_SEED    = $7A31
L12_SHX     = $8000
L12_SHY     = $8000
L12_SHHD    = 0
L12_MISN    = 1
L12_MPAR    = 0
L12_GTX     = $8000
L12_GTY     = $1800
L12_BASE_ON = 0
L12_BASE_X  = $8000
L12_BASE_Y  = $5800
L12_FF_ON   = 0
L12_FF_X    = $8000
L12_FF_Y    = $8000
L12_FF_VIS  = 1
L12_ZONE    = 2
L12_FCAP    = 4

; level 13 - "32 THE TOWER"
L13_N192    = 0
L13_N128    = 0
L13_N64     = 4
L13_N32     = 8
L13_N16     = 12
L13_SEED    = $8B32
L13_SHX     = $8000
L13_SHY     = $2C00
L13_SHHD    = 128
L13_MISN    = 1
L13_MPAR    = 0
L13_GTX     = $2000
L13_GTY     = $E000
L13_BASE_ON = 0
L13_BASE_X  = $8000
L13_BASE_Y  = $5800
L13_FF_ON   = 1
L13_FF_X    = $8000
L13_FF_Y    = $8000
L13_FF_VIS  = 1
L13_ZONE    = 3
L13_FCAP    = 3

; level 14 - "33 THE WAY BACK"
L14_N192    = 4
L14_N128    = 6
L14_N64     = 12
L14_N32     = 12
L14_N16     = 12
L14_SEED    = $9C33
L14_SHX     = $8000
L14_SHY     = $8000
L14_SHHD    = 0
L14_MISN    = 1
L14_MPAR    = 0
L14_GTX     = $8000
L14_GTY     = $E000
L14_BASE_ON = 0
L14_BASE_X  = $8000
L14_BASE_Y  = $5800
L14_FF_ON   = 0
L14_FF_X    = $8000
L14_FF_Y    = $8000
L14_FF_VIS  = 1
L14_ZONE    = 2
L14_FCAP    = 5

; level 15 - "41 SIEGE"
L15_N192    = 0
L15_N128    = 2
L15_N64     = 6
L15_N32     = 8
L15_N16     = 10
L15_SEED    = $AD41
L15_SHX     = $8000
L15_SHY     = $A800
L15_SHHD    = 0
L15_MISN    = 1
L15_MPAR    = 0
L15_GTX     = $8000
L15_GTY     = $D000
L15_BASE_ON = 3
L15_BASE_X  = $8000
L15_BASE_Y  = $5800
L15_FF_ON   = 0
L15_FF_X    = $8000
L15_FF_Y    = $8000
L15_FF_VIS  = 1
L15_ZONE    = 1
L15_FCAP    = 5

; level 16 - "42 OPEN GROUND"
L16_N192    = 6
L16_N128    = 10
L16_N64     = 16
L16_N32     = 16
L16_N16     = 16
L16_SEED    = $BE42
L16_SHX     = $8000
L16_SHY     = $8000
L16_SHHD    = 0
L16_MISN    = 1
L16_MPAR    = 0
L16_GTX     = $8000
L16_GTY     = $2000
L16_BASE_ON = 0
L16_BASE_X  = $8000
L16_BASE_Y  = $5800
L16_FF_ON   = 0
L16_FF_X    = $8000
L16_FF_Y    = $8000
L16_FF_VIS  = 1
L16_ZONE    = 2
L16_FCAP    = 5

; level 17 - "43 GROUND ZERO"
L17_N192    = 0
L17_N128    = 0
L17_N64     = 0
L17_N32     = 10
L17_N16     = 16
L17_SEED    = $CF43
L17_SHX     = $6000
L17_SHY     = $1800
L17_SHHD    = 128
L17_MISN    = 1
L17_MPAR    = 0
L17_GTX     = $E800
L17_GTY     = $E800
L17_BASE_ON = 0
L17_BASE_X  = $8000
L17_BASE_Y  = $5800
L17_FF_ON   = 1
L17_FF_X    = $8000
L17_FF_Y    = $8000
L17_FF_VIS  = 1
L17_ZONE    = 3
L17_FCAP    = 5

; level 18 - "51 RETREAT"
L18_N192    = 4
L18_N128    = 8
L18_N64     = 12
L18_N32     = 14
L18_N16     = 14
L18_SEED    = $D051
L18_SHX     = $8000
L18_SHY     = $8000
L18_SHHD    = 0
L18_MISN    = 1
L18_MPAR    = 0
L18_GTX     = $8000
L18_GTY     = $E000
L18_BASE_ON = 0
L18_BASE_X  = $8000
L18_BASE_Y  = $5800
L18_FF_ON   = 0
L18_FF_X    = $8000
L18_FF_Y    = $8000
L18_FF_VIS  = 1
L18_ZONE    = 2
L18_FCAP    = 5

; level 19 - "52 THE RUINS"
L19_N192    = 0
L19_N128    = 2
L19_N64     = 6
L19_N32     = 10
L19_N16     = 12
L19_SEED    = $E152
L19_SHX     = $8000
L19_SHY     = $A800
L19_SHHD    = 0
L19_MISN    = 1
L19_MPAR    = 0
L19_GTX     = $8000
L19_GTY     = $E000
L19_BASE_ON = 2
L19_BASE_X  = $8000
L19_BASE_Y  = $5800
L19_FF_ON   = 0
L19_FF_X    = $8000
L19_FF_Y    = $8000
L19_FF_VIS  = 1
L19_ZONE    = 1
L19_FCAP    = 0

; level 20 - "53 THE RINGS"
L20_N192    = 5
L20_N128    = 8
L20_N64     = 14
L20_N32     = 16
L20_N16     = 16
L20_SEED    = $F253
L20_SHX     = $8000
L20_SHY     = $8000
L20_SHHD    = 0
L20_MISN    = 1
L20_MPAR    = 0
L20_GTX     = $8000
L20_GTY     = $1C00
L20_BASE_ON = 0
L20_BASE_X  = $8000
L20_BASE_Y  = $5800
L20_FF_ON   = 0
L20_FF_X    = $8000
L20_FF_Y    = $8000
L20_FF_VIS  = 1
L20_ZONE    = 2
L20_FCAP    = 5

; The hand-placed blocks, and the counts DERIVED from their own length - so a
; record added or deleted by hand needs nothing else changed.
; level 0 - "MINING ZONE"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL0_ROCKS:
LVL0_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL0_FOES:
        .byte   $B8, $8B, $D0, $87, 0, 0, 0       ; UFO at 35768, 34768, holding its post
        .byte   $C0, $60, $A0, $8F, 0, 64, 80       ; UFO at 24768, 36768, course 64 at 80 px/s
        .byte   $F8, $AA, $90, $68, 0, 192, 120       ; UFO at 43768, 26768, course 192 at 120 px/s
        .byte   $3C, $76, $D8, $5C, 0, 0, 0       ; UFO at 30268, 23768, holding its post
        .byte   $50, $C6, $00, $80, 0, 128, 175       ; UFO at 50768, 32768, course 128 at 175 px/s
        .byte   $00, $80, $E0, $31, 0, 96, 60       ; UFO at 32768, 12768, course 96 at 60 px/s
        .byte   $0E, $0B, $F4, $28, 1, 0, 0       ; SPIDER at 2830, 10484, holding its post
        .byte   $E7, $B5, $8D, $03, 1, 0, 0       ; SPIDER at 46567, 909, holding its post
        .byte   $F2, $1D, $DF, $C1, 1, 0, 0       ; SPIDER at 7666, 49631, holding its post
        .byte   $59, $6D, $FF, $4E, 2, 64, 40       ; PULSAR at 27993, 20223, course 64 at 40 px/s
        .byte   $75, $50, $6C, $2A, 2, 0, 0       ; PULSAR at 20597, 10860, holding its post
        .byte   $00, $C0, $00, $C0, 3, 0, 0       ; EMP MINE at 49152, 49152, holding its post
        .byte   $00, $40, $00, $40, 3, 0, 0       ; EMP MINE at 16384, 16384, holding its post
        .byte   $00, $80, $50, $65, 4, 128, 0       ; FREIGHTER at 32768, 25936, docked: stern to the base
        .byte   $00, $94, $00, $90, 4, 0, 120       ; FREIGHTER at 37888, 36864, course 0 at 120 px/s
LVL0_FOES_END:
L0_ROCKN    = (LVL0_ROCKS_END - LVL0_ROCKS) / 6
L0_FOEN     = (LVL0_FOES_END - LVL0_FOES) / 7
L0_TOTAL    = L0_N192 + L0_N128 + L0_N64 + L0_N32 + L0_N16 + L0_ROCKN

; level 1 - "SECTOR ZERO"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL1_ROCKS:
        .byte   $CD, $CC, $14, $6E, 0, 0       ; 192A at 52429, 28180
        .byte   $F1, $95, $0F, $EA, 0, 0       ; 192A at 38385, 59919
        .byte   $23, $18, $74, $DF, 0, 0       ; 192A at 6179, 57204
        .byte   $B1, $69, $CE, $3D, 3, 0       ; 32A at 27057, 15822
        .byte   $FD, $DD, $B1, $E9, 3, 0       ; 32A at 56829, 59825
        .byte   $56, $CB, $09, $E6, 3, 0       ; 32A at 52054, 58889
LVL1_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL1_FOES:
        .byte   $00, $30, $00, $60, 0, 0, 0       ; UFO at 12288, 24576, holding its post
        .byte   $0C, $88, $D4, $21, 0, 64, 60       ; UFO at 34828, 8660, course 64 at 60 px/s
        .byte   $82, $09, $75, $D0, 1, 0, 0       ; SPIDER at 2434, 53365, holding its post
        .byte   $04, $D3, $94, $D5, 2, 192, 40       ; PULSAR at 54020, 54676, course 192 at 40 px/s
        .byte   $2F, $20, $71, $1D, 3, 0, 0       ; EMP MINE at 8239, 7537, holding its post
        .byte   $A5, $E1, $45, $9F, 3, 0, 0       ; EMP MINE at 57765, 40773, holding its post
LVL1_FOES_END:
L1_ROCKN    = (LVL1_ROCKS_END - LVL1_ROCKS) / 6
L1_FOEN     = (LVL1_FOES_END - LVL1_FOES) / 7
L1_TOTAL    = L1_N192 + L1_N128 + L1_N64 + L1_N32 + L1_N16 + L1_ROCKN

; level 2 - "FORCE FIELD TEST"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL2_ROCKS:
        .byte   $00, $80, $00, $60, 0, 0       ; 192A at 32768, 24576 - inside the field
        .byte   $00, $A0, $00, $80, 0, 0       ; 192A at 40960, 32768 - inside the field
        .byte   $00, $60, $00, $28, 1, 0       ; 128A at 24576, 10240
        .byte   $00, $A0, $00, $28, 1, 0       ; 128A at 40960, 10240
        .byte   $00, $50, $00, $40, 1, 0       ; 128A at 20480, 16384
LVL2_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL2_FOES:
        .byte   $00, $80, $00, $80, 0, 0, 0       ; UFO at 32768, 32768, holding its post
        .byte   $00, $98, $00, $80, 0, 0, 60       ; UFO at 38912, 32768, course 0 at 60 px/s
        .byte   $00, $20, $00, $20, 0, 64, 60       ; UFO at 8192, 8192, course 64 at 60 px/s
        .byte   $00, $98, $00, $2C, 0, 0, 0       ; UFO at 38912, 11264, holding its post
        .byte   $00, $E0, $00, $E0, 128, 0, 0       ; GHOST UFO at 57344, 57344, holding its post: the reserve's (FCAP 0 - never wakes)
LVL2_FOES_END:
L2_ROCKN    = (LVL2_ROCKS_END - LVL2_ROCKS) / 6
L2_FOEN     = (LVL2_FOES_END - LVL2_FOES) / 7
L2_TOTAL    = L2_N192 + L2_N128 + L2_N64 + L2_N32 + L2_N16 + L2_ROCKN

; level 3 - "GHOST TEST"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL3_ROCKS:
        .byte   $00, $80, $00, $70, 0, 128       ; 192A ghost at 32768, 28672
        .byte   $00, $74, $00, $78, 1, 129       ; 128B ghost at 29696, 30720
        .byte   $00, $8C, $00, $78, 2, 130       ; 64C ghost at 35840, 30720
        .byte   $00, $80, $00, $64, 3, 128       ; 32A ghost at 32768, 25600
        .byte   $00, $70, $00, $88, 0, 0       ; 192A at 28672, 34816
        .byte   $00, $90, $00, $88, 1, 0       ; 128A at 36864, 34816
LVL3_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL3_FOES:
        .byte   $00, $80, $00, $58, 128, 0, 0       ; GHOST UFO at 32768, 22528, holding its post
        .byte   $00, $68, $00, $68, 130, 64, 40       ; GHOST PULSAR at 26624, 26624, course 64 at 40 px/s
        .byte   $00, $80, $00, $70, 129, 0, 0       ; GHOST SPIDER at 32768, 28672: the 192 ghost's passenger (awake, cloaked)
        .byte   $00, $98, $00, $68, 3, 0, 0       ; EMP MINE at 38912, 26624, holding its post (a mine is never held back)
        .byte   $00, $60, $00, $90, 128, 0, 0       ; GHOST UFO at 24576, 36864, holding its post
        .byte   $00, $A0, $00, $90, 130, 128, 40       ; GHOST PULSAR at 40960, 36864, course 128 at 40 px/s
        .byte   $00, $50, $00, $50, 128, 0, 0       ; GHOST UFO at 20480, 20480, holding its post: the reserve (the list is full)
        .byte   $00, $B0, $00, $50, 130, 0, 0       ; GHOST PULSAR at 45056, 20480, holding its post: the reserve
        .byte   $00, $50, $00, $B0, 128, 0, 0       ; GHOST UFO at 20480, 45056, holding its post: the reserve
        .byte   $00, $B0, $00, $B0, 128, 0, 0       ; GHOST UFO at 45056, 45056, holding its post: the reserve
LVL3_FOES_END:
L3_ROCKN    = (LVL3_ROCKS_END - LVL3_ROCKS) / 6
L3_FOEN     = (LVL3_FOES_END - LVL3_FOES) / 7
L3_TOTAL    = L3_N192 + L3_N128 + L3_N64 + L3_N32 + L3_N16 + L3_ROCKN

; level 4 - "WRECK TEST"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL4_ROCKS:
LVL4_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL4_FOES:
        .byte   $00, $80, $50, $65, 132, 128, 0       ; WRECKED FREIGHTER at 32768, 25936, docked: stern to the wrecked base
        .byte   $00, $94, $00, $70, 132, 0, 120       ; WRECKED FREIGHTER at 37888, 28672: the speed is ignored, a wreck does not move
        .byte   $00, $6C, $00, $90, 4, 0, 120       ; FREIGHTER at 27648, 36864, course 0 at 120 px/s - a live one beside them
LVL4_FOES_END:
L4_ROCKN    = (LVL4_ROCKS_END - LVL4_ROCKS) / 6
L4_FOEN     = (LVL4_FOES_END - LVL4_FOES) / 7
L4_TOTAL    = L4_N192 + L4_N128 + L4_N64 + L4_N32 + L4_N16 + L4_ROCKN

; level 5 - "SIEGE TEST"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL5_ROCKS:
LVL5_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL5_FOES:
        .byte   $00, $70, $00, $50, 0, 64, 60       ; UFO at 28672, 20480, course 64 at 60 px/s - round the base
        .byte   $00, $90, $00, $62, 0, 192, 60       ; UFO at 36864, 25088, course 192 at 60 px/s
        .byte   $00, $80, $00, $46, 0, 0, 0       ; UFO at 32768, 17920, holding its post above the base
        .byte   $00, $A0, $00, $90, 2, 0, 0       ; PULSAR at 40960, 36864, holding its post - pulsars as ever
LVL5_FOES_END:
L5_ROCKN    = (LVL5_ROCKS_END - LVL5_ROCKS) / 6
L5_FOEN     = (LVL5_FOES_END - LVL5_FOES) / 7
L5_TOTAL    = L5_N192 + L5_N128 + L5_N64 + L5_N32 + L5_N16 + L5_ROCKN

; level 6 - "11 PERIMETER"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL6_ROCKS:
        .byte   $00, $60, $00, $4C, 0, 0       ; 192A at 24576, 19456
        .byte   $00, $A0, $00, $4C, 0, 1       ; 192B at 40960, 19456
        .byte   $00, $80, $00, $34, 0, 2       ; 192C at 32768, 13312
LVL6_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL6_FOES:
        .byte   $00, $80, $50, $65, 4, 128, 0       ; FREIGHTER at 32768, 25936, holding its post
LVL6_FOES_END:
L6_ROCKN    = (LVL6_ROCKS_END - LVL6_ROCKS) / 6
L6_FOEN     = (LVL6_FOES_END - LVL6_FOES) / 7
L6_TOTAL    = L6_N192 + L6_N128 + L6_N64 + L6_N32 + L6_N16 + L6_ROCKN

; level 7 - "12 FREIGHT LANE"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL7_ROCKS:
        .byte   $00, $C0, $00, $30, 1, 0       ; 128A at 49152, 12288
        .byte   $00, $C0, $00, $70, 1, 1       ; 128B at 49152, 28672
        .byte   $00, $C0, $00, $B0, 1, 2       ; 128C at 49152, 45056
LVL7_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL7_FOES:
        .byte   $00, $80, $50, $65, 4, 128, 0       ; FREIGHTER at 32768, 25936, holding its post
        .byte   $00, $C0, $00, $90, 4, 0, 100       ; FREIGHTER at 49152, 36864, course 0 at 100 px/s
        .byte   $00, $C4, $00, $18, 4, 128, 80       ; FREIGHTER at 50176, 6144, course 128 at 80 px/s
LVL7_FOES_END:
L7_ROCKN    = (LVL7_ROCKS_END - LVL7_ROCKS) / 6
L7_FOEN     = (LVL7_FOES_END - LVL7_FOES) / 7
L7_TOTAL    = L7_N192 + L7_N128 + L7_N64 + L7_N32 + L7_N16 + L7_ROCKN

; level 8 - "13 THE FALSE ROCK"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL8_ROCKS:
        .byte   $00, $C0, $00, $C0, 0, 128       ; 192A ghost at 49152, 49152
        .byte   $00, $30, $00, $D0, 0, 129       ; 192B ghost at 12288, 53248
        .byte   $00, $D8, $00, $28, 1, 129       ; 128B ghost at 55296, 10240
        .byte   $00, $24, $00, $34, 1, 130       ; 128C ghost at 9216, 13312
LVL8_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL8_FOES:
        .byte   $00, $B8, $00, $C8, 128, 0, 0       ; GHOST UFO at 47104, 51200, holding its post
        .byte   $00, $2C, $00, $D8, 128, 0, 0       ; GHOST UFO at 11264, 55296, holding its post
        .byte   $00, $D0, $00, $30, 128, 0, 0       ; GHOST UFO at 53248, 12288, holding its post
LVL8_FOES_END:
L8_ROCKN    = (LVL8_ROCKS_END - LVL8_ROCKS) / 6
L8_FOEN     = (LVL8_FOES_END - LVL8_FOES) / 7
L8_TOTAL    = L8_N192 + L8_N128 + L8_N64 + L8_N32 + L8_N16 + L8_ROCKN

; level 9 - "21 UNDER THE FIELD"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL9_ROCKS:
        .byte   $00, $70, $00, $70, 0, 0       ; 192A at 28672, 28672
        .byte   $00, $94, $00, $74, 0, 1       ; 192B at 37888, 29696
        .byte   $00, $74, $00, $94, 1, 0       ; 128A at 29696, 37888
        .byte   $00, $90, $00, $98, 1, 2       ; 128C at 36864, 38912
        .byte   $00, $68, $00, $84, 2, 0       ; 64A at 26624, 33792
        .byte   $00, $98, $00, $88, 2, 1       ; 64B at 38912, 34816
LVL9_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL9_FOES:
        .byte   $00, $70, $00, $70, 1, 0, 0       ; SPIDER at 28672, 28672, holding its post
        .byte   $00, $94, $00, $74, 1, 0, 0       ; SPIDER at 37888, 29696, holding its post
        .byte   $00, $74, $00, $94, 1, 0, 0       ; SPIDER at 29696, 37888, holding its post
        .byte   $00, $DC, $00, $D4, 128, 0, 0       ; GHOST UFO at 56320, 54272, holding its post
LVL9_FOES_END:
L9_ROCKN    = (LVL9_ROCKS_END - LVL9_ROCKS) / 6
L9_FOEN     = (LVL9_FOES_END - LVL9_FOES) / 7
L9_TOTAL    = L9_N192 + L9_N128 + L9_N64 + L9_N32 + L9_N16 + L9_ROCKN

; level 10 - "22 WAKING"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL10_ROCKS:
        .byte   $00, $B0, $00, $A8, 1, 128       ; 128A ghost at 45056, 43008
        .byte   $00, $4C, $00, $50, 1, 129       ; 128B ghost at 19456, 20480
LVL10_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL10_FOES:
        .byte   $00, $A0, $00, $60, 0, 64, 60       ; UFO at 40960, 24576, course 64 at 60 px/s
        .byte   $00, $58, $00, $A8, 0, 192, 60       ; UFO at 22528, 43008, course 192 at 60 px/s
        .byte   $00, $B8, $00, $B8, 2, 0, 40       ; PULSAR at 47104, 47104, course 0 at 40 px/s
        .byte   $00, $44, $00, $48, 2, 0, 0       ; PULSAR at 17408, 18432, holding its post
        .byte   $00, $C8, $00, $40, 128, 0, 0       ; GHOST UFO at 51200, 16384, holding its post
        .byte   $00, $30, $00, $C0, 130, 64, 40       ; GHOST PULSAR at 12288, 49152, course 64 at 40 px/s
        .byte   $00, $E0, $00, $90, 128, 0, 0       ; GHOST UFO at 57344, 36864, holding its post
        .byte   $00, $20, $00, $70, 128, 0, 0       ; GHOST UFO at 8192, 28672, holding its post
        .byte   $00, $80, $00, $E8, 130, 0, 0       ; GHOST PULSAR at 32768, 59392, holding its post
        .byte   $00, $80, $00, $18, 128, 0, 0       ; GHOST UFO at 32768, 6144, holding its post
LVL10_FOES_END:
L10_ROCKN    = (LVL10_ROCKS_END - LVL10_ROCKS) / 6
L10_FOEN     = (LVL10_FOES_END - LVL10_FOES) / 7
L10_TOTAL    = L10_N192 + L10_N128 + L10_N64 + L10_N32 + L10_N16 + L10_ROCKN

; level 11 - "23 DEBRIEF"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL11_ROCKS:
LVL11_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL11_FOES:
        .byte   $00, $80, $50, $65, 4, 128, 0       ; FREIGHTER at 32768, 25936, holding its post
        .byte   $00, $8C, $00, $48, 0, 0, 0       ; UFO at 35840, 18432, holding its post
        .byte   $00, $30, $00, $A0, 2, 64, 40       ; PULSAR at 12288, 40960, course 64 at 40 px/s
        .byte   $00, $C8, $00, $B0, 2, 0, 0       ; PULSAR at 51200, 45056, holding its post
LVL11_FOES_END:
L11_ROCKN    = (LVL11_ROCKS_END - LVL11_ROCKS) / 6
L11_FOEN     = (LVL11_FOES_END - LVL11_FOES) / 7
L11_TOTAL    = L11_N192 + L11_N128 + L11_N64 + L11_N32 + L11_N16 + L11_ROCKN

; level 12 - "31 MINES"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL12_ROCKS:
        .byte   $00, $C4, $00, $C4, 0, 128       ; 192A ghost at 50176, 50176
LVL12_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL12_FOES:
        .byte   $00, $50, $00, $50, 3, 0, 0       ; EMP MINE at 20480, 20480, holding its post
        .byte   $00, $B0, $00, $50, 3, 0, 0       ; EMP MINE at 45056, 20480, holding its post
        .byte   $00, $50, $00, $B0, 3, 0, 0       ; EMP MINE at 20480, 45056, holding its post
        .byte   $00, $B0, $00, $B0, 3, 0, 0       ; EMP MINE at 45056, 45056, holding its post
        .byte   $00, $98, $00, $98, 0, 64, 60       ; UFO at 38912, 38912, course 64 at 60 px/s
        .byte   $00, $60, $00, $70, 0, 192, 60       ; UFO at 24576, 28672, course 192 at 60 px/s
        .byte   $00, $D8, $00, $60, 128, 0, 0       ; GHOST UFO at 55296, 24576, holding its post
        .byte   $00, $28, $00, $D8, 130, 0, 0       ; GHOST PULSAR at 10240, 55296, holding its post
        .byte   $00, $28, $00, $28, 128, 0, 0       ; GHOST UFO at 10240, 10240, holding its post
        .byte   $00, $E0, $00, $E0, 128, 0, 0       ; GHOST UFO at 57344, 57344, holding its post
LVL12_FOES_END:
L12_ROCKN    = (LVL12_ROCKS_END - LVL12_ROCKS) / 6
L12_FOEN     = (LVL12_FOES_END - LVL12_FOES) / 7
L12_TOTAL    = L12_N192 + L12_N128 + L12_N64 + L12_N32 + L12_N16 + L12_ROCKN

; level 13 - "32 THE TOWER"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL13_ROCKS:
        .byte   $00, $70, $00, $70, 0, 0       ; 192A at 28672, 28672
        .byte   $00, $94, $00, $90, 0, 2       ; 192C at 37888, 36864
        .byte   $00, $74, $00, $94, 1, 1       ; 128B at 29696, 37888
        .byte   $00, $90, $00, $6C, 1, 0       ; 128A at 36864, 27648
        .byte   $00, $68, $00, $84, 2, 0       ; 64A at 26624, 33792
        .byte   $00, $98, $00, $80, 2, 1       ; 64B at 38912, 32768
        .byte   $00, $80, $00, $64, 2, 2       ; 64C at 32768, 25600
        .byte   $00, $6C, $00, $7C, 3, 0       ; 32A at 27648, 31744
        .byte   $00, $90, $00, $9C, 3, 1       ; 32B at 36864, 39936
LVL13_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL13_FOES:
        .byte   $00, $70, $00, $70, 1, 0, 0       ; SPIDER at 28672, 28672, holding its post
        .byte   $00, $74, $00, $94, 1, 0, 0       ; SPIDER at 29696, 37888, holding its post
        .byte   $00, $40, $00, $28, 0, 64, 60       ; UFO at 16384, 10240, course 64 at 60 px/s
        .byte   $00, $C0, $00, $D8, 0, 192, 60       ; UFO at 49152, 55296, course 192 at 60 px/s
        .byte   $00, $D8, $00, $28, 128, 0, 0       ; GHOST UFO at 55296, 10240, holding its post
        .byte   $00, $28, $00, $D0, 128, 0, 0       ; GHOST UFO at 10240, 53248, holding its post
        .byte   $00, $E0, $00, $80, 130, 0, 0       ; GHOST PULSAR at 57344, 32768, holding its post
        .byte   $00, $1C, $00, $80, 128, 0, 0       ; GHOST UFO at 7168, 32768, holding its post
LVL13_FOES_END:
L13_ROCKN    = (LVL13_ROCKS_END - LVL13_ROCKS) / 6
L13_FOEN     = (LVL13_FOES_END - LVL13_FOES) / 7
L13_TOTAL    = L13_N192 + L13_N128 + L13_N64 + L13_N32 + L13_N16 + L13_ROCKN

; level 14 - "33 THE WAY BACK"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL14_ROCKS:
        .byte   $00, $C0, $00, $40, 0, 0       ; 192A at 49152, 16384
        .byte   $00, $40, $00, $C0, 1, 128       ; 128A ghost at 16384, 49152
LVL14_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL14_FOES:
        .byte   $00, $C0, $00, $40, 1, 0, 0       ; SPIDER at 49152, 16384, holding its post
        .byte   $00, $40, $00, $C0, 1, 0, 0       ; SPIDER at 16384, 49152, holding its post
        .byte   $00, $9C, $00, $9C, 0, 64, 60       ; UFO at 39936, 39936, course 64 at 60 px/s
        .byte   $00, $64, $00, $60, 2, 0, 40       ; PULSAR at 25600, 24576, course 0 at 40 px/s
        .byte   $00, $B0, $00, $B8, 3, 0, 0       ; EMP MINE at 45056, 47104, holding its post
        .byte   $00, $50, $00, $48, 3, 0, 0       ; EMP MINE at 20480, 18432, holding its post
        .byte   $00, $D0, $00, $80, 128, 0, 0       ; GHOST UFO at 53248, 32768, holding its post
        .byte   $00, $30, $00, $80, 130, 0, 40       ; GHOST PULSAR at 12288, 32768, course 0 at 40 px/s
        .byte   $00, $80, $00, $C4, 128, 0, 0       ; GHOST UFO at 32768, 50176, holding its post
        .byte   $00, $80, $00, $38, 130, 0, 0       ; GHOST PULSAR at 32768, 14336, holding its post
        .byte   $00, $E8, $00, $E8, 128, 0, 0       ; GHOST UFO at 59392, 59392, holding its post
        .byte   $00, $18, $00, $18, 128, 0, 0       ; GHOST UFO at 6144, 6144, holding its post
        .byte   $00, $E8, $00, $18, 130, 0, 0       ; GHOST PULSAR at 59392, 6144, holding its post
        .byte   $00, $18, $00, $E8, 128, 0, 0       ; GHOST UFO at 6144, 59392, holding its post
LVL14_FOES_END:
L14_ROCKN    = (LVL14_ROCKS_END - LVL14_ROCKS) / 6
L14_FOEN     = (LVL14_FOES_END - LVL14_FOES) / 7
L14_TOTAL    = L14_N192 + L14_N128 + L14_N64 + L14_N32 + L14_N16 + L14_ROCKN

; level 15 - "41 SIEGE"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL15_ROCKS:
LVL15_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL15_FOES:
        .byte   $00, $70, $00, $50, 0, 64, 60       ; UFO at 28672, 20480, course 64 at 60 px/s
        .byte   $00, $90, $00, $62, 0, 192, 60       ; UFO at 36864, 25088, course 192 at 60 px/s
        .byte   $00, $80, $00, $46, 0, 0, 0       ; UFO at 32768, 17920, holding its post
        .byte   $00, $68, $00, $68, 0, 0, 60       ; UFO at 26624, 26624, course 0 at 60 px/s
        .byte   $00, $A0, $00, $90, 2, 0, 0       ; PULSAR at 40960, 36864, holding its post
        .byte   $00, $50, $00, $30, 2, 64, 40       ; PULSAR at 20480, 12288, course 64 at 40 px/s
        .byte   $00, $C0, $00, $58, 128, 0, 0       ; GHOST UFO at 49152, 22528, holding its post
        .byte   $00, $40, $00, $58, 128, 0, 0       ; GHOST UFO at 16384, 22528, holding its post
        .byte   $00, $80, $00, $20, 128, 0, 0       ; GHOST UFO at 32768, 8192, holding its post
        .byte   $00, $B0, $00, $28, 130, 0, 0       ; GHOST PULSAR at 45056, 10240, holding its post
LVL15_FOES_END:
L15_ROCKN    = (LVL15_ROCKS_END - LVL15_ROCKS) / 6
L15_FOEN     = (LVL15_FOES_END - LVL15_FOES) / 7
L15_TOTAL    = L15_N192 + L15_N128 + L15_N64 + L15_N32 + L15_N16 + L15_ROCKN

; level 16 - "42 OPEN GROUND"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL16_ROCKS:
        .byte   $00, $B4, $00, $58, 0, 128       ; 192A ghost at 46080, 22528
        .byte   $00, $4C, $00, $A8, 0, 129       ; 192B ghost at 19456, 43008
        .byte   $00, $A8, $00, $C0, 1, 130       ; 128C ghost at 43008, 49152
LVL16_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL16_FOES:
        .byte   $00, $B4, $00, $58, 129, 0, 0       ; GHOST SPIDER at 46080, 22528, holding its post
        .byte   $00, $4C, $00, $A8, 129, 0, 0       ; GHOST SPIDER at 19456, 43008, holding its post
        .byte   $00, $A8, $00, $C0, 129, 0, 0       ; GHOST SPIDER at 43008, 49152, holding its post
        .byte   $00, $98, $00, $68, 2, 64, 40       ; PULSAR at 38912, 26624, course 64 at 40 px/s
        .byte   $00, $60, $00, $9C, 2, 192, 40       ; PULSAR at 24576, 39936, course 192 at 40 px/s
        .byte   $00, $68, $00, $60, 0, 0, 60       ; UFO at 26624, 24576, course 0 at 60 px/s
        .byte   $00, $D0, $00, $D0, 130, 0, 0       ; GHOST PULSAR at 53248, 53248, holding its post
        .byte   $00, $30, $00, $30, 128, 0, 0       ; GHOST UFO at 12288, 12288, holding its post
        .byte   $00, $D0, $00, $30, 130, 0, 0       ; GHOST PULSAR at 53248, 12288, holding its post
        .byte   $00, $30, $00, $D0, 128, 0, 0       ; GHOST UFO at 12288, 53248, holding its post
        .byte   $00, $80, $00, $E0, 130, 0, 0       ; GHOST PULSAR at 32768, 57344, holding its post
        .byte   $00, $E4, $00, $80, 130, 0, 0       ; GHOST PULSAR at 58368, 32768, holding its post
LVL16_FOES_END:
L16_ROCKN    = (LVL16_ROCKS_END - LVL16_ROCKS) / 6
L16_FOEN     = (LVL16_FOES_END - LVL16_FOES) / 7
L16_TOTAL    = L16_N192 + L16_N128 + L16_N64 + L16_N32 + L16_N16 + L16_ROCKN

; level 17 - "43 GROUND ZERO"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL17_ROCKS:
        .byte   $00, $70, $00, $70, 0, 0       ; 192A at 28672, 28672
        .byte   $00, $94, $00, $90, 0, 1       ; 192B at 37888, 36864
        .byte   $00, $74, $00, $94, 1, 2       ; 128C at 29696, 37888
        .byte   $00, $90, $00, $6C, 1, 0       ; 128A at 36864, 27648
        .byte   $00, $68, $00, $84, 2, 0       ; 64A at 26624, 33792
        .byte   $00, $98, $00, $80, 2, 1       ; 64B at 38912, 32768
LVL17_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL17_FOES:
        .byte   $00, $70, $00, $70, 1, 0, 0       ; SPIDER at 28672, 28672, holding its post
        .byte   $00, $94, $00, $90, 1, 0, 0       ; SPIDER at 37888, 36864, holding its post
        .byte   $00, $74, $00, $94, 1, 0, 0       ; SPIDER at 29696, 37888, holding its post
        .byte   $00, $90, $00, $6C, 1, 0, 0       ; SPIDER at 36864, 27648, holding its post
        .byte   $00, $80, $00, $34, 3, 0, 0       ; EMP MINE at 32768, 13312, holding its post
        .byte   $00, $C4, $00, $5C, 3, 0, 0       ; EMP MINE at 50176, 23552, holding its post
        .byte   $00, $C4, $00, $A4, 3, 0, 0       ; EMP MINE at 50176, 41984, holding its post
        .byte   $00, $80, $00, $CC, 3, 0, 0       ; EMP MINE at 32768, 52224, holding its post
        .byte   $00, $3C, $00, $A4, 3, 0, 0       ; EMP MINE at 15360, 41984, holding its post
        .byte   $00, $3C, $00, $5C, 3, 0, 0       ; EMP MINE at 15360, 23552, holding its post
        .byte   $00, $28, $00, $80, 0, 0, 60       ; UFO at 10240, 32768, course 0 at 60 px/s
        .byte   $00, $D8, $00, $80, 128, 0, 0       ; GHOST UFO at 55296, 32768, holding its post
        .byte   $00, $80, $00, $E0, 130, 0, 0       ; GHOST PULSAR at 32768, 57344, holding its post
        .byte   $00, $20, $00, $20, 128, 0, 0       ; GHOST UFO at 8192, 8192, holding its post
        .byte   $00, $E0, $00, $20, 128, 0, 0       ; GHOST UFO at 57344, 8192, holding its post
LVL17_FOES_END:
L17_ROCKN    = (LVL17_ROCKS_END - LVL17_ROCKS) / 6
L17_FOEN     = (LVL17_FOES_END - LVL17_FOES) / 7
L17_TOTAL    = L17_N192 + L17_N128 + L17_N64 + L17_N32 + L17_N16 + L17_ROCKN

; level 18 - "51 RETREAT"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL18_ROCKS:
        .byte   $00, $50, $00, $B0, 1, 128       ; 128A ghost at 20480, 45056
LVL18_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL18_FOES:
        .byte   $00, $A0, $00, $60, 0, 64, 80       ; UFO at 40960, 24576, course 64 at 80 px/s
        .byte   $00, $60, $00, $60, 0, 192, 80       ; UFO at 24576, 24576, course 192 at 80 px/s
        .byte   $00, $80, $00, $A8, 0, 128, 60       ; UFO at 32768, 43008, course 128 at 60 px/s
        .byte   $00, $B8, $00, $A0, 2, 0, 40       ; PULSAR at 47104, 40960, course 0 at 40 px/s
        .byte   $00, $48, $00, $40, 3, 0, 0       ; EMP MINE at 18432, 16384, holding its post
        .byte   $00, $C0, $00, $C8, 3, 0, 0       ; EMP MINE at 49152, 51200, holding its post
        .byte   $00, $D8, $00, $80, 128, 0, 0       ; GHOST UFO at 55296, 32768, holding its post
        .byte   $00, $28, $00, $80, 130, 0, 0       ; GHOST PULSAR at 10240, 32768, holding its post
        .byte   $00, $80, $00, $24, 128, 0, 0       ; GHOST UFO at 32768, 9216, holding its post
        .byte   $00, $80, $00, $D4, 128, 0, 0       ; GHOST UFO at 32768, 54272, holding its post
        .byte   $00, $20, $00, $20, 130, 0, 0       ; GHOST PULSAR at 8192, 8192, holding its post
        .byte   $00, $E0, $00, $20, 128, 0, 0       ; GHOST UFO at 57344, 8192, holding its post
LVL18_FOES_END:
L18_ROCKN    = (LVL18_ROCKS_END - LVL18_ROCKS) / 6
L18_FOEN     = (LVL18_FOES_END - LVL18_FOES) / 7
L18_TOTAL    = L18_N192 + L18_N128 + L18_N64 + L18_N32 + L18_N16 + L18_ROCKN

; level 19 - "52 THE RUINS"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL19_ROCKS:
LVL19_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL19_FOES:
        .byte   $00, $80, $50, $65, 132, 128, 0       ; WRECKED FREIGHTER at 32768, 25936, holding its post
        .byte   $00, $94, $00, $70, 132, 0, 0       ; WRECKED FREIGHTER at 37888, 28672, holding its post
        .byte   $00, $60, $00, $88, 3, 0, 0       ; EMP MINE at 24576, 34816, holding its post
        .byte   $00, $A0, $00, $88, 3, 0, 0       ; EMP MINE at 40960, 34816, holding its post
        .byte   $00, $58, $00, $50, 3, 0, 0       ; EMP MINE at 22528, 20480, holding its post
        .byte   $00, $A8, $00, $50, 3, 0, 0       ; EMP MINE at 43008, 20480, holding its post
        .byte   $00, $80, $00, $C0, 3, 0, 0       ; EMP MINE at 32768, 49152, holding its post
        .byte   $00, $40, $00, $B0, 3, 0, 0       ; EMP MINE at 16384, 45056, holding its post
        .byte   $00, $80, $00, $38, 128, 0, 0       ; GHOST UFO at 32768, 14336, holding its post
        .byte   $00, $C0, $00, $60, 128, 0, 0       ; GHOST UFO at 49152, 24576, holding its post
        .byte   $00, $40, $00, $68, 130, 0, 0       ; GHOST PULSAR at 16384, 26624, holding its post
        .byte   $00, $C4, $00, $B8, 128, 0, 0       ; GHOST UFO at 50176, 47104, holding its post
        .byte   $00, $30, $00, $30, 130, 0, 0       ; GHOST PULSAR at 12288, 12288, holding its post
LVL19_FOES_END:
L19_ROCKN    = (LVL19_ROCKS_END - LVL19_ROCKS) / 6
L19_FOEN     = (LVL19_FOES_END - LVL19_FOES) / 7
L19_TOTAL    = L19_N192 + L19_N128 + L19_N64 + L19_N32 + L19_N16 + L19_ROCKN

; level 20 - "53 THE RINGS"
; rocks: XL, XH, YL, YH, class, type - 6 bytes each, class 0..4 = 192..16
LVL20_ROCKS:
        .byte   $00, $C0, $00, $B0, 0, 128       ; 192A ghost at 49152, 45056
        .byte   $00, $40, $00, $50, 1, 129       ; 128B ghost at 16384, 20480
        .byte   $00, $58, $00, $C0, 0, 0       ; 192A at 22528, 49152
LVL20_ROCKS_END:
; enemies: XL, XH, YL, YH, kind, heading, speed - 7 bytes each
LVL20_FOES:
        .byte   $00, $58, $00, $C0, 1, 0, 0       ; SPIDER at 22528, 49152, holding its post
        .byte   $00, $A0, $00, $60, 0, 64, 80       ; UFO at 40960, 24576, course 64 at 80 px/s
        .byte   $00, $60, $00, $A0, 0, 192, 80       ; UFO at 24576, 40960, course 192 at 80 px/s
        .byte   $00, $9C, $00, $A4, 0, 0, 60       ; UFO at 39936, 41984, course 0 at 60 px/s
        .byte   $00, $64, $00, $5C, 2, 0, 40       ; PULSAR at 25600, 23552, course 0 at 40 px/s
        .byte   $00, $B0, $00, $80, 2, 0, 0       ; PULSAR at 45056, 32768, holding its post
        .byte   $00, $48, $00, $80, 3, 0, 0       ; EMP MINE at 18432, 32768, holding its post
        .byte   $00, $B8, $00, $40, 3, 0, 0       ; EMP MINE at 47104, 16384, holding its post
        .byte   $00, $D8, $00, $90, 128, 0, 0       ; GHOST UFO at 55296, 36864, holding its post
        .byte   $00, $28, $00, $70, 130, 0, 0       ; GHOST PULSAR at 10240, 28672, holding its post
        .byte   $00, $90, $00, $D8, 128, 0, 0       ; GHOST UFO at 36864, 55296, holding its post
        .byte   $00, $70, $00, $28, 128, 0, 0       ; GHOST UFO at 28672, 10240, holding its post
        .byte   $00, $E4, $00, $E4, 128, 0, 0       ; GHOST UFO at 58368, 58368, holding its post
        .byte   $00, $1C, $00, $1C, 130, 0, 0       ; GHOST PULSAR at 7168, 7168, holding its post
        .byte   $00, $E4, $00, $1C, 128, 0, 0       ; GHOST UFO at 58368, 7168, holding its post
        .byte   $00, $1C, $00, $E4, 130, 0, 0       ; GHOST PULSAR at 7168, 58368, holding its post
LVL20_FOES_END:
L20_ROCKN    = (LVL20_ROCKS_END - LVL20_ROCKS) / 6
L20_FOEN     = (LVL20_FOES_END - LVL20_FOES) / 7
L20_TOTAL    = L20_N192 + L20_N128 + L20_N64 + L20_N32 + L20_N16 + L20_ROCKN

; -----------------------------------------------------------------------------
; The tables load_level indexes by level. Nothing here is a number: every cell
; is one of the constants above, so this half of the file cannot drift from it.
; -----------------------------------------------------------------------------
LVL_N192:   .byte   L0_N192, L1_N192, L2_N192, L3_N192, L4_N192, L5_N192, L6_N192, L7_N192, L8_N192, L9_N192, L10_N192, L11_N192
            .byte   L12_N192, L13_N192, L14_N192, L15_N192, L16_N192, L17_N192, L18_N192, L19_N192, L20_N192
LVL_N128:   .byte   L0_N128, L1_N128, L2_N128, L3_N128, L4_N128, L5_N128, L6_N128, L7_N128, L8_N128, L9_N128, L10_N128, L11_N128
            .byte   L12_N128, L13_N128, L14_N128, L15_N128, L16_N128, L17_N128, L18_N128, L19_N128, L20_N128
LVL_N64:    .byte   L0_N64, L1_N64, L2_N64, L3_N64, L4_N64, L5_N64, L6_N64, L7_N64, L8_N64, L9_N64, L10_N64, L11_N64
            .byte   L12_N64, L13_N64, L14_N64, L15_N64, L16_N64, L17_N64, L18_N64, L19_N64, L20_N64
LVL_N32:    .byte   L0_N32, L1_N32, L2_N32, L3_N32, L4_N32, L5_N32, L6_N32, L7_N32, L8_N32, L9_N32, L10_N32, L11_N32
            .byte   L12_N32, L13_N32, L14_N32, L15_N32, L16_N32, L17_N32, L18_N32, L19_N32, L20_N32
LVL_N16:    .byte   L0_N16, L1_N16, L2_N16, L3_N16, L4_N16, L5_N16, L6_N16, L7_N16, L8_N16, L9_N16, L10_N16, L11_N16
            .byte   L12_N16, L13_N16, L14_N16, L15_N16, L16_N16, L17_N16, L18_N16, L19_N16, L20_N16

LVL_SEEDL:  .byte   <L0_SEED, <L1_SEED, <L2_SEED, <L3_SEED, <L4_SEED, <L5_SEED, <L6_SEED, <L7_SEED, <L8_SEED, <L9_SEED, <L10_SEED, <L11_SEED
            .byte   <L12_SEED, <L13_SEED, <L14_SEED, <L15_SEED, <L16_SEED, <L17_SEED, <L18_SEED, <L19_SEED, <L20_SEED
LVL_SEEDH:  .byte   >L0_SEED, >L1_SEED, >L2_SEED, >L3_SEED, >L4_SEED, >L5_SEED, >L6_SEED, >L7_SEED, >L8_SEED, >L9_SEED, >L10_SEED, >L11_SEED
            .byte   >L12_SEED, >L13_SEED, >L14_SEED, >L15_SEED, >L16_SEED, >L17_SEED, >L18_SEED, >L19_SEED, >L20_SEED

LVL_SHXL:   .byte   <L0_SHX, <L1_SHX, <L2_SHX, <L3_SHX, <L4_SHX, <L5_SHX, <L6_SHX, <L7_SHX, <L8_SHX, <L9_SHX, <L10_SHX, <L11_SHX
            .byte   <L12_SHX, <L13_SHX, <L14_SHX, <L15_SHX, <L16_SHX, <L17_SHX, <L18_SHX, <L19_SHX, <L20_SHX
LVL_SHXH:   .byte   >L0_SHX, >L1_SHX, >L2_SHX, >L3_SHX, >L4_SHX, >L5_SHX, >L6_SHX, >L7_SHX, >L8_SHX, >L9_SHX, >L10_SHX, >L11_SHX
            .byte   >L12_SHX, >L13_SHX, >L14_SHX, >L15_SHX, >L16_SHX, >L17_SHX, >L18_SHX, >L19_SHX, >L20_SHX
LVL_SHYL:   .byte   <L0_SHY, <L1_SHY, <L2_SHY, <L3_SHY, <L4_SHY, <L5_SHY, <L6_SHY, <L7_SHY, <L8_SHY, <L9_SHY, <L10_SHY, <L11_SHY
            .byte   <L12_SHY, <L13_SHY, <L14_SHY, <L15_SHY, <L16_SHY, <L17_SHY, <L18_SHY, <L19_SHY, <L20_SHY
LVL_SHYH:   .byte   >L0_SHY, >L1_SHY, >L2_SHY, >L3_SHY, >L4_SHY, >L5_SHY, >L6_SHY, >L7_SHY, >L8_SHY, >L9_SHY, >L10_SHY, >L11_SHY
            .byte   >L12_SHY, >L13_SHY, >L14_SHY, >L15_SHY, >L16_SHY, >L17_SHY, >L18_SHY, >L19_SHY, >L20_SHY
LVL_SHHD:   .byte   L0_SHHD, L1_SHHD, L2_SHHD, L3_SHHD, L4_SHHD, L5_SHHD, L6_SHHD, L7_SHHD, L8_SHHD, L9_SHHD, L10_SHHD, L11_SHHD
            .byte   L12_SHHD, L13_SHHD, L14_SHHD, L15_SHHD, L16_SHHD, L17_SHHD, L18_SHHD, L19_SHHD, L20_SHHD

LVL_MISN:   .byte   L0_MISN, L1_MISN, L2_MISN, L3_MISN, L4_MISN, L5_MISN, L6_MISN, L7_MISN, L8_MISN, L9_MISN, L10_MISN, L11_MISN
            .byte   L12_MISN, L13_MISN, L14_MISN, L15_MISN, L16_MISN, L17_MISN, L18_MISN, L19_MISN, L20_MISN
LVL_MPAR:   .byte   L0_MPAR, L1_MPAR, L2_MPAR, L3_MPAR, L4_MPAR, L5_MPAR, L6_MPAR, L7_MPAR, L8_MPAR, L9_MPAR, L10_MPAR, L11_MPAR
            .byte   L12_MPAR, L13_MPAR, L14_MPAR, L15_MPAR, L16_MPAR, L17_MPAR, L18_MPAR, L19_MPAR, L20_MPAR
LVL_GTXL:   .byte   <L0_GTX, <L1_GTX, <L2_GTX, <L3_GTX, <L4_GTX, <L5_GTX, <L6_GTX, <L7_GTX, <L8_GTX, <L9_GTX, <L10_GTX, <L11_GTX
            .byte   <L12_GTX, <L13_GTX, <L14_GTX, <L15_GTX, <L16_GTX, <L17_GTX, <L18_GTX, <L19_GTX, <L20_GTX
LVL_GTXH:   .byte   >L0_GTX, >L1_GTX, >L2_GTX, >L3_GTX, >L4_GTX, >L5_GTX, >L6_GTX, >L7_GTX, >L8_GTX, >L9_GTX, >L10_GTX, >L11_GTX
            .byte   >L12_GTX, >L13_GTX, >L14_GTX, >L15_GTX, >L16_GTX, >L17_GTX, >L18_GTX, >L19_GTX, >L20_GTX
LVL_GTYL:   .byte   <L0_GTY, <L1_GTY, <L2_GTY, <L3_GTY, <L4_GTY, <L5_GTY, <L6_GTY, <L7_GTY, <L8_GTY, <L9_GTY, <L10_GTY, <L11_GTY
            .byte   <L12_GTY, <L13_GTY, <L14_GTY, <L15_GTY, <L16_GTY, <L17_GTY, <L18_GTY, <L19_GTY, <L20_GTY
LVL_GTYH:   .byte   >L0_GTY, >L1_GTY, >L2_GTY, >L3_GTY, >L4_GTY, >L5_GTY, >L6_GTY, >L7_GTY, >L8_GTY, >L9_GTY, >L10_GTY, >L11_GTY
            .byte   >L12_GTY, >L13_GTY, >L14_GTY, >L15_GTY, >L16_GTY, >L17_GTY, >L18_GTY, >L19_GTY, >L20_GTY

LVL_BASE_ON: .byte   L0_BASE_ON, L1_BASE_ON, L2_BASE_ON, L3_BASE_ON, L4_BASE_ON, L5_BASE_ON, L6_BASE_ON, L7_BASE_ON, L8_BASE_ON, L9_BASE_ON, L10_BASE_ON, L11_BASE_ON
            .byte   L12_BASE_ON, L13_BASE_ON, L14_BASE_ON, L15_BASE_ON, L16_BASE_ON, L17_BASE_ON, L18_BASE_ON, L19_BASE_ON, L20_BASE_ON
LVL_BASE_XL: .byte   <L0_BASE_X, <L1_BASE_X, <L2_BASE_X, <L3_BASE_X, <L4_BASE_X, <L5_BASE_X, <L6_BASE_X, <L7_BASE_X, <L8_BASE_X, <L9_BASE_X, <L10_BASE_X, <L11_BASE_X
            .byte   <L12_BASE_X, <L13_BASE_X, <L14_BASE_X, <L15_BASE_X, <L16_BASE_X, <L17_BASE_X, <L18_BASE_X, <L19_BASE_X, <L20_BASE_X
LVL_BASE_XH: .byte   >L0_BASE_X, >L1_BASE_X, >L2_BASE_X, >L3_BASE_X, >L4_BASE_X, >L5_BASE_X, >L6_BASE_X, >L7_BASE_X, >L8_BASE_X, >L9_BASE_X, >L10_BASE_X, >L11_BASE_X
            .byte   >L12_BASE_X, >L13_BASE_X, >L14_BASE_X, >L15_BASE_X, >L16_BASE_X, >L17_BASE_X, >L18_BASE_X, >L19_BASE_X, >L20_BASE_X
LVL_BASE_YL: .byte   <L0_BASE_Y, <L1_BASE_Y, <L2_BASE_Y, <L3_BASE_Y, <L4_BASE_Y, <L5_BASE_Y, <L6_BASE_Y, <L7_BASE_Y, <L8_BASE_Y, <L9_BASE_Y, <L10_BASE_Y, <L11_BASE_Y
            .byte   <L12_BASE_Y, <L13_BASE_Y, <L14_BASE_Y, <L15_BASE_Y, <L16_BASE_Y, <L17_BASE_Y, <L18_BASE_Y, <L19_BASE_Y, <L20_BASE_Y
LVL_BASE_YH: .byte   >L0_BASE_Y, >L1_BASE_Y, >L2_BASE_Y, >L3_BASE_Y, >L4_BASE_Y, >L5_BASE_Y, >L6_BASE_Y, >L7_BASE_Y, >L8_BASE_Y, >L9_BASE_Y, >L10_BASE_Y, >L11_BASE_Y
            .byte   >L12_BASE_Y, >L13_BASE_Y, >L14_BASE_Y, >L15_BASE_Y, >L16_BASE_Y, >L17_BASE_Y, >L18_BASE_Y, >L19_BASE_Y, >L20_BASE_Y

LVL_FF_ON:  .byte   L0_FF_ON, L1_FF_ON, L2_FF_ON, L3_FF_ON, L4_FF_ON, L5_FF_ON, L6_FF_ON, L7_FF_ON, L8_FF_ON, L9_FF_ON, L10_FF_ON, L11_FF_ON
            .byte   L12_FF_ON, L13_FF_ON, L14_FF_ON, L15_FF_ON, L16_FF_ON, L17_FF_ON, L18_FF_ON, L19_FF_ON, L20_FF_ON
LVL_FF_XL:  .byte   <L0_FF_X, <L1_FF_X, <L2_FF_X, <L3_FF_X, <L4_FF_X, <L5_FF_X, <L6_FF_X, <L7_FF_X, <L8_FF_X, <L9_FF_X, <L10_FF_X, <L11_FF_X
            .byte   <L12_FF_X, <L13_FF_X, <L14_FF_X, <L15_FF_X, <L16_FF_X, <L17_FF_X, <L18_FF_X, <L19_FF_X, <L20_FF_X
LVL_FF_XH:  .byte   >L0_FF_X, >L1_FF_X, >L2_FF_X, >L3_FF_X, >L4_FF_X, >L5_FF_X, >L6_FF_X, >L7_FF_X, >L8_FF_X, >L9_FF_X, >L10_FF_X, >L11_FF_X
            .byte   >L12_FF_X, >L13_FF_X, >L14_FF_X, >L15_FF_X, >L16_FF_X, >L17_FF_X, >L18_FF_X, >L19_FF_X, >L20_FF_X
LVL_FF_YL:  .byte   <L0_FF_Y, <L1_FF_Y, <L2_FF_Y, <L3_FF_Y, <L4_FF_Y, <L5_FF_Y, <L6_FF_Y, <L7_FF_Y, <L8_FF_Y, <L9_FF_Y, <L10_FF_Y, <L11_FF_Y
            .byte   <L12_FF_Y, <L13_FF_Y, <L14_FF_Y, <L15_FF_Y, <L16_FF_Y, <L17_FF_Y, <L18_FF_Y, <L19_FF_Y, <L20_FF_Y
LVL_FF_YH:  .byte   >L0_FF_Y, >L1_FF_Y, >L2_FF_Y, >L3_FF_Y, >L4_FF_Y, >L5_FF_Y, >L6_FF_Y, >L7_FF_Y, >L8_FF_Y, >L9_FF_Y, >L10_FF_Y, >L11_FF_Y
            .byte   >L12_FF_Y, >L13_FF_Y, >L14_FF_Y, >L15_FF_Y, >L16_FF_Y, >L17_FF_Y, >L18_FF_Y, >L19_FF_Y, >L20_FF_Y
LVL_FF_VIS: .byte   L0_FF_VIS, L1_FF_VIS, L2_FF_VIS, L3_FF_VIS, L4_FF_VIS, L5_FF_VIS, L6_FF_VIS, L7_FF_VIS, L8_FF_VIS, L9_FF_VIS, L10_FF_VIS, L11_FF_VIS
            .byte   L12_FF_VIS, L13_FF_VIS, L14_FF_VIS, L15_FF_VIS, L16_FF_VIS, L17_FF_VIS, L18_FF_VIS, L19_FF_VIS, L20_FF_VIS
LVL_ZONE:   .byte   L0_ZONE, L1_ZONE, L2_ZONE, L3_ZONE, L4_ZONE, L5_ZONE, L6_ZONE, L7_ZONE, L8_ZONE, L9_ZONE, L10_ZONE, L11_ZONE
            .byte   L12_ZONE, L13_ZONE, L14_ZONE, L15_ZONE, L16_ZONE, L17_ZONE, L18_ZONE, L19_ZONE, L20_ZONE
LVL_FCAP:   .byte   L0_FCAP, L1_FCAP, L2_FCAP, L3_FCAP, L4_FCAP, L5_FCAP, L6_FCAP, L7_FCAP, L8_FCAP, L9_FCAP, L10_FCAP, L11_FCAP
            .byte   L12_FCAP, L13_FCAP, L14_FCAP, L15_FCAP, L16_FCAP, L17_FCAP, L18_FCAP, L19_FCAP, L20_FCAP

LVL_ROCKN:  .byte   L0_ROCKN, L1_ROCKN, L2_ROCKN, L3_ROCKN, L4_ROCKN, L5_ROCKN, L6_ROCKN, L7_ROCKN, L8_ROCKN, L9_ROCKN, L10_ROCKN, L11_ROCKN
            .byte   L12_ROCKN, L13_ROCKN, L14_ROCKN, L15_ROCKN, L16_ROCKN, L17_ROCKN, L18_ROCKN, L19_ROCKN, L20_ROCKN
LVL_ROCKLO: .byte   <LVL0_ROCKS, <LVL1_ROCKS, <LVL2_ROCKS, <LVL3_ROCKS, <LVL4_ROCKS, <LVL5_ROCKS, <LVL6_ROCKS, <LVL7_ROCKS, <LVL8_ROCKS, <LVL9_ROCKS, <LVL10_ROCKS, <LVL11_ROCKS
            .byte   <LVL12_ROCKS, <LVL13_ROCKS, <LVL14_ROCKS, <LVL15_ROCKS, <LVL16_ROCKS, <LVL17_ROCKS, <LVL18_ROCKS, <LVL19_ROCKS, <LVL20_ROCKS
LVL_ROCKHI: .byte   >LVL0_ROCKS, >LVL1_ROCKS, >LVL2_ROCKS, >LVL3_ROCKS, >LVL4_ROCKS, >LVL5_ROCKS, >LVL6_ROCKS, >LVL7_ROCKS, >LVL8_ROCKS, >LVL9_ROCKS, >LVL10_ROCKS, >LVL11_ROCKS
            .byte   >LVL12_ROCKS, >LVL13_ROCKS, >LVL14_ROCKS, >LVL15_ROCKS, >LVL16_ROCKS, >LVL17_ROCKS, >LVL18_ROCKS, >LVL19_ROCKS, >LVL20_ROCKS

LVL_FOEN:   .byte   L0_FOEN, L1_FOEN, L2_FOEN, L3_FOEN, L4_FOEN, L5_FOEN, L6_FOEN, L7_FOEN, L8_FOEN, L9_FOEN, L10_FOEN, L11_FOEN
            .byte   L12_FOEN, L13_FOEN, L14_FOEN, L15_FOEN, L16_FOEN, L17_FOEN, L18_FOEN, L19_FOEN, L20_FOEN
LVL_FOELO:  .byte   <LVL0_FOES, <LVL1_FOES, <LVL2_FOES, <LVL3_FOES, <LVL4_FOES, <LVL5_FOES, <LVL6_FOES, <LVL7_FOES, <LVL8_FOES, <LVL9_FOES, <LVL10_FOES, <LVL11_FOES
            .byte   <LVL12_FOES, <LVL13_FOES, <LVL14_FOES, <LVL15_FOES, <LVL16_FOES, <LVL17_FOES, <LVL18_FOES, <LVL19_FOES, <LVL20_FOES
LVL_FOEHI:  .byte   >LVL0_FOES, >LVL1_FOES, >LVL2_FOES, >LVL3_FOES, >LVL4_FOES, >LVL5_FOES, >LVL6_FOES, >LVL7_FOES, >LVL8_FOES, >LVL9_FOES, >LVL10_FOES, >LVL11_FOES
            .byte   >LVL12_FOES, >LVL13_FOES, >LVL14_FOES, >LVL15_FOES, >LVL16_FOES, >LVL17_FOES, >LVL18_FOES, >LVL19_FOES, >LVL20_FOES

; The one thing a level cannot be allowed to get wrong, checked by the
; assembler rather than discovered in the simulator.
        .assert L0_TOTAL <= NOBJ, error, "level 0 (MINING ZONE) asks for more rocks than NOBJ slots"
        .assert (L0_ZONE >= 1) && (L0_ZONE <= 3), error, "level 0 (MINING ZONE): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L0_BASE_ON) || (L0_ZONE = 1), error, "level 0 (MINING ZONE) has the base outside the inner zone (ZONE 1)"
        .assert (!L0_FF_ON) || (L0_ZONE = 3), error, "level 0 (MINING ZONE) has the force field outside the void (ZONE 3)"
        .assert L0_FCAP <= FOE_MAX, error, "level 0 (MINING ZONE): FCAP is more than FOE_MAX enemy slots"
        .assert L1_TOTAL <= NOBJ, error, "level 1 (SECTOR ZERO) asks for more rocks than NOBJ slots"
        .assert (L1_ZONE >= 1) && (L1_ZONE <= 3), error, "level 1 (SECTOR ZERO): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L1_BASE_ON) || (L1_ZONE = 1), error, "level 1 (SECTOR ZERO) has the base outside the inner zone (ZONE 1)"
        .assert (!L1_FF_ON) || (L1_ZONE = 3), error, "level 1 (SECTOR ZERO) has the force field outside the void (ZONE 3)"
        .assert L1_FCAP <= FOE_MAX, error, "level 1 (SECTOR ZERO): FCAP is more than FOE_MAX enemy slots"
        .assert L2_TOTAL <= NOBJ, error, "level 2 (FORCE FIELD TEST) asks for more rocks than NOBJ slots"
        .assert (L2_ZONE >= 1) && (L2_ZONE <= 3), error, "level 2 (FORCE FIELD TEST): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L2_BASE_ON) || (L2_ZONE = 1), error, "level 2 (FORCE FIELD TEST) has the base outside the inner zone (ZONE 1)"
        .assert (!L2_FF_ON) || (L2_ZONE = 3), error, "level 2 (FORCE FIELD TEST) has the force field outside the void (ZONE 3)"
        .assert L2_FCAP <= FOE_MAX, error, "level 2 (FORCE FIELD TEST): FCAP is more than FOE_MAX enemy slots"
        .assert L3_TOTAL <= NOBJ, error, "level 3 (GHOST TEST) asks for more rocks than NOBJ slots"
        .assert (L3_ZONE >= 1) && (L3_ZONE <= 3), error, "level 3 (GHOST TEST): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L3_BASE_ON) || (L3_ZONE = 1), error, "level 3 (GHOST TEST) has the base outside the inner zone (ZONE 1)"
        .assert (!L3_FF_ON) || (L3_ZONE = 3), error, "level 3 (GHOST TEST) has the force field outside the void (ZONE 3)"
        .assert L3_FCAP <= FOE_MAX, error, "level 3 (GHOST TEST): FCAP is more than FOE_MAX enemy slots"
        .assert L4_TOTAL <= NOBJ, error, "level 4 (WRECK TEST) asks for more rocks than NOBJ slots"
        .assert (L4_ZONE >= 1) && (L4_ZONE <= 3), error, "level 4 (WRECK TEST): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L4_BASE_ON) || (L4_ZONE = 1), error, "level 4 (WRECK TEST) has the base outside the inner zone (ZONE 1)"
        .assert (!L4_FF_ON) || (L4_ZONE = 3), error, "level 4 (WRECK TEST) has the force field outside the void (ZONE 3)"
        .assert L4_FCAP <= FOE_MAX, error, "level 4 (WRECK TEST): FCAP is more than FOE_MAX enemy slots"
        .assert L5_TOTAL <= NOBJ, error, "level 5 (SIEGE TEST) asks for more rocks than NOBJ slots"
        .assert (L5_ZONE >= 1) && (L5_ZONE <= 3), error, "level 5 (SIEGE TEST): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L5_BASE_ON) || (L5_ZONE = 1), error, "level 5 (SIEGE TEST) has the base outside the inner zone (ZONE 1)"
        .assert (!L5_FF_ON) || (L5_ZONE = 3), error, "level 5 (SIEGE TEST) has the force field outside the void (ZONE 3)"
        .assert L5_FCAP <= FOE_MAX, error, "level 5 (SIEGE TEST): FCAP is more than FOE_MAX enemy slots"
        .assert L6_TOTAL <= NOBJ, error, "level 6 (11 PERIMETER) asks for more rocks than NOBJ slots"
        .assert (L6_ZONE >= 1) && (L6_ZONE <= 3), error, "level 6 (11 PERIMETER): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L6_BASE_ON) || (L6_ZONE = 1), error, "level 6 (11 PERIMETER) has the base outside the inner zone (ZONE 1)"
        .assert (!L6_FF_ON) || (L6_ZONE = 3), error, "level 6 (11 PERIMETER) has the force field outside the void (ZONE 3)"
        .assert L6_FCAP <= FOE_MAX, error, "level 6 (11 PERIMETER): FCAP is more than FOE_MAX enemy slots"
        .assert L7_TOTAL <= NOBJ, error, "level 7 (12 FREIGHT LANE) asks for more rocks than NOBJ slots"
        .assert (L7_ZONE >= 1) && (L7_ZONE <= 3), error, "level 7 (12 FREIGHT LANE): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L7_BASE_ON) || (L7_ZONE = 1), error, "level 7 (12 FREIGHT LANE) has the base outside the inner zone (ZONE 1)"
        .assert (!L7_FF_ON) || (L7_ZONE = 3), error, "level 7 (12 FREIGHT LANE) has the force field outside the void (ZONE 3)"
        .assert L7_FCAP <= FOE_MAX, error, "level 7 (12 FREIGHT LANE): FCAP is more than FOE_MAX enemy slots"
        .assert L8_TOTAL <= NOBJ, error, "level 8 (13 THE FALSE ROCK) asks for more rocks than NOBJ slots"
        .assert (L8_ZONE >= 1) && (L8_ZONE <= 3), error, "level 8 (13 THE FALSE ROCK): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L8_BASE_ON) || (L8_ZONE = 1), error, "level 8 (13 THE FALSE ROCK) has the base outside the inner zone (ZONE 1)"
        .assert (!L8_FF_ON) || (L8_ZONE = 3), error, "level 8 (13 THE FALSE ROCK) has the force field outside the void (ZONE 3)"
        .assert L8_FCAP <= FOE_MAX, error, "level 8 (13 THE FALSE ROCK): FCAP is more than FOE_MAX enemy slots"
        .assert L9_TOTAL <= NOBJ, error, "level 9 (21 UNDER THE FIELD) asks for more rocks than NOBJ slots"
        .assert (L9_ZONE >= 1) && (L9_ZONE <= 3), error, "level 9 (21 UNDER THE FIELD): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L9_BASE_ON) || (L9_ZONE = 1), error, "level 9 (21 UNDER THE FIELD) has the base outside the inner zone (ZONE 1)"
        .assert (!L9_FF_ON) || (L9_ZONE = 3), error, "level 9 (21 UNDER THE FIELD) has the force field outside the void (ZONE 3)"
        .assert L9_FCAP <= FOE_MAX, error, "level 9 (21 UNDER THE FIELD): FCAP is more than FOE_MAX enemy slots"
        .assert L10_TOTAL <= NOBJ, error, "level 10 (22 WAKING) asks for more rocks than NOBJ slots"
        .assert (L10_ZONE >= 1) && (L10_ZONE <= 3), error, "level 10 (22 WAKING): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L10_BASE_ON) || (L10_ZONE = 1), error, "level 10 (22 WAKING) has the base outside the inner zone (ZONE 1)"
        .assert (!L10_FF_ON) || (L10_ZONE = 3), error, "level 10 (22 WAKING) has the force field outside the void (ZONE 3)"
        .assert L10_FCAP <= FOE_MAX, error, "level 10 (22 WAKING): FCAP is more than FOE_MAX enemy slots"
        .assert L11_TOTAL <= NOBJ, error, "level 11 (23 DEBRIEF) asks for more rocks than NOBJ slots"
        .assert (L11_ZONE >= 1) && (L11_ZONE <= 3), error, "level 11 (23 DEBRIEF): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L11_BASE_ON) || (L11_ZONE = 1), error, "level 11 (23 DEBRIEF) has the base outside the inner zone (ZONE 1)"
        .assert (!L11_FF_ON) || (L11_ZONE = 3), error, "level 11 (23 DEBRIEF) has the force field outside the void (ZONE 3)"
        .assert L11_FCAP <= FOE_MAX, error, "level 11 (23 DEBRIEF): FCAP is more than FOE_MAX enemy slots"
        .assert L12_TOTAL <= NOBJ, error, "level 12 (31 MINES) asks for more rocks than NOBJ slots"
        .assert (L12_ZONE >= 1) && (L12_ZONE <= 3), error, "level 12 (31 MINES): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L12_BASE_ON) || (L12_ZONE = 1), error, "level 12 (31 MINES) has the base outside the inner zone (ZONE 1)"
        .assert (!L12_FF_ON) || (L12_ZONE = 3), error, "level 12 (31 MINES) has the force field outside the void (ZONE 3)"
        .assert L12_FCAP <= FOE_MAX, error, "level 12 (31 MINES): FCAP is more than FOE_MAX enemy slots"
        .assert L13_TOTAL <= NOBJ, error, "level 13 (32 THE TOWER) asks for more rocks than NOBJ slots"
        .assert (L13_ZONE >= 1) && (L13_ZONE <= 3), error, "level 13 (32 THE TOWER): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L13_BASE_ON) || (L13_ZONE = 1), error, "level 13 (32 THE TOWER) has the base outside the inner zone (ZONE 1)"
        .assert (!L13_FF_ON) || (L13_ZONE = 3), error, "level 13 (32 THE TOWER) has the force field outside the void (ZONE 3)"
        .assert L13_FCAP <= FOE_MAX, error, "level 13 (32 THE TOWER): FCAP is more than FOE_MAX enemy slots"
        .assert L14_TOTAL <= NOBJ, error, "level 14 (33 THE WAY BACK) asks for more rocks than NOBJ slots"
        .assert (L14_ZONE >= 1) && (L14_ZONE <= 3), error, "level 14 (33 THE WAY BACK): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L14_BASE_ON) || (L14_ZONE = 1), error, "level 14 (33 THE WAY BACK) has the base outside the inner zone (ZONE 1)"
        .assert (!L14_FF_ON) || (L14_ZONE = 3), error, "level 14 (33 THE WAY BACK) has the force field outside the void (ZONE 3)"
        .assert L14_FCAP <= FOE_MAX, error, "level 14 (33 THE WAY BACK): FCAP is more than FOE_MAX enemy slots"
        .assert L15_TOTAL <= NOBJ, error, "level 15 (41 SIEGE) asks for more rocks than NOBJ slots"
        .assert (L15_ZONE >= 1) && (L15_ZONE <= 3), error, "level 15 (41 SIEGE): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L15_BASE_ON) || (L15_ZONE = 1), error, "level 15 (41 SIEGE) has the base outside the inner zone (ZONE 1)"
        .assert (!L15_FF_ON) || (L15_ZONE = 3), error, "level 15 (41 SIEGE) has the force field outside the void (ZONE 3)"
        .assert L15_FCAP <= FOE_MAX, error, "level 15 (41 SIEGE): FCAP is more than FOE_MAX enemy slots"
        .assert L16_TOTAL <= NOBJ, error, "level 16 (42 OPEN GROUND) asks for more rocks than NOBJ slots"
        .assert (L16_ZONE >= 1) && (L16_ZONE <= 3), error, "level 16 (42 OPEN GROUND): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L16_BASE_ON) || (L16_ZONE = 1), error, "level 16 (42 OPEN GROUND) has the base outside the inner zone (ZONE 1)"
        .assert (!L16_FF_ON) || (L16_ZONE = 3), error, "level 16 (42 OPEN GROUND) has the force field outside the void (ZONE 3)"
        .assert L16_FCAP <= FOE_MAX, error, "level 16 (42 OPEN GROUND): FCAP is more than FOE_MAX enemy slots"
        .assert L17_TOTAL <= NOBJ, error, "level 17 (43 GROUND ZERO) asks for more rocks than NOBJ slots"
        .assert (L17_ZONE >= 1) && (L17_ZONE <= 3), error, "level 17 (43 GROUND ZERO): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L17_BASE_ON) || (L17_ZONE = 1), error, "level 17 (43 GROUND ZERO) has the base outside the inner zone (ZONE 1)"
        .assert (!L17_FF_ON) || (L17_ZONE = 3), error, "level 17 (43 GROUND ZERO) has the force field outside the void (ZONE 3)"
        .assert L17_FCAP <= FOE_MAX, error, "level 17 (43 GROUND ZERO): FCAP is more than FOE_MAX enemy slots"
        .assert L18_TOTAL <= NOBJ, error, "level 18 (51 RETREAT) asks for more rocks than NOBJ slots"
        .assert (L18_ZONE >= 1) && (L18_ZONE <= 3), error, "level 18 (51 RETREAT): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L18_BASE_ON) || (L18_ZONE = 1), error, "level 18 (51 RETREAT) has the base outside the inner zone (ZONE 1)"
        .assert (!L18_FF_ON) || (L18_ZONE = 3), error, "level 18 (51 RETREAT) has the force field outside the void (ZONE 3)"
        .assert L18_FCAP <= FOE_MAX, error, "level 18 (51 RETREAT): FCAP is more than FOE_MAX enemy slots"
        .assert L19_TOTAL <= NOBJ, error, "level 19 (52 THE RUINS) asks for more rocks than NOBJ slots"
        .assert (L19_ZONE >= 1) && (L19_ZONE <= 3), error, "level 19 (52 THE RUINS): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L19_BASE_ON) || (L19_ZONE = 1), error, "level 19 (52 THE RUINS) has the base outside the inner zone (ZONE 1)"
        .assert (!L19_FF_ON) || (L19_ZONE = 3), error, "level 19 (52 THE RUINS) has the force field outside the void (ZONE 3)"
        .assert L19_FCAP <= FOE_MAX, error, "level 19 (52 THE RUINS): FCAP is more than FOE_MAX enemy slots"
        .assert L20_TOTAL <= NOBJ, error, "level 20 (53 THE RINGS) asks for more rocks than NOBJ slots"
        .assert (L20_ZONE >= 1) && (L20_ZONE <= 3), error, "level 20 (53 THE RINGS): ZONE is 1 inner, 2 outer or 3 void"
        .assert (!L20_BASE_ON) || (L20_ZONE = 1), error, "level 20 (53 THE RINGS) has the base outside the inner zone (ZONE 1)"
        .assert (!L20_FF_ON) || (L20_ZONE = 3), error, "level 20 (53 THE RINGS) has the force field outside the void (ZONE 3)"
        .assert L20_FCAP <= FOE_MAX, error, "level 20 (53 THE RINGS): FCAP is more than FOE_MAX enemy slots"
; === END GENERATED ===

; THE CAMPAIGN (the user, 2026-11-30): levels LV_FIRST.. are the fifteen sectors
; 1-1 .. 5-3, in order - chapter = (level - LV_FIRST) / 3 + 1, sector the rest
; + 1. The HUD shows them as "11" .. "53" (hud_game.s), the title's sector
; select lists them (screens.s), and flying out of the last goes round to the
; first. Levels below LV_FIRST are the test levels (make run-fftest &c.).
LV_FIRST    = 6
LV_COUNT    = 15
        .assert NLEVELS = LV_FIRST + LV_COUNT, error, "levels.s: the campaign is levels LV_FIRST.. to the end, fifteen of them"
