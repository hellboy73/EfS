; =============================================================================
; demo.s - the ATTRACT DEMO: SECTOR ZERO, flown by a pilot of its own
; =============================================================================
; The user, 2026-12-03 (open_questions H1). After the HALL OF FAME the title
; hands over to a short play of the game with nobody at the stick: SECTOR ZERO
; (levels.s level 0, LV_DEMO), the fourth ZONE (ZN_DEMO, slots.s) - no base, no
; force field, no ghosts, so the WALL SLOTS hold this file instead: the pilot in
; slot A (DMWALL), its frame and the vector table in slot B (DMFRAME).
;
;   - the ship spawns anywhere, facing anywhere (objects.s load_level, out of
;     FRAME); the field is the level's seed's, as in every sector
;   - every enemy kind is there; the exit gate never opens (MISN MC_EV on a bit
;     nothing sets)
;   - a smallest rock pays HALF THE HOLD (DM_SATB), so two of them fill it
;   - no HUD but the radar, no messages, no speech; PUSH FIRE blinks on the top
;     line the whole time, DEMO MODE stands on the background's line 48 (the
;     SCORE row's, centred); the title's song plays on under it all
;   - the ship cannot die and loses no hull
;   - 30 s (DM_LEN), then back to the title, the song still playing; FIRE on
;     either port is a player who wants a game: the SECTOR SELECT
;
; THE PILOT is a joystick. It runs in WS_FRAME, inside the bracket, after
; everything that moves, and leaves the stick it wants for the NEXT frame's
; do_input in the three zero-page bytes at DM_ZP: held, previous and pressed,
; in the OS's own JOY1 order. JOYPORT, the offset everything reads its pad
; through (input.s), is set to point at them - so the game is flown through the
; very code a player's stick goes through: the turn's momentum, the throttle,
; the gun's edge, the FIRE2 click that changes weapon, the double click that
; teleports, the FIRE+FIRE2 chord of the EMP. No resident byte had to change
; for it. $F2/$F3 are shots.s's EXPTR, a pointer set afresh inside
; do_explosions, which runs after do_input and before this; $F4 is free.
;
; WHAT IT DOES - a kill with each weapon in turn (the user, 2026-12-03); the
; target re-chosen every 16 frames:
;   1. the hold not yet full: the gun. A UFO within DM_UFOR pages is fought;
;      any other enemy within DM_HAZR is fled; otherwise the nearest rock of
;      the two smallest classes is shot (a 32 breaks into 16s).
;   2. the hold full, no kill by the gun yet (DF_GK): the gun goes hunting -
;      the nearest UFO, or any enemy if there is none.
;   3. after it, the hold full until it runs low (DM_LOW): the laser, against
;      the nearest enemy wherever it is, until one dies to it (DF_LK).
;   4. then the EMP, if there is time: the hold topped up on small rocks to
;      its price, the hunt again, and the chord once an enemy is within
;      DM_EMPR - well inside the ring's reach, so it takes somebody with it.
;   5. after the EMP the laser SWEEPS: lit with the nose up to DM_SWE off the
;      target and turning, the turn held one way through the whole beam - and
;      every kill from then on swaps the weapon (DF_ALT): some gun, some beam.
;   always: a rock in the way (the nearest EDGE within DM_OBR pages, its
;   middle DM_OBE brad either side of the nose) is aimed at and shot, not
;   flown into - even with the target far beyond the weapon's reach.
;   and a teleport, once: toward an enemy far ahead (DM_TPD) with the laser
;   chosen - or from DM_TPT on, whatever else, with the price in the hold.
; A kill is the target enemy's slot found dead (FOEST), put down to the
; weapon in hand.
; The macros (dm_mac) are the clicks, frame by frame.
;
; IT POKES THE ENGINE'S OWN BYTES rather than adding tests to resident code,
; which is full (each one is the state that code already reads):
;   SHIPINV = 7 every frame: physics.s ship_hurt pays nothing during the
;     respawn blink, and gameover.s ship_hidden blinks on bit 3 only - so the
;     ship is solid, bounces, klangs, and never loses a point of hull
;   HUD_PHASE = 0: hud_tick's next phase is 1, which paints nothing - no rows,
;     no message bar, so no speech either (it is said only from the bar)
;   RUMSH = $FF, RUMBLE = 0: the pad never shakes (rumble.s)
; and the trainer's pad (trainer.s) keeps out while JOYPORT is DM_JP.
; =============================================================================

