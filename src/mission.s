; =============================================================================
; mission.s - the sector's goals: two tracks of steps, the reminders, the gate
; =============================================================================
; The specification is docs/levels_missions.md (the user, 2026-11-30). A sector
; has TWO TRACKS that run side by side:
;
;   track A  the main goal: ONE step per level, built from the level's own
;            LVL_MISN / LVL_MPAR (rocks, enemies, both) by MSAREC below.
;   track B  the tutorial / story chain: up to four steps, a script in MSTAB.
;
; THE GATE OPENS WHEN BOTH TRACKS ARE FINISHED. A sector with no script has an
; empty track B, so it behaves as it always did.
;
; A STEP is MS_STEP bytes: COND (one of MC_*), PAR (its parameter), GOAL (an id:
; announced when the step begins and repeated every minute until it is done;
; 0 = none), DONE (an id said when it is done; 0 = none) and ACT (what happens
; besides - the flying finds, a wake-up) and REW (the pay, in HUNDREDS of points, 0 =
; none: score_add, paid once when the step is done - the user, 2026-12-04).
;
; THE VOICE: a goal is SPOKEN when it begins; its reminders come every
; MS_PERIOD ticks (a tick is 256 frames, ~59 s) and only every second one is
; spoken (the user, 2026-12-01). A silent reminder is the goal's TWIN, the id
; one above it: the same text with no phonemes (hud_game.s), so no code is spent
; on muting. EVERY GOAL IS SAID AT THE START, both tracks' (the user, 2026-12-01: otherwise the
; Saturnium is collected before the order to is heard); only the reminders are
; spaced, B's 30 s behind A's.
;
; WHERE IT RUNS, and why (2026-12-01: the resident areas were ~full): the engine
; is LOADER CODE (LDCODE, bank 8), run in the window once every 8 frames through
; ld_enter (LD_MS) from do_gate, and it reads its steps straight out of MSTAB in
; the same bank - so it keeps NO copy of a script: the whole state is the eight
; bytes below, in the run area. What lives under the window - the enemies, the
; Saturnium, the gate - it reaches by WCALL (ms_foes, ms_satn, ms_ld - which
; live under the window themselves - gate_open, indicate_msg), as the loader
; always does.
; =============================================================================

MC_ROCKS    = MS_ROCKS          ; COND: the rocks of classes 0..PAR are gone
MC_FOES     = MS_FOES           ; ...every enemy is dead (and none held back)
MC_OPEN     = MS_OPEN           ; ...nothing: done at once
MC_BOTH     = MS_BOTH           ; ...the rocks AND the enemies
MC_SATN     = 4                 ; ...the hold has what a teleport costs
MC_TELEP    = 5                 ; ...a teleport has been made since the sector began
MC_EV       = 6                 ; ...an event bit (MSEV) PAR is set by a hook
MC_LSR      = 7                 ; ...the laser has been taken
MC_EMP      = 8                 ; ...the EMP has been taken
MC_NEAR     = 9                 ; ...the ship is within PAR pages of the base, both
                                ;   ways; PAR bit 7: of the force field's centre
MC_TWDOWN   = 10                ; ...the tower has been taken down by the EMP (at least once)
MC_TWDEAD   = 11                ; ...the tower is destroyed
MC_EMPUSE   = 12                ; ...the EMP is being fired (its ring is growing: 31 frames,
                                ;   so the check every 8th frame cannot miss it)
MC_LSRUSE   = 13                ; ...the beam is lit (20 frames, the same)
MC_GHOST    = 14                ; ...PAR 0: a ghost rock found out (bumped or hit),
                                ;   or none left; PAR 1: none left (ms_ghost)

; ACT, what a finished step also does (ms_act, resident)
MA_FIND     = 1                 ; a FIND leaves the tower for the ship (pickup.s SPT_FIND)
MA_LIVES    = 2                 ; the ships lost come back: up to LIVES_START, at least one more
MA_POD      = 3                 ; MA_FIND, drawn as the escape capsule (EV_POD)
MA_REPORT   = 4                 ; a FIND leaves the SHIP for the BASE (EV_BASE)
MA_KLAX     = 5                 ; the discovery klaxon, and TIME STOPPED while it sounds (sfx.s)
MA_CAP      = $80               ; + n: the enemy cap (ghosts.s FCAP) becomes n - a
                                ;   sector held at FCAP 0 starts waking its reserve
