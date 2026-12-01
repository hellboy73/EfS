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
; besides - RESERVED, nothing reads it yet: the flying finds, a wake-up).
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
; Saturnium, the gate - it reaches by WCALL (ms_foes, ms_satn, gate_open,
; indicate_msg), as the loader always does.
; =============================================================================

MC_ROCKS    = MS_ROCKS          ; COND: the rocks of classes 0..PAR are gone
MC_FOES     = MS_FOES           ; ...every enemy is dead (and none held back)
MC_OPEN     = MS_OPEN           ; ...nothing: done at once
MC_BOTH     = MS_BOTH           ; ...the rocks AND the enemies
MC_SATN     = 4                 ; ...the hold has what a teleport costs
MC_TELEP    = 5                 ; ...a teleport has been made since the sector began
MC_EV       = 6                 ; ...an event bit (MSEV) PAR is set by a hook

MS_STEP     = 5
MS_PERIOD   = 14                ; ticks between reminders: 14 * 256 / 60.317 = 59 s
MS_END_ID   = $FF               ; a script's terminator; an offset: the track is finished

; --- state: the run area, readable from the window (eight bytes) ----------------
        .pushseg
        .segment "CODE8"
MSI:    .byte   0, 0            ; each track's current step: its offset in MSTAB
MST:    .byte   0, 0            ; ticks to its next reminder; $FF = not announced yet
MSV:    .byte   0, 0            ; 1 = its next reminder is spoken, 0 = the silent twin
MSTP:   .byte   0               ; TPCNT at the sector's start
MSEV:   .byte   0               ; event bits, set by hooks (tsb), read by MC_EV
        .popseg

; -----------------------------------------------------------------------------
; Resident helpers: what the engine needs of the RAM under the window. Reached
; by WCALL, so A is the answer.
; -----------------------------------------------------------------------------
        .pushseg
        .segment "CODE6"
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
        lda     FRAME
        and     #$07
        beq     @go
        rts
@go:    ldx     #1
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
        ldy     MSV,x                   ; ...as it is, or its silent twin
        bne     @say
        inc     a
@say:   jsr     ms_say
        bra     @skip
@ann:   lda     MSTAB+2,y
        jsr     ms_say
        lda     ms_t0,x
        sta     MST,x
        lda     #1                      ; the next reminder is the silent one
        sta     MSV,x
        bra     @skip
@done:  lda     MSTAB+3,y
        jsr     ms_say
        lda     #$FF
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
@skip:  dex
        bpl     @trk
        lda     MSI                     ; both finished: the gate
        and     MSI+1
        cmp     #MS_END_ID
        bne     @out
        WCALL   gate_open
@out:   rts

ms_t0:  .byte   MS_PERIOD, MS_PERIOD + 7   ; the first reminder: B's is ~30 s behind A's

; ms_say - A = a message id, 0 = none. Preserves X and Y.
ms_say: beq     @r
        phx
        WCALL   indicate_msg
        plx
@r:     rts

; ms_eval - Y = a step's offset: C SET when its condition holds. Clobbers A, X.
ms_eval:
        lda     MSTAB,y
        beq     @rocks
        cmp     #MC_FOES
        beq     @foes
        cmp     #MC_BOTH
        beq     @both
        cmp     #MC_SATN
        beq     @satn
        cmp     #MC_TELEP
        beq     @tel
        cmp     #MC_EV
        beq     @ev
        sec                             ; MC_OPEN, or a type nothing knows:
        rts                             ;   open rather than a sector with no exit
@satn:  WCALL   ms_satn
        bra     @c
@foes:  WCALL   ms_foes
@c:     cmp     #1                      ; C = the answer was 1
        rts
@tel:   lda     TPCNT
        eor     MSTP
        cmp     #1                      ; C = they differ
        rts
@ev:    lda     MSTAB+1,y
        and     MSEV
        cmp     #1                      ; C = a bit of PAR is set
        rts