DM_ZP       = EXPTR             ; held, previous, pressed - the pilot's stick
DM_JP       = DM_ZP - JOY1      ; ...as JOYPORT reads it: JOY1,x / _PREV,x / _PRESS,x
        .assert JOY1_PREV = JOY1 + 1 && JOY1_PRESS = JOY1 + 2, error, "demo.s: DM_ZP mirrors the OS's JOY1 triple"
        .assert DM_ZP = $F2, error, "demo.s: the pilot's stick is $F2-$F4 (EXPTR, and the free byte after it)"

DM_START    = 1                 ; DMODE (screens.s): to be flown...
DM_RUN      = 2                 ; ...flying...
DM_BACK     = 3                 ; ...going back to the title, the song playing on

DM_LEN      = 1810              ; frames of demo: 30 s
DM_TPT      = 1086              ; the teleport, from 18 s on whatever else
DM_SATB     = 128               ; what a smallest rock pays here: half the hold
DM_FULL     = 240               ; "full" - the laser from here on...
DM_LOW      = 2 * SATN_LSR_COST ; ...until two beams' worth are left: the gun
DM_UFOR     = 16                ; pages (256 world units): a UFO this near is fought
DM_HAZR     = 8                 ; ...any other enemy this near is fled, with the gun
DM_EMPR     = 24                ; ...and the EMP wants one this near (its kill
                                ;   reaches 62)
DM_TPD      = 24                ; distance (high byte): an enemy this far is
                                ;   teleported toward
DM_TPE      = 6                 ; ...with the nose this many brad off it
DM_GIVE     = 30                ; picks (16 frames each) spent on one rock before
                                ;   it is given up on: 8 s
DM_GUNR     = 3000              ; world units: the gun fires inside this...
DM_LSRR     = 3600              ; ...the beam inside this
DM_GUNE     = 3                 ; ...with the nose this many brad off it...
DM_LSRE     = 6                 ; ...or this many: the turn sweeps the beam across
DM_SWE      = 16                ; ...or, after the EMP, this many: a real sweep
DM_HARD     = 40                ; brad off: a hard turn, taken slowly
;   HUMAN, NOT PERFECT (the user, 2026-12-03: it played too well) - the rate
;   of fire a third of the first cut's, and reflexes: a new target is looked
;   at for DM_REACT frames before the stick answers, and the nose must sit on
;   the mark for DM_AIMT frames before the trigger goes.
DM_GCD      = 12                ; frames between gun shots (was 4)
DM_LCD      = 66                ; frames from beam to beam (was ~22: the beam's
                                ;   20 and the edge)
DM_REACT    = 15                ; frames: a quarter second to react
DM_AIMT     = 6                 ; frames on the mark before a shot
DM_OBR      = 5                 ; pages: a rock's EDGE this near...
DM_OBE      = 32                ; ...its middle this many brad off the nose: in
                                ;   the way (a 192 at arm's length is 28 brad
                                ;   wide either side of its middle)

DT_ROCK     = 1                 ; DMTK: what the target is
DT_FOE      = 2

DF_FULL     = $01               ; DMFLG
DF_TP       = $02
DF_EMP      = $04
DF_GK       = $08               ; an enemy killed by the gun...
DF_LK       = $10               ; ...and by the laser
DF_ALT      = $20               ; after the EMP: the gun, flipped at every kill
        .assert DF_LK = DF_GK << 1, error, "demo.s: dm_think shifts DF_GK into DF_LK"

        .assert DM_SATB <= SATN_MAX && DM_SATB > SATN_ADD, error, "demo.s: a rock's bonus is the Saturnium past what satn_kill paid"
        .assert DM_FULL >= SATN_EMP_COST, error, "demo.s: a full hold must buy the EMP"
        .assert FEDXH = FEDXL + 1 && FEDYL = FEDXL + 2 && FEDYH = FEDXL + 3, error, "demo.s: dm_bear indexes FEDX/FEDY by 2"
        .assert FEAXL = FEDXL + 4 && FEAYL = FEAXL + 2 && FEAXH = FEAXL + 1 && FEAYH = FEAXL + 3, error, "demo.s: dm_bear indexes FEAX/FEAY by 2"
        .assert FK_UFO = 0, error, "demo.s: dm_pick tests KIND for zero"

        .pushseg