MA_CAPK     = $40               ; ...+ this: and the discovery klaxon too (n is then under 64)

; the event bits the hooks set in MSEV
EV_FIND     = 1                 ; a find reached the ship (pickup.s pk_arrive)
EV_FFHIT    = 2                 ; the ship or its bullet struck the field (ffield.s)
EV_TOWER    = 4                 ; the tower came onto the screen (tw_seen)
EV_POD      = $40               ; not an event: the find is drawn as a capsule (pk_draw
                                ;   reads it as BIT's V)
EV_BASE     = $80               ; not an event: the find flies to the base (pk_aim,
                                ;   BIT's N)

MS_STEP     = 6
MS_PERIOD   = 14                ; ticks between reminders: 14 * 256 / 60.317 = 59 s
MS_END_ID   = $FF               ; a script's terminator; an offset: the track is finished
MS_WAIT     = 7                 ; after a step: 7 skipped calls, the 8th acts = 64 frames, ~1 s

; --- state: the run area, readable from the window (eight bytes) ----------------
        .pushseg
        .segment "CODE8"
MSI:    .byte   0, 0            ; each track's current step: its offset in MSTAB
MST:    .byte   0, 0            ; ticks to its next reminder; $FF = not announced yet
MSV:    .byte   0, 0            ; 1 = its next reminder is spoken, 0 = the silent twin
MSTP:   .byte   0               ; TPCNT at the sector's start
MSEV:   .byte   0               ; event bits, set by hooks (tsb), read by MC_EV
MSW:    .byte   0               ; calls (8 frames) still to wait: a second after a step

; tw_seen - ffield.s tw_frame, FX/FY = the tower's centre on the framebuffer: within
; 0..511 px both ways (on the screen or just off it) is EV_TOWER. Here and not in
; tw_frame because FFWALL is full; it keeps X and Y.
tw_seen:
        lda     FXH
        ora     FYH
        and     #$FE
        bne     @r
        lda     #EV_TOWER
        tsb     MSEV
@r:     rts
        .popseg

; -----------------------------------------------------------------------------
; Resident helpers: what the engine needs of the RAM under the window. Reached
; by WCALL, so A is the answer. They live UNDER the window themselves (SHAPES,
; $9800+, copied at power-on): WCALL has already turned the window off when it
; jumps, and nothing else ever calls them - so they cost no flight RAM at all.
; -----------------------------------------------------------------------------
        .pushseg
        .segment "SHAPES"
ms_satn:                                ; A = 1 when the hold has a teleport's worth
        lda     SATN
        cmp     #SATN_TP_COST
        lda     #$00
        rol     a
        rts
ms_foes:                                ; A = 1 when no enemy is left, held back or asleep
        lda     RSVN
        ora     GHN
        bne     @no
        ldx     NFOE                    ; FOEST 0 is dead or never filled
        beq     @yes
:       dex
        lda     FOEST,x
        bne     @no
        txa
        bne     :-
@yes:   lda     #$01
        rts
@no:    lda     #$00
        rts

; ms_ghost - A = 0: no ghost rock left; 1: some, none found out yet; 2: one found
; out (bumped, GH_SEEN, or hit, under its class's ROCK_HP - gh_lit's test). Walks
; the slots below NROCK, the field's high-water mark. Y kept; T0 clobbered.
ms_ghost:
        phy
        stz     T0
        ldx     NROCK
        beq     @end
@l:     dex
        lda     OBJTYPE,x
        bpl     @n                      ; not a ghost
        ldy     OBJSHP,x
        cpy     #BODY_SPIDER            ; a live rock: classes 0..4 (not dead, not
        bcs     @n                      ;   a carrier)
        lda     #1
        sta     T0
        lda     OBJTYPE,x
        and     #GH_SEEN
        bne     @f
        lda     OBJHP,x
        cmp     ROCK_HP,y
        bcc     @f
@n:     txa
        bne     @l
@end:   lda     T0
        bra     @r
@f:     lda     #2
@r:     ply
        rts

; ms_ld - A = 0: the tower's state (TWST), 1: the EMP's ring (EMPN) - both under the window.
ms_ld:  lsr     a
        lda     TWST
        bcc     @r
        lda     EMPN
@r:     rts
        .popseg

        .pushseg
        .segment "LDCODE"
; -----------------------------------------------------------------------------
; ms_win - LD_MS, from do_gate while the gate is closed, every 8th frame. Per
; track: is the step done? then its DONE message and on to the next; if not,
; announce it once, then remind. X = track (1 = B, 0 = A), Y = its step's offset.
; Both tracks finished: open the gate.
; -----------------------------------------------------------------------------
ms_win:
        lda     KLXT                    ; time stopped (sfx.s): the wait after a step
        bne     @hold                   ;   starts when it ends, so the next goal comes a
        lda     FRAME                   ;   second AFTER the klaxon
        and     #$07
        beq     @go
@hold:  rts
@go:    lda     MSW                     ; a step was just done: its line is on the bar,
        beq     @w0                     ;   and the next thing - the next goal, or the
        dec     MSW                     ;   gate - waits a second (MS_WAIT calls)
        rts
@w0:    ldx     #1
@trk:   ldy     MSI,x
        cpy     #MS_END_ID
        beq     @skip
        phx
        jsr     ms_eval                 ; (clobbers X)
        plx
        bcs     @done
        lda     MST,x
        inc     a
        beq     @ann                    ; $FF: not announced yet
        lda     FRAME                   ; a tick is 256 frames
        bne     @skip
        dec     MST,x
        bne     @skip
        lda     #MS_PERIOD
        sta     MST,x
        lda     MSV,x
        eor     #1
        sta     MSV,x
        lda     MSTAB+2,y               ; the goal...
        beq     @skip
        phy                             ; (the step's offset, for ms_goal)
        ldy     MSV,x                   ; ...as it is, or its silent twin
        bne     :+
        inc     a
:       ply
        jsr     ms_goal
        bra     @skip
@ann:   jsr     ms_ann
        bra     @skip
@done:  lda     MSTAB+3,y
        pha                             ; its own line, or 0: popped at @nx
        jsr     ms_say
        lda     MSTAB+4,y               ; ...and what else it does
        beq     @adv
        phx
        phy
        jsr     ms_act
        ply
        plx
@adv:   lda     MSTAB+5,y               ; the pay, hundreds
        beq     :+
        phx
        tax
        jsr     ms_pay
        plx
:       lda     #$FF
        sta     MST,x                   ; the next step announces itself
        txa
        beq     @fin                    ; track A has the one step
        tya
        clc
        adc     #MS_STEP
        tay
        lda     MSTAB,y
        cmp     #MS_END_ID
        bne     @nx
@fin:   ldy     #MS_END_ID
@nx:    tya
        sta     MSI,x
        pla                             ; the step's own line, or 0
        jmp     ms_fin                  ; tail: the wait starts, nothing more this call
@skip:  dex
        bpl     @trk
        lda     MSI                     ; both finished: the gate
        and     MSI+1
        cmp     #MS_END_ID
        bne     @out
        lda     MSW                     ; ...once MISSION ACCOMPLISHED has had its second
        bne     @out
        WCALL   gate_open
@out:   rts

; ms_fin - a step is done and its track advanced; A = the line it said itself, or 0.
; The last step of both tracks: MISSION ACCOMPLISHED (the gate follows after the
; wait). Any other with no line of its own: TASK COMPLETED. Then the wait, so the
; next goal comes a second later. Keeps X.
ms_fin: tay
        lda     MSI
        and     MSI+1
        cmp     #MS_END_ID
        beq     @all
        tya
        bne     @wt                     ; it said its own: no TASK COMPLETED
        lda     KLXT                    ; ...nor does a step the klaxon announced
        bne     @wt
        lda     #IM_TASK
        bra     @sy
@all:   lda     #IM_MISSION
@sy:    jsr     ms_say
@wt:    lda     #MS_WAIT
        sta     MSW
        lda     MSI,x                   ; this track has no step left: the OTHER track's
        cmp     #MS_END_ID              ;   goal is said again after the wait (its
        bne     @r                      ;   timers wound anew by ms_ann)
        txa
        eor     #1
        tax
        lda     #$FF
        sta     MST,x
        txa
        eor     #1
        tax
@r:     rts

ms_t0:  .byte   MS_PERIOD, MS_PERIOD + 7   ; the first reminder: B's is ~30 s behind A's

; ms_ann - X = a track, Y = its step: its goal said, and its reminders wound.
; Also gameover.s lb_hud's, for track A: the sector's line and A's goal are ONE
; message in two parts (the user, 2026-12-01), queued together so that nothing
; comes between them. Keeps X and Y.
ms_ann: lda     MSTAB+2,y
        jsr     ms_goal
        lda     ms_t0,x
        sta     MST,x
        lda     #1                      ; the next reminder is the silent one
        sta     MSV,x
        rts

; ms_goal - A = a step's goal line, said. A MC_BOTH step has two goals: the rocks'
; (its record's) and the enemies', IM_DEFEAT, the same voice or silent twin: A + 2.
; Preserves X and Y.
ms_goal:
        pha
        jsr     ms_say
        lda     MSTAB,y
        eor     #MC_BOTH
        beq     @both
        pla
        rts
@both:  pla
        clc
        adc     #IM_DEFEAT - IM_ROCKS
        ; falls into ms_say

; ms_say - A = a message id, 0 = none. Preserves X and Y.
ms_say: beq     @r
        phx
        WCALL   indicate_msg
        plx
@r:     rts

; ms_pay - X = hundreds of points onto the score. WCALL: score_add may queue EXTRA
; SHIP BONUS, and indicate_msg is under the window. Keeps Y; clobbers A and X.
ms_pay: lda     #100
        WCALL   score_add
        dex
        bne     ms_pay
        rts

; ms_act - A = MA_*, a finished step's action. Clobbers A, X, Y.
ms_act: tax
        bpl     :+
        and     #$7F                    ; MA_CAP + n
        pha
        and     #$3F
        sta     FCAP
        pla
        and     #MA_CAPK                ; MA_CAPK: the klaxon as well (5-2: the wreck seen)
        beq     @cr
        jmp     klx_start               ; tail
@cr:    rts
:       cmp     #MA_KLAX
        bne     :+
        jmp     klx_start               ; tail
:       cmp     #MA_REPORT
        bne     :+
        lda     #EV_BASE                ; the report: from the ship, to the base
        tsb     MSEV
        lda     SHXL
        sta     EXTXL
        lda     SHXH
        sta     EXTXH
        lda     SHYL
        sta     EXTYL
        lda     SHYH
        sta     EXTYH
        bra     @spawn
:       cmp     #MA_POD
        bne     :+
        lda     #EV_POD
        tsb     MSEV
        bra     @find
:       cmp     #MA_FIND
        bne     @lives
@find:
        ldx     CURLEV                  ; a find at the tower's middle: it is a pickup,
        lda     LVL_FF_XL,x             ;   so it homes on the ship from any distance
        sta     EXTXL
        lda     LVL_FF_XH,x
        sta     EXTXH
        lda     LVL_FF_YL,x
        sta     EXTYL
        lda     LVL_FF_YH,x
        sta     EXTYH
@spawn: lda     #SPT_FIND
        WCALL   pk_spawn
        rts
@lives: lda     LIVES                   ; up to LIVES_START, and at least one
        cmp     #LIVES_START
        bcc     @five
        cmp     #LIVES_MAX
        bcs     @r
        inc     LIVES
@r:     rts
@five:  lda     #LIVES_START
        sta     LIVES
        rts

; ms_eval - Y = a step's offset: C SET when its condition holds. Clobbers A, X.
; One routine a condition, by a table: they are not all near each other.
ms_eval:
        lda     MSTAB,y
        cmp     #MC_COUNT
        bcs     mev_open                ; a type nothing knows: open rather than a
        asl     a                       ;   sector with no exit
        tax
        jmp     (ms_ct,x)
ms_ct:  .addr   mev_rocks, mev_foes, mev_open, mev_both, mev_satn, mev_tel, mev_ev
        .addr   mev_lsr, mev_emp, mev_near, mev_twd, mev_twx, mev_empu, mev_lsru
        .addr   mev_ghost
MC_COUNT = (* - ms_ct) / 2
        .assert MC_COUNT = MC_GHOST + 1, error, "mission.s: ms_ct has a row for every MC_*"

mev_open:
        sec
        rts
mev_c:  cmp     #1                      ; C = the answer was 1 or more
        rts
mev_satn:
        WCALL   ms_satn
        bra     mev_c
mev_foes:
        WCALL   ms_foes
        bra     mev_c
mev_tel:
        lda     TPCNT
        eor     MSTP
        bra     mev_c                   ; C = they differ
mev_ev: lda     MSTAB+1,y
        and     MSEV
        bra     mev_c                   ; C = a bit of PAR is set
mev_lsr:
        lda     LSRHAVE
        bra     mev_c
mev_emp:
        lda     EMPHAVE
        bra     mev_c
mev_lsru:
        lda     LSRN
        bra     mev_c
mev_empu:
        lda     #1
        bra     mev_ld
mev_twd:
        lda     #0
mev_ld: WCALL   ms_ld
        bra     mev_c                   ; C = the tower is down / the ring is up
mev_ghost:
        WCALL   ms_ghost
        tax                             ; 0 none left, 1 all hidden, 2 one found
        beq     mev_open                ; none left: done, either PAR
        lda     MSTAB+1,y
        bne     mev_no                  ; PAR 1: some are left
        dex                             ; PAR 0: done once one is found
        bne     mev_open
        bra     mev_no
mev_twx:
        lda     #0
        WCALL   ms_ld
        cmp     #$FF                    ; C = dead
        rts
mev_rocks:
        ldx     MSTAB+1,y               ; classes PAR down to 0, all empty
:       lda     RKLIVE,x
        bne     mev_no
        dex
        bpl     :-
        sec
        rts
mev_both:
        jsr     mev_rocks               ; the rocks first; C clear = not yet
        bcs     mev_foes
        rts
mev_near:
        ldx     CURLEV                  ; the centre's high bytes: the base's, or
        lda     MSTAB+1,y               ;   with PAR bit 7 the field's
        bmi     @ff
        lda     LVL_BASE_XH,x
        sta     T0
        lda     LVL_BASE_YH,x
        bra     @c
@ff:    lda     LVL_FF_XH,x
        sta     T0
        lda     LVL_FF_YH,x
@c:     sta     T1
        lda     MSTAB+1,y
        and     #$7F
        tax                             ; X = the half-size, pages
        lda     SHXH
        sec
        sbc     T0
        jsr     @in
        bcc     mev_no
        lda     SHYH
        sec
        sbc     T1
@in:    bpl     :+                      ; |d| (one short when negative: a page)
        eor     #$FF
:       sta     T0
        cpx     T0                      ; C set: within
        rts
mev_no: clc
        rts

; -----------------------------------------------------------------------------
; ms_load - level_begin's step, after gate_load. Both tracks at their first step,
; nothing announced, the teleports counted from here.
; -----------------------------------------------------------------------------
ms_load:
        lda     CURLEV
        asl     a                       ; track A's record: MS_STEP (6) bytes a level
        adc     CURLEV
        asl     a
        sta     MSI
        .assert MS_STEP = 6, error, "mission.s: ms_load computes CURLEV * 6"
        ldx     CURLEV
        ldy     LVL_MSO,x               ; track B's script, if the level has one
        lda     MSTAB,y
        cmp     #MS_END_ID
        bne     :+
        ldy     #MS_END_ID
:       sty     MSI+1
        lda     #$FF                    ; both announce themselves at once, behind the
        sta     MST                     ;   sector's own line
        sta     MST+1
        lda     TPCNT
        sta     MSTP
        stz     MSEV
        stz     MSW
        stz     RSVQ                   ; ...and no wake queued from the last one
        ldx     CURLEV                  ; THE RADAR shows the rocks the WHOLE
        ldy     LVL_MSO,x               ;   mission asks for (the user,
@rc:    lda     MSTAB,y                 ;   2026-12-01): gate_load took track A's,
        cmp     #MS_END_ID              ;   and any track B step on rocks widens
        beq     @rd                     ;   RADCL to its classes 0..PAR
        cmp     #MC_ROCKS
        beq     @rk
        cmp     #MC_BOTH
        bne     @rn
@rk:    ldx     MSTAB+1,y
        inx
        cpx     RADCL
        bcc     @rn
        stx     RADCL
@rn:    tya
        clc
        adc     #MS_STEP
        tay
        bra     @rc
@rd:    rts

; =============================================================================
; The script table (bank 8, with the levels): track A's record for every level,
; then the scripts of track B - MSTEP rows ending in MSEND - and LVL_MSO, which
; says which script a level has. Offsets are bytes: MSTAB must stay under 255.
; =============================================================================
.macro  MSTEP   cond, par, goal, done, act, rew
        .byte   cond, par, goal, done, act, rew
.endmacro
.macro  MSEND
        .byte   MS_END_ID
.endmacro
.macro  MSAREC  m, p, rew               ; track A: the mission as one step. The goal says
        .byte   m, p, ((m = MS_ROCKS) | (m = MS_BOTH)) * IM_ROCKS + (m = MS_FOES) * IM_DEFEAT, 0, 0, rew
.endmacro

MSTAB:
        MSAREC  L0_MISN,  L0_MPAR, 0           ; SECTOR ZERO
        MSAREC  L1_MISN,  L1_MPAR, 10
        MSAREC  L2_MISN,  L2_MPAR, 5
        MSAREC  L3_MISN,  L3_MPAR, 5
        MSAREC  L4_MISN,  L4_MPAR, 5
        MSAREC  L5_MISN,  L5_MPAR, 5
        MSAREC  L6_MISN,  L6_MPAR, 10
        MSAREC  L7_MISN,  L7_MPAR, 5
        MSAREC  L8_MISN,  L8_MPAR, 5
        MSAREC  L9_MISN,  L9_MPAR, 10
        MSTEP   MC_FOES, L10_MPAR, IM_DEFBASE, IM_BASESEC, 0, 15 ; 4-1: the base under siege
                                        ;   says so, and BASE SECURED comes before
                                        ;   EXIT GATE OPEN (the same pass opens it)
        .assert L10_MISN = MS_FOES, error, "mission.s: 4-1's own track A record is MC_FOES"
        MSAREC  L11_MISN, L11_MPAR, 10
        MSAREC  L12_MISN, L12_MPAR, 5
        MSAREC  L13_MISN, L13_MPAR, 10
        MSAREC  L14_MISN, L14_MPAR, 5
        MSAREC  L15_MISN, L15_MPAR, 10
        .assert * - MSTAB = NLEVELS * MS_STEP, error, "mission.s: MSAREC is not one record a level"

MS_S0   = * - MSTAB                     ; no track B
        MSEND
MS_S1   = * - MSTAB                     ; 1-2: the teleport
        MSTEP   MC_SATN,   0, IM_SMALL, IM_TPAV, 0, 2
        MSTEP   MC_TELEP,  0, IM_TPDO,  0,       0, 2
        MSEND
MS_S2   = * - MSTAB                     ; 2-2: the laser
        MSTEP   MC_LSR,    0, IM_PULSAR, 0, 0, 2
        MSTEP   MC_LSRUSE, 0, IM_LSRUSE, 0, 0, 2
        MSEND
MS_S3   = * - MSTAB                     ; 2-3: the report to the base
        MSTEP   MC_FOES,   0, IM_DEFEAT, 0, 0, 0
        MSTEP   MC_NEAR,  12, IM_REPORT, 0, MA_REPORT, 0  ; the report leaves the ship...
        MSTEP   MC_EV,     EV_FIND, 0, IM_DELIV, 0, 5     ; ...and lands in the base
        MSEND
MS_S4   = * - MSTAB                     ; 3-1: the EMP
        MSTEP   MC_EMP,    0, IM_MINE, 0, 0, 2
        MSTEP   MC_EMPUSE, 0, IM_EMPUSE, 0, 0, 2
        MSEND
MS_S5   = * - MSTAB                     ; 3-2: the tower gives up its pilots
        MSTEP   MC_TWDOWN, 0, IM_TWOFF, 0, MA_POD, 5
        MSTEP   MC_EV,     EV_FIND, 0, IM_PILOTS, MA_LIVES, 5
        MSEND
MS_S6   = * - MSTAB                     ; 4-3: the tower's data
        MSTEP   MC_ROCKS,  2, IM_BIGROCK, 0, 0, 5
        MSTEP   MC_TWDOWN, 0, IM_TWOFF, IM_TWDIS, 0, 5
        MSTEP   MC_TWDEAD, 0, IM_TWKILL, 0, MA_FIND, 10
        MSTEP   MC_EV,     EV_FIND, 0, IM_DATA, 0, 5
        MSEND
MS_S7   = * - MSTAB                     ; 1-3: the ghost rocks
        MSTEP   MC_GHOST,  0, IM_ANOM, IM_ANFND, MA_KLAX, 5   ; found: the klaxon, time stands, THEN the line
        MSTEP   MC_GHOST,  1, IM_GHROCK, 0, 0, 5
        MSEND
MS_S8   = * - MSTAB                     ; 2-1: into the field, a look at the tower
        MSTEP   MC_EV,     EV_FFHIT, IM_EXPLORE, 0, MA_KLAX, 2  ; the field touched: klaxon, time stands, no TASK COMPLETED
        MSTEP   MC_NEAR,   $80 | 44, IM_TPFF, 0, 0, 5     ; inside: the square in R's circle
        MSTEP   MC_EV,     EV_TOWER, IM_TOWER, IM_TWLOC, MA_CAP | 8, 0  ; the UFO by the exit
        MSEND
MS_S9   = * - MSTAB                     ; 5-2: the report wakes them (FCAP 0 until then)
        MSTEP   MC_NEAR,  12, IM_REPORT, 0, MA_CAP | MA_CAPK | 12, 5
        MSEND
        .assert * - MSTAB < 255, error, "mission.s: an offset into MSTAB is a byte"

; LVL_MSO: the script of each level, by CURLEV (0..NLEVELS-1)
LVL_MSO:    .byte   MS_S0                                       ; SECTOR ZERO
            .byte   MS_S0, MS_S1, MS_S7                         ; 1-1 .. 1-3
            .byte   MS_S8, MS_S2, MS_S3                         ; 2-1 .. 2-3
            .byte   MS_S4, MS_S5, MS_S0                         ; 3-1 .. 3-3
            .byte   MS_S0, MS_S0, MS_S6                         ; 4-1 .. 4-3
            .byte   MS_S0, MS_S9, MS_S0                         ; 5-1 .. 5-3
        .assert * - LVL_MSO = NLEVELS, error, "mission.s: LVL_MSO is not one byte a level"
        .popseg

; -----------------------------------------------------------------------------
; The texts. IM_ROCKS and IM_DEFEAT say what the demo's two goals did, so they
; share those texts and phonemes; a twin (id + 1) is the same text, silent.
; -----------------------------------------------------------------------------
        .pushseg
        .segment "MSGDATA"
IM_SMALL_S: .byte   "BREAK SMALL ROCKS FOR SATURNIUM", 0
IM_TPAV_S:  .byte   "TELEPORT AVAILABLE", 0
IM_TPDO_S:  .byte   "DOUBLE CLICK 2ND FIRE TO TELEPORT", 0
IM_PULSAR_S:    .byte   "DESTROY A PULSAR, TAKE ITS LASER", 0
IM_LSRUSE_S:    .byte   "USE 2ND FIRE TO ARM THE LASER", 0
IM_MINE_S:      .byte   "DESTROY A MINE, TAKE ITS EMP", 0
IM_EMPUSE_S:    .byte   "PRESS BOTH FIRE BUTTONS FOR EMP", 0
IM_TWOFF_S:     .byte   "USE EMP TO DISABLE THE TOWER", 0
IM_BIGROCK_S:   .byte   "CLEAR BIG ROCKS INSIDE THE FIELD", 0
IM_TWKILL_S:    .byte   "DESTROY THE TOWER TO GET THE DATA", 0
IM_REPORT_S:    .byte   "REPORT TO BASE", 0
IM_PILOTS_S:    .byte   "PILOTS RESCUED", 0
IM_TWDIS_S:     .byte   "TOWER DEFENCE DISABLED", 0
IM_DATA_S:      .byte   "ALIEN DATA PICKED UP", 0
IM_DELIV_S:     .byte   "REPORT DELIVERED", 0
IM_ANOM_S:      .byte   "FIND THE ANOMALY", 0
IM_ANFND_S:     .byte   "ANOMALY FOUND", 0
IM_GHROCK_S:    .byte   "DESTROY GHOST ROCKS FOR SAMPLES", 0
IM_EXPLORE_S:   .byte   "EXPLORE THE AREA", 0
IM_TPFF_S:      .byte   "TELEPORT TO PENETRATE THE FORCE FIELD", 0
IM_TOWER_S:     .byte   "FIND THE ALIEN TOWER", 0
IM_TWLOC_S:     .byte   "ALIEN TOWER LOCATED", 0
IM_DEFBASE_S:   .byte   "DEFEND THE BASE, DESTROY ALL ENEMIES", 0
IM_BASESEC_S:   .byte   "BASE SECURED", 0
IM_TASK_S:      .byte   "TASK COMPLETED", 0
IM_MISSION_S:   .byte   "MISSION ACCOMPLISHED", 0
        .popseg
