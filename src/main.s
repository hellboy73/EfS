; =============================================================================
; Escape from Saturn — the frame
; =============================================================================
; THE GAME LIVES HERE. This file holds the two entry points the console calls —
; cart_init once at boot and cart_frame once a frame — and the state they run
; on: every tunable, every zero-page location and the whole RAM map. Everything
; those two call lives in the modules included at the bottom, and the manifest
; there says what each one is for.
;
; The code came from proto/03_radar, promoted whole once the benches had
; answered what they were built to answer. proto/ is frozen and nothing in the
; build reads it; if you are changing behaviour, you are changing src/.
;
; TATE: turn the monitor 90 deg CLOCKWISE (madsim: --tate, or F12).
;
; WHAT IS ON SCREEN
;   * a starfield: 110 stars in their own 256x256 wrapping layer, drawn as
;     half-res DOT_PIXELS. They are NOT world objects, have no world coordinates
;     and do not scale with the zoom. They move at 1/8 of the ship's speed and
;     they ROTATE with the camera — parallax applies to translation only, so a
;     layer that slid but did not turn would tear away from the world on every
;     turn. A nearer layer of MOTE_N specks runs at twice ship speed.
;   * the ship: an authored 14-vertex outline, always nose-up, riding up and
;     down the screen with the throttle. (It was a 32x32 sprite once - removed;
;     design_technical 11.14 says why the outline won.)
;   * NOBJ asteroids with real world positions, velocities and spins, drawn as
;     SOLID FULL-RES outlines ($4E POLYGON16) at one of five sizes: 192, 128,
;     64, 32 and 16 full-res pixels across. They collide with each other; see
;     physics.s.
;   * UFOs: the classic saucer, never turning, zooming with the world. They
;     patrol, chase the ship once they see it, keep off the rocks, and fire the
;     gun's own bullet at it once a second. See foes.s.
;   * the RADAR, hard into the bottom-left corner of the portrait screen: every
;     enemy within 25,600 world units, and every rock of the two largest size
;     classes that still exist, one point each, on a scale that does not move
;     with the zoom. Enemies blink. Its ring and ship icon are a BACKGROUND
;     BITMAP uploaded at start-up (the background takes whole bytes only, never
;     lines), and the starfield is suppressed inside its disc so a contact does
;     not read as one more star. See radar.s.
;
; WHAT IS STILL A KNOB RATHER THAN A DECISION
;   * HUD_ON — the text readout. OFF, and it assembles to nothing while it is;
;     turn it on to read the counters. See the note on it below.
;   * ROCK_FAMILY — which opcode draws a rock. A measurement control.
;   * the speed table and the camera's lag constants: open_questions B1 and B3
;     are open and are settled by flying them, not by argument.
;   * the reduced outlines left unused in shapes.s (design_technical 11.9).
;   * heading is a full 8-bit brad angle with a fraction, not the 32 directions
;     the design assumes (open_questions B5). With the ship always drawn
;     nose-up, the only place the difference can show is the smoothness of the
;     world's rotation.
;
; CONTROLS
;   joystick 1  LEFT / RIGHT   turn (held)
;               UP / DOWN      throttle (held) — a continuous position over the
;                              speed table, not a step between tiers
;   joystick 2  UP             boost, from the top tier only
;               DOWN           teleport along the heading
;
; COORDINATE SYSTEMS — the one thing worth reading before editing
;   world        16-bit per axis, unit = 1/16 full-res pixel. Wraps by 16-bit
;                overflow: there is no wrap code anywhere in this program, and a
;                16-bit subtract read as signed IS the shortest distance across
;                the seam. Do not "fix" that by adding a boundary test.
;   view         the player's portrait screen, +x right, +y down, origin centre.
;   framebuffer  what the hardware draws. TATE clockwise means
;                  fb_x = portrait_y   and   fb_y = 299 - portrait_x
;                so the full-res centre is fb (200, 148) and the half-res centre
;                is fb (100, 74).
;
;   asteroid     a vertex list in half-res pixels, signed bytes, origin-centred.
;                It is sent to the GPU EXACTLY AS AUTHORED, with the rock's
;                half-res screen centre, one angle and one scale beside it; the
;                GPU rotates, scales and clips it. One angle, not two, because
;                the camera's rotation and the object's spin compose - that part
;                is still the cartridge's, and it is now the only arithmetic the
;                cartridge does per rock.
;
;   ship forward in world = (sin H, -cos H)
;   view of a world delta d:   vx =  dx*cos + dy*sin
;                              vy = -dx*sin + dy*cos
;   framebuffer:               fb_x = CX + vy       fb_y = CY - vx
; =============================================================================

.setcpu "65SC02"

        .include "mad65.inc"

        .export cart_init
        .export cart_frame

; --- tunables ----------------------------------------------------------------
STAR_N      = 50                ; stars in the layer; ~46% are on screen at once.
                                ;   Was 88, thinned by a quarter: the field is
                                ;   backdrop, and the radar now owns a corner of
                                ;   the screen that used to be sky
MOTE_N      = 10                ; motes: a second layer much CLOSER than the
                                ;   action, so they streak past at twice the
                                ;   ship's speed. ~5 on screen at a time - they
                                ;   are there to sell speed when nothing else is
                                ;   in view, not to be looked at.
NOBJ        = 255               ; asteroid SLOTS. How many rocks a level puts
                                ;   in them is the level's own business (see
                                ;   levels.s); this is the ceiling the arrays
                                ;   are cut to, and a budget number rather than
                                ;   a world one. The world is about 140 screens,
                                ;   so 120 is a bit over one rock per screen by
                                ;   centre - and because they are up to 192 px
                                ;   across, that comes out as 3 to 6 actually on
                                ;   camera. It was 250 while these were dots;
                                ;   every one of them costs the position
                                ;   integrate and the coarse reject whether or
                                ;   not it is anywhere near, which is the single
                                ;   largest item in the frame - see the budget
                                ;   note in README.md.
                                ;
                                ;   IT WAS 120, AND THE SPLIT IS WHY IT IS NOT.
                                ;   A destroyed rock becomes two of the next
                                ;   class down (shots.s rock_split), so the
                                ;   field MULTIPLIES: one 192 broken all the way
                                ;   down is sixteen 16s, and a level that starts
                                ;   with 120 rocks peaks at 570 if every one of
                                ;   them is taken apart. The slots cannot hold
                                ;   that and never will - see rock_recycle for
                                ;   what happens instead - but every slot that
                                ;   does exist is one less time it has to
                                ;   happen.
                                ;
                                ;   255 IS THE CEILING, not a choice. An object
                                ;   id is a byte and $FF is the sector grid's
                                ;   end-of-list marker (CELLHD / OBJNXT), so
                                ;   there are 255 usable ids and the arrays are
                                ;   whole pages. Going past it means widening
                                ;   every index in do_objects, physics.s and the
                                ;   grid to 16 bits.