; =============================================================================
; DMFRAME - slot B: after slots.s's vector table, the frame
; =============================================================================
        .segment "DMFRAME"

; -----------------------------------------------------------------------------
; dm_frame - WS_FRAME: the whole demo, once a frame, inside the bracket.
; -----------------------------------------------------------------------------
dm_frame:
        lda     DMODE
        cmp     #DM_RUN
        beq     @run
        cmp     #DM_START
        beq     :+
        rts                             ; DM_BACK: the title is on its way
:       jsr     dm_init
@run:   ldx     #0                      ; FIRE on either port: a player - the
        lda     JOY1_PRESS              ;   SECTOR SELECT, from that port, the
        and     #JOY_FIRE               ;   song still playing (title_fire's way)
        bne     @fire
        ldx     #JOY2 - JOY1
        lda     JOY2_PRESS
        and     #JOY_FIRE
        beq     @time
@fire:  stx     JOYPORT
        stz     DMODE
        lda     #SC_LSEL
        bra     @leave
@time:  inc     DMT
        bne     :+
        inc     DMT+1
:       lda     DMT
        cmp     #<DM_LEN
        lda     DMT+1
        sbc     #>DM_LEN
        bcc     @fly
        stz     JOYPORT                 ; 30 s: the title, no intro (SCR_SKIP),
        lda     #1                      ;   and the song not restarted (DM_BACK -
        sta     SCR_SKIP                ;   screens.s intro_frame / tload_frame)
        lda     #DM_BACK
        sta     DMODE
        lda     #SC_INTRO
@leave: pha                             ; the effects PSG hushed: the screech's
        ldy     #2                      ;   and the EMP's programs are in CODE6,
:       phy                             ;   which the screens' code is about to
        lda     #<dm_qp                 ;   overwrite - the sequencer would play
        ldx     #>dm_qp                 ;   it as notes, for good. Tone voices
        jsr     API_SFX_PLAY_PTR        ;   2..0 get a frame of silence here,
        ply                             ;   which UICODE does not reach
        dey
        bpl     :-
        pla
        sta     SCR_STATE               ; FIELD -> SCREEN is this and nothing
        stz     SCR_PH                  ;   else (overlay.s): frame_body swaps
        stz     SCR_T                   ;   on the next frame
        rts

@fly:   lda     #7                      ; the engine's own bytes - the header
        sta     SHIPINV
        stz     HUD_PHASE
        lda     #$FF
        sta     RUMSH
        stz     RUMBLE
        jsr     dm_satn
        jsr     dm_pf
        jsr     dm_think
        lda     DMHLD                   ; ...and the stick for the next frame
        sta     DM_ZP
        lda     DMPRV
        sta     DM_ZP+1
        eor     #$FF
        and     DMHLD
        sta     DM_ZP+2
        lda     DMHLD
        sta     DMPRV
        rts

; dm_pf - PUSH FIRE on the top line, the title's place and blink (screens.s
; push_fire): on the image layer, drawn on the lit frames. And DEMO MODE on the
; background, which keeps it: laid again every 16 frames, nothing else of the
; HUD writing there (HUD_PHASE) to collide with.
DM_MLINE    = 48                ; the SCORE row's line, the last but one...
DM_MCOL     = (37 - (dm_pft - dm_mmt - 1)) / 2  ; ...centred: cell 14, clear
        .assert DM_MCOL + dm_pft - dm_mmt - 1 <= HUD_RADAR_C0, error, "demo.s: DEMO MODE runs into the radar"
dm_pf:  lda     DMT
        and     #15
        bne     :+
        lda     #DM_MCOL
        ldx     #DM_MLINE
        ldy     #<dm_mmt
        jsr     dm_arg
        jsr     API_GPU_VTEXT_BG
:       lda     DMT
        and     #63
        cmp     #30
        bcs     @r
        lda     #PF_COL
        ldx     #PF_LINE
        ldy     #<dm_pft
        jsr     dm_arg
        jmp     API_GPU_VTEXT
@r:     rts
dm_arg: sta     OS_ARG+0                ; A = the cell, X = the line, Y = the
        stx     OS_ARG+1                ;   string's low byte
        stz     OS_ARG+2
        sty     OS_ARG+3
        lda     #>dm_mmt
        sta     OS_ARG+4
        rts
