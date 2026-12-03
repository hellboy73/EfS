; =============================================================================
; gameover.s - the two states this game has, and the line between them
; =============================================================================
; Until now there was one: the frame ran, and it ran the same way for ever.
; Lives were a number in the corner that nothing ever decremented. This file is
; the smallest honest state machine that makes a life mean something:
;
;   GS_PLAY   the game. The ship flies, and losing a life costs one of LIVES.
;   GS_OVER   the last one is gone. The world still runs - the rocks still
;             drift and grind into each other - but the ship is not in it, the
;             stick is dead, and one line across the middle of the screen says
;             GAME OVER for GO_HOLD frames (3 s). Then the MISSION FAILED
;             picture and text (screens.s brief_frame), and FIRE there goes
;             back to the title (2026-12-02; it used to start a new game).
;
; It is deliberately TWO and not five. CETAS has a title screen, a level
; summary, a continue countdown and a hall of fame, and every one of those is a
; real screen with its own art and its own song; none of them exists here yet
; and inventing them as a side effect of "the ship should explode" would be the
; wrong way round. What this gives is the SHAPE - one GSTATE byte, one restart
; entry point - so that when those screens arrive they have somewhere to attach
; instead of a frame loop with no seams in it.
;
; THE SEQUENCE, from the hit that empties the hull on the last life:
;
;   frame 0        ship_die: the puff on the ship's own position, SE_DEATH, and
;                  SHIPGONE. The outline and the flames stop being drawn, the
;                  stick is masked to zero (input.s JOYIN), and the throttle
;                  starts walking itself back to the resting tier - so the
;                  camera EASES out to 1:1 rather than snapping there
;   frames 0-119   the wreck: four pieces of the hull drifting and tumbling
;                  (debris.s). The world is untouched and keeps running
;   frame 120      GS_OVER. The banner goes up on the HUD's own next paint
;                  phase, opening on GAME OVER, and FIRE is armed - not before,
;                  so the reflexive shot a player fires as the ship dies cannot
;                  skip the wreck
;   FIRE           game_start: a whole new game, from level 1 with a fresh
;                  score and three ships
;
; THE BANNER IS BACKGROUND TEXT, like everything else this game prints. It goes
; through hud_game.s's bgtext_claim arbiter on a paint phase of its own, so it
; can never land inside another row's replay window (see that file's note on why
; that matters), and once painted it costs the GPU nothing per frame - it is in
; the VRAM background, which the hardware re-copies for free. That is also why
; it has to be UNPAINTED explicitly on restart: nothing clears the background
; but another write over the same cells. Each swap of the two words is one such
; write, which is the whole price of the alternation: one command every 64
; frames, and nothing at all in between.
; =============================================================================

GS_PLAY     = 0
GS_OVER     = 1

SHIP_INVULN = 180               ; frames a respawned ship cannot be hurt, 3 s at
                                ;   60.317 Hz - CETAS's HERO_INVULN, which is
                                ;   long enough to fly out of whatever killed
                                ;   you and short enough not to be a free pass

; --- THE BANNER IS ONE LINE, AND THE TWO WORDS TRADE PLACES ON IT ------------
; "GAME OVER" and "PUSH FIRE" are both NINE characters, which is not a
; coincidence any more - it is the constraint the second one was written
; against. They occupy the same nine cells on the same row and swap every
; GO_SWAP frames, so nothing on the screen moves: the line does not jump width,
; there is no second row of text competing with it, and the alternation itself
; is what draws the eye. Two static rows said the same thing and sat there.
GO_ROW      = 24                ; the screen's middle text row
GO_COL      = 14                ; ...and centred on it: (37 - 9) / 2
GO_HOLD     = 181               ; frames GAME OVER holds before MISSION FAILED, 3 s
                                ;   at 60.317 Hz (over_wait counts it down to 1;
                                ;   the user, 2026-12-02). The word no longer
                                ;   swaps with PUSH FIRE: FIRE is the failed
                                ;   screen's, which takes the machine to the title

