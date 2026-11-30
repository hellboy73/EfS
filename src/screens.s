; =============================================================================
; screens.s - the power-on INTRO, the TITLE screen, and the line into the game
; =============================================================================
; SCR_STATE decides what a frame is. SC_PLAY is 0 and is the game exactly as it
; was: cart_frame tests the byte once and falls straight into the flight. Every
; other value hands the whole frame to scr_frame here, before any of the game's
; passes run, so while a screen is up the world is not simulated, not drawn and
; not paid for.
;
;   SC_INTRO   black; the MAD-65 logo; MISSION / ASTEROID / DESTRUCTION revealed
;              one at a time, each on a note of the MAD-65 jingle (music.s);
;              then the blinder. Power-on only: the demo's loops (game over,
;              the ending) come back with SCR_SKIP set, which takes the same
;              dark-and-clear steps and goes straight on to the title
;   SC_TLOAD   the title picture streamed onto the background under the blinder
;   SC_TITLE   the picture, the marquee one line above the bottom, the title
;              song (music.s, started on the frame the picture is shown), and
;              FIRE
;
; THE PICTURES ARE BACKGROUND, SENT COMPRESSED. Both go through the transport
; block (MAD-65 CPU OS): RECT_BG_BEGIN arms the rectangle, then RECT_BG_CART
; sends one RLE band at a time straight out of the cartridge, and the GPU
; expands it. tools/artgen.py cut them into bands and packed the bands into
; banks 5-6; the runtime only walks its table (art_step). No CPU1 RAM holds a
; pixel of either.
;
; THE BLINDER hides every stream-in. It goes on before a picture's first band
; and comes off two frames after its last, which is when the OS's replay of
; that band has landed in the second of the two background buffers - so a
; picture is only ever seen whole.
;
; WHERE IT LIVES. The code is UICODE, SCREENRAM - the overlay's SCREEN tenant
; (overlay.s), cart_loaded over CODE5/CODE6's FIELDRAM whenever SCR_STATE is
; not SC_PLAY (frame_body, main.s); the bootstrap does not copy it any more.
; Its state is in KEEP (hiscore.s), straight after the hiscore table: always
; mapped, no bracket, and a pointer into it may be handed to the OS. The state
; is set by scr_boot from cart_init, because KEEP holds the CPU OS demo's
; bytes on entry.
; =============================================================================

SC_PLAY     = 0
SC_INTRO    = 1
SC_TLOAD    = 2
SC_TITLE    = 3
SC_SECTOR   = 4                 ; SECTOR COMPLETED - gate.s sector_frame
SC_TUNNEL   = 5                 ; the tunnel - tunnel.s tunnel_frame (TUNRAM)
SC_LSEL     = 6                 ; SECTOR SELECT, after the title's FIRE (LSEL_ON)
SC_BRIEF    = 7                 ; the SECTOR PICTURE before a sector (LSEL_ON)

VR_BLIND_OFF = 4                ; API_GPU_VREG sub-ops (MAD65_CPU_OS.md)
VR_BLIND_ON  = 5

; --- the intro, in the player's portrait view --------------------------------
; The logo is 128 x 82 (the site's) and the Makefile places it at portrait (22,158): its right
; edge on the screen's centre line (x 150) and flush to the bottom (158..239).
; The words start one cell right of that line: VTEXT puts cell X at 2 + 8X px.
INTRO_COL   = 19                ; x 154
INTRO_LINE  = 23                ; lines 23 / 25 / 27 = y 184..223, the logo's middle
SETTLE      = 2                 ; frames for a background write's replay to land

; --- WHEN, in FRAMES SINCE THE LOGO WAS REVEALED -----------------------------
; (FRAME, zeroed on the reveal; 60.317 Hz.) The jingle is started on that same
; frame (jingle_start, music.s) and plays a note every INTRO_TICK - so the logo
; comes with the first and each word with the next, Dino Run's beat. The jingle
; does not read these, nor these the jingle: change one, change the other. The
; logo is held INTRO_END frames in all, as Dino Run holds its own, and then the
; title streams in under the blinder and is shown the frame it has landed.
INTRO_TICK  = 20                ; 0.33 s: the jingle's beat (16 frames a note,
                                ;   4 of silence)
INTRO_W1    = 1 * INTRO_TICK    ; MISSION
INTRO_W2    = 2 * INTRO_TICK    ; ASTEROID
INTRO_W3    = 3 * INTRO_TICK    ; DESTRUCTION, on the chord
INTRO_END   = 175               ; dark, and the title loads (~13 frames)
        .assert INTRO_END < 256, error, "screens.s: the intro's clock is FRAME's low byte"
        .assert INTRO_W3 < INTRO_END, error, "screens.s: the last word would come after the screen has gone dark"