dm_qp:      .byte   $00, 1, 45, 0, $FF  ; a tone, a frame, volume 0
        .assert VOICE_GUN = 0 && VOICE_ROCK = 1 && VOICE_SHIP = 2, error, "demo.s: @leave hushes tone voices 2..0"
        .assert __UICODE_RUN__ + __UICODE_SIZE__ <= dm_qp, error, "demo.s: UICODE now reaches dm_qp - the hush must live elsewhere"
dm_mmt:     .byte   "DEMO MODE", 0
dm_pft:     .byte   "PUSH FIRE", 0
        .assert >dm_mmt = >(dm_pft + 9), error, "demo.s: dm_arg wants both strings in one page"

; =============================================================================
; DMWALL - slot A: the pilot and its state (upper RAM, never overlaid)
; =============================================================================
        .segment "DMWALL"

DMVARS:
DMT:        .res    2           ; frames flown
DMHLD:      .res    1           ; the stick this frame...
DMPRV:      .res    1           ; ...and last frame
DMSAT:      .res    1           ; SATN as last seen
DMFLG:      .res    1           ; DF_*
DMSW:       .res    1           ; the turn a sweeping beam holds
DMCD:       .res    1           ; frames until the trigger is free again
DMON:       .res    1           ; frames the nose has been on the mark
DMRT:       .res    1           ; frames of reaction left on a new target
DMOI:       .res    1           ; the nearest rock, any size...
DMOD:       .res    1           ;   ...and its distance in pages
DMMP:       .res    1           ; the macro: its next pair in dm_mac, 0 = none...
DMMN:       .res    1           ;   frames left of the pair running...
DMMB:       .res    1           ;   and its buttons
DMTK:       .res    1           ; the target: DT_*, 0 = none...
DMTI:       .res    1           ;   its slot...
DMTT:       .res    1           ;   and picks spent on it
DMSKIP:     .res    1           ; a rock given up on
DMUI:       .res    1           ; the nearest UFO, enemy and hazard (another
DMUD:       .res    1           ;   kind), and their distances in pages; $FF =
DMEI:       .res    1           ;   none
DMED:       .res    1
DMHI:       .res    1
DMHD:       .res    1
DMRI:       .res    1           ; ...and the nearest small rock
DMRD:       .res    1
DMERR:      .res    1           ; bearing - HEAD, signed...
DMAE:       .res    1           ;   and its magnitude
DMDL:       .res    1           ; the distance to what is aimed at, world units
DMDH:       .res    1
DMTA:       .res    1           ; scratch
DM_VARN     = * - DMVARS

; dm_init - DM_START: everything zero, no rock given up on, nothing seen yet.
dm_init:
        lda     #DM_RUN
        sta     DMODE
        ldx     #DM_VARN - 1
:       stz     DMVARS,x
        dex
        bpl     :-
        dec     DMSKIP                  ; $FF: no slot
        lda     #$FF
        sta     DMUD
        sta     DMED
        sta     DMHD
        sta     DMRD
        sta     DMOD
        lda     SATN
        sta     DMSAT
        rts

; dm_satn - the bonus: every SATN_ADD satn_kill paid since last frame is a
; smallest rock, and here it is worth DM_SATB. Clamped like satn_kill.
dm_satn:
        lda     SATN
        sec
        sbc     DMSAT
        bcc     @done                   ; spent, not paid
@lp:    cmp     #SATN_ADD
        bcc     @done
        sbc     #SATN_ADD               ; (C set)
        pha
        lda     SATN
        clc
        adc     #DM_SATB - SATN_ADD
        bcc     :+
        lda     #SATN_MAX
:       sta     SATN
        pla
        bra     @lp
@done:  lda     SATN
        sta     DMSAT
        rts

; -----------------------------------------------------------------------------
; dm_think - the stick for this frame, into DMHLD.
; -----------------------------------------------------------------------------
dm_think:
        stz     DMHLD
        lda     DMTK                    ; the enemy aimed at, dead: a kill, the
        cmp     #DT_FOE                 ;   weapon in hand's
        bne     :++
        ldx     DMTI
        lda     FOEST,x
        bne     :++
        stz     DMTK
        lda     #DF_GK
        ldx     WEAPON
        beq     :+
        asl     a                       ; DF_LK