@rocks: ldx     MSTAB+1,y               ; classes PAR down to 0, all empty
:       lda     RKLIVE,x
        bne     @no
        dex
        bpl     :-
        sec
        rts
@both:  jsr     @rocks                  ; the rocks first; C clear = not yet, and
        bcs     @foes                   ;   that C comes straight back out
@no:    clc
        rts

; -----------------------------------------------------------------------------
; ms_load - level_begin's step, after gate_load. Both tracks at their first step,
; nothing announced, the teleports counted from here.
; -----------------------------------------------------------------------------
ms_load:
        lda     CURLEV
        sta     MSI
        asl     a                       ; track A's record: five bytes a level
        asl     a
        adc     CURLEV
        sta     MSI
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
        rts

; =============================================================================
; The script table (bank 8, with the levels): track A's record for every level,
; then the scripts of track B - MSTEP rows ending in MSEND - and LVL_MSO, which
; says which script a level has. Offsets are bytes: MSTAB must stay under 255.
; =============================================================================
.macro  MSTEP   cond, par, goal, done, act
        .byte   cond, par, goal, done, act
.endmacro
.macro  MSEND
        .byte   MS_END_ID
.endmacro
.macro  MSAREC  m, p                    ; track A: the mission as one step. The goal says
        .byte   m, p, ((m = MS_ROCKS) | (m = MS_BOTH)) * IM_ROCKS + (m = MS_FOES) * IM_DEFEAT, 0, 0
.endmacro

MSTAB:
        MSAREC  L0_MISN,  L0_MPAR
        MSAREC  L1_MISN,  L1_MPAR
        MSAREC  L2_MISN,  L2_MPAR
        MSAREC  L3_MISN,  L3_MPAR
        MSAREC  L4_MISN,  L4_MPAR
        MSAREC  L5_MISN,  L5_MPAR
        MSAREC  L6_MISN,  L6_MPAR
        MSAREC  L7_MISN,  L7_MPAR
        MSAREC  L8_MISN,  L8_MPAR
        MSAREC  L9_MISN,  L9_MPAR
        MSAREC  L10_MISN, L10_MPAR
        MSAREC  L11_MISN, L11_MPAR
        MSAREC  L12_MISN, L12_MPAR
        MSAREC  L13_MISN, L13_MPAR
        MSAREC  L14_MISN, L14_MPAR
        MSAREC  L15_MISN, L15_MPAR
        MSAREC  L16_MISN, L16_MPAR
        MSAREC  L17_MISN, L17_MPAR
        MSAREC  L18_MISN, L18_MPAR
        MSAREC  L19_MISN, L19_MPAR
        MSAREC  L20_MISN, L20_MPAR
        .assert * - MSTAB = NLEVELS * MS_STEP, error, "mission.s: MSAREC is not one record a level"

MS_S0   = * - MSTAB                     ; no track B
        MSEND
MS_S1   = * - MSTAB                     ; 1-2: the teleport
        MSTEP   MC_SATN,   0, IM_SMALL, IM_TPAV, 0
        MSTEP   MC_TELEP,  0, IM_TPDO,  0,       0
        MSEND
        .assert * - MSTAB < 255, error, "mission.s: an offset into MSTAB is a byte"

; LVL_MSO: the script of each level, by CURLEV (0..NLEVELS-1)
LVL_MSO:    .byte   MS_S0, MS_S0, MS_S0, MS_S0, MS_S0, MS_S0    ; the test levels
            .byte   MS_S0, MS_S1, MS_S0                         ; 1-1 .. 1-3
            .byte   MS_S0, MS_S0, MS_S0                         ; 2-1 .. 2-3
            .byte   MS_S0, MS_S0, MS_S0                         ; 3-1 .. 3-3
            .byte   MS_S0, MS_S0, MS_S0                         ; 4-1 .. 4-3
            .byte   MS_S0, MS_S0, MS_S0                         ; 5-1 .. 5-3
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
        .popseg