; --- the marquee --------------------------------------------------------------
SC_LINE     = 48                ; one above the bottom line of the 37 x 50 VTEXT grid
SC_WIN      = 39                ; 37 visible cells + the two guard cells a
                                ;   character enters from the right through
SC_SPEED    = 1                 ; px a frame
SC_TERM     = $FF

; --- PUSH FIRE ---------------------------------------------------------------
; On the image layer, drawn on the frames it is lit and simply not drawn on the
; others - so a blink costs nothing to switch off, and nothing to clean up when
; FIRE ends the title.
PF_DELAY    = 603               ; frames of title before it starts: 10 s
PF_ON       = 30                ; frames lit...
PF_OFF      = 30                ; ...and dark
PF_LINE     = 1                 ; one below the top line
PF_COL      = (37 - (pf_text_end - pf_text - 1)) / 2   ; centred: cell 14

; --- state, in KEEP straight after the hiscore table ---------------------------
SCR_STATE   = HOF_END           ; SC_*
SCR_PH      = HOF_END + 1       ; the step inside the state
SCR_T       = HOF_END + 2       ; frames counted inside a step
SCR_BI      = HOF_END + 3       ; art_step: the next band's offset in ART_TAB
SCR_BE      = HOF_END + 4       ; ...and the picture's end
SC_PTRL     = HOF_END + 5       ; the marquee's first character in SC_MSG
SC_PTRH     = HOF_END + 6
SC_SCRL     = HOF_END + 7       ; ...and how many px it has slid left, 0-7
PF_WAITL    = HOF_END + 8       ; frames of title left before PUSH FIRE, 16-bit
PF_WAITH    = HOF_END + 9
PF_PH       = HOF_END + 10      ; ...then the blink's place, 0..PF_ON+PF_OFF-1
JOYPORT     = HOF_END + 11      ; THE PLAYING PORT, as an offset from JOY1: 0 is
                                ;   port 1, JOY2-JOY1 is port 2. Set by the FIRE
                                ;   that starts a game, from either port, and
                                ;   read by everything that reads a stick
                                ;   (input.s, gameover.s, sfx.s) as JOY1,x -
                                ;   CETAS's joy_port. Port 1 from power-on
SCR_SKIP    = HOF_END + 12      ; nonzero: no intro - FIRE skipped it, or the
                                ;   demo has looped back (gameover.s, gate.s)
                                ;   and the logo is for power-on only
SC_BUF      = HOF_END + 13      ; SC_WIN characters + NUL, handed to VTEXT
        .assert JOY2 - JOY1 = 3 && JOY2_PRESS - JOY1_PRESS = 3 && JOY2_PREV - JOY1_PREV = 3, error, "screens.s: JOYPORT indexes the two ports' triples by one stride"
LSEL        = SC_BUF + SC_WIN + 1 ; the SECTOR SELECT's pick, 0..LV_COUNT-1
                                ;   (1-1 .. 5-3) - kept across games, so the
                                ;   next one offers the sector last flown; read
                                ;   by lg_head (gameover.s) for the new game
LSREP       = LSEL + 1          ; frames a held stick has left before it steps
BRFNEW      = LSREP + 1         ; nonzero: the sector picture up is a NEW
                                ;   GAME's (lsel_frame), so its FIRE starts one;
                                ;   zero: the next sector's (the tunnel)
SCR_END     = BRFNEW + 1
        .assert SCR_END <= DEMO_TOP, error, "screens.s: the screens' state runs out of KEEP"
        .assert SC_PLAY = 0, error, "screens.s: cart_frame tests SCR_STATE for zero"

        .pushseg

        .include "brief_art.s"          ; GENERATED - the sector pictures (briefgen.py) -
                                        ;   in every build, so the banks are the same
        .include "screens_art.s"        ; GENERATED - the pictures (artgen.py)
.if LSEL_ON
        .segment "UICODE"               ; (it is already - straight after ART_TAB)
; The sector picture's band table, in RAM: brief_frame copies ONE picture's out of
; the bank it is in (brief_art.s) and arms it like the title. RIGHT AFTER ART_TAB
; on purpose, and its geometry row right after that, so ART_RUNTIME's art_arm /
; art_step take it as one more picture - their indexes are bytes.
BRF_TAB:    .res    BRF_TLEN
BRF_GEO:    .byte   BRF_XB, BRF_WB, 0, BRF_H, BRF_TAB - ART_TAB, BRF_TAB - ART_TAB + BRF_TLEN
ART_BRF     = BRF_GEO - ART_GEO
        .assert BRF_TAB - ART_TAB + BRF_TLEN < 256 && ART_BRF < 250, error, "screens.s: the sector picture's table is past art_step's byte index"
.endif
        .include "scroller_text.s"      ; SC_MSG - the marquee's text, by hand

        .segment "UICODE"