:       tsb     DMFLG
        lda     #DF_EMP                 ; the script done: every kill swaps
        bit     DMFLG
        beq     :+
        eor     DMFLG                   ; (A = DF_EMP, set: DMFLG ^ DF_EMP ^
        eor     #DF_EMP | DF_ALT        ;   DF_EMP ^ DF_ALT)
        sta     DMFLG
:       lda     DMT                     ; the rocks round the ship, every 4th
        and     #3                      ;   frame
        bne     :+
        jsr     dm_near
:       lda     DMT
        and     #15
        beq     @pick
        jsr     dm_valid
        bcs     @keep
@pick:  jsr     dm_pick
@keep:  jsr     dm_decide
        lda     DMRT                    ; a new target: a moment to see it, the
        beq     :+                      ;   stick left as it was, no trigger
        dec     DMRT
        lda     DMPRV
        and     #<~(JOY_FIRE | JOY_FIRE2)
        sta     DMHLD
        jmp     @btn
:
        lda     DMFLG                   ; filling the hold: a hazard near is fled
        and     #DF_FULL
        ora     WEAPON
        bne     @tgt
        lda     DMHD
        cmp     #DM_HAZR
        bcs     @tgt
        ldx     DMHI
        lda     #DT_FOE
        jsr     dm_bear
        lda     FEANG                   ; away from it, at speed
        eor     #$80
        jsr     dm_steer
        lda     #9
        jsr     dm_tier
        bra     @btn
@tgt:   lda     DMOD                    ; a rock in the way: that first
        cmp     #DM_OBR
        bcs     @aim
        ldx     DMOI
        lda     #DT_ROCK
        jsr     dm_bear
        lda     FEANG
        sec
        sbc     HEAD
        bpl     :+
        eor     #$FF
        inc     a
:       cmp     #DM_OBE
        bcs     @aim
        lda     FEANG
        bra     @go
@aim:   lda     DMTK
        bne     :+
        lda     #8                      ; nothing to go for: on, straight
        jsr     dm_tier
        bra     @btn
:       ldx     DMTI
        jsr     dm_bear
        lda     FEANG
@go:    jsr     dm_steer
        lda     LSRN                    ; a beam burning after the EMP: the turn
        beq     :+                      ;   it was lit with, held through
        lda     #DF_EMP
        bit     DMFLG
        beq     :+
        lda     #JOY_LEFT | JOY_RIGHT
        trb     DMHLD
        lda     DMSW
        tsb     DMHLD
:       ldx     #0                      ; the speed by the distance...
        lda     DMDH
:       cmp     dm_tlim,x
        bcc     :+
        inx
        cpx     #4
        bne     :-
:       lda     dm_tw,x
        ldy     DMAE                    ; ...and slow through a hard turn
        cpy     #DM_HARD
        bcc     :+
        cmp     #6
        bcc     :+
        lda     #5
:       jsr     dm_tier
        jsr     dm_shoot
@btn:   jsr     dm_mstep                ; a macro owns both fire buttons
        bcc     @r
        sta     DMTA
        lda     DMHLD
        and     #<~(JOY_FIRE | JOY_FIRE2)
        ora     DMTA
        sta     DMHLD
@r:     rts

dm_tlim:    .byte   >1280, >2560, >4096, >8192          ; distance (high byte)...
dm_tw:      .byte   2, 4, 6, 8, 10                      ; ...-> the tier wanted

; dm_steer - A = the bearing wanted: LEFT or RIGHT into DMHLD, the turn's own
; momentum let run out (TURNVH) before the nose gets there.
dm_steer:
        sec
        sbc     HEAD
        sta     DMERR
        bpl     :+
        eor     #$FF
        inc     a
:       sta     DMAE
        lda     TURNVH                  ; brad a frame, signed: the dead band is
        bpl     :+                      ;   2 + twice its size
        eor     #$FF
        inc     a
:       asl     a
        adc     #2
        cmp     DMAE
        bcs     @r                      ; inside it: let the turn unwind
        lda     #JOY_RIGHT              ; a right turn raises HEAD
        bit     DMERR
        bpl     :+
        lda     #JOY_LEFT
:       tsb     DMHLD
@r:     rts

; dm_tier - A = the speed tier wanted: UP or DOWN until the throttle is on it.
dm_tier:
        cmp     TIER
        beq     @r
        lda     #JOY_UP
        bcs     :+
        lda     #JOY_DOWN
:       tsb     DMHLD
@r:     rts

; dm_shoot - the weapon chosen, at the target, when the nose is on it.
dm_shoot:
        lda     DMCD                    ; a trigger finger, not a machine's: a
        beq     :+                      ;   cool-down after every shot...
        dec     DMCD
:       ldy     #DM_GUNE                ; ...and the nose held on the mark for
        lda     WEAPON                  ;   DM_AIMT frames first: the gun's
        beq     @on                     ;   window, the beam's, or after the EMP
        ldy     #DM_LSRE                ;   a sweep's
        lda     #DF_EMP
        bit     DMFLG
        beq     @on
        ldy     #DM_SWE
@on:    cpy     DMAE
        bcs     :+
        stz     DMON                    ; off it: the aim starts over
        rts
:       inc     DMON
        bne     :+
        dec     DMON
:       lda     DMON
        cmp     #DM_AIMT
        bcc     @r
        lda     DMCD
        bne     @r
        ldy     #DM_GCD
        lda     WEAPON
        bne     @lsr
        lda     DMDL
        cmp     #<DM_GUNR
        lda     DMDH
        sbc     #>DM_GUNR
        bcs     @r
        bra     @fire
@lsr:   lda     LSRN                    ; one beam at a time, and an edge
        bne     @r
        lda     DMPRV
        and     #JOY_FIRE
        bne     @r
        lda     DMDL
        cmp     #<DM_LSRR
        lda     DMDH
        sbc     #>DM_LSRR
        bcs     @r
        lda     SATN
        cmp     #SATN_LSR_COST
        bcc     @r
        lda     #JOY_RIGHT              ; the way it will sweep: toward it
        bit     DMERR
        bpl     :+
        lda     #JOY_LEFT
:       sta     DMSW
        ldy     #DM_LCD
@fire:  sty     DMCD
        lda     #JOY_FIRE
        tsb     DMHLD
@r:     rts

; -----------------------------------------------------------------------------
; dm_decide - the hold full, the weapon, the EMP and the teleport: each a macro,
; started only when none is running.
; -----------------------------------------------------------------------------
dm_decide:
        lda     DMMP
        ora     DMMN
        beq     :+
        rts
:       lda     SATN                    ; full: the laser, until it runs low
        cmp     #DM_FULL
        bcc     :+
        lda     #DF_FULL
        tsb     DMFLG
:       lda     SATN
        cmp     #DM_LOW
        bcs     :+
        lda     #DF_FULL
        trb     DMFLG
:       lda     DMFLG
        and     #DF_FULL | DF_GK | DF_ALT  ; the laser: full, the gun has killed,
        eor     #DF_FULL | DF_GK        ;   and not the gun's turn (DF_ALT)
        cmp     #1                      ; C = not all that
        lda     #0
        rol     a
        eor     #1
        cmp     WEAPON
        beq     @tp
        ldx     #M_WPN
        bra     @go
@tp:    lda     #DF_TP                  ; the teleport: once
        bit     DMFLG
        bne     @emp
        lda     SATN
        cmp     #SATN_TP_COST
        bcc     @emp
        lda     DMT                     ; from DM_TPT on, whatever else...
        cmp     #<DM_TPT
        lda     DMT+1
        sbc     #>DM_TPT
        bcs     :+
        lda     WEAPON                  ; ...or the laser chosen and an enemy
        beq     @emp                    ;   far ahead
        lda     DMTK
        cmp     #DT_FOE
        bne     @emp
        lda     DMDH
        cmp     #DM_TPD
        bcc     @emp
        lda     DMAE
        cmp     #DM_TPE + 1
        bcs     @emp
:       lda     #DF_TP
        ldx     #M_TP
        bra     @set
@emp:   lda     DMFLG                   ; the EMP: once, after the laser's kill,
        and     #DF_LK | DF_EMP         ;   with an enemy in its reach
        cmp     #DF_LK
        bne     @r
        lda     SATN
        cmp     #SATN_EMP_COST
        bcc     @r
        lda     DMED
        cmp     #DM_EMPR
        bcs     @r
        lda     #DF_EMP
        ldx     #M_EMP
@set:   tsb     DMFLG
@go:    stx     DMMP
@r:     rts

; dm_mstep - the macro's buttons this frame: carry SET and A = them, or carry
; CLEAR, none running.
dm_mstep:
        lda     DMMN
        bne     @run
        ldx     DMMP
        beq     @off
        lda     dm_mac,x
        bmi     @end
        sta     DMMB
        lda     dm_mac+1,x
        sta     DMMN
        inx
        inx
        stx     DMMP
@run:   dec     DMMN
        lda     DMMB
        sec
        rts
@end:   stz     DMMP
@off:   clc
        rts

; The clicks, as (buttons, frames) pairs, $FF-terminated - input.s's own
; gestures: a single FIRE2 click is the other weapon once TPCLICK_FRAMES pass
; with no second; two inside them are the teleport; FIRE with FIRE2 the EMP.
; Each ends with the buttons left alone long enough for TPWIN/TPLOCK to lapse.
dm_mac:     .byte   $FF                 ; offset 0: none
M_WPN       = * - dm_mac
            .byte   JOY_FIRE2, 1, 0, TPCLICK_FRAMES + 2, $FF
M_TP        = * - dm_mac
            .byte   JOY_FIRE2, 1, 0, 2, JOY_FIRE2, 1, 0, TPLOCK_FRAMES + 2, $FF
M_EMP       = * - dm_mac
            .byte   JOY_FIRE | JOY_FIRE2, 1, 0, TPLOCK_FRAMES + 2, $FF

; -----------------------------------------------------------------------------
; dm_valid - carry SET: the target is still there.
; -----------------------------------------------------------------------------
dm_valid:
        ldx     DMTI
        lda     DMTK
        cmp     #DT_ROCK
        bne     @foe
        lda     OBJSHP,x
        cmp     #SHP_DEAD
        beq     @no
        sec
        rts
@foe:   cmp     #DT_FOE
        bne     @no
        lda     FOEST,x
        beq     @no
        sec
        rts
@no:    clc
        rts

; -----------------------------------------------------------------------------
; dm_pick - the nearest UFO, enemy and hazard, the nearest small rock, and out
; of them the target. Distances by the high bytes, max + min/2 pages.
; -----------------------------------------------------------------------------
dm_pick:
        lda     #$FF
        sta     DMUD
        sta     DMED
        sta     DMHD
        sta     DMRD
        ldx     #FOE_MAX - 1
@fl:    lda     FOEST,x
        beq     @fn
        lda     FOEXH,x
        ldy     FOEYH,x
        jsr     dm_pg
        cmp     DMED
        bcs     :+
        sta     DMED
        stx     DMEI
:       ldy     FOEKIND,x
        bne     @hz
        cmp     DMUD
        bcs     @fn
        sta     DMUD
        stx     DMUI
        bra     @fn
@hz:    cmp     DMHD
        bcs     @fn
        sta     DMHD
        stx     DMHI
@fn:    dex
        bpl     @fl

        ldx     #0
@rl:    lda     OBJSHP,x                ; the two smallest classes, alive
        cmp     #3
        bcc     @rn
        cmp     #SHP_DEAD
        beq     @rn
        cpx     DMSKIP
        beq     @rn
        lda     OBJXH,x
        ldy     OBJYH,x
        jsr     dm_pg
        cmp     DMRD
        bcs     @rn
        sta     DMRD
        stx     DMRI
@rn:    inx
        cpx     #NOBJ
        bne     @rl

        lda     WEAPON                  ; the gun's time: a UFO near, or a rock
        bne     @lz
        ldy     DMUD
        lda     #DF_FULL                ; ...or, full, a hunt for the gun's kill:
        bit     DMFLG                   ;   a UFO, any enemy if there is none
        beq     @near
        iny
        beq     @hunt
        bra     @ufo
@near:  cpy     #DM_UFOR
        bcs     @rock
@ufo:   lda     DMUI
        bra     @foe
@lz:    lda     DMFLG                   ; the laser's: the nearest enemy, wherever
        and     #DF_LK | DF_EMP         ;   - unless the EMP, next, wants its
        cmp     #DF_LK                  ;   price back in the hold first
        bne     @hunt
        lda     SATN
        cmp     #SATN_EMP_COST
        bcc     @rock
@hunt:  ldy     DMED
        iny
        beq     @rock                   ; no enemy left
        lda     DMEI
@foe:   ldy     #DT_FOE
        bra     @set
@rock:  ldy     DMRD
        iny
        beq     @none                   ; no small rock left anywhere
        lda     DMRI
        ldy     #DT_ROCK
@set:   cmp     DMTI
        bne     @new
        cpy     DMTK
        bne     @new
        inc     DMTT                    ; the same: how long it has taken
        lda     DMTT
        cmp     #DM_GIVE
        bcc     @r
        cpy     #DT_ROCK
        bne     @r                      ; an enemy is chased for good
        lda     DMTI                    ; a rock too long: given up on
        sta     DMSKIP
@none:  stz     DMTK
@r:     rts
@new:   ldx     #DM_REACT
        stx     DMRT
        sta     DMTI
        sty     DMTK
        stz     DMTT
        rts

; dm_near - the nearest live rock of any size, for the one in the way: by its
; EDGE, the middle's distance less the radius (physics.s BODY_R, in pages) -
; a 192's middle is 5 pages off when the ship is already against it.
dm_near:
        lda     #$FF
        sta     DMOD
        ldx     #0
@l:     lda     OBJSHP,x
        cmp     #SHP_DEAD
        beq     @n
        lda     OBJXH,x
        ldy     OBJYH,x
        jsr     dm_pg
        ldy     OBJSHP,x
        sec
        sbc     dm_orad,y
        bcs     :+
        lda     #0                      ; inside the circle (the metric errs)
:       cmp     DMOD
        bcs     @n
        sta     DMOD
        stx     DMOI
@n:     inx
        cpx     #NOBJ
        bne     @l
        rts

dm_orad:    .byte   (39*32+128)/256, (26*32+128)/256, (13*32+128)/256, (7*32+128)/256, (3*32+128)/256

; dm_pg - A / Y = a position's high bytes -> A = its distance from the ship in
; pages, max + min/2 (192 at most). X kept.
dm_pg:  sec
        sbc     SHXH
        bpl     :+
        eor     #$FF
        inc     a
:       sta     DMTA
        tya
        sec
        sbc     SHYH
        bpl     :+
        eor     #$FF
        inc     a
:       cmp     DMTA
        bcs     :+
        ldy     DMTA                    ; |dx| the larger
        sta     DMTA
        tya
:       lsr     DMTA
        clc
        adc     DMTA
        rts

; -----------------------------------------------------------------------------
; dm_bear - A = DT_*, X = the slot -> FEANG, the bearing from the ship (foes.s
; foe_atan, the ship's convention), and DMDL/H, the distance in world units,
; max + min/2. Uses foes.s's think scratch: do_foes is over for the frame.
; -----------------------------------------------------------------------------
dm_bear:
        cmp     #DT_ROCK
        bne     @foe
        sec
        lda     OBJXL,x
        sbc     SHXL
        sta     FEDXL
        lda     OBJXH,x
        sbc     SHXH
        sta     FEDXH
        sec
        lda     OBJYL,x
        sbc     SHYL
        sta     FEDYL
        lda     OBJYH,x
        sbc     SHYH
        bra     @mag
@foe:   sec
        lda     FOEXL,x
        sbc     SHXL
        sta     FEDXL
        lda     FOEXH,x
        sbc     SHXH
        sta     FEDXH
        sec
        lda     FOEYL,x
        sbc     SHYL
        sta     FEDYL
        lda     FOEYH,x
        sbc     SHYH
@mag:   sta     FEDYH
        ldx     #2                      ; |d|, each axis: Y then X
@ab:    lda     FEDXH,x
        bpl     @pos
        sec
        lda     #0
        sbc     FEDXL,x
        sta     FEAXL,x
        lda     #0
        sbc     FEDXH,x
        bra     @hi
@pos:   lda     FEDXL,x
        sta     FEAXL,x
        lda     FEDXH,x
@hi:    sta     FEAXH,x
        dex
        dex
        bpl     @ab
        jsr     foe_atan
        ldx     #0                      ; X = the larger axis, Y = the smaller
        ldy     #2
        lda     FEAXL
        cmp     FEAYL
        lda     FEAXH
        sbc     FEAYH
        bcs     :+
        ldx     #2
        ldy     #0
:       lda     FEAXH,y
        lsr     a
        sta     DMDH
        lda     FEAXL,y
        ror     a
        clc
        adc     FEAXL,x
        sta     DMDL
        lda     DMDH
        adc     FEAXH,x
        sta     DMDH
        rts

        .popseg