.ifndef FFTEST
FFTEST        = 0               ; 1: a new game starts in the force field's test
.endif                          ;   level (make run-fftest)
.ifndef GHTEST
GHTEST        = 0               ; 1: ...in the ghosts' test level (make run-ghtest)
.endif
.ifndef WRTEST
WRTEST        = 0               ; 1: ...in the wrecks' test level (make run-wrtest)
.endif
.ifndef SGTEST
SGTEST        = 0               ; 1: ...in the siege's test level (make run-sgtest)
.endif
.if FFTEST
START_LEVEL = 2                 ; FORCE FIELD TEST (levels.s)
.elseif GHTEST
START_LEVEL = 3                 ; GHOST TEST (levels.s)
.elseif WRTEST
START_LEVEL = 4                 ; WRECK TEST (levels.s)
.elseif SGTEST
START_LEVEL = 5                 ; SIEGE TEST (levels.s)
.else
START_LEVEL = DEMO              ; (0 = MINING ZONE, 1 = SECTOR ZERO - the demo's)
.endif
LSEL_ON = (!DEMO) && (!(FFTEST || GHTEST || WRTEST || SGTEST))
                                ; 1: the title's FIRE opens the SECTOR SELECT
                                ;   (screens.s) and a new game starts in the
                                ;   sector picked there - START_LEVEL is then
                                ;   unread. The demo and the test images keep
                                ;   their one level and go straight in
                                ; was 0                 ; which of levels.s's levels cart_init loads.
                                ;   One level exists; the campaign is five
                                ;   (design_technical 9), and picking between
                                ;   them is the menu's job, not a constant's.
HIT_HP      = 10                ; ONE ORDINARY HIT, in hit points: what a bullet,
                                ;   a ram and a UFO's bullet each take off what
                                ;   they land on. Every hit point in the game
                                ;   was multiplied by it, so that the laser can
                                ;   deal a fraction of one hit a frame (laser.s
                                ;   LSR_DMG): ROCK_HP, FOE_HP and HP_MAX are all
                                ;   written as so many of these, and a hit
                                ;   bigger than what is left is simply the last
CRACK_HP    = HIT_HP            ; a rock at or under this is on its LAST hit: the
                                ;   crack is drawn (one_asteroid's ACRACK) and
                                ;   the crack shake fires on the hit that takes
                                ;   it across (rock_take_hit)
HP_MAX      = 5 * HIT_HP        ; the ship's hit points at full health. It lives
                                ;   HERE, and not beside the hull bar that draws
                                ;   it, because it is a property of the SHIP -
                                ;   cart_init seeds SHIPHP from it and the HUD
                                ;   scales its bar by it, and the two must not be
                                ;   able to disagree. Expected to change: the bar
                                ;   is proportional, not two characters per
                                ;   point, so raising this needs no HUD edit at
                                ;   all (hud_game.s hud_bar_fill).
; The HUD is SEVEN VTEXT commands and ~9,900 CPU cycles a frame (finding 18) on
; the IMAGE layer, which is not where the real game will put it - text is
; destructive, so it belongs on the background where the hardware re-copies it
; for nothing (5.5).
;
; It is OFF, and nothing on screen needs it: the radar suppresses the starfield
; inside its own disc (add_radar_occluder), so it reads as a dark hole with
; contacts in it rather than as a patch of sky that happens to have extra
; stars. Turn it on to read the counters while flying a tuning question - the
; STARS line carries the contact count in its R field - and expect to pay for
; it: 83.9% of CPU1's worst frame against 78.5%, and a derived outline budget
; of 78 vertices against 104. With it off, hud.s assembles to nothing at all.
HUD_ON      = 0

; TEMPORARY, and one edit removes every byte of it: the class census top left,
; five hex counts one under the other, largest class first. See hud_game.s.
; PARKED, not deleted: the whole thing is behind `.if DBG_CLASSES` - the call in
; cart_frame, the routine, its RAM and its asserts - so this 0 takes it off the
; screen and out of the image, and a 1 brings it back when a tuning question
; wants the counts again.
DBG_CLASSES = 0

; TEMPORARY, likewise: the ship's Saturnium (satn.s SATN) as two hex digits on
; the IMAGE text layer, so charge and spend can be watched while flying. 0
; takes every byte of it out.
DBG_SATN      = 0
DBG_SATN_ROW  = 3               ; below the message bar (IND_ROW)
DBG_SATN_CELL = 0

; TEMPORARY - THE TRAINER: test cheats on the SECOND pad (trainer.s says which
; is which, and what each control does). 1 while the game is being tuned; 0
; takes every byte of it out of the image, and it ships at 0.
; DEMO = 1 builds the expo demo (alpha v0.6): the trainer out, three ships, the
; radar showing only the mission's rocks, the idle loop back to the title, the
; spoken ending, and sector zero (level 1) as the only sector. 0 is the game as
; it is developed: trainer on, five ships, the full radar, MINING ZONE, and
; SECTOR COMPLETED leading to the next sector. Build the demo with:
;     make DEMO=1 -B        (and the game again with plain  make -B)
.ifndef DEMO
DEMO          = 0
.endif
TRAINER       = 1 - DEMO

; TEMPORARY, likewise: one letter on the BACKGROUND at line 3, cell 36 - C while CPU1 is degraded (fuse.s DEGR), G while
; the zoom brake holds after a real GPU overrun (GPU_LAST), Z while ZCAP is
; above 0 for any reason, blank when the brake is off. cam.s dbg_brake. Off in
; the demo build; 0 takes every byte of it out.
DBG_BRAKE     = TRAINER

; TEMPORARY, likewise: the CPU load's high-water marks, kept in RAM at
; $70CB-$70CE for an F2 dump - the highest FRAME_LOAD, that frame's checkpoint,
; the highest tail cost, the late-frame count (fuse.s dbg_load). Nothing on
; screen. Off in the demo build.
DBG_LOAD      = TRAINER

; Which opcode draws a rock. All three are the SAME command - one closed figure
; per outline, with the centre, the angle, the scale and the RAW shape sent as
; data - and the GPU does the rotate, the scale and the clip. They differ only in
; what they rasterise, and in what resolution the centre and the offsets are read
; at:
;
;   0  $4C DOT_POLYGON  dotted, half-res. The cheapest, and what a rock has
;                       always looked like here.
;   1  $4D POLYGON      solid, half-res. About twice the pixels, because a dotted
;                       line skips every other row.
;   2  $4E POLYGON16    solid, FULL-res. Buys two things, and it is worth being
;                       precise about which:
;
;                       * THE CENTRE. This is the real one. At half-res a rock's
;                         screen position is the full-res one >> 1, so it steps
;                         TWO pixels at a time and a slow drift stutters - the
;                         same defect finding 39 found on the ship and fixed with
;                         LINE16. $4E reads the centre the view transform already
;                         computed, unshifted.
;                       * THE RASTER, drawn solid at full resolution.
;
;                       What it does NOT buy yet is a finer SHAPE, and that is a
;                       measurement, not an oversight: see the note on SHAPE_16X
;                       below. The offsets are the half-res tables doubled, which
;                       is an exact scale-up and lands every vertex on an even
;                       full-res pixel.
;
;                       And note what it TAKES AWAY: there is no dotted full-res
;                       figure. $4E is solid, and finding 24 chose dotted rocks on
;                       purpose - a dotted rim is what reads as rock, and it is
;                       why the asteroids get a suppression disc instead of an
;                       occluder box (a hollow outline lets the field shine
;                       through). Going full-res means going solid; that is an
;                       art decision riding on a resolution one, so look at it
;                       before adopting it.
ROCK_FAMILY = 2

.if ROCK_FAMILY = 2
ROCK_BUILDER = API_GPU_POLYGON16
SHAPE_16X    = 1                ; ...and the offsets are doubled on the way out
.elseif ROCK_FAMILY = 1
ROCK_BUILDER = API_GPU_POLYGON
SHAPE_16X    = 0
.else
ROCK_BUILDER = API_GPU_DOTPOLYGON
SHAPE_16X    = 0
.endif

; Doubling the shape rather than keeping a second, full-res table is deliberate,
; and the reason is that a full-res table CANNOT BE DERIVED - it has to be
; authored, and that is a design job, not a build step. The half-res integers
; carry no sub-half-res information: recovering (angle, radius) from a vertex and
; re-rounding it at twice the radius gives back exactly twice the vertex, every
; time, for every shape here. Measured, because it looked like it ought to work.
;
; So the choice is an honest doubling now, or new artwork. Doubling costs one ASL
; per byte in the copy below, keeps ONE table that cannot drift out of step with
; itself, and makes "these are not full-res shapes" a fact of the code rather
; than a comment on a duplicate. When the shapes ARE authored at full res -
; deeper bays, sharper points, radii that land between the half-res rungs, which
; matters most on SHP16 where one half-res pixel is a quarter of the whole rock -
; this becomes a second table and SHAPE_16X goes away.
;
; The doubling is safe for every shape: the largest authored coordinate is 44
; (SHP192), so the largest doubled one is 88, well inside the +/-127 the GPU's
; multiply needs. Author a half-res vertex past 63 and that stops being true.

SPR_W2      = 8                 ; the ship is 32x32 full-res -> 16x16 half-res,
SPR_H2      = 8                 ;   so half of that, for the occluder box

; The star-occlusion pass is indexed by SCREEN ROW BAND. The old shape was "for
; each star, for every occluder", which is O(stars x occluders) - 40 survivors
; times up to 16 boxes is 640 tests, and it grows with exactly the thing that
; overloads the frame. Inverted: an occluder is registered in the bands its box
; spans, and a star tests only the occluders in ITS band.
;
; 16 half-res rows a band (OCCB_SH = 4) keeps the list index in a byte -
; band*16 + slot is at most 9*16+15 = 159 - and it is why the base offset comes
; out as FBY & $F0 with no shifting at all. A band holds 16 (OCCB_SLOTS) and the
; list holds OCC_MAX = 32, so a band CAN fill: occ_bands tests for it (occlude.s).
OCCB_SH     = 4                 ; FBY >> this = band
OCCB_N      = 10                ; bands covering FBY 0..149

; The SECTOR GRID. do_objects used to walk all NOBJ every frame just to ask each
; rock whether it was near - 40 cycles a rock, paid on the 99% that are not, and
; the reason NOBJ is a budget parameter rather than a world parameter.
;
; A cell is the top nibble of each position high byte: 16 x 16 cells over the
; torus, 4096 world units (256 reference px) a side. The cell index is one byte,
; (YH & $F0) | (XH >> 4), and THE WRAP IS FREE - a cell column past 15 masks back
; to 0, which is the same overflow that makes the world a torus in the first
; place. Only cells overlapping the cull window are visited, so the cost becomes
; proportional to what is NEAR rather than to how many rocks exist.
;
; Rocks outside the window are frozen (finding 11), so they can never change
; cell: the lists only need maintaining for the handful being integrated, and a
; rock crosses a 4096-unit boundary about once in 300 frames.
PEND_MAX    = 16                ; deferred cell moves per frame; overflow is safe
                                ;   - it just relinks on a later frame instead
; The ship is a VECTOR OUTLINE, not a sprite: it scales for nothing, where a
; sprite would need a pre-scaled frame per zoom step, and it is the one object
; in the game that never rotates so the usual argument for sprites does not
; apply to it. Settled (design_technical.md 11.9): sprites are for thruster
; flames, arrows and pickups, not for the ship or for rocks. The 32x32 sprite
; it started as, and the upload path that installed it, are gone.

; The outline itself - SHIP_SHAPE, up to 13 signed byte (dx,dy) vertices, and
; SHIP_VN, how many of them are used - lives in shapes.s next to the rock
; outlines, so the shape editor has one file for every drawable shape. It was
; a fixed triangle (SHIP_NOSE/TAIL/HALFW), then an authored N-gon still drawn
; as CPU1-transformed LINE16 segments (one sscale per axis per vertex). Now
; that it is 14 vertices rather than 3, that transform was the one outline
; left costing CPU1 instead of the GPU (design_technical.md 11.14), so
; emit_ship builds the same argument block a rock does and lets the GPU
; rotate (by 0 - the ship never spins), scale and draw it instead.

; LOD_R and the per-rock switch to an authored reduced outline (SHAPE_LODN,
; shapes.s) are retired (design_technical.md 11.9): rocks draw at full
; authored detail at every on-screen size now. The GPU is the resource that
; vertex count was ever a budget against (AST_BUDGET/AST_VCOST below), and
; every bench that measured it found headroom there while CPU1 was the tighter
; side. The authored reduced shapes are left in shapes.s, unused rather than
; deleted, in case that balance moves back the other way.
; THE FRAME SHOULD NOT OVERRUN - though the reason is no longer the one this note
; was written for. The ping-pong SRAMs swap owner at EVERY VSYNC, unconditionally,
; in hardware. If CPU1 is still building when that happens, the rest of its list
; lands in the OTHER chip - on top of the list from two frames ago - and gpu_end
; USED TO stamp CPU_READY on that splice. The GPU had no way to tell, walked into
; the seam mid-command, and started executing whatever followed as opcodes. What
; follows is the HUD, and HUD text is full of live opcodes: ' ' is CLEAR_BG, '0'
; is LOAD (258 bytes into an arbitrary GPU page), 'D' is DOT_LINE with letters
; for coordinates. That is how a late frame wrote to the background layer and how
; it eventually latched BLINDER and killed the screen for good. Reproduced,
; decoded out of an F2 dump, and written up in README finding 30.
;
; THE OS CLOSED THAT HOLE on 2026-08-27 (MAD-65 firmware changelog): pp_room
; refuses once VSYNC_FLAG is set, and gpu_end withholds CPU_READY and lays down
; no WAI, so a list straddling a swap is never published. A late frame now costs
; two undrawn frames and nothing else - one, if ABORT_VEC ($0246) is ever given a
; handler. Still a frame the player does not get, which is what the budget below
; is for; no longer damage. What came of treating it as damage AFTER the hole was
; sealed is the OVERRUN_FLAG block in cart_frame.
;
; The GPU has its OWN version of this, and moving work there is what makes it
; ours to worry about. Its policy is "the new frame wins": the ping-pong swap is
; unconditional hardware, so a GPU still dispatching when VSYNC arrives has had
; the list it was reading swapped away underneath it, and resuming would splice
; one frame into another. It abandons the rest instead - the picture loses
; whatever the list had not reached yet, which is why the decorative layers are
; appended LAST - and counts it in OVERRUN_CNT. That counter lives in GPU RAM and
; CPU1 cannot read it; madsim's F3 meter is where you see it.
;
; So the outlines get a hard budget rather than a count: a rock costs what it
; actually costs, and the unit is one VERTEX, because the cost is linear in
; vertices on either side of the machine.
;
; WHAT CHANGED WITH THE POLYGON FAMILY: the budget still counts vertices, but it
; is no longer CPU1's frame it is protecting. A vertex used to be ~530 cycles of
; CPU1 transform; it is now ~30 of copying, and 1,500-1,900 GPU cycles of
; transform, clip and raster. Same valve, same lever - fewer vertices - but the
; GPU's frame on the other end of it. AST_CLIP is gone: a rock that straddles an
; edge used to cost ~3,000 CPU cycles a crossing segment through
; gpu_dotline_clip, and it is now one command like any other.
;
; SO THE BUDGET IS DERIVED, NOT TYPED. Hand-picking it went wrong once already
; and the failure was invisible on screen: see proto 01 finding 49. The opcodes
; rasterise different amounts, the HUD is ~48,700 GPU cycles when it is on, and a
; constant tuned for one combination silently drops rocks in another. Writing the
; arithmetic out means changing ROCK_FAMILY or HUD_ON re-derives both valves.
;
;   AST_VCOST    GPU cycles a vertex, measured over a 200-frame flight, worst
;   AST_NONROCK  what the GPU's worst frame costs WITHOUT any rocks in it
;   209,000      of the 237,404 available - the same 88% discipline the original
;                budget kept on CPU1, leaving margin for a frame busier than
;                any that has been flown
.if ROCK_FAMILY = 2
AST_VCOST   = 1873              ; $4E POLYGON16
.elseif ROCK_FAMILY = 1
AST_VCOST   = 1749              ; $4D POLYGON
.else
AST_VCOST   = 1564              ; $4C DOT_POLYGON
.endif
.if HUD_ON
AST_NONROCK = 62700             ; ...of which ~48,700 is seven VTEXT commands
.else
AST_NONROCK = 14000
.endif
AST_BUDGET  = (209000 - AST_NONROCK) / AST_VCOST

; The count cap exists to bound PPRAM and the per-rock fixed costs the vertex
; budget does not model, NOT to limit rocks - so it must never bind before the
; budget does. The smallest shape is 5 vertices and has no authored reduced
; outline (shapes.s SHAPE_LODN), so five is the fewest units a drawn rock can
; cost, and a ceiling of
; BUDGET/5 cannot be reached until the budget is spent.
;
; This is exactly what went wrong at 10: it fired with budget still unspent and
; abandoned every REMAINING entry in the visible list - wherever those rocks
; happened to be on screen. A count cap is not a cost cap and must not act like
; one. Finding 49.
AST_MAX     = (AST_BUDGET + 4) / 5

FBCX        = 200               ; full-res framebuffer centre
FBCY        = 148               ; was 149: moved ONE PX TO THE RIGHT on the
                                ;   screen (TATE: fb y down is screen right),
                                ;   by eye, so the shield's half-res circle
                                ;   (shield.s) sits round the hull at rest.
                                ;   300 px across has no middle pixel, so 148
                                ;   is as central as 149 was. A tuning value,
                                ;   not a rule - in flight the lean moves the
                                ;   ship off it anyway
HCX         = 100               ; half-res framebuffer centre
HCY         = 74

SHIP_SX     = FBCX - 16         ; sprite top-left, so its centre is the screen's
SHIP_SY     = FBCY - 16

; --- cartridge zero page ($80-$FF belongs to the game) -----------------------
FRAME       = $80               ; $80-$81 16-bit frame counter
BGDONE      = $82
HEAD        = $83               ; heading, brad 0-255 (the integer part)
TIER        = $84               ; DERIVED each frame from THRTLL/THRTLH, 0..
                                ;   TIER_N-1 - see do_input. (ETIER/BOOSTN are
                                ;   NOT here - $9B/$9C are star_rebase's SDXI/
                                ;   SDXF, and do_stars runs after do_ship, so it
                                ;   would eat them)

TURNIX      = $85               ; index into TURN_RATE
TURNR       = $86               ; the selected rate itself, brad per frame
COSV        = $87               ; cos(HEAD), signed Q0.7
SINV        = $88               ; sin(HEAD), signed Q0.7
SGNC        = $89               ; $FF when COSV < 0, else $00
SGNS        = $8A
SHXL        = $8B               ; ship world X, 16.8
SHXH        = $8C
SHXF        = $8D
SHYL        = $8E
SHYH        = $8F
SHYF        = $90
VELXL       = $91               ; ship velocity, signed 16.8 world units/frame
VELXH       = $92
VELYL       = $93
VELYH       = $94
VELXT       = $95               ; ...their top bytes, so the ship's velocity is
VELYT       = $96               ;   16.8 like its position and a boost can exceed
                                ;   what 8.8 holds - see vel_shl
ACCL        = $97               ; running sum while building ROTC / ROTS
ACCH        = $98
CDXI        = $99               ; rebase scratch: the eight table reads, 8.8
CDXF        = $9A
SDXI        = $9B
SDXF        = $9C
FBX         = $9D               ; per-star half-res framebuffer position
FBY         = $9E
DIDX        = $9F               ; write index into DOTBUF
STARN       = $A0               ; stars that survived clip + occlusion
OCCN        = $A1               ; live occluder boxes
SAMPX       = $A2               ; star-layer sample point
SAMPY       = $A3
MAL         = $A4               ; smul: multiplicand, signed 16
MAH         = $A5
MB          = $A6               ; smul: multiplier, signed byte
MAT         = $0CAE             ; ...and a third byte the multiply never touches:
                                ;   vel_shl widens its result into it
MR0         = $A7               ; smul: 24-bit magnitude product
MR1         = $A8
MR2         = $A9
MSGN        = $AA               ; smul: 1 = negate the result
PXL         = $AB               ; object offset, full-res pixels
PXH         = $AC
PYL         = $AD
PYH         = $AE
VXL         = $AF               ; object view coords
VXH         = $B0
VYL         = $B1
VYH         = $B2
FXL         = $B3               ; object full-res framebuffer position
FXH         = $B4
FYL         = $B5
FYH         = $B6
T0          = $B7
T1          = $B8
DEC0        = $B9               ; 3-digit decimal / 2-digit hex scratch
DEC1        = $BA
DEC2        = $BB
OBJI        = $BC
SPDL        = $BD               ; this frame's speed, signed 8.8 world units
SPDH        = $BE               ;   per frame. 8.8 so the tiers can be round
                                ;   numbers of pixels per second instead of
                                ;   whatever a whole world unit lands on
PRNGL       = $BF               ; the cartridge's own LFSR state
PRNGH       = $D2
TRAVL       = $C0               ; distance flown since the last star rebase,
TRAVH       = $C1               ;   signed 8.8, in half-res screen pixels
TRAVI       = $C2               ;   ...its integer part, the frame's scroll offset
BASEHEAD    = $C3               ; the heading the star bases were built for
BASEOFF     = $DA               ; ...and the ship offset they were built for
T2          = $DB               ; the camera point, while a rebase computes it
T3          = $DC
PSHOFFL     = $DD               ; last frame's ship offset, so the ease between
PSHOFFH     = $DE               ;   speed tiers can be fed to the scroll
TURNVL      = $DF               ; angular velocity, signed 8.8 brad per frame
TURNVH      = $E0
RAMPIX      = $E1               ; how sharply it reaches the held turn rate
MSAMPX      = $E2               ; the mote layer's sample point
MSAMPY      = $E3
MOTEN       = $E4               ; motes that survived the clip
MDIDX       = $E5
MFRACX      = $E6               ; the sub-unit part of the mote sample
MFRACY      = $E7
VYT         = $C4               ; per-star scrolled view-y
HEADF       = $C5               ; heading fraction - turning is sub-brad, so the
                                ;   rate table can have steps finer than 1/256 turn
                                ;   per frame without the heading itself getting one
FRACX       = $C6               ; the sub-unit part of the star sample, 0.8
FRACY       = $C7
UXL         = $C8               ; -R * frac, the sub-unit registration of a rebase
UXH         = $C9
UYL         = $CA
UYH         = $CB
TSCALE      = $CC               ; 1 = turn rate rises with flight speed
RATEL       = $CD               ; this frame's effective turn rate, 8.8 brad
RATEH       = $CE
SHOFFL      = $CF               ; how far down the screen the ship is drawn,
SHOFFH      = $D0               ;   signed 8.8 full-res pixels, eased toward
                                ;   the speed tier's target - see do_ship
REFI        = $D1               ; the scroll offset at the last star refresh
RBMODE      = $D3               ; 0 = rebuild every star, 1 = only parked ones
CDYI        = $D4
CDYF        = $D5
SDYI        = $D6
SDYF        = $D7
CF          = $D8               ; carry out of a fractional sum, -1..2
PKX         = $D9               ; nonzero if this star must be parked
; --- the asteroids ($E8-$EF and $F5-$FF; $F0-$F4 belong to the bootstrap, which
;     is dead by the first frame but not worth reusing for eight bytes) --------
MQA         = $E8               ; quarter-square multiply: the two MAGNITUDES in,
MQB         = $E9               ;   0..127 each
MQR         = $EA               ; ...and its scratch, $EA-$EB
SPRJOB      = $EC               ; the sprites' bulk upload (sprites.s): 0 = done or
                                ;   not armed, 1 = the art pages draining, 2 = the
                                ;   definition pages
THRTLL      = $ED               ; throttle position, 0..THRTL_MAX - see do_input.
THRTLH      = $EE               ;   Two of the three bytes this used to be FREE;
                                ;   they held the rock transform's split trig
                                ;   before that loop moved to the GPU with $4C.
ARAD        = $EF               ; its bounding radius, half-res pixels
SHPL        = $F5               ; pointer to the shape's vertex list
SHPH        = $F6
AVN         = $F7               ; vertices in that list
AVN2        = $F8               ; ...and 2N, the copy loop's stop
CX2L        = $F9               ; the rock's centre in HALF-res framebuffer
CX2H        = $FA               ;   coordinates, signed 16
CY2L        = $FB
CY2H        = $FC
THFRAC      = $FD               ; ...and THRTL's low 7 bits, a ready-made Q0.7
                                ;   fraction for do_ship's lerp
ADRAWN      = $FE               ; rocks drawn so far this frame
; The bootstrap's own scratch at $F0-$F4 is still free and dead by the first
; frame - not worth reusing for five bytes.

; --- cartridge RAM ($0400-$77FF is free game RAM) ----------------------------
; ...and so are $A000-$BEFF (RODATA/HIDATA run there), the RAM under the window
; at $8000-$9FFF (bracketed - window.s), and since 2026-09-11 $C000-$DFFF,
; DEMO_RAM: 8 KB the CPU OS hands the cartridge at cart_init, always mapped,
; code or data, holding the demo's image on entry. Nothing uses it yet. The
; map and its rules: design_technical.md 11.19.
ROTC_I      = $0400             ; the rotation tables, 8.8: ROT[i] = signed(i) *
ROTC_F      = $0500             ;   coef / 128, integer byte and fraction byte.
ROTS_I      = $0600             ;   Keeping the fraction is what stops a rebase
ROTS_F      = $0700             ;   truncating twice - see star_rebase.
STARBX      = $0800             ; STAR_N bytes: star layer X (the layer IS 0-255)
STARBY      = $0880             ; STAR_N bytes: star layer Y
DOTBUF      = $0900             ; 1 + 2*STAR_N: the DOT_PIXELS payload we build
OCCX0       = $0A00             ; occluders: the clamped BOX, half-res, max 16
OCCX1       = $0A20             ;   - the cheap per-star reject
OCCY0       = $0A40
OCCY1       = $0A60
OCCCX       = $0A80             ; ...and the DISC inside it: centre (low byte
OCCCY       = $0AA0             ;   only - see disc_hit) and the radius squared.
OCCR2L      = $0AC0             ;   r2 = $FFFF makes the entry a plain box, which
OCCR2H      = $0AE0             ;   is what the ship's is
OCCBN       = $8B40             ; OCCB_N bytes: occluders registered in each band
OCCBL       = $8B50             ; OCCB_N * 16: their ids, band b at offset b*16
PEND        = $8BF0             ; PEND_MAX ids whose cell changed this frame
                                ;   (OCCBL ends at $1BEF and CELLHD starts at
                                ;   $1C00, so this slot is exactly 16 bytes)
CELLHD      = $8C00             ; 256 cells: the first object in each, $FF = empty
OBJNXT      = $8D00             ; NOBJ bytes: the next object in the same cell
OBJCEL      = $8E00             ; NOBJ bytes: which cell each one is LINKED into
DSQL        = $62D1             ; disc_hit's own 16-bit scratch
DSQH        = $62D2
AOCR        = $62D3             ; this rock's star-suppression radius
ZEASL       = $62D4             ; the EASED zoom reciprocal, 8.8 Q0.7-per-1,
ZEASH       = $62D5             ;   read by nothing but the quantiser
ZOOMH       = $62F8             ; ...and the snapped one, which is what the whole
                                ;   rest of the frame means by "the zoom"
ZSHEAD      = $62D6             ; the reciprocal the ZS tables were built for
; The cull window is PER WORLD AXIS and follows the HEADING as well as the zoom.
; It used to be one radius applied to both axes, which made the admitted region a
; SQUARE of half-side CULL_R - and CULL_R has to be the worst-case DIAGONAL,
; sqrt(422^2 + 266^2) = 499 px, because the cull runs on the UNROTATED world
; delta. So the square stood in for a 532 x 844 px screen with a 1068 x 1068 one,
; and the sector walk that reads it visited 121 cells where 63 would do.
;
; The screen is a ROTATED RECTANGLE in world space, and the bounding box of a
; rotated rectangle is not a square:
;
;   max|dx| = A|cos| + B|sin|        A = 266 px, the cross-axis reach (vx)
;   max|dy| = A|sin| + B|cos|        B = 422 px, the along-axis reach (vy)
;
; Both are <= 499 at every heading, and equal to it only where the diagonal lines
; up, so this can never admit MORE than the old square did. do_ship scales
; ZOOM_CULLR by the two factors, in Q0.7, out of the cos/sin do_camera has
; already computed - four qmuls and two smul16q7s, once a frame.
;
; CULRL/CULRH and CUL2L/CUL2H are TWO-ENTRY ARRAYS - [0] = world X, [1] = world Y
; - and in_range takes the axis in X, which costs it nothing: abs,x is the same
; four cycles as abs. $62DB came free and is gameover.s's IDLEC; $62D7-$62DA and $62E1
; are BOOST_AVAIL, thrust.s's boost-pair ramp, and BOOSTARM below.
BOOST_AVAIL = $62D7             ; nonzero = a boost can be triggered. Always 1
                                ;   for now (see do_input) - the hook for a
                                ;   later limited-charge boost (open_questions).
FLSW        = $62D8             ; thrust.s: boost pair (C/D) wanted this frame
                                ;   - BOOSTN held nonzero. Parked here, not in
                                ;   thrust.s's own $7000 block, because that
                                ;   block's next free byte ($701F) butts
                                ;   straight into shots.s's SHTC/SHTS.
FLSTARGET   = $62D9             ; ...the boost pair's ramp target, 0 or 3
FLSPHASE    = $62DA             ; ...and its own ramp - same shape as
                                ;   FLBPHASE, driven by FLSW instead
CULRL       = $624A             ; this frame's cull radius, PER AXIS, from
CULRH       = $624C             ;   ZOOM_CULLR scaled by CULFX / CULFY
CUL2L       = $624E             ; ...and 2*CULR + 1, which in_range compares to
CUL2H       = $6250
CULH        = $6252             ; the high-byte windows, same two-entry shape...
CULH2       = $6254             ; ...each doubled plus one, the compare it feeds
CULFX       = $6256             ; the two shrink factors themselves, Q0.7, in the
CULFY       = $6257             ;   same order - cull_axis reads them by axis too
CULBL       = $6258             ; the isotropic radius the table gave, before the
CULBH       = $6259             ;   heading narrowed it
CULAC       = $625A             ; |cos| and |sin|, 0..127, for the four qmuls
CULAS       = $625B
CULT        = $625C             ; ...the first of each pair's products...
CULAX       = $625D             ; ...and the axis, parked because smul_core
                                ;   clobbers X
BOOSTARM    = $62E1             ; do_input's boost gesture: 0 idle, 1 armed -
                                ;   the player let go of forward at the top
                                ;   tier and a re-press now fires the boost
ASHP        = $62E2             ; this rock's size class, kept because qmul
                                ;   clobbers both index registers
AVSTEP      = $62E3             ; bytes to the next vertex: 2, or 4 at half LOD
OVRCNT      = $62E4             ; frames the OS reported as overrun
ABUDGET     = $62E5             ; outline work left this frame, in vertex-units
SIDX        = $62E6             ; the star loop's index, parked over the band walk
OCCBW       = $62E7             ; ...and how many of that band's occluders are left
OCCBMAX     = $62E8             ; deepest band ever walked, for the harness
GX0         = $62E9             ; the sector walk: first cell column and row...
GY0         = $62EA
GN          = $62EB             ; ...how many COLUMNS, 2*Rx+1...
GNROW       = $62EC             ; ...and how many ROWS, 2*Ry+1. Two numbers now
                                ;   and not one: the cull window is a heading-
                                ;   shaped box, not a square (see CULRL above)
GDY         = $62ED             ; ...and the cursor over the rows
GROW        = $62EE             ; this row's cell index, already shifted
GNEXT       = $62EF             ; the successor in the cell list, read BEFORE the
                                ;   body runs so a relink cannot lose the walk
GTMP        = $62F0
GOBJ        = $62F1             ; the object cell_flush is moving
PENDN       = $62F2             ; deferred cell moves waiting
GCELLS      = $62F3             ; cells visited this frame, for the harness
GPENDMX     = $62F4             ; deepest PEND ever reached, likewise
GRUN        = $62F5             ; cells left in the contiguous run being walked
GRUN2       = $62F6             ; ...and in the one that wrapped past column 15
GCELL       = $62F7             ; the run cursor, parked while a rock is drawn
ETIER       = $62F9             ; the tier the frame actually uses: TIER, except
                                ;   while boosting, when it is TIER_BOOST
BOOSTN      = $62FA             ; frames of boost left, 0 = not boosting
ACRACK      = $62FB             ; this rock is at its LAST hit point (not just
                                 ;   spawned there) - one_asteroid draws the
                                 ;   crack when this is nonzero
SHAKEX      = $62FC             ; this frame's screen-shake offset, signed
                                 ;   full-res pixels - 0,0 when idle. Folded
                                 ;   into zoom_fb's FXL/FXH so every rock,
                                 ;   bullet and puff rattles the same amount;
                                 ;   do_stars and emit_ship fold it in
                                 ;   separately, since neither goes through
                                 ;   zoom_fb (objects.s, stars.s, ship.s)
SHAKEY      = $62FD
SHK_TIMER   = $62FE             ; frames of shake left, 0 = idle (objects.s
                                 ;   shake_tick/shake_arm)
SHK_SHIFT   = $62FF             ; how many bits the running shake's waveform
                                 ;   is shifted down by - smaller is LOUDER
NFREE       = $62DC             ; slots on the free stack (see FREEL)
NFREEMIN    = $62DD             ; ...and the fewest there have ever been, which
                                ;   is the only number that says whether the
                                ;   slot ceiling is anywhere near binding
NRECYC      = $62DE             ; rocks quietly recycled to make room, likewise
SOCCW       = $62DF             ; the ship's occluder box, half-extents
SOCCH       = $62E0
; THE RAM UNDER THE WINDOW HAS TWO TENANTS. Below SHAPES_AT the hand-placed
; state - the object pool at $8000, then every subsystem's arrays and scratch,
; each chained after the last (satn.s, emp.s, shield.s, gate.s assert their own
; end against it). From SHAPES_AT to $9FFF, the SHAPES segment: every vertex
; table in the game - rocks, ship, enemies (shapes.s, enemies.s) - copied in
; from ROM bank 2 at boot (bootstrap.s), so it costs no upper RAM at all and is
; read at full speed by the passes that already run inside cart_frame's win_off
; bracket. cart.cfg's WINSHP area starts here too; the linker checks that the
; two agree (below), and that the tables fit.
SHAPES_AT   = $9800
        .import __SHAPES_RUN__
        .assert __SHAPES_RUN__ = SHAPES_AT, lderror, "main.s: SHAPES_AT and cart.cfg's WINSHP disagree"

OBJXL       = $8000             ; object world positions, 16.8, structure-of-arrays
OBJXH       = $8100
OBJXF       = $8200
OBJYL       = $8300
OBJYH       = $8400
OBJYF       = $8500
OBJVXL      = $8600             ; object velocities, signed 8.8
OBJVXH      = $8700
OBJVYL      = $8800
OBJVYH      = $8900
; The VISIBLE LIST: what came through do_objects' cull this frame, packed.
; This used to be five whole pages indexed by object id — a screen position and
; a flag for all NOBJ, of which a dozen were ever set. Packed, it is 320 bytes
; instead of 1280, and emit_asteroids walks the dozen instead of scanning two
; hundred flags. The reason it matters beyond that is the zoom: pulling the
; camera back multiplies the number of rocks in view, AST_MAX starts to bite,
; and a packed list can be SORTED so the ones that get dropped are the furthest
; away. A sparse flag array can only ever drop by object id, which is random.
VIS_MAX     = 64                ; entries; anything past this is simply not drawn
VISIDX      = $8A00             ; which object each entry is
VSXL        = $8A40             ; ...and its full-res screen centre, signed 16
VSXH        = $8A80
VSYL        = $8AC0
VSYH        = $8B00
BASEX       = $0B00             ; STAR_N bytes: each star's VIEW-space position at
BASEY       = $0B80             ;   the last rebase - see do_stars
PARKED      = $0D00             ; STAR_N bytes: 1 = out of byte range, do not draw
MOTEBX      = $0D80             ; MOTE_N bytes: the mote layer
MOTEBY      = $0D90
MOTEBUF     = $0DA0             ; 1 + 2*MOTE_N: the motes' DOT_PIXELS payload
MOTESX      = $0DC0             ; per-mote screen position, kept by index so the
MOTESY      = $0DD0             ;   harness can measure a single mote's motion
MOTEVIS     = $0DE0
STR_SPD     = $0C00             ; HUD strings, patched in place every frame
STR_TRN     = $0C20
STR_HDG     = $0C40
STR_STA     = $0C60
SHOFXL      = $0CA0             ; the CROSS-axis camera offset, signed 8.8
SHOFXH      = $0CA1             ;   full-res px. Nothing but the world, the ship
                                ;   and the ship's occluder box reads it.
SHCY        = $0CA2             ; ...and HCY + half of it, the HALF-res cross
                                ;   centre the ship's occluder box is built about
SHOFXQ      = $0CAC             ; the lean >> 4, ready for the object loop
TPGO        = $0CAF             ; a teleport was asked for this frame
TPDST       = $0CB0             ; ...the SHOFF it will land on, signed
TPML        = $0CB1             ; ...and how far it moves, full-res screen px
TPMH        = $0CB2
TPCNT       = $0CB3             ; teleports so far, for the HUD and the harness
SHOFT       = $0CB4             ; the SHOFF ease's 24-bit gap: target top byte...
SHOFC       = $0CB5             ;   ...and the current offset's
TPSGN       = $0CB6             ; the landing point's sign extension
LVLIX       = $0CB7             ; load_level's own state, nearly all of it dead
NROCK       = $0CB8             ;   once the field is built: the level that was
SCATN       = $0CB9             ;   loaded, how many rocks it came to, the five
SCATC       = $0CBE             ;   per-class scatter countdowns, the class (and
SLOT        = $0CBF             ;   then the placed-record) counter, the object
LVREC       = $0CC0             ;   slot being filled, one staged six-byte
LVTMP       = $0CC6             ;   record, and a scratch byte. NROCK is the one
                                ;   that outlives init - see init_cells.
STR_SCL     = $0C80
QSL         = $0E00             ; the quarter-square multiply table, f(x) = x*x/4
QSH         = $0F00             ;   for x = 0..255, low byte and high byte
QRL         = $6400             ; ...and the same table plus 64. Subtracting the
QRH         = $6500             ;   plain one from THIS one is the rounding: the
                                ;   +64 that a >>7 needs, for no cycles at all
ZSI         = $6600             ; the ZOOM table: ZS[i] = signed(i)*RZ/128, 8.8,
ZSF         = $6700             ;   the same shape as ROT and read the same way -
                                ;   see RPROD. Rebuilt when the reciprocal moves
; The per-rock arrays are ALL whole pages now. Five of them used to share pages
; on a 128-byte stride - which is what made NOBJ 128 rather than 255 - and the
; split needed the slots more than the 640 bytes were worth. Everything else was
; already a full page and did not move.
OBJSHP      = $8F00             ; NOBJ bytes: which of the five sizes each rock is,
                                ;   or SHP_DEAD once it has been shot to pieces
OBJTYPE     = $7500             ; NOBJ bytes: which authored variant of that size
                                ;   (0..AST_TYPES-1) - see shapes.s and TYPE_PICK
OBJSPNL     = $7400             ; NOBJ bytes each: this rock's OWN spin rate,
OBJSPNH     = $7600             ;   signed 8.8 brad per frame. It starts as a
                                ;   COPY of its class's AST_SPIN and a hit
                                ;   changes it (shots.s rock_spin) - which is
                                ;   the whole reason it is an array now and not
                                ;   the table read the integrator used to do.
                                ;   It costs nothing: reading two bytes indexed
                                ;   by the rock is CHEAPER than indexing a table
                                ;   by its class, so do_objects got faster.
; THE SLEEP, and why it is temporal and not spatial. do_objects transforms every
; rock inside CULRL/CULRH, and on a busy frame nearly all of that work is thrown
; away: measured on dumps/00018207, 88 rocks were linked in the sector window, 53
; survived the coarse reject, 49 were fully transformed - and SEVEN were drawn.
; The 42 transforms in between cost 38,000 cycles, 16% of CPU1's frame, and
; produced nothing at all.
;
; THEY CANNOT BE CULLED EARLIER. CULRL/CULRH is already the tightest AXIS-ALIGNED
; box that contains the rotated screen, and those 42 are off screen only BECAUSE
; of the rotation - which is exactly what view_xform computes. There is no
; cheaper test that separates them: a circular one is worse, because the circle
; circumscribing that box is larger than the box.
;
; So the answer is to do the work LESS OFTEN rather than to avoid it. A rock
; whose screen centre lands more than SLEEP_MRG outside the framebuffer is put to
; sleep for SLEEP_N frames, and the walk then skips it for about seven cycles
; instead of twelve hundred. The margin is what makes that safe: the camera moves
; at most ~93 world units a frame, SLEEP_MRG is 128 full-res pixels, and nothing
; can cross from outside the margin onto the screen inside SLEEP_N frames.
;
; WHAT IT COSTS is that a sleeping rock neither moves nor collides, so a rock
; between the screen edge and the cull edge drifts at 1/SLEEP_N speed. That is
; not a new kind of lie - everything past the COARSE window is already frozen
; solid, and this is the gentler version of the same decision applied one ring
; further in. At ~13 world units a frame against a screen some 12,600 units wide
; it is a third of a pixel a frame.
;
; The radar is deliberately NOT told. It scans flat by slot and reads a position
; at most SLEEP_N frames stale - about 40 units against a radar pixel worth 1,024
; - so a sleeping rock stays a contact, and RKLIVE is untouched, so it stays part
; of the level the player has to clear.
; The stamp is SLEEP_N + (slot & SLEEP_N-1), never a flat SLEEP_N, so the sleepers
; wake spread over SLEEP_N frames instead of all at once. Measured both ways on
; that dump: flat gave 56.6% of the frame every fourth one and 35.5% on the rest,
; and it is the spike that overruns a frame, not the average.
SLEEP_N     = 4                 ; frames a rock stays asleep once it is stamped
        .assert (SLEEP_N & (SLEEP_N-1)) = 0, error, "main.s: SLEEP_N must be a power of two - the phase is an AND"
; THE MARGIN IS THE ROCK'S OWN, and it was not: a flat 128 px was sized for the
; largest rock in the game and then applied to the smallest. What a rock actually
; needs is its own radius - so that a body poking onto the screen with its centre
; outside still draws - plus slack for the camera's motion while it sleeps.
;
; SLEEP_SLACK is exactly what the old flat 128 had left over the biggest rock,
; which is 2 x 48 full-res: the number has not changed, only who it is added to.
; Class 0 therefore keeps the 128 it had, and a 32 px rock drops from 128 to 48.
;
; Measured on dumps/00031125, a field of 58 class-2 and 110 class-3: 26 rocks got
; the full transform and ELEVEN were then thrown away by emit_asteroids' own
; cull - inside the old margin, off the screen, ~990 cycles each for nothing.
;
; SLP_R* is 2 x shapes.s SHAPE_R for that class, and shapes.s is written by
; tools/shape_editor.py so it cannot be restructured to share one constant.
; tools/preview.py checks the two against each other instead, which is what this
; project does about stale mirrors.
SLEEP_SLACK = 32                ; full-res px beyond the rock's own radius
SLP_R0      = 96                ; ...and the radii, 2 * SHAPE_R per size class
SLP_R1      = 64
SLP_R2      = 32
SLP_R3      = 16
SLP_R4      = 8
        .assert SLP_R0 + SLEEP_SLACK = 128, error, "main.s: the biggest rock's margin changed - it was 128 and nothing measured says it should move"

OBJSLP      = $9000             ; NOBJ bytes: frames left asleep, 0 = awake.
                                ;   It lives in the 4 KB that sits BESIDE the
                                ;   pool under the window, and the numbers there
                                ;   are two different things: BGDATA's labels
                                ;   start at $919D and are cartridge ROM in bank
                                ;   1, read with CART_EN SET, while this is the
                                ;   RAM underneath, read with it CLEAR. They do
                                ;   not overlap either way - see cart.cfg.
FREEL       = $7700             ; NOBJ bytes: the FREE SLOT STACK. Which slots are
                                ;   not carrying a rock, most recently freed on
                                ;   top - see rock_alloc / rock_free. Without it
                                ;   a split would have to scan the field for a
                                ;   hole, and it is the one thing in this program
                                ;   that has to happen inside a frame where
                                ;   something else has just been destroyed.
OBJHP       = $7200             ; NOBJ bytes: hit points left, from ROCK_HP by
                                ;   size class (objects.s). Kept for EVERY rock,
                                ;   on camera or not - see the note on ROCK_HP.
                                ;   $7000-$71FF is thrust.s's block and shots.s's
BODY_SPIDER = 5                 ; the BODY CLASS of a drifting spider's
                                ;   CARRIER (foes.s spider_carrier): an object
                                ;   in this pool that the physics moves, spins
                                ;   and bounces like a rock, and that nothing
                                ;   else treats as one. 0..4 are the rock size
                                ;   classes; physics.s's header kept 5 up for
                                ;   exactly this. It is past the end of every
                                ;   per-SIZE table - ROCK_HP, RKLIVE, the shape
                                ;   tables - which is why the few paths that
                                ;   would read one stop on it by name
SHP_DEAD    = $FF               ; the OBJSHP a destroyed rock is stamped with.
                                ;   It is not a class, and it does not have to
                                ;   be tested for anywhere: the rock is unlinked
                                ;   from the sector grid, which is the only way
                                ;   the frame reaches an object, and the radar's
                                ;   flat scan - the one walk that goes by slot -
                                ;   rejects it through the class window it was
                                ;   already applying. See shots.s rock_kill.
; $6800-$6FFF belongs to radar.s - six DOT_PIXELS pages, its own scalars and
; the enemy table - and $F0/$F1 to its one zero-page pointer. Declared there,
; beside the code that reads them, exactly as physics.s declares its own. It
; sits that high because RAM from $2000 up is where cart.cfg RUNS the program.
OBJANG      = $6000             ; NOBJ bytes: its spin angle, brad (integer part)
OBJANGF     = $6100             ; ...and the fraction, so a spin can be far slower
                                ;   than one brad a frame
SHIPHP      = $6241             ; the ship's hit points, starts at HP_MAX
                                ;   (game_start) - RAM_DMG a ram, FSH_DMG a
                                ;   UFO's bullet (physics.s ship_hurt),
                                ;   0 = broken apart (ship_die)
SHIPINV     = $6FC2             ; frames of post-respawn INVULNERABILITY left,
                                ;   0 = the hull pays for hits again. It is
                                ;   NOT intangibility: the ship still rams,
                                ;   bounces and rings (ship_hurt keeps the
                                ;   klang and drops only the hit point) -
                                ;   flying THROUGH a rock you can see the far
                                ;   side of reads as a bug, not as mercy.
                                ;   Bit 3 of the counter is the blink phase,
                                ;   4 frames shown / 4 hidden - see ship_hidden
SHIPGONE    = $6FC3             ; 1 from the frame the LAST life is lost until
                                ;   the next game_start. The ship is not drawn,
                                ;   not flown and not collided against, and the
                                ;   stick it would have read is masked to zero
                                ;   (input.s JOYIN) so nothing downstream -
                                ;   flames, nozzle puffs, the gun - has to test
                                ;   for it separately
JOYIN       = $6FC4             ; THE STICK AS THE GAME SEES IT: JOY1 / _PRESS /
JOYINP      = $6FC5             ;   _PREV, or all three zero while SHIPGONE.
JOYINV      = $6FC6             ;   do_input publishes them at the top of the
                                ;   frame and input.s, thrust.s and shots.s read
                                ;   these and never the hardware bytes, so "a
                                ;   dead ship does not turn, throttle, boost,
                                ;   teleport, puff or shoot" is ONE test in ONE
                                ;   place rather than six scattered guards.
                                ;   gameover.s's state_tick still reads the RAW
                                ;   JOY1_PRESS - the one control that has to
                                ;   work when there is no ship is the one that
                                ;   starts a new game
TPWIN       = $6FC7             ; do_input's FIRE2 click gesture: frames left in
                                ;   the double-click window after a FIRST press,
                                ;   0 = idle. Hitting zero with no second press
                                ;   is a confirmed single click.
TPLOCK      = $6FC8             ; ...frames left swallowing FIRE2 after a
                                ;   teleport just fired, so a triple click's
                                ;   third edge cannot land as a fresh single
                                ;   click the instant after teleporting
        .assert SHIPINV > OVSUB && TPLOCK < FLWDIR, error, "main.s: the death/state block no longer fits between gameover.s's bytes and thrust.s's"
                                ; THESE FIVE LIVE AT $6FC2, NOT DOWN HERE WITH
                                ; SHIPHP, and the assert above is why. $6240-$625D
                                ; LOOKS free from this page - the names around
                                ; SHIPHP stop at $6247 - but physics.s's COL_UX/UY
                                ; and this file's own CULRL/CULRH further up both
                                ; claim bytes in it, and hand-placed equates in
                                ; four files do not collide loudly: the first cut
                                ; of this block sat on all four, the cull window
                                ; and the collision normal came out as the
                                ; joystick, and the only symptom was a 220-frame
                                ; preview whose score came out different. They sit
                                ; with debris.s and gameover.s instead, at the top
                                ; of the one genuinely empty stretch left below
                                ; thrust.s ($6F50-$6FFF), and the assert nails
                                ; both ends of it.
KNBXL       = $6242             ; the KNOCKBACK: a decaying velocity added on
KNBXH       = $6243             ;   top of the throttle-computed VELX/VELY every
KNBYL       = $6244             ;   frame (ship.s knb_tick, in HIDATA) - not
KNBYH       = $6245             ;   written INTO VELX/VELY directly, because
                                ;   those are rebuilt from SPD/HEAD from zero
                                ;   every frame and would erase it (physics.md
                                ;   4.6). Signed 16-bit, same 8.8 scale as a
                                ;   rock's OBJVXL/OBJVXH.
BGFLASH     = $6246             ; the explosion flash's two-frame state machine
                                ;   (sfx.s): 0 idle, 1 turn BG_REG on, 2 turn
                                ;   it off. Armed by rock_destroy, run by
                                ;   bgflash_tick at the top of the frame
; sfx.s's own block. The PSG has ONE noise voice and three things that want it
; - the explosion, the thruster puffs and the boost hiss - so the game keeps
; its own record of who holds it, and thrust_sfx keeps last frame's nozzle
; wants so it can puff on the EDGE rather than every frame the key is down.
PSST_WT     = $625E             ; last frame's turn want (thrust.s FLWDIR)
PSST_WA     = $625F             ; ...the throttle's (JOY_UP)
PSST_WB     = $6260             ; ...and the brake's (thrust.s FLBW)
VPRI        = $6263             ; VOICE_N bytes: the priority of whatever now
VLEN        = $6267             ;   owns each voice, and the frames it has left
                                ;   (0 = that voice is free). Four claims, not
                                ;   the one the noise voice used to have alone -
                                ;   the ship's death put a long effect on a tone
                                ;   voice that a ram was cutting to pieces. See
                                ;   sfx.s's PRI_ block
SHIPKILL_PEND = $6247           ; a rock's slot ($FF = none) that reached 0 HP
                                ;   from a ship collision, held until do_objects'
                                ;   grid walk is over - rock_destroy relinks the
                                ;   sector grid (rock_split reuses the parent's
                                ;   OWN slot for a child - shots.s's own note on
                                ;   it), and do_collide is still walking that
                                ;   grid when ship_respond would otherwise want
                                ;   to call it. See ship_kill_pending (physics.s)
PBUF        = $6280             ; the POLYGON argument block: 7 header bytes and
                                ;   then 2*AVN of shape - 31 at the largest
                                ;   rock, 35 for the ship's 14 vertices - and
                                ;   emit_ship's block too now, the two never
                                ;   being live at once. $6200-$627F and
                                ;   $62A0-$62BF used to hold the transformed
                                ;   outline and its outcodes, and then
                                ;   emit_ship's own per-vertex scratch; the GPU
                                ;   owns the whole ship outline now too, so
                                ;   those bytes came back as well.
ROTHEAD     = $62CE             ; the heading the ROT tables were built for
VISN        = $62CF             ; entries in the visible list this frame
VISI        = $62D0             ; ...and the draw loop's cursor into it
SPL         = $62C6             ; span_test's own scratch
SPH         = $62C7
SPLIM       = $62C8
SPLOL       = $62C9
SPLOH       = $62CA
SPHIL       = $62CB
SPHIH       = $62CC

; BUILD_ROT — fill a 256-byte table with signed(i) * coef / 128.
; -----------------------------------------------------------------------------
; The positive half is a running 16-bit sum: add the coefficient, store the top
; nine bits. That is exact — no rounding drift accumulates over 128 entries —
; and the negative half is just the mirror. This is what buys the star loop its
; multiply-free inner body: four table lookups and two adds per star.
; -----------------------------------------------------------------------------
.macro  BUILD_ROT tblI, tblF, coef, sgn
        .local  pos, neg
        stz     ACCL
        stz     ACCH
        ldx     #$00
pos:    lda     ACCL                    ; the entry is acc/128, i.e. acc<<1 read
        asl     a                       ;   as 8.8 - so the fraction is free, it
        sta     tblF,x                  ;   is the byte we used to throw away
        lda     ACCH
        rol     a
        sta     tblI,x
        clc
        lda     ACCL
        adc     coef
        sta     ACCL
        lda     ACCH
        adc     sgn
        sta     ACCH
        inx
        cpx     #128
        bne     pos
        stz     tblF+128                ; index 128 IS -128, so this entry is
        sec                             ;   exactly -coef, with no fraction
        lda     #$00
        sbc     coef
        sta     tblI+128
        ldx     #127                    ; mirror: tbl[256-k] = -tbl[k], negated
        ldy     #129                    ;   as the 16-bit value it now is
neg:    sec
        lda     #$00
        sbc     tblF,x
        sta     tblF,y
        lda     #$00
        sbc     tblI,x
        sta     tblI,y
        iny
        dex
        bne     neg
.endmacro

; -----------------------------------------------------------------------------
; RPROD — one product of the view transform, straight out of the ROT tables.
; -----------------------------------------------------------------------------
;     (srcL, srcH) signed 16 world units  x  coef/128  ->  T0/T1, signed 16
;
; The tables the starfield already builds are `ROT[i] = signed(i)*coef/128`, in
; 8.8 and EXACT. They are linear, so they work on a 16-bit operand too:
;
;     delta = hi*256 + lo    ->    delta*coef/128 = 256*ROT[hi] + ROT[lo]
;
; and `256 * ROT[hi]` needs no shifting at all — multiplying an 8.8 by 256 moves
; the fraction byte into the integer, so the two table bytes ARE the 16-bit
; value, fraction byte low. The only care needed is that the table reads its
; index as SIGNED while `lo` is the unsigned low byte of the delta: for lo >= 128
; the table returns (lo-256)*coef/128, so the missing 256 is borrowed from the
; high index instead. `hi+1` cannot overflow because this only ever runs on a
; delta that has already passed in_range.
;
; ~65 cycles against smul_core's ~300, and more accurate: nothing is truncated
; on the way through, and the low entry's fraction byte rounds the result.
; Clobbers A, X, Y.
; -----------------------------------------------------------------------------
.macro  RPROD tblI, tblF, srcL, srcH
        .local  nohi, pos, norm, done
        ldx     srcL
        ldy     srcH
        cpx     #$80                    ; lo >= 128: the table will read it as
        bcc     nohi                    ;   negative, so borrow the 256 back
        iny
nohi:   lda     tblF,y                  ; 256 * ROT[hi], as one 16-bit value
        sta     T0
        lda     tblI,y
        sta     T1
        lda     tblI,x                  ; + ROT[lo], sign-extended
        bpl     pos
        dec     T1
pos:    clc
        adc     T0
        sta     T0
        bcc     norm
        inc     T1
norm:   lda     tblF,x                  ; ...and rounded by its own fraction
        cmp     #$80
        bcc     done
        inc     T0
        bne     done
        inc     T1
done:
.endmacro

        .segment "CODE"

; =============================================================================
; cart_init — called ONCE by the boot ROM, before interrupts are enabled.
; =============================================================================
; No GPU calls here: init runs outside the gpu_begin/gpu_end pair, so anything
; drawn would land in no frame at all.
; =============================================================================
cart_init:
        jsr     win_off                 ; the object pool lives under the window
                                        ;   now (window.s), and load_level does
                                        ;   not merely FILL it - init_cells walks
                                        ;   it back to build the sector grid, and
                                        ;   rock_alloc reads the free stack. So
                                        ;   the whole of init is bracketed, not
                                        ;   just the writes. Nothing in here
                                        ;   reads the cartridge: the four
                                        ;   cart_loads are bootstrap.s's and are
                                        ;   long finished by the time this runs.
        jsr     power_on                ; the session's one-time state and the
                                        ;   first game_start: the LOADER, run in
                                        ;   the cartridge window (loader.s,
                                        ;   ld_power_on below). FIELD (CODE5/
                                        ;   CODE6) is resident by now - bootstrap.s
                                        ;   loads it at boot - for what it calls
        jsr     win_on                  ; ...and the window is a cartridge again
                                        ;   before init can return - the OS jumps
                                        ;   to boot_frame THROUGH it (window.s)
                                        ; (SCREEN is loaded by ld_power_on, at
                                        ;   its end, untimed - overlay.s)
        jsr     scr_boot                ; ...and power-on is the intro, not the
                                        ;   flight (screens.s, resident now)
        jsr     spr_arm                 ; ...and every sprite the game has goes
                                        ;   to the GPU in bulk, from the first
                                        ;   frames on (sprites.s)
                                        ; (No song here any more: the intro
                                        ;   plays the jingle from the logo's
                                        ;   reveal, the title starts the song -
                                        ;   screens.s, music.s)
.if HUD_ON
        jmp     init_strings            ; ...and the tuning readout's RAM copies
.else                                   ;   last, since it is the only thing that
        rts                             ;   patches a string in place
.endif


; -----------------------------------------------------------------------------
; ld_power_on - cart_init's own work, in the loader (loader.s): what a SESSION
; does once - the tables, the two backdrop layers, the seed, the settled
; flight-model dials - and then the first game. Everything a NEW GAME resets -
; the ship, the field, the HUD - is game_start (gameover.s), because FIRE on the
; game-over screen has to do exactly the same thing and a second copy of this
; list would drift from the first the day either changed.
; -----------------------------------------------------------------------------
        .pushseg
        .segment "LDCODE"
ld_power_on:
        stz     FRAME
        stz     FRAME+1
        stz     BGDONE
        lda     #3                      ; 2.83 s per revolution - the settled-on
        sta     TURNIX                  ;   default; see design_technical.md 11.15
        lda     #2                      ; the settled-on wind-up; ramp/tscale no
        sta     RAMPIX                  ;   longer change at runtime - see do_input
        lda     #2                      ; the settled-on speed-coupled turn rate,
        sta     TSCALE                  ;   x1.25 at the top tier
        stz     OVC                     ; the background opens CLEAR, so that is
                                        ;   what the banner believes is showing
                                        ;   (GO_BLANK) - see gameover.s
.if LSEL_ON
        stz     BRFNEW                  ; (no sector picture is up)
        stz     LSEL                    ; the sector select offers 1-1 - before
                                        ;   the first game_start below reads it
                                        ;   (KEEP holds the OS demo's bytes)
.endif

        lda     #$A5                    ; any nonzero seed; see prng
        sta     PRNGL
        lda     #$3C
        sta     PRNGH

        jsr     init_qs
        jsr     init_stars
        jsr     init_motes
        jsr     hof_seed                ; the hiscore board - HERE and not in
                                        ;   game_start, which is exactly what
                                        ;   lets it survive a new game
                                        ;   (hiscore.s)

        ; ...and everything a NEW GAME resets - the ship, the field, the HUD -
        ; is game_start (gameover.s), because FIRE on the game-over screen has
        ; to do exactly the same thing and a second copy of this list would
        ; drift from the first the day either changed. What stays above is only
        ; what a SESSION does once: the tables, the two backdrop layers, the
        ; seed, the settled flight-model dials.
        jsr     ld_game_start           ; ...then SCREEN over FIELD: frame 1
        jsr     ovl_load_screen         ;   is SC_INTRO, and cart_init's
        jmp     ovl_flush               ;   scr_boot is SCREEN code - copied
        .popseg                         ;   now, untimed: no frame runs yet

; THE KERNEL (CODE8): cart_frame and frame_body stay resident when the tunnel
; overwrites the run area (open_questions.md H1, the tunnel memory audit).
        .pushseg
        .segment "CODE8"
; =============================================================================
; cart_frame — called once per frame, between gpu_begin and gpu_end.
; =============================================================================
; The sprites' bulk upload drains into whatever PPRAM the frame left unused, so
; it is the LAST thing in every frame - the screens' frames included, which is
; why it wraps the whole of frame_body rather than sitting inside it.
cart_frame:
        jsr     frame_body
        jmp     spr_pump                ; tail

frame_body:
        inc     FRAME
        bne     :+
        inc     FRAME+1
:       jsr     ld_pump                 ; THE STAGED LOAD (overlay.s): a frame
        bcc     :+                      ;   with copying or loader steps to do
        pla                             ;   is the loader's, whole - it closes
        pla                             ;   an empty list and nothing else runs,
        rts                             ;   not even cart_frame's spr_pump: out
                                        ;   of cart_frame from here. The sprite
                                        ;   upload FILLS what PPRAM the frame left
                                        ;   (~2 KB out of the cartridge at boot),
                                        ;   and a loading frame leaves all of it
:       lda     SCR_STATE               ; SC_PLAY (0) needs FIELD resident;
        beq     @field                  ;   anything else needs SCREEN - a
        cmp     #SC_TUNNEL              ; ...except the tunnel, its own tenant
        beq     @tunnel
        lda     overlay_cur             ;   screen (screens.s) takes the whole
        cmp     #OVL_SCREEN             ;   frame either way, so the swap (if
        beq     @go_scr                 ;   any) has to land before it does:
        ldx     #LD_OVLS                ;   QUEUED (overlay.s, through the
        jmp     ld_enter                ;   loader), and the screen runs once
                                        ;   ld_pump has landed it
@go_scr:
        jmp     scr_frame
@tunnel:
        lda     overlay_cur
        cmp     #OVL_TUNNEL
        beq     :+
        ldx     #LD_OVLT                ; (overlay.s) - queued the same way, the
        jmp     ld_enter
:       jmp     tunnel_frame            ;   frame after the field set SC_TUNNEL
@field:
        lda     overlay_cur
        cmp     #OVL_FIELD
        beq     :+
        ldx     #LD_OVLFN               ; SAFETY NET ONLY: set_state_field
        jsr     ld_enter                ;   (overlay.s) is the real entry point
        stz     BGDONE                  ;   and has normally already done both
                                        ;   of these on the SAME frame SCR_STATE
                                        ;   went to 0 - this only fires if
                                        ;   SCR_STATE reached 0 some OTHER way
                                        ;   (preview.py's boot_cart), and copies
                                        ;   on the spot, untimed, so the bench's
                                        ;   frames are the game's as they were
:
        lda     BGDONE                  ; one-shot: wipe the boot screen off the
        bne     :+                      ;   background. The OS replays background
        jsr     API_GPU_CLEARBG         ;   commands on the next frame for us, so
        lda     #$01                    ;   issuing this once is the whole job.
        sta     BGDONE
        jsr     ring_restart            ; ...and the radar's ring goes on top of
                                        ;   the cleared background, one
                                        ;   RECT_BG_RLE command - see radar.s
        jsr     hud_reset               ; ...and the HUD's cached inputs go with
                                        ;   it: the clear took its text off the
                                        ;   background, so every row has to
                                        ;   believe it has changed
:
        ; ---- a frame we failed to deliver: COUNT IT, DO NOT REPAIR IT ------
        ; OVERRUN_FLAG is set by the OS when a VSYNC fired before gpu_end. It is
        ; sticky and the OS never clears it, so a cartridge that reads and clears
        ; it gets per-frame detection - and the count is all this one wants.
        ;
        ; THERE IS NOTHING LEFT TO REPAIR. This used to re-issue CLEAR_BG, because
        ; a late list was published spliced and the GPU ran HUD text as opcodes
        ; into the BACKGROUND layer - the one plane not rebuilt every frame, so
        ; the damage accumulated. The OS sealed that on 2026-08-27; see the note
        ; on AST_BUDGET. A straddling list is never published now.
        ;
        ; And keeping the repair was far worse than the fault. CLEAR_BG is the
        ; most expensive opcode in the instruction set - 9.6 ms, 58% of a GPU
        ; frame (gpu_os.s, op_clear_bg) - and the OS's two-frame auto-replay
        ; charges it AGAIN on the next frame. Neither frame could finish, so the
        ; repair caused the next overrun, which issued another one; replay and new
        ; command then met in a single list, 116% of a frame before a pixel, and
        ; the GPU never got past clearing. One dropped frame became seconds of
        ; black screen with the radar's ring wiped off the background. Measured in
        ; dumps/00256035: GPU 100% util, PC inside clear_vram_bg, both VRAM planes
        ; all-zero, and a command list of eight polygons.
        lda     OVERRUN_FLAG
        beq     :+
        stz     OVERRUN_FLAG
        inc     OVRCNT
:
        jsr     frame_services          ; rumble_tick (the pad, rumble.s - every
                                        ;   frame, the screens' included) and then
                                        ;   sfx_tick: ONE call so CODE gains no
                                        ;   bytes - it is full to the byte
                                        ;   with the trainer in.
                                        ;   sfx_tick is the sound layer's own frame: age the
                                        ;   noise voice's claim, then the
                                        ;   explosion flash - one VIDEO_REG
                                        ;   byte, FIRST in the frame so it lands
                                        ;   high on the command list. Emits
                                        ;   nothing at all while idle (sfx.s)
        jsr     ring_frame              ; the radar's furniture, one
                                        ;   RECT_BG_RLE command, retried until
                                        ;   it lands. FIRST in the frame for the
                                        ;   same reason ring_frame is: dropped
                                        ;   for want of PPRAM leaves a permanent
                                        ;   hole, not a one-frame blink
        jsr     bgtext_tick             ; the shared background-text window ages
                                        ;   BEFORE any emitter looks at it
        jsr     hud_tick                ; ...and the HUD is the only emitter, on
                                        ;   a 6-frame stagger: one row of text
                                        ;   every two frames at most, never two
                                        ;   inside the OS's replay window. EARLY
                                        ;   in the frame for ring_frame's reason
                                        ;   - a dropped background command costs
                                        ;   far more than one frame (hud_game.s)
        ; ---- THE WINDOW BECOMES RAM HERE ------------------------------------
        ; Everything from here to emit_stars reads the object pool, and the pool
        ; is moving into $8000-$8FFF - the RAM under the cartridge window (see
        ; window.s). ring_frame and hud_tick are ABOVE this line because they
        ; are the frame's cartridge readers; do_explosions is the other, and it
        ; gets the window handed back for its own borrow, below.
        jsr     win_off
        jsr     state_tick              ; the two states, and the line between
                                        ;   them (gameover.s): the respawn blink
                                        ;   ages, the wreck drifts, and FIRE on
                                        ;   a game over starts a new one. FIRST
                                        ;   in the bracket for two reasons - the
                                        ;   blink counter has to age before
                                        ;   anything reads its phase, and a
                                        ;   restart walks the object pool, which
                                        ;   is what the bracket is for
        jsr     do_input
.if TRAINER
        jsr     trainer_tick            ; TEMPORARY - the second pad's cheats
.endif
        jsr     do_camera               ; cos/sin, then the two rotation tables
        jsr     do_ship                 ; velocity from tier + heading, integrate
        jsr     shake_tick              ; publish this frame's SHAKEX/SHAKEY -
                                         ;   BEFORE anything that folds them in
        jsr     do_objects              ; move and spin the rocks, transform them
        jsr     emit_asteroids          ; ...which also registers their occluder
                                        ;   discs, which do_stars needs: it is the
                                        ;   one pass that has to run after them
        jsr     ship_kill_pending        ; a rock a ship collision took to 0 HP
                                        ;   this frame (physics.s ship_respond)
                                        ;   waits until here for the same reason
                                        ;   do_shots itself waits - see its note,
                                        ;   just below
        jsr     do_shots                ; the gun: fire, fly, hit, draw. AFTER
                                        ;   emit_asteroids, because it hits
                                        ;   against the visible list that pass
                                        ;   has just finished reading and kills
                                        ;   rocks out of the sector grid, which
                                        ;   nothing may be standing on - see
                                        ;   shots.s rock_kill
        jsr     do_foes                 ; the UFOs: think, fly, fire, get hit,
                                        ;   draw (foes.s). AFTER do_shots for
                                        ;   that pass's two reasons - the
                                        ;   player's bullets are on the screen
                                        ;   now, and nothing is standing on a
                                        ;   cell list when a UFO's bullet
                                        ;   breaks a rock - and inside the
                                        ;   bracket, because their state lives
                                        ;   under the window too
        jsr     klx_tick                ; the discovery klaxon's next cycle (sfx.s)
        jsr     rsv_tick                ; ...and, while few are alive, one more
                                        ;   wakes out of the reserve (ghosts.s)
        jsr     win_on                  ; do_explosions reads EXPL_OFF straight
        jsr     do_explosions           ;   out of the COLD bank, so it needs a
        jsr     win_off                 ;   cartridge to read - and it touches
                                        ;   nothing in the object pool, so
                                        ;   handing the window over for the
                                        ;   length of it costs nothing. It would
                                        ;   in fact compose without this pair -
                                        ;   it saves and restores CART_BANK_MIR
                                        ;   itself - but a pass that needs the
                                        ;   cartridge should SAY so rather than
                                        ;   lean on another routine's internals.
                                        ; ...the pixel puffs its hits threw off,
                                        ;   which outlive the bullet that made
                                        ;   them by a few frames
        jsr     WS_FRAME                ; the wall slots' tenant (slots.s): the
                                        ;   freighters and the human base, or the
                                        ;   force field - moved, drawn and, above
                                        ;   all, their discs in: do_stars reads
                                        ;   the list - in frame_tail, below
        jsr     emit_ship
        jsr     do_flames                ; the side thruster flames, riding the
                                        ; screen centre emit_ship just placed
        jsr     cam_arrow               ; the arrow at the edge, for an enemy
                                        ;   the camera could not frame (cam.s)
        jsr     do_gate                 ; the exit gate: is the mission done,
                                        ;   has the ship flown in - then the X,
                                        ;   its arrow and its radar mark
                                        ;   (gate.s). AFTER cam_arrow, whose
                                        ;   edge-arrow code it borrows and
                                        ;   whose blink it takes turns with
        jsr     do_debris               ; ...and, when there is no ship left to
                                        ;   hang them on, the four pieces of it
                                        ;   (debris.s). AFTER do_flames, not
                                        ;   before: that pass is what computes
                                        ;   FLCX/FLCY, the ship's drawn screen
                                        ;   centre with the shake folded in, and
                                        ;   it goes on computing them after the
                                        ;   ship stops being drawn precisely so
                                        ;   this can read them
        jsr     capsule_draw            ; the ejected capsule
                                        ;   (capsule.s), for the same reason -
                                        ;   it is screen-anchored on FLCX/FLCY
                                        ;   too
        jsr     do_satn                 ; Saturnium: the homing motes and the
                                        ;   hull sparks, one DOT_PIXELS. AFTER
                                        ;   do_flames for FLCX/FLCY too
                                        ;   (satn.s)
        jsr     do_emp                  ; the EMP: this frame's kills and its
                                        ;   ring, about FLCX/FLCY too (emp.s)
        jsr     do_shield               ; ...and the shield's circle and clock
                                        ;   (shield.s)
.if HUD_ON
        jsr     do_hud                  ; (the tuning readout: with the radar's
                                        ;   compute in frame_tail it reads last
                                        ;   frame's contact count)
.endif
        jsr     frame_tail              ; THE CHECKPOINT, then the work that may
                                        ;   be cut: the radar's contact lists,
                                        ;   the starfield and the motes. Their
                                        ;   buffers survive the frame, so a cut
                                        ;   re-emits last frame's (fuse.s,
                                        ;   open_questions E12)
        ; The radar goes in ahead of the backdrop and behind everything else.
        ; It is information, not decoration: if the GPU runs out of frame, a
        ; missing contact is a worse loss than a missing star, and a better one
        ; than a missing rock. See open_questions G7 for the priority INSIDE it,
        ; which is CPU1's own business - the GPU can only drop whole commands.
.if DBG_CLASSES
        jsr     dbg_classes             ; TEMPORARY - the class census, top left.
.endif                                  ;   BEFORE emit_radar, because from there
                                        ;   to emit_stars the list is one
                                        ;   contiguous run of DOT_PIXELS that has
                                        ;   to END it: the backdrop is appended
                                        ;   last so that a GPU running out of
                                        ;   frame drops the starfield rather than
                                        ;   the ship. A VTEXT in the middle of
                                        ;   that run breaks the invariant
        jsr     emit_radar

        ; The two decorative layers are appended LAST, and in this order: if the
        ; GPU ever runs out of frame to finish the list, what it drops should be
        ; the backdrop, not the ship or the HUD. Stars second to last, motes
        ; last, because motes are the cheapest thing on screen to lose.
        jsr     win_on                  ; ...and the window is a cartridge again
                                        ;   before anything can leave this
                                        ;   routine: the OS jumps to boot_frame
                                        ;   THROUGH the window next frame
                                        ;   (window.s). The two backdrop layers
                                        ;   read $0900/$0DA0 and want nothing
                                        ;   from the pool, so this is the
                                        ;   earliest the bracket can close.
        jsr     emit_stars
        jmp     emit_motes
        .popseg

; =============================================================================
; The rest of the frame
; =============================================================================
; Everything above is the two entry points and the state they run on; every
; routine they call lives in one of these. They are .include, not separate
; translation units, for the reason they always were: one assembly sees every
; equate above without an import list, and the linker never has to resolve a
; cross-module reference. Reading order, which is also roughly the order a
; frame uses them:

        ; enemies.s comes FIRST, and before the code, because foes.s needs its
        ; animation SCALARS as assembler constants - EN_*_ASH is a .repeat
        ; count, EN_*_AMSK an immediate. The file pushes its own RODATA
        ; segment, so only the constants arrive early; the tables land where
        ; they always did. Its outlines are data like shapes.s's, and it is
        ; listed with them under "Data" below.
        .include "enemies.s"            ; the enemies' outlines, as PARTS, and
                                        ; their frames. See that file and
                                        ; tools/enemy_editor.py

        .include "loader.s"             ; the sector loader: LDCODE, run in the
                                        ;   cartridge window (bank 8), and the
                                        ;   WCALL macro every loader file uses -
                                        ;   so before any of them
        .include "math.s"               ; the quarter-square multiply, the LFSR,
                                        ; and the shifts every transform is
                                        ; built out of. Nothing here knows what
                                        ; a rock or a star is.
        .include "input.s"              ; joystick -> heading, throttle, boost,
                                        ; teleport. The only file that reads a
                                        ; joystick.
        .include "camera.s"             ; the heading's cos/sin, the two rotation
                                        ; tables built from them, and the world
                                        ; -> view transform every object goes
                                        ; through.
        .include "ship.s"               ; the ship's own motion - velocity,
                                        ; integration, the screen slide and the
                                        ; zoom that ride the throttle - and the
                                        ; outline that draws it.
        .include "thrust.s"             ; the four side thruster flames -
                                        ; sprites riding the vector ship. See
                                        ; that file's header.
        .include "objects.s"            ; the field: the level's opening state,
                                        ; the sector grid, the per-frame walk
                                        ; that culls, moves and transforms it,
                                        ; and the outlines it emits.
        .include "physics.s"            ; rock against rock: the sector-grid pair
                                        ; walk, the circle test and the impulse.
                                        ; See that file's header.
        .include "stars.s"              ; the two parallax layers - the 256x256
                                        ; star field and the near motes - which
                                        ; are sampled, not simulated (5.3).
        .include "occlude.s"            ; what the star layers are NOT drawn
                                        ; behind: the ship's box and every
                                        ; rock's disc (5.4).
        .include "hud.s"                ; the text readout. Assembles to nothing
                                        ; while HUD_ON = 0 - see the note on it.

        ; ...and the radar lands in the SECOND bank's code segment, because
        ; with the HUD switched on it is what took bank 0 past 8 KB. Nothing
        ; about it is special - CODE and CODE2 run contiguously in RAM and
        ; every reference between them resolves after the copy - it is simply
        ; where the room is. See cart.cfg and bootstrap.s.
        .segment "HUDCODE"              ; (its own segment, behind CODE2: the
                                        ;   tunnel overwrites the run area's
                                        ;   bottom and calls this - cart.cfg)
        .include "hud_game.s"           ; the SHIPPING HUD - two rows at the
                                        ; bottom, a message bar at the top, all
                                        ; three on the VRAM background where they
                                        ; cost the GPU nothing per frame. Not to
                                        ; be confused with hud.s above, which is
                                        ; the tuning readout and is off.
        .segment "CODE2"
        .include "radar.s"              ; the HUD radar: a second, wider walk of
                                        ; the same sector grid, on high bytes
                                        ; only. See that file's header.
        .include "rumble.s"             ; the pad shakes when the ship is hurt
        .include "gameover.s"           ; the two game states, the banner across
                                        ; the middle of the screen and the
                                        ; new-game entry point cart_init also
                                        ; uses. AFTER hud_game.s: its banner
                                        ; rows are emitters on that file's paint
                                        ; schedule and are asserted against its
                                        ; constants.
        .include "debris.s"             ; ...and what is drawn where the ship
                                        ; was: four runs of SHIP_SHAPE's own
                                        ; ring, drifting apart. See that file.
        .include "shots.s"              ; the gun: six OPEN POLYGON16 bullets,
                                        ; and what a hit takes off a rock. Here
                                        ; rather than in bank 0 for the room,
                                        ; and after radar.s because rock_kill
                                        ; decrements that file's census.
        .include "foes.s"               ; the enemies - the UFO: patrol, chase,
                                        ; keep off the rocks, shoot, and the
                                        ; wreck it leaves. AFTER shots.s, whose
                                        ; bullet test and rock kill it reuses.
        .include "laser.s"              ; the second weapon: a beam from the
                                        ; nose to the top of the screen, and
                                        ; the FIRE2 click that chooses it. Its
                                        ; code is CODE4 (cart.cfg). After
                                        ; foes.s, whose UFO kill it reuses.
        .include "satn.s"               ; Saturnium: the homing pool, the
                                        ; counter and the hull sparks. CODE5.
                                        ; After shots.s, whose puffs it reads.
        .include "pulsar.s"             ; the pulsar: spin, a two-ended laser
                                        ; on its frame 0, the teleport. CODE6,
                                        ; after foes.s and laser.s, whose
                                        ; tunables and hooks it uses.
        .include "emp.s"                ; the EMP: FIRE1+FIRE2, a ring off the
                                        ; ship, every enemy in it dead; and the
                                        ; enemies' death screech. CODE6, after
                                        ; satn.s, whose state it follows
        .include "shield.s"             ; the shield: a quarter of every hit
                                        ; for 30 s, a dotted circle round the
                                        ; hull. CODE2, after emp.s, whose
                                        ; state it follows
        .include "trainer.s"            ; TEMPORARY - TRAINER's test cheats
        .include "cam.s"                ; the camera frames the nearest enemy,
                                        ; and an edge arrow points at one it
                                        ; cannot. CODE4, after laser.s.
        .include "fuse.s"               ; the CPU load fuse: frame_tail's
                                        ; checkpoint and DEGR (E12). CODE4
        .include "hiscore.s"            ; the hiscore table in KEEP, the page
                                        ; of DEMO_RAM a new game never
                                        ; resets. CODE5, after cam.s.
        .include "screens.s"            ; the intro, the title and the line into
                                        ; the game. UICODE (bank 6), run in
                                        ; SCREENRAM - overlay.s swaps it for
                                        ; CODE5/CODE6's FIELDRAM.
        .include "overlay.s"            ; the FIELD/SCREEN swap itself - CODE4,
                                        ; the run area, on purpose: see its
                                        ; header for why it cannot be one of
                                        ; the segments it swaps.
        .include "tunnel.s"             ; the tunnel between sectors: TUNCODE
                                        ; (bank 10), run in TUNRAM - the third
                                        ; tenant of DEMO_RAM (overlay.s)
        .include "gate.s"               ; the exit gate, the mission that opens
                                        ; it, and SECTOR COMPLETED. CODE6, after
                                        ; shield.s (its state follows that
                                        ; file's) and screens.s (SC_SECTOR)
        .include "mission.s"            ; the sector's goals: two tracks of steps, their
                                        ; reminders; what opens the gate (after gate.s,
                                        ; whose MS_* it uses)
        .include "slots.s"              ; the wall slots: the base's code or the
                                        ; force field's, swapped per sector, and
                                        ; the vectors every caller goes through.
                                        ; FIRST in BSFRAME/FFFRAME (the tables)
        .include "base.s"               ; the human base: fifteen squares drawn
                                        ; by a rule, their star-occlusion discs,
                                        ; and the field the ship cannot enter.
                                        ; Slots A/B (base tenant), its state
                                        ; behind gate.s's
        .include "empmine.s"            ; the EMP mine: a static trap that
                                        ; spins up and discharges. CODE7 (UPPER),
                                        ; its state behind base.s's
        .include "freight.s"            ; the freighter: a neutral transport, a
                                        ; base that drifts - its walls are base.s's
        .include "ffield.s"             ; the force field: the slots' other tenant
        .include "ghosts.s"             ; the ghosts, enemies and rocks: the slots'
                                        ;   third tenant, the far zone
        .include "pickup.s"             ; the laser, the shield and the EMP,
                                        ; dropped by a kill and homing like
                                        ; Saturnium. CODE6, its art in SPRART
        .include "capsule.s"            ; the ejected capsule: a ship and its
                                        ; pilot lost - the tunnel's lifepods
                                        ; are the same capsules, caught.
                                        ; CODE6, its art in SPRART, after
                                        ; pickup.s so the art lands behind it
        .include "sprites.s"            ; every sprite's memory map, the
                                        ; definition pages, and the bulk upload
                                        ; that puts them all on the GPU at
                                        ; power-on. AFTER the four files whose
                                        ; art it lays out
        .include "sfx.s"                ; the sound effects and the explosion
                                        ; flash. A HIDATA file end to end - the
                                        ; SFX engine reads the step programs
                                        ; from the frame IRQ, so they have to
                                        ; live in RAM that is always mapped.
        .include "speech.s"             ; the VOICE: the phoneme strings for the
                                        ;   messages that are spoken, in the
                                        ;   message bank beside their text
        .include "music.s"              ; the song, and MUSIC_ON, which takes
                                        ; it and its four banks back out. A
                                        ; PLACEHOLDER - see that file for the
                                        ; measurement it exists to allow.
        .include "window.s"             ; win_off / win_on - borrowing
                                        ; $8000-$9FFF as RAM for the length of
                                        ; a pass. See that file: the rules for
                                        ; what may live there are in it.

; =============================================================================
; Data
; =============================================================================
; The authored files, and THE FLIGHT MODEL'S OWN TABLES - the speed tiers, the
; screen offset, the zoom ladder, the turn rates and the two ramps.
;
; A table generally belongs beside the code that reads it, and the ones that do
; have gone there: how a rock drifts and spins is in objects.s, the HUD's canned
; strings are in hud.s, the ship's sprite pages are in ship.s. These stayed on
; purpose. They are not five tables, they are ONE argument about how the ship
; flies - each is indexed by the same swept throttle position, and changing a
; row of one without looking at the others is how you get a camera that lurches
; or a boost that fires backwards. open_questions B1 and B3 are still open
; against exactly these numbers, so they are kept on one page to be read and
; retuned together.
; =============================================================================
        .segment "SHAPES"

        .include "shapes.s"             ; every vertex table - rocks, ship. See
                                         ; that file's header and tools/shape_editor.py
                                        ; (enemies.s is NOT here - it moved
                                        ; above the code, see the note there)
        .pushseg                        ; ...and every level's opening state. See
        .include "levels.s"             ; that file's header and
        .popseg                         ; tools/level_editor.py. It puts its
                                        ; tables in LEVELS - a cartridge bank of
                                        ; their own, read through the window, no
                                        ; RAM - and its two window helpers in
                                        ; CODE6. It was CODE6 and RODATA before:
                                        ; UPPER ran out when the exit gate
                                        ; (gate.s) joined enemies.s's tables,
                                        ; and DEMO_RAM would have run out at
                                        ; the third sector. Nothing reads a level
                                        ; but load_level, load_foes, gate.s and
                                        ; base.s, once a sector
        .include "radar_bg.s"           ; the radar's ring and ship icon as a
                                        ; background bitmap - GENERATED from
                                        ; assets/png/radar100.png by
                                        ; tools/bggen.py. See radar.s.

; The ceiling on the array itself. That every level FITS in it is asserted from
; levels.s, per level, off sums the assembler makes out of that file's own
; constants - so a count edited there by hand is checked too.
; An object id is a BYTE, and $FF is the sector grid's end-of-list marker, so
; 255 slots is the ceiling the whole design sits under - not a RAM limit.
        .assert NOBJ <= 255, error, "$FF is CELLHD's empty marker, so id 255 cannot exist"

; Speed tiers, signed 8.8 world units per frame. A world unit is 1/16 of a
; full-res pixel and the frame is 60.317 Hz, so one unit per frame is 3.77 px/s
; and the tiers below come out as exact round numbers of pixels per second -
; which is the whole reason the speed is 8.8 and not a byte.
TIER_N      = 11                ; rows in TIER_SPD/SHOFF/ZOOM_RZ/CAMX_TIER the
                                ;   throttle can reach, 0..10 - it used to be
                                ;   the count the player picked from directly;
                                ;   now it is just how finely those tables are
                                ;   authored, and the throttle sweeps them
TIER_ZERO   = 3
TIER_BOOST  = 11                ; ...and the one only the boost can reach
BOOST_FRAMES = 90               ; 1.5 s at 60.317 Hz

; THRTL is a position in the same units as TIER*128 - see do_input - so
; THRTL_MAX has to land exactly on TIER_N-1's row or the top tier could never
; be reached exactly (THFRAC would never settle at 0). THRTL_ACCEL is a first
; cut (TBM): full range in THRTL_MAX/THRTL_ACCEL frames, ~1.3 s at 60.317 Hz -
; the number to retune once this is actually being flown.
THRTL_MAX   = (TIER_N-1)*128
THRTL_ACCEL = 16
THRTL_REST  = TIER_ZERO*128     ; ...and the position that means a standstill.
                                ;   A collision walks THRTL toward this and is
                                ;   not allowed past it (physics.s
                                ;   throttle_hit): a hit can stop the ship
                                ;   dead, it cannot put it into reverse.

; THE TELEPORT lands the ship on a FIXED screen point, and that one decision is
; what makes it cheap. The ship sits at FBCX + SHOFF, so a fixed landing point
; means a fixed SHOFF afterwards - and since SHOFF is a signed byte, the landing
; point only has to satisfy L >= 72 for the whole thing to fit the representation
; the cartridge already has. No 16-bit camera offset, and - because the ship
; never leaves the screen - no clipping of a ship whose LINE16 coordinates the
; GPU would not have validated.
;
; TP_OFF 120 lands it 80 px from the leading edge: 8 units of margin in the byte
; and 66 px of clearance for the nose at 1:1.
;
; The jump length falls out of the geometry rather than being authored: it is
; (SHOFF - landing), so +350 jumps 246 px and a standstill jumps 160. Faster
; means further, which is what you want from an escape move, and no code decides
; it. Reverse mirrors: the ship rides ABOVE centre backing up, so it lands low
; and the jump goes backwards along the heading.
TP_OFF      = 120               ; |SHOFF| the ship lands on, sign by direction

; FIRE2 is double-click-to-teleport now: a single click changes the weapon
; (laser.s wpn_toggle - the gun and the laser, in turn), and do_input tells the
; two apart by whether a second press lands inside TPCLICK_FRAMES of the first -
; which is also why a weapon change lands TPCLICK_FRAMES after its click. TPLOCK_FRAMES then swallows
; FIRE2 for a stretch after the teleport fires, so an eager triple click's
; third edge cannot register as the very next single click. Both TBM - picked
; to feel like an ordinary double-click, not measured against anyone's thumb.
TPCLICK_FRAMES = 18             ; ~300 ms at 60.317 Hz
TPLOCK_FRAMES  = 15             ; ~250 ms
TIER_SPD:
        .word   $D836, $E579, $F2BD, $0000, $0D43, $1A87
        .word   $27CA, $350E, $4251, $4F94, $5CD8
        .word   $5CD8                   ; TIER_BOOST: 350 authored, doubled by
                                        ;   TIER_SHL to 700 px/s
;
; 480 and not 500, and the 4% is not a rounding preference. SPD is signed 8.8
; world units per frame; a unit is 1/16 px at 60.317 Hz, so one unit a frame is
; 3.7698 px/s and $7FFF - the largest value the type holds - is 482.5 px/s.
; 500 px/s is 132.6 units a frame, which is $8499: a NEGATIVE number in signed
; 8.8. Typing 500 into this table does not give a slower boost, it fires the ship
; backwards at ~490 px/s. Above 482.5 the speed has to become 16.8, which widens
; smul16q7 by one partial product - twice a frame, not once per object - and
; makes the position add cheaper, because a 16.8 velocity needs no sign extension
; into the 24-bit accumulator.
;
; The cull does not constrain this. The boost only starts from the top tier and
; does not touch the zoom, so RZ stays 64, where the gap between the coarse
; window and the precise cull is 256 units. Ship 127 + rock 13 = 140. 1.8x.

; How far down the screen the ship sits at each tier, in full-res pixels.
; Forward pushes it down so the player sees further ahead; reverse lifts it for
; the same reason. SHOFF_LAG is the ease: the offset closes 1/(2^LAG) of the
; remaining gap each frame.
;
; The table has to be MONOTONIC. It is a screen position swept by the throttle,
; so a row that dips below its predecessor means the ship slides BACKWARDS as
; the player speeds up - which reads as the ship being shoved, not as the
; camera looking ahead. Both ends have been re-spaced for that reason as the
; two anchors moved: 70 at rest and 0 at full reverse are the authored
; decisions, and the eight rows between them are just an even ramp to each.
;
; At REST it is 70 px below centre, not on it - 35% of the screen's half-height.
; Dead centre gives the same amount of screen ahead and behind, and the thing
; ahead is the thing you are flying into. 40 was the first cut; 70 is being
; flown against it (B3).
;
; At FULL REVERSE it is now dead centre rather than 40 px above it. Backing up
; is the one time the player has no idea what is behind them and every reason
; to want the view even, so the lift the first cut gave it is gone: reverse
; walks the ship from 70 back to 0 and stops there.
;
; The forward end is squashed to fit, and the ceiling is not aesthetic: SHOFFH is
; the high byte of a SIGNED 8.8 offset and is read as a signed byte everywhere,
; so 127 is the wall. The first cut of this table ran to 140 and the offset wrapped
; to -127 mid-flight - the ship shot to the top of the screen and took the star
; camera point with it. Squashing costs little now that the ZOOM provides most of
; the look-ahead the slide used to.
SHOFF_LAG   = 5                 ; 1/32 of the gap a frame, ~1.6 s to cross the
                                ;   table. 4 was the first cut and closed in
                                ;   0.8 s - FASTER than the throttle's own
                                ;   1.33 s sweep, so the ship arrived at each
                                ;   tier's mark before the player had finished
                                ;   asking for it and the slide read as a
                                ;   snap. At 5 it trails the throttle, which is
                                ;   the whole point of easing it at all. (TBM)
ZOOM_LAG    = 4                 ; the camera pull-back, which used to BE
                                ;   SHOFF_LAG and is now its own number. The
                                ;   note in do_ship - "both exist so the player
                                ;   is looking at where they are going, so they
                                ;   must move together" - is right about the
                                ;   gesture and wrong about the constant: flown,
                                ;   the zoom is what sells the speed and wants
                                ;   to stay responsive, while the SLIDE at the
                                ;   same rate outruns the throttle and snaps.
                                ;   They are one gesture at two scales, so they
                                ;   get two rates. Do not fold these back
                                ;   together without flying it.
                                ;
                                ;   preview.py also holds this end: the zoom
                                ;   ease has to LAND inside the 220-frame
                                ;   script ("the zoom settles on its target
                                ;   instead of creeping" - a creeping
                                ;   reciprocal rebuilds a 512-byte table every
                                ;   frame, finding 13). At 5 it was still
                                ;   closing when the script ran out.

; The camera leans INTO a turn, which slides the ship across the screen. Target
; cross-offset = turn velocity * CAMX_GAIN, eased with CAMX_LAG the same way the
; along-axis offset is eased. The turn velocity is 8.8 brad per frame and tops
; out near 3.0 - and is clamped to exactly that before the shift, so the speed
; coupling cannot push it past what the arithmetic holds. Shift 5 and the per-tier
; Q0.7 gain in CAMX_TIER put the target at +/-80 full-res px at full lean and top
; speed. The first cut was a quarter of that and read as almost nothing; the
; second was half; and all three leaned just as hard standing still, which is
; where it looked wrong - see CAMX_TIER. Flip the SIGN of CAMX_GAIN if it leans the
; wrong way - that is the only thing about it that is a guess.
;
; The pivot of the world rotation is the SHIP, not the screen centre (4.2), so
; moving the ship across the screen moves the pivot with it. CULL_R has always
; carried that term for the along axis - "200 half-height + 126 ship offset + 96
; rock radius" - and this adds the same term to the cross axis: 150 + 80 + 96 =
; 326 instead of 246, so the worst-case reach goes from 483 to 534 px. Both cull
; tables are regenerated from that number, and this is the real price of leaning
; harder: a 4.7% bigger CULL_R is 9.6% more area through the precise cull.
;
; The star and mote layers get it too, and the first cut of the lean did not -
; which was wrong and looked it. Those layers are drawn about a screen centre,
; and the ALONG axis is compensated by moving the sample point (the camera sits
; SHOFF ahead of the ship, so the ship's screen offset cancels and the pivot
; lands on the ship). Nothing did that for the cross axis, so the backdrop kept
; turning about the centre of the screen while the ship slid 80 px off it: the
; stars swept sideways past a ship that was supposed to be the still point, and
; the turn read as a strafe. Both layers now draw about SHCY, the ship's own
; half-res cross position, exactly as the ship's occluder box already did.
;
; It is a whole-pixel shift of the whole field, not a sub-unit-registered one -
; and that is consistent, not a shortcut: TRAVI moves the field in whole pixels
; along the other axis for the same reason. Only the OBJECTS need the sub-unit
; treatment (SHOFXQ, folded in before asr4r rounds), because they are drawn at
; full-res and each rounds independently. See findings 6, 12 and 15.
CAMX_CLAMP  = 768               ; ...and the turn velocity it saturates at, 8.8
                                ;   brad per frame, i.e. 3.0
CAMX_LAG    = 5                 ; the ease closes 1/(2^LAG) of the gap a frame
; How many times each tier's velocity is doubled after the direction product.
; Everything the player can select is authored at face value; only the boost is
; multiplied. See vel_shl for why the multiplier is here and not in TIER_SPD.
TIER_SHL:
        .byte   0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
        .byte   1                       ; TIER_BOOST: 350 -> 700 px/s

; How hard the camera leans into a turn, Q0.7, per tier. The lean exists to say
; "the camera is not keeping up with this ship", and that sentence has no meaning
; at a standstill: a pivot the ship is sitting still on has nothing to lag behind.
; So the gain tracks |speed|, zero at TIER_ZERO and 107 at either end of the
; range. Reverse leans too - the camera lags whichever way you are going.
;
; The boost is held at 107 rather than scaled to its 2x speed on purpose: the
; lean is what sets CULL_R's cross-axis term, and a harder one there would mean
; regenerating both cull tables for a case that lasts 90 frames.
;              -150 -100  -50    0  +50 +100 +150 +200 +250 +300 +350
CAMX_TIER:
        .byte    46,  31,  15,   0,  15,  31,  46,  61,  76,  92, 107
        .byte   107                     ; TIER_BOOST

SHIP_OFF:
        .byte      0,   23, 47, 70, 78, 86, 94, 102, 110, 118, 126
        .byte   126                     ; TIER_BOOST: the top tier's, unchanged -
                                        ;   the boost must not move the ship. It
                                        ;   also COULD not: 127 is the ceiling on
                                        ;   a signed byte and 126 is where the top
                                        ;   tier already sits. See finding 28.

; Turn rates in brad per frame (256 brad = one revolution) and the resulting
; milliseconds per revolution. Rate 8 is the "1/32 of a turn per frame" idea:
; half a second for a full revolution, which is why it sits at the far end of
; the list rather than in the middle of it.
; Turn rates, 8.8 brad per frame, and the milliseconds per revolution each one
; gives. Flying the first version showed rates 1, 2 and 3 brad/frame were the
; usable band and that whole-brad steps inside it were far too coarse - hence the
; fractional heading and the quarter-brad ladder here.
TURN_N      = 8
TURN_RATE:  .word   $00C0, $0100, $0140, $0180, $01C0, $0200, $0280, $0300
;                    0.75   1.00   1.25   1.50   1.75   2.00   2.50   3.00

; =============================================================================
; Zoom
; =============================================================================
; The camera pulls BACK as the ship speeds up, and never pushes in past 1:1, so
; the scale is always <= 1. It is carried as its RECIPROCAL in Q0.7 - "how many
; screen pixels per reference pixel, times 128" - because that turns every use
; of it into a multiply and never a divide:
;
;   128 = 1:1, 64 = twice as far out, 43 would be three times
;
; Per tier, and eased toward it on the same curve as the ship's screen offset,
; because they are one gesture: the camera pulls back AND the ship slides down,
; both so the player is looking at where they are going (design_technical 4.4).
;
; Reverse and rest stay at 1:1 - going backwards you want to see what you are
; backing into, not a wider view of it. This is the whole zoom curve and it is
; meant to be flown and re-tuned; making the ramp start later, or making it a
; step, is an edit to this one line.
;              -150  -100   -50     0   +50  +100  +150  +200  +250  +300  +350
ZOOM_RZ:
        .byte   128,  128,  128,  128,  128,  123,  112,   99,   87,   76,   64
        .byte    64                     ; TIER_BOOST: the top tier's, unchanged
;              1:1                            ...                        2x out
;   rung k:      0     0     0     0     0     2     6    12    18    24    32
;
; Every value is a RUNG of ZQ_LADDER, and the shape is "start later, end harder".
; +50 stays at 1:1 - at fifty pixels a second a wider view buys nothing and costs
; a table rebuild. From +100 the steps grow 2, 4, 6, 6, 6, 8 rungs (32-rung
; ladder; see below), so the world opens up fastest exactly where the look-ahead
; is worth most. The old curve was a first cut: it started widening at +50 and
; its steps were 6, 8, 9, 9, 10, 11 reciprocal counts, which is nearly linear
; and put the biggest proportional change at the bottom of the range where it
; reads least.
;
; The whole ramp crosses 32 rungs, so a full acceleration rebuilds the ZS table
; at most 32 times. Un-quantised the same ramp crosses all 64 integer values of
; the reciprocal, at ~10,000 cycles each.

; -----------------------------------------------------------------------------
; ZQ_LADDER / ZQ_SNAP — the zoom is quantised, and the rungs are GEOMETRIC.
; -----------------------------------------------------------------------------
; Two reasons, and they are independent.
;
; CYCLES. The ZS scale table is rebuilt whenever the reciprocal's integer part
; moves - ~10,000 cycles - and the ease walks the reciprocal one count at a time,
; so the un-quantised ramp pays that on nearly every frame it is accelerating.
; Which is the same stretch of frames on which the zoom is multiplying the number
; of rocks in view. Snapping the eased value to 32 rungs an octave cuts that by
; 2x for a 2.2% step in RZ - not "in scale": a rock's own on-screen size reads
; ZEASH, the smooth ease, not this rung (see PBUF+5 in objects.s, one_asteroid).
; What this table actually gates is ZOOM_RZ's position table (ZS, zoom_ma) and
; the cull window, so the visible defect a coarser rung buys is objects' SCREEN
; POSITION stepping as the rung crosses, not their size - worse the further an
; object sits from the ship, which is why big, distant rocks show it first.
; 32 rungs was chosen by doubling the previous 17-rung ladder (halving the RZ
; step from 4.4% to 2.2%); re-tune by ear from madsim, and check the ZS rebuild
; frequency with the F3 meter against an accelerate+turn frame before trusting
; a further increase - see the CYCLES accounting above.
;
; SPRITES used to be a second reason for GEOMETRIC (not evenly-spaced) rungs,
; and no longer applies: rocks stay vector polygons at every on-screen size,
; permanently (design_technical.md 11.9 / 5.1) - there is no rock sprite atlas
; for a geometric rung to line up with any more. Geometric spacing here is kept
; anyway, on its own merits: it holds the percentage step (and so the position
; error) constant across the whole RZ range, where an evenly-spaced ladder would
; make the top of the range (near 1:1) proportionally coarser than the bottom.
ZQ_LADDER:                              ; 128 * 2^(-k/32), k = 0..32
        .byte    64,  65,  67,  68,  70,  71,  73,  74,  76,  78,  79
        .byte    81,  83,  85,  87,  89,  91,  92,  95,  97,  99, 101
        .byte   103, 105, 108, 110, 112, 115, 117, 120, 123, 125, 128

; ...and the nearest rung for every reciprocal the ease can produce, indexed by
; the eased value: ZQ_SNAP-64,x with x = ZEASH. One table read a frame.
; TPQ - (128/RZ) - 1 in Q0.7, indexed by the snapped reciprocal. The teleport
; distance is authored on the SCREEN, so it has to be divided by the zoom to get
; world units; this turns that divide into one multiply and one add.
TPQ:
        .byte   127, 124, 120, 117, 113, 109, 106, 103, 100,  96,  93,  90,  88
        .byte    85,  82,  79,  77,  74,  72,  69,  67,  65,  63,  60,  58,  56
        .byte    54,  52,  50,  48,  46,  44,  43,  41,  39,  37,  36,  34,  33
        .byte    31,  30,  28,  27,  25,  24,  22,  21,  20,  18,  17,  16,  14
        .byte    13,  12,  11,  10,   9,   7,   6,   5,   4,   3,   2,   1,   0

ZQ_SNAP:
        .byte    64,  65,  65,  67,  68,  68,  70,  71,  71,  73,  74,  74,  76
        .byte    76,  78,  79,  79,  81,  81,  83,  83,  85,  85,  87,  87,  89
        .byte    89,  91,  92,  92,  95,  95,  95,  97,  97,  99,  99, 101, 101
        .byte   103, 103, 105, 105, 108, 108, 108, 110, 110, 112, 112, 115, 115
        .byte   115, 117, 117, 120, 120, 120, 123, 123, 123, 125, 125, 128, 128

; What the cull has to admit, per zoom step: CULL_R scales as 128/RZ, because
; pulling the camera back makes the visible window that much wider in world
; units. Indexed by (RZ >> 3) - 8, so RZ 64..128 is nine entries. Rounded UP.
;
; This is the ISOTROPIC radius - the worst case over every heading. cull_window
; (ship.s) narrows it per world axis before anything reads it, and derives the
; high-byte window from the result rather than from a second table: see CULRL in
; the RAM map above. The table ZOOM_CULLH that used to sit here is gone with it.
;              RZ 64   72     80     88     96    104    112    120    128
ZOOM_CULLR:
        .word   17088, 15190, 13671, 12428, 11392, 10516,  9765,  9114,  8544
;
; Regenerated when the camera gained its cross-axis lean. The pivot of the world
; rotation is the SHIP, so moving the ship across the screen moves the pivot: the
; cross-axis reach goes from 150 + 96 = 246 to 150 + 20 + 96 = 266, and the
; worst-case vector from sqrt(422^2 + 246^2) = 483 px to sqrt(422^2 + 266^2) =
; 499. At 483 the big rocks popped in and out at the edges - see finding 18 -
; and the cross axis would have started doing the same thing on hard turns.
;
; Those two reaches, 266 across and 422 along, are also what cull_window's
; coefficients (68 and 108, as Q0.7 fractions of 499) are made of.

; Optional speed coupling: rate = rate * (1 + xtra/128), indexed by speed tier.
; Standstill is unchanged, top speed is doubled.
; The speed coupling, at full strength: rate * (1 + xtra/128), so the top tier
; turns 1.5x faster than a standstill. TSCALE 2 and 1 shift this right once and
; twice, giving 1.25x and 1.12x.
; How sharply the turn reaches the stick's rate: the angular velocity closes
; 1/(2^shift) of the gap each frame. Index 0 is no ramp at all - the old on/off
; behaviour - so the two can be compared side by side.
RAMP_N      = 4
RAMP_SHIFT: .byte   0, 2, 3, 4

TURN_XTRA:  .byte    27,  18,   9,   0,   9,  18,  27,  37,  46,  55,  64