; -----------------------------------------------------------------------------
; scr_boot - from cart_init: the machine powers on into the intro.
; -----------------------------------------------------------------------------
scr_boot:
.if TUNTEST
        lda     #SC_TUNNEL              ; make run-tunnel: straight into the tunnel
.else
        lda     #SC_INTRO
.endif
        sta     SCR_STATE
        stz     SCR_PH
        stz     JOYPORT                 ; port 1 until a FIRE says otherwise
        stz     SCR_SKIP                ; (LSEL is zeroed by ld_power_on, main.s)
        rts

; -----------------------------------------------------------------------------
; scr_frame - the whole frame while SCR_STATE is not SC_PLAY.
; -----------------------------------------------------------------------------
scr_frame:
        lda     SCR_STATE
        cmp     #SC_SECTOR
        bne     :+
        jmp     sector_frame
:
.if LSEL_ON
        cmp     #SC_LSEL
        bne     :+
        jmp     lsel_frame
:       cmp     #SC_BRIEF
        bne     :+
        jmp     brief_frame
:
.endif
        cmp     #SC_TITLE
        bne     :+
        jmp     title_frame
:       cmp     #SC_TLOAD
        bne     intro_frame
        jmp     tload_frame

; -----------------------------------------------------------------------------
; intro_frame
; -----------------------------------------------------------------------------
intro_frame:
        lda     SCR_PH
        bne     @p1
        lda     #VR_BLIND_ON            ; step 0: hide the OS's boot screen and
        jsr     API_GPU_VREG            ;   clear it off the background
        jsr     API_GPU_CLEARBG
        jsr     API_VGM_STOP            ; whatever was playing (back from a demo
        jmp     @next                   ;   loop: the title song may still be)

@p1:    cmp     #1                      ; step 1: the clear's replay lands, then
        bne     @p2                     ;   the logo's rectangle is armed
        jsr     @tick
        bcc     @ret
        lda     SCR_SKIP                ; ...unless this is the demo coming back:
        beq     :+                      ;   the logo is power-on's, the title next
        jmp     @tload
:       ldx     #ART_LOGO
        jsr     art_arm
        bra     @next

@p2:    cmp     #2                      ; step 2: the logo's band(s)
        bne     @p3
        jsr     art_step
        bcs     @ret
        bra     @next

@p3:    cmp     #3                      ; step 3: their replay lands - then the
        bne     @p4                     ;   blinder comes off on a finished logo
        jsr     @tick
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        stz     FRAME                   ; the cues below count from the reveal,
        stz     FRAME+1                 ;   and the jingle's notes from the same
        jsr     jingle_start            ;   frame (it sounds on the next tick)
        bra     @next

@p4:    lda     JOY1_PRESS              ; FIRE on EITHER port skips the rest -
        ora     JOY2_PRESS              ;   from here, once the logo is up, and
        and     #JOY_FIRE               ;   not in the five frames before: those
        beq     @words                  ;   have the logo's band pending, and the
        lda     #1                      ;   title may not re-arm the rectangle
        sta     SCR_SKIP                ;   under a band awaiting its replay
        bra     @dark
@words: ldx     SCR_T                   ; step 4: SCR_T is the next word, and a
        cpx     #3                      ;   word goes out once FRAME has reached
        bcs     @end                    ;   its cue - reached, not equalled, so a
        lda     FRAME                   ;   logo that landed late cannot make a
        cmp     intro_cue,x             ;   word miss its frame and never appear
        bcc     @ret
        inc     SCR_T
        bra     @word                   ; (one a frame at most - the cues are a
                                        ;   tick apart)
@end:   lda     FRAME
        cmp     #INTRO_END
        bcc     @ret
@dark:  lda     #VR_BLIND_ON            ; 3 s: the screen goes dark, and the
        jsr     API_GPU_VREG            ;   title streams in behind it
@tload: lda     #SC_TLOAD
        sta     SCR_STATE
        stz     SCR_PH
@ret:   rts

; One word on the background: static strings, so the OS's replay of the pointer
; on the next frame reads the same bytes (the replay contract), and the cues are
; INTRO_TICK apart, so no two background lines go out on adjacent frames.
@word:  lda     #INTRO_COL
        sta     OS_ARG+0
        lda     intro_line,x
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     intro_lo,x
        sta     OS_ARG+3
        lda     intro_hi,x
        sta     OS_ARG+4
        jmp     API_GPU_VTEXT_BG

@next:  inc     SCR_PH
        stz     SCR_T
        rts

; C SET once SETTLE frames have been counted in this step.
@tick:  inc     SCR_T
        lda     SCR_T
        cmp     #SETTLE
        rts