; --- NOBODY AT THE STICK (idle_tick) ------------------------------------------
IDLE_TICKS  = 226               ; 32-frame ticks with nothing held before the
                                ;   hunter comes: 7,232 frames, 2 min at 60.317
                                ;   Hz (the user, 2026-10-28)
IDLE_DIST   = 350*16            ; where it appears, world units straight down
                                ;   -Y from the ship: 350 px, inside FOE_SEE's
                                ;   400, so it sees the ship and gives chase on
                                ;   its own - nothing here steers it
IDLE_SPD    = 120               ; ...and the course it opens on, px/s
        .assert IDLE_DIST < FOE_SEE, error, "gameover.s: the hunter must appear inside FOE_SEE, or it patrols past"

GO_BLANK    = 0                 ; what OVWANT and OVC can be
GO_OVER     = 1
GO_FIRE     = 2

; --- state, straight after debris.s's block ($6FBE on) -----------------------
GSTATE      = $6FBE             ; GS_PLAY / GS_OVER
OVWANT      = $6FBF             ; which of the three the row should be showing
OVC         = $6FC0             ; ...and which it actually IS, so it is never
                                ;   repainted for nothing
OVSUB       = $6FC1             ; frames left before the two words trade places
IDLEC       = $62DB             ; idle_tick: 32-frame ticks with the stick let
                                ;   go (main.s's one free byte in that block)

        .segment "HIDATA"

; -----------------------------------------------------------------------------
; state_tick - once a frame, first thing inside the win_off bracket.
; -----------------------------------------------------------------------------
; Early, and inside the bracket, for one reason each: the invulnerability
; counter has to age before anything reads its blink phase, and game_start
; walks the object pool, which lives under the cartridge window (window.s).
; -----------------------------------------------------------------------------
state_tick:
        jsr     capsule_tick            ; the ejected capsule
                                        ;   (capsule.s) - self-gated on CAPN,
                                        ;   independent of the wreck below

        lda     SHIPINV                 ; the respawn blink ages on every frame,
        beq     @nodeb                  ;   whatever else is happening
        dec     SHIPINV

@nodeb: lda     DBN                     ; the wreck, while there is one
        beq     @arm
        jsr     debris_tick             ; drift, tumble, and count down - and
        bra     @over                   ;   the frame the count reaches 0 is
                                        ;   still a frame the pieces are DRAWN
                                        ;   on, because do_debris runs later in
                                        ;   it. So the banner waits for the NEXT
                                        ;   frame; arming it here would eat the
                                        ;   wreck's last frame, which is exactly
                                        ;   what the first cut did (59 drawn for
                                        ;   a DEBRIS_FRAMES of 60)

@arm:   lda     SHIPGONE                ; no wreck, no ship and still in play:
        beq     @over                   ;   THIS is the frame the game is over on
        lda     GSTATE
        bne     @over
        lda     #GS_OVER                ; the banner, and FIRE is live from here
        sta     GSTATE
        lda     #GO_OVER                ; ...opening on the word that says what
        sta     OVWANT                  ;   happened, not the one that asks for
        lda     #GO_HOLD                ;   something back
        sta     OVSUB
        lda     #HUD_PH_OVER - 1        ; ...and the paint schedule is wound so
        sta     HUD_PHASE               ;   the word lands on the NEXT frame
                                        ;   rather than up to a whole period
                                        ;   later. The gap between the wreck
                                        ;   vanishing and the banner appearing
                                        ;   should be a chosen beat, not
                                        ;   whatever the stagger happened to be
                                        ;   on the frame the ship died

@over:  lda     GSTATE
        beq     @done                   ; GS_PLAY - nothing to wait for
        jmp     over_wait               ; tail: GAME OVER's 3 s, then MISSION FAILED
                                        ;   (CODE9 - upper RAM has no bytes to spare)
@done:  jmp     idle_tick               ; GS_PLAY: nobody at the stick? (CODE9)

; -----------------------------------------------------------------------------
; ship_hidden - C SET = the ship is not drawn this frame.
; -----------------------------------------------------------------------------
; The one place that answers this, read by emit_ship (ship.s) and flame_draw
; (thrust.s) so the hull and its nozzles can never disagree about whether there
; is a ship there. CETAS learned that the hard way with a boost sticker left
; floating over a whale that was not being drawn (its hero_boost_draw note).
;
; Bit 3 of the counter is the blink phase, so it is EIGHT frames shown and
; eight hidden - ~3.75 Hz. That is the same test CETAS blinks its respawned
; whale with (`and #8` on hero_invuln) and therefore the same rate, whatever
; that file's own comment says about it; measured here rather than copied, and
; it reads as a deliberate pulse rather than a flicker, which is what a three-
; second grace period wants.
; -----------------------------------------------------------------------------
ship_hidden:
        lda     SHIPGONE
        bne     @hide
        lda     SHIPINV
        beq     @show
        and     #8
        bne     @hide
@show:  clc
        rts
@hide:  sec
        rts

; -----------------------------------------------------------------------------
; gameover_row - the banner's one line, on its own paint phase (HUD_PH_OVER).
; -----------------------------------------------------------------------------
; It compares what is wanted against what it last put there, exactly as hud_row1
; and hud_row2 compare their caches - so a paint that could not claim the layer
; leaves OVC stale and tries again on the next phase, and a word that is already
; up costs one compare a phase and nothing else. state_tick does the swapping;
; this only ever answers "is the screen showing what it should".
; -----------------------------------------------------------------------------
gameover_row:
        lda     OVWANT
        cmp     OVC
        beq     @ret
        jsr     bgtext_claim
        bcc     @ret
        lda     OVWANT
        sta     OVC
        beq     @blank                  ; GO_BLANK
        cmp     #GO_OVER
        beq     @over
        lda     #<GO_S2                 ; GO_FIRE
        ldx     #>GO_S2
        bra     @go
@over:  lda     #<GO_S1
        ldx     #>GO_S1
        bra     @go
@blank: lda     #<GO_B
        ldx     #>GO_B
@go:    ldy     #GO_ROW
        sta     OS_ARG+3
        stx     OS_ARG+4
        lda     #GO_COL
        jmp     go_emit
@ret:   rts

; A = the cell, Y = the line, OS_ARG+3/4 already the string.
go_emit:
        sta     OS_ARG+0
        sty     OS_ARG+1
        stz     OS_ARG+2                ; no sub-cell scroll
        jmp     API_GPU_VTEXT_BG

; The banner is a STATIC string and is handed to the OS by pointer, unlike the
; HUD's rows, which are built into RAM buffers because their contents change.
; That is safe for the same reason those buffers have to be left alone for a
; frame: the OS replays the POINTER into the other background buffer on the
; following frame, and what these point at never moves. The blanks are separate
; strings of exactly the same length - a background text write is destructive
; per CELL, so unpainting means writing spaces over the same span and nothing
; wider (hud_game.s's note on why the rows have fixed widths).
GO_S1:  .byte   "GAME OVER", 0
GO_S2:  .byte   "PUSH FIRE", 0
GO_B:   .byte   "         ", 0
GO_END:
        .assert GO_S2 - GO_S1 = GO_B - GO_S2, error, "gameover.s: the two words are no longer the same width - they would not swap in place, and the shorter one would leave a tail of the longer"
        .assert GO_END - GO_B = GO_B - GO_S2, error, "gameover.s: the blank no longer covers exactly what the words write"
        .assert GO_COL + (GO_B - GO_S2) <= HUD_COLS + 1, error, "gameover.s: the banner runs off the VTEXT grid"

; -----------------------------------------------------------------------------
; game_start - everything a NEW GAME resets, and nothing a session does once.
; -----------------------------------------------------------------------------
; Called twice: from cart_init, where it is the second half of booting, and
; from state_tick when FIRE ends a game over. The split is exactly the question
; "would doing this twice be wrong?" - the quarter-square tables, the star and
; mote fields, the PRNG seed, the sprite uploads and the song are all built or
; started once and stay built, so they are NOT here; everything that describes
; the state of a game in progress is.
;
; It runs inside the win_off bracket in both callers, because load_level does
; not merely fill the object pool - init_cells walks it back to build the
; sector grid and free_init rebuilds the free stack, and the pool lives under
; the cartridge window.
; -----------------------------------------------------------------------------
        .segment "CODE5"                ; DEMO_RAM, not HIDATA: it runs once a
                                        ;   game, never from the IRQ, and bank 3
                                        ;   (HIDATA + CODE3) ran out of room when
                                        ;   the sticks started reading JOYPORT
; over_idle - GS_OVER without a FIRE: count the 10 s down, and when they are
; gone hand the machine back to the title (the demo loops). Setting SCR_STATE is
; all FIELD -> SCREEN takes: frame_body loads the SCREEN overlay on the next frame
; and intro_frame runs from its step 0 (overlay.s).
        .segment "CODE9"                ; same run area as CODE5, a different ROM bank: bank 4
                                        ;   ran out of room when the demo got its idle clock
over_wait:
        dec     OVSUB                   ; GAME OVER is up for GO_HOLD frames (FIRE
        bne     over_idle               ;   is not read: the ship has to be seen
        lda     CURLEV                  ; the level it ended in, 1-based, for the hall of
        sec                             ;   fame's sign-up (screens.s HOFLV) - before the
        sbc     #LV_FIRST               ;   MISSION FAILED picture's number goes in
        bcs     :+                      ;   CURLEV (a test level: 1)
        lda     #0
:       inc     a
        sta     HOFLV
        lda     #LV_END + 1             ;   gone) - then MISSION FAILED: brief_frame's
        sta     CURLEV                  ;   17th picture, as the WIN is its 16th. FIRE
        stz     BRFNEW                  ;   there goes back to the title (screens.s)
        lda     #SC_BRIEF
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
over_idle:
        rts

; -----------------------------------------------------------------------------
; idle_tick - state_tick's tail in GS_PLAY: count the frames nobody touches the
; stick, and after IDLE_TICKS of them send ONE UFO for the ship.
; -----------------------------------------------------------------------------
; At the expo people walked away mid-sector and the game sat there forever (the
; user, 2026-10-28). It is not ended by force: a plain UFO is put in a free slot
; IDLE_DIST from the ship, sees it and hunts it as any UFO does, and an empty
; seat loses the ships one by one into an ordinary GAME OVER - which the demo's
; own idle clock (over_idle) then hands back to the title. Anybody who comes back
; just has an enemy to deal with. One at a time, no escalation: the count starts
; again from 0, so a second comes only after two more idle minutes. Counted in
; 32-frame ticks so it is one byte. Every port bit counts as a touch, and any
; touch resets it. In the tunnel nothing runs this: it ends on its own in a
; minute.
; -----------------------------------------------------------------------------
        .segment "CODE9"
idle_tick:
        ldx     JOYPORT
        lda     JOY1,x
        beq     :+
        stz     IDLEC                   ; somebody is there
        rts
:       lda     FRAME
        and     #$1F
        bne     @ret
        inc     IDLEC
        lda     IDLEC
        cmp     #IDLE_TICKS
        bcc     @ret
        stz     IDLEC                   ; whatever comes of it, start again
        lda     SHIPGONE                ; between ships: no one to hunt
        bne     @ret
        lda     SHXL                    ; a level record, as load_foes stages
        sta     FEREC+0                 ;   one (FEREC is under the window -
        lda     SHXH                    ;   state_tick runs inside the bracket)
        sta     FEREC+1
        sec                             ; the wrap is free
        lda     SHYL
        sbc     #<IDLE_DIST
        sta     FEREC+2
        lda     SHYH
        sbc     #>IDLE_DIST
        sta     FEREC+3
        lda     #FK_UFO
        sta     FEREC+4
        lda     #128                    ; course +Y, back at the ship
        sta     FEREC+5
        lda     #IDLE_SPD
        sta     FEREC+6
        jmp     foe_spawn               ; tail - a dead slot, or none when
                                        ;   all FOE_MAX are alive
@ret:   rts

        .segment "LDCODE"               ; the loader: run in the cartridge window,
                                        ;   bank 8 (loader.s). game_start and
                                        ;   level_begin are its resident stubs
ld_game_start:
        jsr     lg_head                 ; a new game's own resets, and then a
        bra     ld_level_begin          ;   sector's - all of it, synchronously:
                                        ;   power-on's only (ld_power_on). Every
                                        ;   other new game is STAGED, step by
                                        ;   step (ld_steps_run below)
lg_head:
        jsr     rumble_reset            ; no pulse carries over into a new game
        jsr     hud_init                ; the score, the lives, level 1 on the
.if LSEL_ON                             ;   board, the message bar - none of it
        lda     LSEL                    ;   is zeroed for us. The sector the
        clc                             ;   title's select left in KEEP
        adc     #LV_FIRST               ;   (screens.s)...
.else
        lda     #START_LEVEL            ;   ...or the build's one level
.endif
        sta     CURLEV
        stz     SATN                    ; ...and an empty hold: a NEW GAME's,
        stz     SATARM                  ;   where a sector keeps what it had
        stz     LSRHAVE                 ; ...and no laser, until one is found
        stz     EMPHAVE                 ; ...nor an EMP, the same way - unless
        cmp     #LV_FIRST + 5           ;   the game starts PAST the sector that
        rol     LSRHAVE                 ;   gives it (the user, 2026-12-01): the
        cmp     #LV_FIRST + 7           ;   laser is taken in 2-2, so from 2-3 on
        rol     EMPHAVE                 ;   it is in hand; the EMP in 3-1, so
                                        ;   from 3-2 on. A = CURLEV; C = past it
        lda     DMODE                   ; THE ATTRACT DEMO (demo.s): SECTOR ZERO,
        cmp     #DM_START               ;   the laser and the EMP in hand, and the
        bne     @ret                    ;   pilot's stick at rest
        lda     #LV_DEMO
        sta     CURLEV
        lda     #1
        sta     LSRHAVE
        sta     EMPHAVE
        stz     z:DM_ZP
        stz     z:DM_ZP+1
        stz     z:DM_ZP+2
        lda     #BGTEXT_HOLD + 1        ; ...and the background text layer
        sta     BGTEXT_GAP              ;   busy over the first frame: its
                                        ;   hud_reset winds row 1 to paint at
                                        ;   once, and in the demo there is no HUD
@ret:   rts

; -----------------------------------------------------------------------------
; level_begin - a sector from its first frame: the ship, the field, the enemies
; and the gate of level CURLEV. What a sector does NOT reset is what game_start
; does above it - the score, the ships in hand, the Saturnium in the hold -
; which is the whole difference between flying into the exit gate (gate.s
; sector_frame calls this) and starting over.
;
; It is a TABLE OF STEPS, run back to back in this one call - the place a load
; spread over several frames would be cut, should a sector ever need one
; (loader.s says why it is not). Each step is free to clobber A, X and Y.
; LOADER CODE: never read the RAM under the window here (loader.s).
; -----------------------------------------------------------------------------
ld_level_begin:
        ldx     #$00
@lp:    phx
        jsr     @step
        plx
        inx
        inx
        cpx     #LD_NSTEPS * 2
        bne     @lp
        rts
@step:  jmp     (ld_steps,x)

; -----------------------------------------------------------------------------
; ld_steps_run - THE STAGED LOAD's share in the loader (overlay.s ld_pump,
; through ld_enter, inside its bracket). From step lj_step on, each step is
; STARTED only while FRAME_POS is under LD_STEP_AT - near the top of a frame,
; because the dearest, lb_field, is ~200 of the frame's 232 on its own (the
; first level: 120 rocks). It runs what it can and returns; ld_pump comes back
; next frame. The last step clears lj_act. ld_enter then runs ws_sync, which
; may queue the wall slots' copies - ld_pump does those before anything else.
; -----------------------------------------------------------------------------
LD_STEP_AT  = 20                ; TBM - lb_field from 20 ends near 220

ld_steps_run:
@lp:    lda     FRAME_POS               ; the hardware FIRST, then the flag
        ldx     VSYNC_FLAG
        bne     @out
        cmp     #LD_STEP_AT
        bcs     @out
        ldx     lj_step
        cpx     #LD_NALL * 2
        bcs     @fin
        jsr     @step
        inc     lj_step
        inc     lj_step
        bra     @lp
@fin:   stz     lj_act
@out:   rts
@step:  jmp     (ld_all,x)

ld_all: .addr   lg_head                 ; FE_NEWGAME starts here (ld_request)...
ld_steps:                               ; ...FE_NEXTSECTOR here
        .addr   lb_state                ; the ship, the HUD's state, the guns
        .addr   lb_field                ; the rocks and the sector grid
        .addr   load_foes               ; ...then the enemies (foes.s)
        .addr   gate_load               ; ...the exit, closed (gate.s)
        .addr   ms_load                 ; ...and the goals that open it (mission.s)
        .addr   base_load               ; ...the human base, if any (base.s)
        .addr   ff_load                 ; ...or the force field (ffield.s), which
                                        ;   then asks the wall slots for itself
        .addr   ws_zone                 ; ...and the sector's ZONE picks the wall
                                        ;   slots' tenant (slots.s)
        .addr   lb_hud                  ; ...and the message bar
LD_NSTEPS   = (* - ld_steps) / 2
LD_NALL     = (* - ld_all) / 2

lb_state:
        lda     CURLEV                  ; THE LEVEL'S NUMBER, HUD row 2 cells 7..8,
        sec                             ;   written here once a sector and never
        sbc     #LV_FIRST               ;   by hud_build_row2 (bank 1 is full): the
        bcc     @test                   ;   campaign's levels are 1..15 (levels.s
        cmp     #9                      ;   LV_FIRST)...
        bcs     @two
        adc     #'1'                    ; (C clear) 1..9
        bra     @one
@two:   sbc     #9                      ; (C set) 10..15: a 1 and the units
        ora     #'0'
        sta     HUD_L2+C_LABEL_NUM+1
        lda     #'1'
        bra     @tag
@test:  adc     #LV_FIRST + '1'  ; ...a test level 1-based too (C clear)
@one:   ldx     #' '                    ;   - the demo flies level 1 of levels.s
        stx     HUD_L2+C_LABEL_NUM+1    ;   and calls it LEVEL: 0
@tag:   sta     HUD_L2+C_LABEL_NUM
        .assert LV_COUNT <= 19, error, "gameover.s: lb_state prints a level number as at most 1 and a digit"
        stz     IDLEC                   ; ...nobody has been idle yet
        stz     GSTATE                  ; ...the game is a game again
        stz     SHIPGONE
        stz     SHIPINV
        stz     DBN                     ; ...no wreck left over
        stz     OVWANT                  ; ...and the banner comes off the screen
                                        ;   on the next two paint phases

        stz     HEAD                    ; (load_level overwrites this with the
                                        ;  level's own heading - it is zeroed
                                        ;  first so BASEHEAD below is reliably
                                        ;  different from it)
        lda     #<(TIER_ZERO*128)       ; THRTL starts at TIER_ZERO exactly, so
        sta     THRTLL                  ;   TIER derives to TIER_ZERO and THFRAC
        lda     #>(TIER_ZERO*128)       ;   to 0 on the very first frame - see
        sta     THRTLH                  ;   do_input for the shift that recovers
        lda     #TIER_ZERO              ;   both from this
        sta     TIER
        sta     ETIER
        stz     BOOSTN
        stz     BOOSTARM
        stz     TPWIN                   ; ...and no FIRE2 click carries over
        stz     TPLOCK                  ;   from the life that just ended
        lda     #1                      ; unlimited for now - see BOOST_AVAIL
        sta     BOOST_AVAIL
        stz     SHOFFL
        stz     SHOFFH
        stz     TURNVL
        stz     TURNVH
        stz     PSHOFFL
        stz     PSHOFFH
        stz     HEADF
        stz     TRAVL
        stz     TRAVH
        lda     #$80                    ; != HEAD, so the next frame builds the
        sta     BASEHEAD                ;   tables and rebases the star bases
        sta     ROTHEAD
        lda     #128                    ; 1:1, and ZSHEAD != it so the next
        sta     ZOOMH                   ;   frame builds the scale table too
        sta     ZEASH
        stz     ZEASL
        stz     ZSHEAD

        lda     LIVES                   ; the ships in hand as the sector begins:
        sta     LVSTART                 ;   the tunnel after it returns those lost
        lda     #HP_MAX                 ; the ship's hit points - see SHIPHP,
        sta     SHIPHP                  ;   and HP_MAX for why the number is
        stz     KNBXL                   ;   not here
        stz     KNBXH
        stz     KNBYL
        stz     KNBYH
.if RAM_ROCK_HP
        lda     #$FF
        sta     SHIPKILL_PEND
.endif
        stz     BGFLASH                 ; idle - nothing zeroes cartridge RAM
                                        ;   for us, and a stray 1 here would
                                        ;   open the game on a lit screen
        jsr     voice_reset             ; ...and no voice is claimed, or the
                                        ;   first sound of the new game is
                                        ;   refused by the last one's death
        stz     PSST_WT                 ; ...and no nozzle was firing last
        stz     PSST_WA                 ;   frame, or the game opens on a puff
        stz     PSST_WB

        jsr     shots_init              ; every gun and puff slot free - nothing
                                        ;   zeroes cartridge RAM for us
        jsr     lsr_reset               ; ...the gun chosen, the beam dark
        jsr     satn_reset              ; ...no Saturnium in flight - but the
                                        ;   hold and the armour's carry are the
                                        ;   ship's, and it keeps them: satn_reset
                                        ;   leaves SATN/SATARM alone, and
                                        ;   game_start zeroes them for a new game
        rts

lb_field:
        ldx     CURLEV                  ; the field, the ship's place in it and
        jsr     load_level              ;   the sector grid, all out of levels.s.
        lda     HEAD                    ; ...and the rotation tables and the star
        eor     #$80                    ;   bases owed to the LEVEL's heading:
        sta     ROTHEAD                 ;   lb_state's $80 is itself a heading a
        sta     BASEHEAD                ;   level can start on (128, FORCE FIELD
                                        ;   TEST), and then nothing was built and
                                        ;   the whole field drew on the ship
        stz     RADDOWN                 ; a restart must not inherit an outage
        jmp     radar_alloc             ;   The radar's per-class rock count
                                        ;   (RKLIVE) was taken as load_level
                                        ;   placed the field - see radar_sens.
                                        ;   load_foes comes AFTER it: it places
                                        ;   enemies on rocks (foe_mount)

lb_hud:
        lda     #AST_BUDGET             ; the rock budget FULL for the first frame:
        sta     ABUDGET                 ;   cam_rockbrake reads LAST frame's
                                        ;   leftover, and before the sector's first
                                        ;   frame there is none - the byte held 0,
                                        ;   which read as "spent" and put every
                                        ;   sector's first second on the simpler
                                        ;   rock outlines (LODH) and a rung wider
                                        ;   (the user, 2026-12-01)
        jsr     indicate_reset          ; no message left over from the
        jsr     hud_reset               ;   last sector, and every row repaints
        lda     #HUD_PH_OVER - 1       ; ...and the paint schedule is wound to
        sta     HUD_PHASE               ;   just before the BANNER's two phases,
                                        ;   not to just before row 1 as hud_reset
                                        ;   leaves it. Otherwise the banner is
                                        ;   six frames behind the ship coming
                                        ;   back and the new game opens with GAME
                                        ;   OVER still written across it - a
                                        ;   tenth of a second, and visible. The
                                        ;   two readouts it delays instead are
                                        ;   not urgent on the frame a game starts
        lda     #IM_LEVEL               ; ...and the bar opens with a word, and track
        WCALL   indicate_msg            ;   A's goal straight behind it: two halves
        ldx     #$00                    ;   of one message (mission.s ms_ann). B's
        ldy     MSI                     ;   follows once the sector runs
        jmp     ms_ann                  ; tail

        .segment "CODE2"                ; back to the segment main.s included
                                        ;   this file inside