intro_cue:  .byte   INTRO_W1, INTRO_W2, INTRO_W3
intro_line: .byte   INTRO_LINE, INTRO_LINE + 2, INTRO_LINE + 4
intro_lo:   .byte   <intro_w1, <intro_w2, <intro_w3
intro_hi:   .byte   >intro_w1, >intro_w2, >intro_w3
intro_w1:   .byte   "MISSION", 0
intro_w2:   .byte   "ASTEROID", 0
intro_w3:   .byte   "DESTRUCTION", 0
        .assert INTRO_COL + (intro_w3 - intro_w2) <= 37, error, "screens.s: DESTRUCTION runs off the VTEXT grid"

; -----------------------------------------------------------------------------
; tload_frame - the title picture, under the blinder the intro left on.
; -----------------------------------------------------------------------------
tload_frame:
        lda     SCR_PH
        bne     @p1
        ldx     #ART_TITLE
        jsr     art_arm
        inc     SCR_PH
        stz     SCR_T                   ; art_step's replay flag starts clear
        rts

@p1:    cmp     #1
        bne     @p2
        jsr     art_step
        bcs     @ret
        inc     SCR_PH
        stz     SCR_T
@ret:   rts

@p2:    inc     SCR_T                   ; the last band's replay has landed...
        lda     SCR_T
        cmp     #SETTLE
        bcc     @ret                    ;   - it is shown, and the song starts
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        jsr     API_VGM_STOP            ; the jingle's silence, or its chord if
        jsr     music_start             ;   FIRE cut the intro short (music.s)
        lda     #<SC_MSG                ; the marquee from the top of its text
        sta     SC_PTRL
        lda     #>SC_MSG
        sta     SC_PTRH
        stz     SC_SCRL
        lda     #<PF_DELAY              ; ...and PUSH FIRE's wait from the frame
        sta     PF_WAITL                ;   the picture is shown
        lda     #>PF_DELAY
        sta     PF_WAITH
        lda     #$FF                    ; the blink's first step lands on 0: lit
        sta     PF_PH
        lda     #SC_TITLE
        sta     SCR_STATE
        rts

; -----------------------------------------------------------------------------
; title_frame - the marquee, and FIRE starts a game.
; -----------------------------------------------------------------------------
title_frame:
        jsr     marquee
        jsr     push_fire
        ldx     #0                      ; FIRE on either port - and the port it
        lda     JOY1_PRESS              ;   came from is the one that plays
        and     #JOY_FIRE               ;   (JOYPORT). Port 1 wins a tie
        bne     @go
        ldx     #JOY2 - JOY1
        lda     JOY2_PRESS
        and     #JOY_FIRE
        bne     @go
        rts
@go:    stx     JOYPORT
        lda     JOY1_PRESS,x            ; consume the edge, or the press that
        and     #<~JOY_FIRE             ;   starts the game also fires the gun
        sta     JOY1_PRESS,x            ;   on its first frame
.if LSEL_ON
        lda     #SC_LSEL                ; the SECTOR SELECT first, the song still
        sta     SCR_STATE               ;   playing; its own FIRE starts the game
        stz     SCR_PH                  ;   (lsel_frame, below)
        stz     SCR_T
        rts
scr_newgame:                            ; lsel_frame's FIRE comes in here
.endif
        jsr     API_VGM_STOP            ; the title's song is the title's (and
                                        ;   with MUSIC_ON = 0 this only silences
                                        ;   chips that are already silent - it
                                        ;   is not tested, because music.s is
                                        ;   assembled after this file)
        ldx     #FE_NEWGAME             ; NOT jsr game_start here: this frame is
        jmp     set_state_field         ;   still UICODE, about to be overwritten
                                        ;   by set_state_field's own cart_load -
                                        ;   a jsr's return address would be
                                        ;   inside that the instant it lands, so
                                        ;   this is a tail JMP, never a jsr
                                        ;   (overlay.s has the full account).
                                        ;   set_state_field sets SCR_STATE,
                                        ;   loads CODE5/CODE6, clears BGDONE and
                                        ;   runs game_start, then rts's to
                                        ;   cart_frame on our behalf

.if LSEL_ON
; -----------------------------------------------------------------------------
; lsel_frame - SECTOR SELECT: the fifteen sectors, the pick between two arrows.
; -----------------------------------------------------------------------------
; For designing and testing the levels (the user, 2026-11-30); in the end it is
; to become a CHAPTER select. The list is BACKGROUND text, written once under
; the blinder - one string a frame, each auto-replayed into the other buffer -
; so the frames after cost the GPU two sprites: the enemy arrows (cam.s,
; arrows.s), RIGHT on the left of the pick and LEFT on its right. UP / DOWN
; step one sector, LEFT / RIGHT a chapter (three), round at the ends; a held
; stick steps again after LS_REP1 frames and then every LS_REPN. FIRE starts a
; game in sector LSEL (lg_head, gameover.s).
;
;   SCR_PH 0  dark, and the title off the background
;          1  SETTLE frames for the clear's replay
;          2  the heading and the fifteen lines, one a frame (SCR_T = which)
;          3  SETTLE frames for the last one's replay, then the blinder off
;          4  the arrows, and the stick
; -----------------------------------------------------------------------------
LS_COL      = 8                 ; the lines' first cell...
LS_W        = 20                ; ...and the widest of them (asserted)
LS_HCOL     = 12                ; SELECT SECTOR, centred
LS_HLINE    = 4
LS_LINE0    = 8                 ; 1-1's line; a sector is 2 lines down, a
LS_CHAP     = 8                 ;   chapter 8 (a blank pair between chapters)
LS_REP1     = 20                ; frames held before a held stick repeats...
LS_REPN     = 6                 ; ...and between repeats
LS_RTIP     = 2 + 8 * LS_COL - 5            ; portrait x of the RIGHT arrow's
LS_LTIP     = 2 + 8 * (LS_COL + LS_W) + 2   ;   tip, and of the LEFT one's
LS_DIRS     = JOY_UP | JOY_DOWN | JOY_LEFT | JOY_RIGHT
        .assert JOY_UP = 1 && JOY_DOWN = 2 && JOY_LEFT = 4 && JOY_RIGHT = 8, error, "screens.s: ls_dir is in the stick's bit order"

lsel_frame:
        lda     SCR_PH
        bne     @p1
        lda     #VR_BLIND_ON            ; 0: dark, and the title picture off
        jsr     API_GPU_VREG
        jsr     API_GPU_CLEARBG
        bra     @next
@p1:    cmp     #2
        beq     @p2
        bcs     @p3
        jsr     @tick                   ; 1: the clear has landed
        bcc     @ret
        bra     @next
@p2:    ldx     SCR_T                   ; 2: line SCR_T onto the background
        lda     #LS_COL
        cpx     #0
        bne     :+
        lda     #LS_HCOL
:       sta     OS_ARG+0
        lda     ls_line,x
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     ls_lo,x
        sta     OS_ARG+3
        lda     ls_hi,x
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT_BG
        inc     SCR_T
        lda     SCR_T
        cmp     #LV_COUNT + 1
        bcc     @ret
        bra     @next
@p3:    cmp     #4
        beq     @run
        jsr     @tick                   ; 3: the last line has landed - shown
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
@next:  inc     SCR_PH
        stz     SCR_T
@ret:   rts

@tick:  inc     SCR_T                   ; C SET once SETTLE frames have passed
        lda     SCR_T
        cmp     #SETTLE
        rts

@run:   jsr     ls_arrows               ; 4: the pick, and the stick
        ldx     JOYPORT
        lda     JOY1_PRESS,x
        bit     #JOY_FIRE
        bne     @go
        and     #LS_DIRS                ; a fresh push steps at once...
        beq     @held
        ldy     #LS_REP1
        bra     @step
@held:  lda     JOY1,x                  ; ...a held one after LSREP frames
        and     #LS_DIRS
        beq     @ret
        dec     LSREP
        bne     @ret
        ldy     #LS_REPN
@step:  sty     LSREP
        ldy     #$FF                    ; Y = the first direction's bit
:       iny
        lsr     a
        bcc     :-
        lda     LSEL
        clc
        adc     ls_dir,y
        bpl     :+
        adc     #LV_COUNT               ; under 0: round to the end (C clear)
        bra     @st
:       cmp     #LV_COUNT
        bcc     @st
        sbc     #LV_COUNT               ; past the end: round to 0 (C set)
@st:    sta     LSEL
        rts

@go:    and     #<~JOY_FIRE             ; consume the edge
        sta     JOY1_PRESS,x
        lda     #SC_BRIEF               ; the sector's picture, then the game -
        sta     SCR_STATE               ;   a NEW game's (BRFNEW)
        sta     BRFNEW
        stz     SCR_PH
        stz     SCR_T
        rts

ls_dir:     .byte   <-1, 1, <-3, 3      ; UP, DOWN, LEFT, RIGHT

; ls_arrows - the two arrows level with line ls_line[LSEL+1].
ls_arrows:
        ldy     #1
@a:     ldx     LSEL
        lda     ls_line+1,x             ; fb-x = 8 * line + 4 - the tip's TX
        stz     OS_ARG+2                ;   (a line is 8 px down the portrait
        asl     a                       ;   screen, and fb-x runs down it)
        asl     a
        asl     a
        rol     OS_ARG+2
        sec
        sbc     ls_atx,y
        sta     OS_ARG+1
        bcs     :+
        dec     OS_ARG+2
:       lda     ls_ayl,y                ; fb-y = 299 - portrait x - the tip's TY
        sta     OS_ARG+3
        lda     ls_ayh,y
        sta     OS_ARG+4
        lda     ls_aid,y
        sta     OS_ARG+0
        phy
        jsr     API_GPU_SPRITE
        ply
        dey
        bpl     @a
        rts

ls_aid:     .byte   ARW_SLOT0 + ARW_RIGHT, ARW_SLOT0 + ARW_LEFT
ls_atx:     .byte   ARW_RIGHT_TX - 4, ARW_LEFT_TX - 4
ls_ayl:     .byte   <(CAM_YMAX - LS_RTIP - ARW_RIGHT_TY), <(CAM_YMAX - LS_LTIP - ARW_LEFT_TY)
ls_ayh:     .byte   >(CAM_YMAX - LS_RTIP - ARW_RIGHT_TY), >(CAM_YMAX - LS_LTIP - ARW_LEFT_TY)

; The heading, then 1-1 .. 5-3 - numbered as the HUD numbers them, named as
; campaign.md names them (working titles; levels.s NAME, where they are 11..53).
.define LS_STRS ls_h, ls_11, ls_12, ls_13, ls_21, ls_22, ls_23, ls_31, ls_32, ls_33, ls_41, ls_42, ls_43, ls_51, ls_52, ls_53
ls_lo:      .lobytes LS_STRS
ls_hi:      .hibytes LS_STRS
ls_line:    .byte   LS_HLINE
        .repeat 15, I                   ; (LV_COUNT: levels.s comes later)
            .byte   LS_LINE0 + (I / 3) * LS_CHAP + (I .mod 3) * 2
        .endrepeat
        .assert LV_COUNT = 15, error, "screens.s: ls_line and LS_STRS are fifteen sectors"
        .assert LS_LINE0 + 4 * LS_CHAP + 4 <= 47, error, "screens.s: the select runs into the bottom of the screen"

ls_h:       .byte   "SELECT SECTOR", 0
ls_11:      .byte   "1-1  PERIMETER", 0
ls_12:      .byte   "1-2  FREIGHT LANE", 0
ls_13:      .byte   "1-3  THE FALSE ROCK", 0
ls_21:      .byte   "2-1  UNDER THE FIELD", 0
ls_22:      .byte   "2-2  WAKING", 0
ls_23:      .byte   "2-3  DEBRIEF", 0
ls_31:      .byte   "3-1  MINES", 0
ls_32:      .byte   "3-2  THE TOWER", 0
ls_33:      .byte   "3-3  THE WAY BACK", 0
ls_41:      .byte   "4-1  SIEGE", 0
ls_42:      .byte   "4-2  OPEN GROUND", 0
ls_43:      .byte   "4-3  GROUND ZERO", 0
ls_51:      .byte   "5-1  RETREAT", 0
ls_52:      .byte   "5-2  THE RUINS", 0
ls_53:      .byte   "5-3  THE RINGS", 0
ls_end:
        .assert ls_22 - ls_21 - 1 = LS_W, error, "screens.s: LS_W is not the widest line (21's)"
        .assert ls_11 - ls_h - 1 + 2 * LS_HCOL = 37, error, "screens.s: SELECT SECTOR is not centred"
.endif

.if LSEL_ON
; -----------------------------------------------------------------------------
; brief_frame - THE SECTOR PICTURE: before every sector of the campaign, its
; picture (brief_art.s, one 300 x 300 a sector), its number and name under it,
; and PUSH FIRE. Its FIRE starts a new game in LSEL (BRFNEW, from the select) or
; flies the next sector, CURLEV (from the tunnel). A test level has no picture
; and goes straight in. The text under the picture is to come (level_design.md).
;
;   SCR_PH 0  dark, and the background cleared; which picture (SC_PTRL)
;          1  SETTLE frames; then its table into BRF_TAB, and armed
;          2  the bands, a batch every other frame (art_step)
;          3  the name onto the background
;          4  SETTLE frames, then the blinder off
;          5  PUSH FIRE, and FIRE
; SC_PTRL (the marquee's pointer, unused off the title) holds the picture.
; -----------------------------------------------------------------------------
BRF_LINE    = 41                ; the name: y 328, under the picture (16..315)
BRF_PFLINE  = 46                ; PUSH FIRE

brief_frame:
        lda     SCR_PH
        bne     @p1
        lda     BRFNEW                  ; 0: which picture - the select's pick,
        beq     :+                      ;   or the sector the tunnel set
        lda     LSEL
        bra     @pic
:       lda     CURLEV
        sec
        sbc     #LV_FIRST
        bcs     @pic
        ldx     #FE_NEXTSECTOR          ; a test level: no picture, straight in
        jmp     set_state_field         ;   (a tail JMP - overlay.s)
@pic:   sta     SC_PTRL
        lda     #VR_BLIND_ON
        jsr     API_GPU_VREG
        jsr     API_GPU_CLEARBG
        bra     @next
@p1:    cmp     #1
        bne     @p2
        jsr     @tick                   ; 1: the clear has landed
        bcc     @ret
        ldx     SC_PTRL                 ; the picture's table, out of its bank
        lda     BRF_TLO,x
        sta     T0
        lda     BRF_THI,x
        sta     T1
        lda     CART_BANK_MIR           ; (the whole byte back afterwards, CART_EN
        pha                             ;   and all - window.s)
        lda     #$80 | BRF_TBANK
        jsr     API_CART_BANK
        ldy     #BRF_TLEN - 1
:       lda     (T0),y
        sta     BRF_TAB,y
        dey
        bpl     :-
        pla
        jsr     API_CART_BANK
        ldx     #ART_BRF
        jsr     art_arm
        bra     @next                   ; (SCR_T clear: art_step's replay flag)
@p2:    cmp     #2
        bne     @p3
        jsr     art_step                ; 2: the bands
        bcs     @ret
        bra     @next
@p3:    cmp     #3
        bne     @p4
        lda     #LS_COL                 ; 3: "1-1  PERIMETER", as the select has it
        sta     OS_ARG+0
        lda     #BRF_LINE
        sta     OS_ARG+1
        stz     OS_ARG+2
        ldx     SC_PTRL
        lda     ls_lo+1,x
        sta     OS_ARG+3
        lda     ls_hi+1,x
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT_BG
        bra     @next
@p4:    cmp     #4
        bne     @run
        jsr     @tick                   ; 4: all of it has landed - shown
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
@next:  inc     SCR_PH
        stz     SCR_T
@ret:   rts

@tick:  inc     SCR_T                   ; C SET once SETTLE frames have passed
        lda     SCR_T
        cmp     #SETTLE
        rts

@run:   lda     FRAME                   ; 5: PUSH FIRE, 32 frames lit, 32 dark
        and     #$20
        bne     @fire
        lda     #PF_COL
        sta     OS_ARG+0
        lda     #BRF_PFLINE
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     #<pf_text
        sta     OS_ARG+3
        lda     #>pf_text
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT
@fire:  ldx     JOYPORT
        lda     JOY1_PRESS,x
        and     #JOY_FIRE
        beq     @ret
        lda     JOY1_PRESS,x            ; consume the edge, or the press that
        and     #<~JOY_FIRE             ;   ends the screen also fires the gun
        sta     JOY1_PRESS,x
        lda     BRFNEW
        beq     :+
        stz     BRFNEW
        jmp     scr_newgame             ; a new game (title_frame's way in)
:       ldx     #FE_NEXTSECTOR          ; the next sector - a tail JMP, never a
        jmp     set_state_field         ;   jsr (overlay.s)
.endif

; -----------------------------------------------------------------------------
; push_fire - after PF_DELAY frames of title, PUSH FIRE: PF_ON lit, PF_OFF dark.
; -----------------------------------------------------------------------------
push_fire:
        lda     PF_WAITL                ; still waiting?
        ora     PF_WAITH
        beq     @blink
        lda     PF_WAITL
        bne     :+
        dec     PF_WAITH
:       dec     PF_WAITL
        rts
@blink: lda     PF_PH
        inc     a
        cmp     #PF_ON + PF_OFF
        bcc     :+
        lda     #0
:       sta     PF_PH
        cmp     #PF_ON
        bcs     @ret                    ; the dark half: draw nothing
        lda     #PF_COL
        sta     OS_ARG+0
        lda     #PF_LINE
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     #<pf_text
        sta     OS_ARG+3
        lda     #>pf_text
        sta     OS_ARG+4
        jmp     API_GPU_VTEXT
@ret:   rts

pf_text:    .byte   "PUSH FIRE", 0
pf_text_end:

; -----------------------------------------------------------------------------
; marquee - SC_WIN characters of SC_MSG on line SC_LINE, slid SC_SCRL px.
; -----------------------------------------------------------------------------
; On the IMAGE layer, rebuilt every frame, so it needs no replay and simply
; stops existing when the title does. T0/T1 are the game's scratch pair and are
; a zero-page pointer here: nothing of the game runs while a screen is up.
; -----------------------------------------------------------------------------
marquee:
        lda     SC_PTRL
        sta     T0
        lda     SC_PTRH
        sta     T1
        ldy     #0
@cp:    lda     (T0)
        cmp     #SC_TERM
        bne     @put
        lda     #<SC_MSG                ; the window runs over the end of the
        sta     T0                      ;   text and on round to its start
        lda     #>SC_MSG
        sta     T1
        lda     (T0)
@put:   sta     SC_BUF,y
        inc     T0
        bne     :+
        inc     T1
:       iny
        cpy     #SC_WIN
        bne     @cp
        lda     #0
        sta     SC_BUF,y

        stz     OS_ARG+0                ; cell 0 ...
        lda     #SC_LINE
        sta     OS_ARG+1
        lda     SC_SCRL                 ; ...slid left by the sub-cell offset
        sta     OS_ARG+2
        lda     #<SC_BUF
        sta     OS_ARG+3
        lda     #>SC_BUF
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT

        lda     SC_SCRL                 ; a whole cell slid: the window steps on
        clc                             ;   one character
        adc     #SC_SPEED
        cmp     #8
        bcc     @st
        sbc     #8                      ; (C is set - no borrow)
        pha
        inc     SC_PTRL
        bne     :+
        inc     SC_PTRH
:       lda     SC_PTRL
        sta     T0
        lda     SC_PTRH
        sta     T1
        lda     (T0)
        cmp     #SC_TERM
        bne     @nw
        lda     #<SC_MSG
        sta     SC_PTRL
        lda     #>SC_MSG
        sta     SC_PTRH
@nw:    pla
@st:    sta     SC_SCRL
        rts

; THE ART RUNTIME IS A MACRO because two tenants of DEMO_RAM need it - the screens
; (UICODE, ART_GEO/ART_TAB) and the tunnel (TUNCODE, TUN_ART_GEO/TUN_ART_TAB) -
; and never both at once, so each carries its own copy over its own tables.
; Invoked once per tenant: ART_RUNTIME art_arm, art_step, ART_GEO, ART_TAB.
ART_BATCH   = 4                 ; bands a batch: ~90% of the GPU's frame
.macro ART_RUNTIME ARTARM, ARTSTEP, ARTGEO, ARTTAB
; -----------------------------------------------------------------------------
; art_arm - X = ART_<picture>: arm its rectangle, point art_step at its bands.
; -----------------------------------------------------------------------------
; RECT_BG_BEGIN emits nothing. Never re-arm while a band of the previous
; picture still waits for its replay - the replay would take the new geometry
; (MAD65_CPU_OS.md, the job contract); every caller has SETTLE frames behind it.
; -----------------------------------------------------------------------------
ARTARM:
        lda     ARTGEO,x
        sta     OS_ARG+0                ; XB
        lda     ARTGEO+1,x
        sta     OS_ARG+1                ; WB
        lda     ARTGEO+2,x
        sta     OS_ARG+2                ; GAP
        lda     ARTGEO+3,x
        sta     OS_ARG+3                ; H
        lda     ARTGEO+4,x
        sta     SCR_BI
        lda     ARTGEO+5,x
        sta     SCR_BE
        jmp     API_GPU_RECT_BG_BEGIN

; -----------------------------------------------------------------------------
; art_step - send the picture's next ART_BATCH bands, every OTHER frame.
; C CLEAR = all of them are out; C SET = more next frame.
; -----------------------------------------------------------------------------
; THE GPU'S TIME IS THE BOUND, NOT PPRAM. The first cut sent as many bands as
; the 2 KB of PPRAM took - up to five - and a frame of five cost the GPU
; 252,717 cycles, 106% of its frame (measured: the real GPU OS in py65). It
; never finished that list, so the fifth band reached neither background buffer
; and the title had a black vertical bar down its left side, where that band
; lands. A 15-row band decodes 750 bytes for ~49,000 cycles, so four are ~90%.
;
; EVERY OTHER FRAME, because the OS replays each band into the second buffer on
; the NEXT frame: sending a batch on that frame too would stack a new batch on
; top of the replay. So a batch goes out, the next frame is its replay alone,
; and SCR_T - which no caller counts while this runs - is the flag between them.
;
; RECT_BG_CART can still refuse with C set when PPRAM is full, emitting and
; recording nothing; what is left of the batch then goes on the next free frame.
; -----------------------------------------------------------------------------

ARTSTEP:
        lda     SCR_T                   ; last frame sent a batch: this one is
        beq     @go                     ;   its replay, and nothing else
        stz     SCR_T
        sec
        rts
@go:    ldy     #ART_BATCH
@lp:    ldx     SCR_BI
        cpx     SCR_BE
        bcs     @done
        lda     ARTTAB,x
        sta     OS_ARG+0                ; bank
        lda     ARTTAB+1,x
        sta     OS_ARG+1                ; the band's blob, in the window
        lda     ARTTAB+2,x
        sta     OS_ARG+2
        lda     ARTTAB+3,x
        sta     OS_ARG+3                ; its destination row
        lda     ARTTAB+4,x
        sta     OS_ARG+4
        phy                             ; (the builder's registers are its own)
        jsr     API_GPU_RECT_BG_CART
        ply
        bcs     @more                   ; PPRAM full - the rest next time
        lda     #1                      ; a band is out: next frame is replay
        sta     SCR_T
        lda     SCR_BI
        clc
        adc     #5
        sta     SCR_BI
        dey
        bne     @lp
        cmp     SCR_BE
        bcs     @done                   ; the batch ended on the last band
@more:  sec
        rts
@done:  clc
        rts
.endmacro

        ART_RUNTIME art_arm, art_step, ART_GEO, ART_TAB

        .popseg
