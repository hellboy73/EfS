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
SC_HOF      = 8                 ; the HALL OF FAME, an attract panel between title spells
SC_GAL      = 10                ; the ENEMY GALLERY, between the title and the HALL OF FAME
SC_HOFENT   = 9                 ; the same screen after a game that made the board: initials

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
SC_SPEED    = 2                 ; px a frame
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

; --- the HALL OF FAME panel -----------------------------------------------------
; The title shows HOF_TITLE frames, then the board for HOF_HOLD, then the
; attract DEMO (demo.s, design_technical 11.62), which comes back to the
; title. NO BLINDER (the user, 2026-12-02): the marquee and PUSH FIRE are
; image layer, so they run on through every swap and the scroll
; never stops; the background is cleared and the next picture streams in under
; the running marquee, band by band.
HOF_TITLE   = 1200              ; 20 s of title...
HOF_HOLD    = 720               ; ...12 s of board
HOF_LINE    = 20                ; HALL OF FAME, y 160: the picture is 24..133
HOF_LINE0   = 23                ; the first entry; one every HOF_STEP lines
HOF_STEP    = 2
HOF_COL     = 7                 ; an entry is HOF_W cells from x 58: centred on 300
HOF_W       = 23
; --- the ENEMY GALLERY ----------------------------------------------------------
; The same picture as the board, four enemies drawn LIVE on the image layer as the game
; draws them (POLYGON16, enemies.s tables, scale 128 = 1:1, the largest the game shows) -
; only their DATA is needed, so none of foes.s has to be loaded: the shape tables sit in
; SHAPES, the RAM under the window, read inside a win_off bracket. Names on the left, the
; enemies at portrait x GAL_PX, two lines about each on the right.
GAL_PX      = 100               ; portrait x of the enemies' centres
GAL_L0      = 21                ; the first row's text line; a row is GAL_DL lines on
GAL_DL      = 7
GAL_NEND    = 8                 ; the names' right edge (cell), a little left of the enemies
GAL_DCOL    = 16                ; the descriptions' column
GAL_PERIOD  = 240               ; frames the animations repeat in: the lcm of the UFO's 16,
                                ;   the driller's 30, the pulsar's 24 and its 5-pulse 120
GAL_PANG    = 64 + 21           ; the pulsar's angle to start from: a bar 30 degrees off the horizontal
GAL_DANG    = 12                ; the driller's: standing, a little crooked
GAL_FIRE0   = 96                ; the pulsar fires on its 5th pulse: frames 96..105 of 120 -
GAL_FIRE1   = 106               ;   pulsar.s PLS_FRAMES = 10 - and here its animation runs on (the
                                ;   game freezes it on the long bar; the user asked for it smooth)
GAL_BEAM    = 127               ; the beam's far end, half-res: 254 px, the whole screen, as pls_draw's
HOF_IDLE    = 1800              ; frames of no stick on the sign-up before it takes the name as it is (30 s)
HOF_TLINE   = 41                ; the sign-up's typed text: five lines, every other one, centred
HOF_NT      = 5
HOF_ZW      = 45                ; the stick sleeps this long once the board shows (as in
                                ;   Wizard of Wor: the last game's buttons are still down)
HOF_FIN     = 90                ; ...and the finished board stands this long before the title
HF_RTIP     = 2 + 8 * HOF_COL - 5               ; portrait x of the RIGHT arrow's tip and of the
HF_LTIP     = 2 + 8 * (HOF_COL + HOF_W) + 2     ;   LEFT one's, round the entry row (cf. LS_RTIP)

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
BEEPQ       = BRFNEW + 1        ; the text screen's beep: a one-step SFX program
                                ;   (type, frames, note, volume, $FF), its note
                                ;   patched per letter. In KEEP because the engine
                                ;   reads the program live from the IRQ
HOFTL       = BEEPQ + 5         ; frames left of the title spell / the board's hold
HOFTH       = BEEPQ + 6
HOFPIC      = BEEPQ + 7         ; the picture a swap is streaming: ART_HOF or ART_TITLE
HOFRK       = BEEPQ + 8         ; the sign-up: the new entry's rank, 0..NUM_HOF-1...
HOFOFF      = BEEPQ + 9         ;   its record's offset in HOF (= HOFRK * HOF_REC)...
HOFPOS      = BEEPQ + 10        ;   the initial under the cursor, 0..2...
HOFLV       = BEEPQ + 11        ;   and the level the game ended in, 1..15 (gameover.s over_wait
                                ;   for a loss, brief_frame for the win)
HOFDOT      = BEEPQ + 12        ;   bit n: initial n touched (a letter changed or FIRE on it)
HOFZW       = BEEPQ + 13        ;   frames the stick is deaf after the board shows
GAT         = BEEPQ + 14        ; the gallery's clock, 0..GAL_PERIOD-1...
GAA         = BEEPQ + 15        ;   the mine's angle...
GAAPP       = BEEPQ + 16        ;   and gal_draw's appearance, row, part count and part
GAROW       = BEEPQ + 17
GAPN        = BEEPQ + 18
GAJ         = BEEPQ + 19
GAFIRE      = BEEPQ + 20        ;   and whether the pulsar's beam is lit this frame
DMODE       = BEEPQ + 21        ; the ATTRACT DEMO (demo.s): 0 none, DM_START to be
                                ;   flown, DM_RUN flying, DM_BACK on its way back to
                                ;   the title - whose song then plays on
SCR_END     = BEEPQ + 22
        .assert (HOF & $FF) = 0, error, "screens.s: hof_qualify takes a record's address low byte for its offset"
        .assert SCR_END <= DEMO_TOP, error, "screens.s: the screens' state runs out of KEEP"
        .assert SC_PLAY = 0, error, "screens.s: cart_frame tests SCR_STATE for zero"

        .pushseg

        .include "brief_art.s"          ; GENERATED - the sector pictures (briefgen.py) -
                                        ;   in every build, so the banks are the same
        .include "brief_text.s"         ; GENERATED - what is typed under each (brieftext.py,
                                        ;   docs/briefings.txt): bank 27, after the pictures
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
BRF_TXT:    .res    BRT_LEN             ; ...and its briefing, 5 lines of 37, copied the
                                        ;   same way: typed under the picture (p6)
brf_ll:     .lobytes BRF_TXT, BRF_TXT + BRT_STRIDE, BRF_TXT + 2 * BRT_STRIDE, BRF_TXT + 3 * BRT_STRIDE, BRF_TXT + 4 * BRT_STRIDE
brf_lh:     .hibytes BRF_TXT, BRF_TXT + BRT_STRIDE, BRF_TXT + 2 * BRT_STRIDE, BRF_TXT + 3 * BRT_STRIDE, BRF_TXT + 4 * BRT_STRIDE
        .assert BRT_LINES = 5, error, "screens.s: brf_ll/brf_lh are five lines"
        .assert BRF_TAB - ART_TAB + BRF_TLEN < 256 && ART_BRF < 250, error, "screens.s: the sector picture's table is past art_step's byte index"
.endif
HOFBUF:     .res    HOF_W + 1           ; the entry being written (static for the replay)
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
        stz     DMODE                   ; KEEP holds the CPU OS demo's bytes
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
:       cmp     #SC_HOF
        beq     @hof
        cmp     #SC_GAL
        beq     @hof
        cmp     #SC_HOFENT
        bne     :+
@hof:   jmp     hof_frame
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
        lda     DMODE                   ; back from the attract demo: the title
        bne     :+                      ;   song plays on through it (the user)
        jsr     API_VGM_STOP            ; whatever was playing (back from a demo
:       jmp     @next                   ;   loop: the title song may still be)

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
        lda     DMODE                   ; back from the attract demo: the song
        bne     :+                      ;   never stopped - not from the top
        jsr     API_VGM_STOP            ; the jingle's silence, or its chord if
        jsr     music_start             ;   FIRE cut the intro short (music.s)
:       stz     DMODE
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
        jsr     hof_rearm
        lda     #SC_TITLE
        sta     SCR_STATE
        rts

; -----------------------------------------------------------------------------
; title_frame - the marquee, and FIRE starts a game.
; -----------------------------------------------------------------------------
title_frame:
        jsr     marquee
        jsr     push_fire
        lda     HOFTL                   ; the title spell runs out: the board
        ora     HOFTH
        bne     :+
        lda     #SC_GAL
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
        lda     #ART_HOF
        sta     HOFPIC
        stz     GAT
        stz     GAA
        rts
:       lda     HOFTL
        bne     :+
        dec     HOFTH
:       dec     HOFTL
title_fire:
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

; -----------------------------------------------------------------------------
; hof_frame - the HALL OF FAME, with no blinder: the title's picture swapped for
; the board's and back, the marquee and PUSH FIRE running throughout.
; -----------------------------------------------------------------------------
; The picture (efs_hof.png) sits 16 px down; under it HALL OF FAME centred, and
; under that the table (hiscore.s), one entry every other line. Strings go to
; the background one every OTHER frame, so each one's replay (the next frame)
; reads HOFBUF before it is written again.
;
;   SCR_PH 0  the background cleared     4  the last band's replay lands; the
;          1  the clear's replay lands      title is back - or on to the text
;          2  HOFPIC armed               5  the heading, then the entries
;          3  its bands                  6  the last replay lands; the hold
;                                        7  HOF_HOLD frames, FIRE live; then the
;                                           title is swapped back in (0..4)
; FIRE is not read while a picture streams (a game must not start over a
; half-written background); a swap is a second or two.
; -----------------------------------------------------------------------------
hof_frame:
        lda     SCR_STATE               ; the attract panels keep the marquee and PUSH FIRE
        cmp     #SC_HOFENT              ;   going; the sign-up has neither (its text is
        beq     :+                      ;   typed, and it is under the blinder)
        jsr     marquee
        jsr     push_fire
:       lda     SCR_PH
        bne     @p1
        lda     SCR_STATE
        cmp     #SC_HOFENT
        bne     :+
        lda     #VR_BLIND_ON
        jsr     API_GPU_VREG
:       jsr     API_GPU_CLEARBG         ; 0
        bra     @next
@p1:    cmp     #2
        bcs     @p2
        jsr     @tick                   ; 1
        bcc     @ret
        bra     @next
@p2:    bne     @p3
        ldx     HOFPIC                  ; 2
        jsr     art_arm
        bra     @next
@p3:    cmp     #4
        bcs     @p4
        jsr     art_step                ; 3
        bcs     @ret
        bra     @next
@p4:    bne     @p5
        jsr     @tick                   ; 4
        bcc     @ret
        lda     HOFPIC
        cmp     #ART_TITLE
        bne     @next
        jsr     hof_rearm               ; the title again, its spell restarted
        lda     #SC_TITLE
        sta     SCR_STATE
@ret:   rts
@next:  inc     SCR_PH                  ; (mid-way, for the branches' reach)
        stz     SCR_T
        rts
@p5:    cmp     #6
        bcc     @p5a
        jmp     @p6
@p5a:  lda     GAJ                     ; 5: first, from the gallery, its lines blanked...
        beq     :+
        lda     SCR_T
        lsr     a
        bcs     @binc
        tax
        lda     gal_line,x
        sta     OS_ARG+1
        stz     OS_ARG+0
        stz     OS_ARG+2
        lda     #<gal_blank
        sta     OS_ARG+3
        lda     #>gal_blank
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT_BG
@binc:  inc     SCR_T
        lda     SCR_T
        cmp     #2 * 12
        bcc     @ret
        stz     GAJ
        stz     SCR_T
        rts
:       lda     SCR_STATE               ; ...the gallery's strings...
        cmp     #SC_GAL
        bne     @hs
        jsr     gal_text
        bcc     @ret
        bra     @next
@hs:    lda     SCR_T                   ; ...or the board's: string SCR_T / 2 on the even frames
        lsr     a
        bcs     @inc
        tax
        bne     @ent
        lda     #<hof_head              ; the heading: 12 cells, cell 13 slid 4 px
        sta     OS_ARG+3                ;   left = x 102..197, centred on 300
        lda     #>hof_head
        sta     OS_ARG+4
        lda     #HOF_LINE
        sta     OS_ARG+1
        lda     #13
        sta     OS_ARG+0
        lda     #4
        bra     @send
@ent:   jsr     hof_entry
        lda     #<HOFBUF
        sta     OS_ARG+3
        lda     #>HOFBUF
        sta     OS_ARG+4
        lda     #HOF_COL
        sta     OS_ARG+0
        lda     #0
@send:  sta     OS_ARG+2
        jsr     API_GPU_VTEXT_BG
@inc:   inc     SCR_T
        lda     SCR_T
        cmp     #2 * (NUM_HOF + 1)
        bcc     @r2
        jmp     @next
@r2:    rts
@p6:    bne     @p7
        jsr     @tick                   ; 6
        bcc     @r2
        lda     SCR_STATE
        cmp     #SC_HOFENT
        bne     @att
        lda     #VR_BLIND_OFF           ; the sign-up: shown, and its text starts
        jsr     API_GPU_VREG            ;   to be typed
        stz     SCR_BI
        stz     HOFDOT
        lda     #HOF_ZW
        sta     HOFZW
        lda     #<HOF_IDLE
        ldx     #>HOF_IDLE
        bra     @sv
@att:   lda     #<HOF_HOLD
        ldx     #>HOF_HOLD
@sv:    sta     HOFTL
        stx     HOFTH
        jmp     @next
@p7:    lda     SCR_STATE               ; 7: the hold (the sign-up's and the gallery's own frames)
        cmp     #SC_HOF
        bne     @ent7
        jsr     hof_ufo
        jsr     hof_dec
        beq     @demo
        jmp     title_fire
@demo:  lda     #DM_START               ; the board's hold is over: the ATTRACT
        sta     DMODE                   ;   DEMO (demo.s) - a new game of SECTOR
        lda     #DM_JP                  ;   ZERO, flown by the pilot's stick and
        sta     JOYPORT                 ;   not a port's, the title song still
        ldx     #FE_NEWGAME             ;   playing. A tail JMP: this is UICODE
        jmp     set_state_field         ;   (title_fire says why)
@ent7:  cmp     #SC_GAL
        bne     @ent8
        jmp     gal_frame
@ent8:  jmp     hof_entry_frame
@tick:  inc     SCR_T                   ; C SET once SETTLE frames have passed
        lda     SCR_T
        cmp     #SETTLE
        rts

; hof_rearm - the title's spell of HOF_TITLE frames starts over.
hof_rearm:
        lda     #<HOF_TITLE
        sta     HOFTL
        lda     #>HOF_TITLE
        sta     HOFTH
        rts

; hof_entry - X = 1..NUM_HOF: the entry into HOFBUF and its line into OS_ARG+1.
; "1  LVL  5     50000  T01": place, level, score without its leading zeros
; (right-aligned, a lone 0 kept), initials.
hof_entry:
        stx     T1
        txa
        asl     a
        clc
        adc     #HOF_LINE0 - HOF_STEP
        sta     OS_ARG+1
        lda     #0                      ; Y = the record's offset, (X-1) * HOF_REC
@m:     dex
        beq     @d
        clc
        adc     #HOF_REC
        bra     @m
@d:     tay
        ldx     #HOF_W - 1
        lda     #' '
@sp:    sta     HOFBUF,x
        dex
        bpl     @sp
        stz     HOFBUF + HOF_W
        lda     T1
        ora     #'0'
        sta     HOFBUF
        ldx     #11
@sc:    lda     HOF,y                   ; the score ...
        sta     HOFBUF,x
        iny
        inx
        cpx     #11 + SCORE_DIGITS
        bne     @sc
        ldx     #11
@z:     lda     HOFBUF,x                ; ... its leading zeros blanked (not the last digit)
        cmp     #'0'
        bne     @zd
        lda     #' '
        sta     HOFBUF,x
        inx
        cpx     #11 + SCORE_DIGITS - 1
        bne     @z
@zd:    ldx     #20
@in:    lda     HOF,y                   ; ... the initials, which follow it ...
        sta     HOFBUF,x
        iny
        inx
        cpx     #23
        bne     @in
        lda     HOF,y                   ; ... and the level, 1..15
        cmp     #10
        bcc     :+
        sbc     #10
        ldx     #'1'
        stx     HOFBUF + 7
:       ora     #'0'
        sta     HOFBUF + 8
        ldx     #2
:       lda     hof_lvl,x               ; "LVL"
        sta     HOFBUF + 3,x
        dex
        bpl     :-
        lda     SCR_STATE               ; the entry being signed up is drawn with its
        cmp     #SC_HOFENT              ;   initials blank: they are drawn live
        bne     @rt
        lda     T1
        dec     a
        cmp     HOFRK
        bne     @rt
        lda     #' '
        sta     HOFBUF + 20
        sta     HOFBUF + 21
        sta     HOFBUF + 22
@rt:    rts

hof_lvl:    .byte   "LVL"

; hof_dec - the 16-bit HOFTL/H down one, stopping at 0. Z SET: it was 0 already.
hof_dec:
        lda     HOFTL
        ora     HOFTH
        beq     @r
        lda     HOFTL
        bne     :+
        dec     HOFTH
:       dec     HOFTL
        lda     #1
@r:     rts

; hof_qualify - does SCORE (hud_game.s) beat an entry? The board is sorted, so the
; first it beats is the rank it takes; a tie goes below. C SET: yes, HOFRK and
; HOFOFF say where. Clobbers A, Y, T0/T1.
hof_qualify:
        stz     HOFRK
        lda     #<HOF
        sta     T0
        lda     #>HOF
        sta     T1
@rk:    ldy     #0
@dg:    lda     SCORE,y                 ; ASCII digits both, MSD first, the same length:
        cmp     (T0),y                  ;   a plain compare from the left
        bne     @ne
        iny
        cpy     #SCORE_DIGITS
        bne     @dg
        bra     @nx                     ; equal: not above it
@ne:    bcs     @yes
@nx:    lda     T0
        clc
        adc     #HOF_REC
        sta     T0
        inc     HOFRK
        lda     HOFRK
        cmp     #NUM_HOF
        bcc     @rk
        clc
        rts
@yes:   lda     T0                      ; (HOF is page-aligned: the low byte IS the offset)
        sta     HOFOFF
        rts

; hof_insert - the new record into the board at HOFRK: the ones below move down a
; place (the last falls off), then SCORE, the initials (blank) and HOFLV. Clobbers A, X, Y.
hof_insert:
        lda     HOFOFF
        cmp     #(NUM_HOF - 1) * HOF_REC
        bcs     @new                    ; the last place: nothing to move
        ldx     #(NUM_HOF - 1) * HOF_REC - 1
@sh:    lda     HOF,x
        sta     HOF + HOF_REC,x
        cpx     HOFOFF
        beq     @new
        dex
        bra     @sh
@new:   ldx     HOFOFF
        ldy     #0
@sc:    lda     SCORE,y
        sta     HOF,x
        inx
        iny
        cpy     #SCORE_DIGITS
        bne     @sc
        lda     #' '                    ; three blanks: the first UP gives an A (Wizard of Wor's)
        sta     HOF,x
        sta     HOF + 1,x
        sta     HOF + 2,x
        lda     HOFLV
        sta     HOF + 3,x
        rts

; -----------------------------------------------------------------------------
; hof_entry_frame - the sign-up, from hof_frame's last step: the board, the new
; entry between two arrows (the select's), its initials live on the image layer.
; -----------------------------------------------------------------------------
; UP / DOWN change the letter under the cursor (a held stick repeats, as in the
; select), RIGHT / FIRE move on, LEFT back; FIRE on the third letter is the end -
; and so is HOF_IDLE frames of nobody at the stick. The congratulation is typed
; under the board with brief_frame's own typewriter and beep, centred.
; -----------------------------------------------------------------------------
hof_entry_frame:
        jsr     brf_open
        ldx     #0
@ln:    phx
        txa
        asl     a
        clc
        adc     #HOF_TLINE
        pha
        txa
        clc
        adc     #LS_HOFT
        tax
        pla
        jsr     ls_args                 ; centred, Y its length
        jsr     brf_typed
        lda     #0
        rol     a                       ; the LAST line's C says whether it is all typed
        sta     SC_PTRH
        plx
        inx
        cpx     #HOF_NT
        bne     @ln
        lda     SC_PTRH
        bne     :+
        jsr     brf_adv
:       lda     HOFPOS                  ; the arrows, level with the entry's line - until
        cmp     #3                      ;   the third letter is in
        bcs     @ini
        lda     HOFRK
        asl     a
        clc
        adc     #HOF_LINE0
        ldx     #2
        jsr     ls_arrows
@ini:   lda     HOFRK
        asl     a
        clc
        adc     #HOF_LINE0
        sta     OS_ARG+1
        lda     HOFOFF                  ; its initials, live
        clc
        adc     #HOF_INIT
        tax
        ldy     #0
:       lda     HOF,x
        sta     HOFBUF,y
        inx
        iny
        cpy     #3
        bne     :-
        stz     HOFBUF + 3
        ldy     HOFPOS                  ; the cursor: the letter under it blinks to '_'
        cpy     #3
        bcs     :+
        lda     FRAME
        and     #$10
        beq     :+
        lda     #'_'
        sta     HOFBUF,y
:       lda     #HOF_COL + 20
        sta     OS_ARG+0
        stz     OS_ARG+2
        lda     #<HOFBUF
        sta     OS_ARG+3
        lda     #>HOFBUF
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT

        lda     HOFPOS                  ; all three in: the board stands HOF_FIN frames
        cmp     #3
        bcc     @live
        jsr     hof_dec
        bne     @r1
        jmp     @done
@r1:    rts
@live:  lda     HOFZW
        beq     :+
        dec     HOFZW
        rts
:       ldx     JOYPORT                 ; the stick - edges only, as Wizard of Wor's
        lda     JOY1,x
        beq     @tm
        lda     #<HOF_IDLE
        sta     HOFTL
        lda     #>HOF_IDLE
        sta     HOFTH
        bra     @go
@tm:    jsr     hof_dec
        beq     @idle
@go:    lda     JOY1_PRESS,x
        tay
        and     #<~(JOY_FIRE | JOY_FIRE2 | JOY_LEFT | JOY_RIGHT | JOY_UP | JOY_DOWN)
        sta     JOY1_PRESS,x
        tya
        and     #JOY_UP | JOY_RIGHT     ; next letter: space A..Z .
        bne     @nx
        tya
        and     #JOY_DOWN | JOY_LEFT    ; previous
        bne     @pv
        tya
        and     #JOY_FIRE               ; keep it, and on
        bne     @fire
        tya
        and     #JOY_FIRE2              ; back one (what is typed stays)
        beq     @r1
        lda     HOFPOS
        beq     @r1
        dec     HOFPOS
        rts
@fire:  jsr     hof_touch
        inc     HOFPOS
        lda     HOFPOS
        cmp     #3
        bcc     @ret
@fin:   lda     #<HOF_FIN
        sta     HOFTL
        lda     #>HOF_FIN
        sta     HOFTH
        rts
@idle:  ldx     #2                      ; nobody there: the letters never touched stay blank
:       lda     HOFDOT
        and     hof_bit,x
        bne     :+
        txa
        clc
        adc     HOFOFF
        tay
        lda     #' '
        sta     HOF + HOF_INIT,y
:       dex
        bpl     :--
        lda     #3
        sta     HOFPOS
        bra     @fin
@nx:    jsr     hof_cur
        cmp     #' '
        bne     :+
        lda     #'A' - 1
:       cmp     #'.'
        bne     :+
        lda     #' ' - 1
:       cmp     #'Z'
        bne     :+
        lda     #'.' - 1
:       inc     a
        bra     @st
@pv:    jsr     hof_cur
        cmp     #' '
        bne     :+
        lda     #'.' + 1
:       cmp     #'A'
        bne     :+
        lda     #' ' + 1
:       cmp     #'.'
        bne     :+
        lda     #'Z' + 1
:       dec     a
@st:    sta     HOF + HOF_INIT,x
        jsr     hof_touch
        lda     HOF + HOF_INIT,x
        jmp     brf_beep                ; the letter's own note
@done:  lda     #1                      ; the name is on the board: the title, no intro
        sta     SCR_SKIP
        lda     #SC_INTRO
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
@ret:   rts

; hof_cur - X = the entry's initial under the cursor, in HOF; A = that letter.
hof_cur:
        lda     HOFOFF
        clc
        adc     HOFPOS
        tax
        lda     HOF + HOF_INIT,x
        rts

; hof_touch - the initial under the cursor counts as typed. Clobbers A, Y.
hof_touch:
        ldy     HOFPOS
        lda     hof_bit,y
        ora     HOFDOT
        sta     HOFDOT
        rts
hof_bit:    .byte   1, 2, 4
hof_head:   .byte   "HALL OF FAME", 0
        .assert HOF_INIT = SCORE_DIGITS && HOF_LEVEL = HOF_INIT + 3, error, "screens.s: hof_entry reads a record straight through: score, initials, level"
        .assert 11 + SCORE_DIGITS = 18 && HOF_W = 23, error, "screens.s: hof_entry's columns are for a 7-digit score"

; -----------------------------------------------------------------------------
; The ENEMY GALLERY. gal_text writes its background strings (hof_frame step 5),
; gal_frame is the hold: four enemies drawn live, then on to the HALL OF FAME.
; -----------------------------------------------------------------------------
; gal_text - string SCR_T / 2 on the even frames: the heading, then each row's name and
; its two lines. C SET once the last one has gone out.
gal_text:
        lda     SCR_T
        lsr     a
        bcs     @inc
        tax
        lda     gal_col,x
        sta     OS_ARG+0
        lda     gal_line,x
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     gal_lo,x
        sta     OS_ARG+3
        lda     gal_hi,x
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT_BG
@inc:   inc     SCR_T
        lda     SCR_T
        cmp     #2 * 12
        rts

.define GAL_STRS gal_n1, gal_a1, gal_b1, gal_n2, gal_a2, gal_b2, gal_n3, gal_a3, gal_b3, gal_n4, gal_a4, gal_b4
gal_lo:     .lobytes GAL_STRS
gal_hi:     .hibytes GAL_STRS
gal_col:    .byte   GAL_NEND - 3, GAL_DCOL, GAL_DCOL        ; the names end at cell GAL_NEND,
            .byte   GAL_NEND - 6, GAL_DCOL, GAL_DCOL        ;   against the enemies (right-aligned)
            .byte   GAL_NEND - 7, GAL_DCOL, GAL_DCOL
            .byte   GAL_NEND - 4, GAL_DCOL, GAL_DCOL
gal_line:
        .repeat 4, I
            .byte   GAL_L0 + GAL_DL * I + 1, GAL_L0 + GAL_DL * I, GAL_L0 + GAL_DL * I + 2   ; the name between its two lines
        .endrepeat
gal_blank:  .res     37, ' '                 ; blanks a line (VTEXT_BG paints its cells: spaces erase)
            .byte   0
gal_n1:     .byte   "UFO", 0
gal_a1:     .byte   "FAST HUNTER. LOCKS ON", 0
gal_b1:     .byte   "AND OPENS FIRE.", 0
gal_n2:     .byte   "PULSAR", 0
gal_a2:     .byte   "SPINNING LASER BAR.", 0
gal_b2:     .byte   "TELEPORTS WHEN HIT.", 0
gal_n3:     .byte   "DRILLER", 0
gal_a3:     .byte   "CLINGS TO A ROCK AND", 0
gal_b3:     .byte   "HARVESTS SATURNIUM.", 0
gal_n4:     .byte   "MINE", 0
gal_a4:     .byte   "A STATIC EMP TRAP.", 0
gal_b4:     .byte   "KEEP YOUR DISTANCE.", 0
        .assert GAL_DCOL + (gal_b3 - gal_a3 - 1) <= 37, error, "screens.s: a gallery line runs off the VTEXT grid"
        .assert GAL_L0 + 3 * GAL_DL + 2 <= 47, error, "screens.s: the gallery runs into the marquee"

; gal_frame - the hold: the clock, the four enemies, and the spell running out.
gal_frame:
        inc     GAT
        lda     GAT
        cmp     #GAL_PERIOD
        bcc     :+
        stz     GAT
:       lda     FRAME                   ; the mine turns half a brad a frame
        lsr     a
        bcs     :+
        inc     GAA
:       ldx     #0                      ; the UFO: level, its own animation, and a slow sway
        jsr     gal_at
        stz     PBUF+4
        lda     GAT                     ; x: a cycle per GAL_PERIOD, y: two (GAT / 4 = 0..59)
        lsr     a
        lsr     a
        tay
        lda     gal_sin,y
        ldx     #2
        jsr     gal_add
        tya
        asl     a
        adc     #15                     ; (C clear: GAT / 4 < 60)
:       cmp     #60
        bcc     :+
        sbc     #60
        bra     :-
:       tay
        lda     gal_sin,y
        ldx     #0
        jsr     gal_add
        lda     #16
        ldx     #4
        jsr     gal_step
        tax
        lda     #EA_UFO
        jsr     gal_draw
        ldx     #1                      ; the pulsar: tilted, pulsing; on every fifth pulse its
        jsr     gal_at                  ;   laser is lit for GAL_FIRE1 - GAL_FIRE0 frames
        lda     #GAL_PANG               ; ...and turning slowly, against the mine (the game's PLS_SPIN
        sec                             ;   is the same half brad a frame), so the beam goes
        sbc     GAA                     ;   out at a different angle each time
        sta     PBUF+4
        stz     GAFIRE
        lda     GAT
:       cmp     #120
        bcc     :+
        sbc     #120
        bra     :-
:       cmp     #GAL_FIRE0
        bcc     @pulse
        cmp     #GAL_FIRE1
        bcs     @pulse
        inc     GAFIRE
@pulse: lda     #24
        ldx     #3
        jsr     gal_step
        tax
        lda     #EA_PULSAR
        jsr     gal_draw
        lda     GAFIRE
        beq     :+
        jsr     gal_beams
:       ldx     #2                      ; the driller: rocking on its legs, a little crooked
        jsr     gal_at
        lda     #GAL_DANG
        sta     PBUF+4
        lda     #30
        ldx     #6
        jsr     gal_step
        tax
        lda     #EA_SPIDER
        jsr     gal_draw
        ldx     #3                      ; the mine: turning, never going off
        jsr     gal_at
        lda     GAA
        sta     PBUF+4
        ldx     #0
        lda     #EA_EMP_MINE
        jsr     gal_draw
        jsr     hof_dec                 ; the spell: on to the HALL OF FAME (swapped in
        bne     :+                      ;   as the title is), FIRE starting a game
        lda     #SC_HOF                 ; the same picture is on the background: no clear, no
        sta     SCR_STATE               ;   swap - straight to the text (phase 5), after the
        lda     #5                      ;   gallery's lines are blanked (GAJ, free here, flags it)
        sta     SCR_PH
        stz     SCR_T
        sta     GAJ
        rts
:       jmp     title_fire

; gal_add - A = a signed offset to the 16-bit PBUF+X (X = 0: fb_x, 2: fb_y).
gal_add:
        pha
        clc
        adc     PBUF,x
        sta     PBUF,x
        pla
        bpl     :+
        lda     #$FF
        bra     :++
:       lda     #0
:       adc     PBUF+1,x
        sta     PBUF+1,x
        rts

; one cycle of the sway, 4 px either way, 60 steps
gal_sin:    .byte   0, 0, 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 3, 3, 3, 3, 2, 2, 2, 1, 1, 0, 0, 0, <-1, <-1, <-2, <-2, <-2, <-3, <-3, <-3, <-3, <-4, <-4, <-4, <-4, <-4, <-4, <-4, <-4, <-4, <-3, <-3, <-3, <-3, <-2, <-2, <-2, <-1, <-1, 0

; gal_at - X = the row 0..3: PBUF's centre (fb_x = the row's y, fb_y = GAL_CY) and scale.
gal_at:
        lda     gal_xl,x
        sta     PBUF+0
        lda     gal_xh,x
        sta     PBUF+1
        lda     gal_cy,x
        sta     PBUF+2
        stz     PBUF+3
        lda     #128
        sta     PBUF+5
        rts
; Each anchor is placed so the drawn shape's own middle (measured off madsim's screen)
; sits on the row's centre - the UFO's dome and the driller's legs hang off their anchors -
; and the UFO and the mine a little left of the column (the user, 2026-12-02).
GAL_Y0      = 8 * (GAL_L0 + 1) + 4      ; the middle of the name's line (the middle of the row)
GAL_YS      = 8 * GAL_DL
gal_xl:     .byte   <(GAL_Y0 + 4), <(GAL_Y0 + GAL_YS), <(GAL_Y0 + 2 * GAL_YS - 15), <(GAL_Y0 + 3 * GAL_YS)
gal_xh:     .byte   >(GAL_Y0 + 4), >(GAL_Y0 + GAL_YS), >(GAL_Y0 + 2 * GAL_YS - 15), >(GAL_Y0 + 3 * GAL_YS)
gal_cy:     .byte   299 - (GAL_PX - 4), 299 - GAL_PX, 299 - (GAL_PX - 5), 299 - (GAL_PX - 4)

; gal_step - A = the clock (GAT), X = frames a step lasts, T0 = the animation's whole
; period in frames (set from A below): the step the clock is on.
;   in: A = period, X = hold; uses GAT. out: A = step. Clobbers X, T0, T1.
gal_step:
        sta     T0
        stx     T1
        lda     GAT
@p:     cmp     T0
        bcc     @s
        sbc     T0
        bra     @p
@s:     ldx     #0
@h:     cmp     T1
        bcc     @r
        sbc     T1
        inx
        bra     @h
@r:     txa
        rts

; gal_draw - A = the appearance (EA_*), X = the playlist step: its parts, one POLYGON16
; each, at the centre, angle and scale in PBUF+0..5. The tables are in SHAPES, the RAM
; under the window: all of it inside a win_off bracket.
gal_draw:
        sta     GAAPP
        phx
        jsr     win_off
        plx
        ldy     GAAPP
        txa
        clc
        adc     EN_ABASE,y
        tax
        lda     EN_ANIM,x               ; the frame's row within its appearance...
        clc
        adc     EN_RBASE,y              ; ...and into the flat table
        sta     GAROW
        lda     EN_PN,y
        sta     GAPN
        stz     GAJ
@part:  lda     GAROW
        clc
        adc     GAJ
        tay
        lda     EN_PLO,y
        sta     T0
        lda     EN_PHI,y
        sta     T1
        ldy     #0
        lda     (T0),y                  ; N, OPEN bit and all
        sta     PBUF+6
        and     #$7F
        asl     a
        tax
        ldy     #1
:       lda     (T0),y
        sta     PBUF+6,y
        iny
        dex
        bne     :-
        lda     #<PBUF
        sta     OS_ARG+0
        lda     #>PBUF
        sta     OS_ARG+1
        jsr     API_GPU_POLYGON16
        inc     GAJ
        lda     GAJ
        cmp     GAPN
        bcc     @part
        jmp     win_on

; gal_beams - the pulsar's two beams, pulsar.s pls_draw's: one OPEN two-vertex DOT_POLYGON
; from the bar's end out, and the same half a turn round. Half-res, so the centre is halved.
gal_beams:
        ldx     #1
        jsr     gal_at
        lda     PBUF+1
        lsr     a
        sta     PBUF+1
        lda     PBUF+0
        ror     a
        sta     PBUF+0
        lda     PBUF+3
        lsr     a
        sta     PBUF+3
        lda     PBUF+2
        ror     a
        sta     PBUF+2
        lda     #GAL_PANG
        sec
        sbc     GAA
        sta     PBUF+4
        lda     #$82
        sta     PBUF+6
        lda     #7                      ; the bar's end (15 px: PLS_ARM) in half-res...
        sta     PBUF+7
        stz     PBUF+8
        lda     #GAL_BEAM               ; ...to GAL_BEAM
        sta     PBUF+9
        stz     PBUF+10
        jsr     @one
        lda     PBUF+4
        eor     #$80
        sta     PBUF+4
@one:   lda     #<PBUF
        sta     OS_ARG+0
        lda     #>PBUF
        sta     OS_ARG+1
        jmp     API_GPU_DOTPOLYGON

; -----------------------------------------------------------------------------
; hof_ufo - a UFO's fly-by over the board's hold (the user, 2026-12-03): in from
; the left, a figure eight in the gap between the table and the marquee, then
; off at the top right corner. tools/hof_ufo_path.py draws the path - curves
; only, the speed never constant - and samples it every 8 frames into hu_k;
; here a straight line runs from key to key. The clock is the hold's own
; (hof_dec counts HOFT down from HOF_HOLD), so it keeps no byte of state. It
; banks with the way it goes across. Uses T0-T3 (the camera's T2/T3 are free
; off the field).
; -----------------------------------------------------------------------------
HU_SCALE    = 96                ; its size: 128 is the gallery's 1:1 (the user: smaller)
hof_ufo:
        sec                             ; frames held: the key, and f within it
        lda     #<HOF_HOLD
        sbc     HOFTL
        sta     T0
        and     #7
        sta     T2
        lda     #>HOF_HOLD
        sbc     HOFTH
        .repeat 3
        lsr     a
        ror     T0
        .endrepeat
        ldx     T0
        cpx     #HU_N - 1
        bcs     @r                      ; flown off
        jsr     hu_ax                   ; x: fb_y = 299 - x
        sta     T0
        sty     T1
        sec
        lda     #<299
        sbc     T0
        sta     PBUF+2
        lda     #>299
        sbc     T1
        sta     PBUF+3
        lda     T3                      ; the bank: the step across
        sta     PBUF+4
        lda     #HU_SCALE
        sta     PBUF+5
        txa                             ; y: fb_x = y
        clc
        adc     #HU_N
        tax
        jsr     hu_ax
        sta     PBUF+0
        sty     PBUF+1
        lda     FRAME                   ; its lights, as in the gallery: 4 frames a step
        lsr     a
        lsr     a
        and     #3
        tax
        lda     #EA_UFO
        jmp     gal_draw
@r:     rts

; hu_ax - X = a key in hu_k, T2 = f: A/Y = the coordinate, p = (8*b0 + d*f)/4 - 40
; for d = b1 - b0 (left in T3) - the key's b = (p + 40)/2, f/8 of the way on.
hu_ax:  lda     hu_k+1,x
        sec
        sbc     hu_k,x
        sta     T3
        stz     T1
        lda     hu_k,x
        .repeat 3
        asl     a
        rol     T1
        .endrepeat
        ldy     T2
        beq     @div
@add:   clc                             ; + d, signed, f times
        adc     T3
        bcc     :+
        inc     T1
:       bit     T3
        bpl     :+
        dec     T1
:       dey
        bne     @add
@div:   lsr     T1
        ror     a
        lsr     T1
        ror     a
        sec
        sbc     #40
        pha
        lda     T1
        sbc     #0
        tay
        pla
        rts

; tools/hof_ufo_path.py's output, as it printed it
HU_N        = 74                ; keys, 8 frames each: 577 frames of flight from the hold's start
hu_k:
; x
            .byte   0, 0, 0, 0, 0, 0, 12, 24, 35, 46, 56, 65, 74, 83, 91, 98
            .byte   105, 111, 118, 124, 129, 134, 138, 141, 143, 145, 145, 144, 143, 140, 137, 133
            .byte   128, 122, 116, 110, 103, 96, 89, 82, 75, 69, 64, 58, 54, 50, 48, 46
            .byte   45, 45, 46, 48, 51, 55, 60, 65, 71, 77, 84, 91, 98, 106, 116, 126
            .byte   136, 146, 154, 162, 168, 173, 178, 182, 185, 185
; y
            .byte   188, 188, 188, 188, 188, 188, 192, 194, 196, 197, 197, 197, 196, 194, 192, 190
            .byte   188, 187, 185, 184, 184, 184, 185, 186, 188, 189, 191, 193, 195, 196, 197, 198
            .byte   198, 197, 196, 195, 193, 191, 189, 188, 186, 185, 184, 184, 184, 185, 187, 188
            .byte   190, 192, 194, 196, 197, 198, 198, 198, 197, 196, 194, 192, 190, 188, 184, 177
            .byte   168, 156, 141, 124, 105, 84, 60, 35, 8, 5
        .assert HOF_HOLD < 2048, error, "screens.s: hof_ufo's key is a byte of HOF_HOLD / 8"

.if LSEL_ON
; -----------------------------------------------------------------------------
; lsel_frame - LEVEL SELECT: the five chapters and their fifteen levels, the
; pick between two arrows.
; -----------------------------------------------------------------------------
; For designing and testing the levels (the user, 2026-11-30); in the end it is
; to start a game from one of the five CHAPTERS. Levels are numbered 1..15 in
; the game; a chapter is only a heading here and on the level's start screen
; (the user, 2026-12-01). The list is BACKGROUND text, written once under the
; blinder - one string a frame, each auto-replayed into the other buffer - so
; the frames after cost the GPU two sprites: the enemy arrows (cam.s,
; arrows.s), RIGHT on the left of the pick and LEFT on its right. UP / DOWN
; step one level, LEFT / RIGHT three (a chapter), round at the ends; a held
; stick steps again after LS_REP1 frames and then every LS_REPN. FIRE: the
; level's start screens (brief_frame), then a game in level LSEL.
;
;   SCR_PH 0  dark, and the title off the background
;          1  SETTLE frames for the clear's replay
;          2  the heading, the levels and the chapters, one a frame (SCR_T)
;          3  SETTLE frames for the last one's replay, then the blinder off
;          4  the arrows, and the stick
; -----------------------------------------------------------------------------
LS_COL      = 6                 ; the levels' first cell...
LS_W        = 24                ; ...and the widest of them (asserted)
LS_CCOL     = 4                 ; the chapters', two to the left
LS_HLINE    = 2                 ; SELECT LEVEL, centred
LS_LINE0    = 8                 ; level 1's line; a level is 2 lines down, a
LS_CHAP     = 8                 ;   chapter 8 - its heading 2 above its first
LS_NSTR     = 1 + 15 + 5        ; strings lsel writes: heading, levels, chapters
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
@p2:    ldx     SCR_T                   ; 2: string SCR_T onto the background -
        lda     ls_line,x               ;   the heading centred, a level at
        jsr     ls_args                 ;   LS_COL, a chapter at LS_CCOL
        txa
        beq     :++
        lda     #LS_COL
        cpx     #1 + 15
        bcc     :+
        lda     #LS_CCOL
:       sta     OS_ARG+0
:       jsr     API_GPU_VTEXT_BG
        inc     SCR_T
        lda     SCR_T
        cmp     #LS_NSTR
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

@run:   ldx     LSEL                    ; 4: the pick, and the stick
        lda     ls_line+1,x
        ldx     #0
        jsr     ls_arrows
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
        lda     #SC_BRIEF               ; the level's start screens, then the
        sta     SCR_STATE               ;   game - a NEW game's (BRFNEW)
        sta     BRFNEW
        stz     SCR_PH
        stz     SCR_T
        rts

ls_dir:     .byte   <-1, 1, <-3, 3      ; UP, DOWN, LEFT, RIGHT

; ls_args - OS_ARG for VTEXT / VTEXT_BG: string X (ls_lo/ls_hi) on line A,
; CENTRED on the 37 cells. X is kept; T0/T1 are the pointer (nothing of the
; game runs while a screen is up).
ls_args:
        sta     OS_ARG+1
        stz     OS_ARG+2
        lda     ls_lo,x
        sta     OS_ARG+3
        sta     T0
        lda     ls_hi,x
        sta     OS_ARG+4
        sta     T1
        ldy     #$FF                    ; Y = its length
:       iny
        lda     (T0),y
        bne     :-
        tya                             ; (37 - length) / 2
        eor     #$FF
        sec
        adc     #37
        lsr     a
        sta     OS_ARG+0
        rts

; ls_arrows - the two arrows level with text line A. X = 0: the select's pair of
; tips (ls_ayl/h), X = 2: the sign-up's (round the entry row).
ls_arrows:
        sta     T0
        stx     T1
        ldy     #1
@a:     lda     T0                      ; fb-x = 8 * line + 4 - the tip's TX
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
:       tya                             ; fb-y = 299 - portrait x - the tip's TY
        clc
        adc     T1
        tax
        lda     ls_ayl,x
        sta     OS_ARG+3
        lda     ls_ayh,x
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
            .byte   <(CAM_YMAX - HF_RTIP - ARW_RIGHT_TY), <(CAM_YMAX - HF_LTIP - ARW_LEFT_TY)
ls_ayh:     .byte   >(CAM_YMAX - LS_RTIP - ARW_RIGHT_TY), >(CAM_YMAX - LS_LTIP - ARW_LEFT_TY)
            .byte   >(CAM_YMAX - HF_RTIP - ARW_RIGHT_TY), >(CAM_YMAX - HF_LTIP - ARW_LEFT_TY)

; Every string of the select and of the start screens, by index:
;   0 the heading, 1..15 the levels, 16..20 the chapters (campaign.md's working
;   names), 21..23 the three zones (levels.s ZONE 1..3).
LS_LEV      = 1
LS_CHAPS    = 16
LS_ZONES    = 21
LS_HOFT     = 24
.define LS_STRS ls_h, ls_l1, ls_l2, ls_l3, ls_l4, ls_l5, ls_l6, ls_l7, ls_l8, ls_l9, ls_l10, ls_l11, ls_l12, ls_l13, ls_l14, ls_l15, ls_c1, ls_c2, ls_c3, ls_c4, ls_c5, ls_z1, ls_z2, ls_z3, ls_t1, ls_t2, ls_t3, ls_t4, ls_t5
ls_lo:      .lobytes LS_STRS
ls_hi:      .hibytes LS_STRS
ls_line:    .byte   LS_HLINE
        .repeat 15, I                   ; (LV_COUNT: levels.s comes later)
            .byte   LS_LINE0 + (I / 3) * LS_CHAP + (I .mod 3) * 2
        .endrepeat
        .repeat 5, I
            .byte   LS_LINE0 - 2 + I * LS_CHAP
        .endrepeat
        .assert LV_COUNT = 15, error, "screens.s: ls_line and LS_STRS are fifteen levels"
        .assert LS_LINE0 + 4 * LS_CHAP + 4 <= 47, error, "screens.s: the select runs into the bottom of the screen"

ls_h:       .byte   "SELECT LEVEL", 0
ls_l1:      .byte   "LEVEL 1: PERIMETER", 0
ls_l2:      .byte   "LEVEL 2: FREIGHT LANE", 0
ls_l3:      .byte   "LEVEL 3: THE FALSE ROCK", 0
ls_l4:      .byte   "LEVEL 4: UNDER THE FIELD", 0
ls_l5:      .byte   "LEVEL 5: WAKING", 0
ls_l6:      .byte   "LEVEL 6: DEBRIEF", 0
ls_l7:      .byte   "LEVEL 7: MINES", 0
ls_l8:      .byte   "LEVEL 8: THE TOWER", 0
ls_l9:      .byte   "LEVEL 9: THE WAY BACK", 0
ls_l10:     .byte   "LEVEL 10: REPRISAL", 0
ls_l11:     .byte   "LEVEL 11: COUNTERSTRIKE", 0
ls_l12:     .byte   "LEVEL 12: THE SOURCE", 0
ls_l13:     .byte   "LEVEL 13: RETREAT", 0
ls_l14:     .byte   "LEVEL 14: THE RUINS", 0
ls_l15:     .byte   "LEVEL 15: BREAKOUT", 0
ls_c1:      .byte   "CHAPTER 1: SENSOR ANOMALY", 0
ls_c2:      .byte   "CHAPTER 2: CONTACT", 0
ls_c3:      .byte   "CHAPTER 3: RESCUE", 0
ls_c4:      .byte   "CHAPTER 4: SIEGE", 0
ls_c5:      .byte   "CHAPTER 5: ESCAPE", 0
ls_z1:      .byte   "LOCATION: INNER ZONE", 0
ls_z2:      .byte   "LOCATION: OUTER ZONE", 0
ls_z3:      .byte   "LOCATION: VOID", 0
ls_t1:      .byte   "CONGRATULATIONS PILOT", 0       ; the sign-up's text (hof_entry_frame)
ls_t2:      .byte   "YOU HAVE QUALIFIED TO", 0
ls_t3:      .byte   "THE HALL OF FAME", 0
ls_t4:      .byte   "YOUR NAME WILL", 0
ls_t5:      .byte   "NOT BE FORGOTTEN", 0
        .assert HOF_NT = 5, error, "screens.s: ls_t1..ls_t5 are the sign-up's HOF_NT lines"
        .assert ls_l5 - ls_l4 - 1 = LS_W, error, "screens.s: LS_W is not the widest level (4's)"

; -----------------------------------------------------------------------------
; brief_frame - A LEVEL'S START SCREENS, before every level of the campaign:
;
;   1. the TEXT screen, in the middle of the screen (the user, 2026-12-01):
;                CHAPTER 1: SENSOR ANOMALY
;                  LEVEL 1: PERIMETER
;                 LOCATION: INNER ZONE     (levels.s ZONE, read from bank 8)
;      the colons in one column, the space after them on the middle cell -
;      TYPED like a terminal, one character per BRF_CHAR frames, each letter
;      with its own short beep (brf_beep; the user, 2026-12-01), then held
;      BRF_INFO frames - or until FIRE;
;   2. the PICTURE (brief_art.s, one 300 x 300 a level), the briefing typed under it,
;      and PUSH FIRE. Its FIRE starts a new game in LSEL (BRFNEW, from the
;      select) or flies the next level, CURLEV (from the tunnel).
;
; A test level has neither and goes straight in. The text under the picture
; is to come (level_design.md).
;
;   SCR_PH 0  which level (SC_PTRL) and zone (SC_PTRH), the picture's table into
;             BRF_TAB; dark, and the background cleared
;          1  SETTLE frames, then the blinder off
;          2  the text, every frame (SCR_BI characters of it typed, SCR_T the
;             frames into the character), until FIRE or typed + BRF_INFO; then dark
;             and the picture armed
;          3  the bands, a batch every other frame (art_step)
;          4  (nothing - the level was named on the text screen)
;          5  SETTLE frames, then the blinder off
;          6  PUSH FIRE, and FIRE
; SC_PTRL/SC_PTRH (the marquee's, unused off the title) hold level and zone.
; -----------------------------------------------------------------------------
BRF_INFO    = 150               ; frames the text screen is held once typed: 2.5 s
                                ;   at 60.317 Hz (PF_WAITL/H count them)
BRF_CHAR    = 3                 ; frames a character takes to be typed (the user,
                                ;   2026-12-01: 6 first, then 4, then 3)
BEEP_LEN    = 2                ; frames the character's beep sounds (of BRF_CHAR)
BEEP_VOL    = 5                 ; 15 is the PSG's loudest, 2 dB a step: 12 was half
                                ;   the amplitude, 6 a quarter of that, 5 one step
                                ;   (2 dB) quieter still, so the song is not drowned
BEEP_BASE   = 80                ; MIDI note of the letter A; a semitone a letter
                                ;   up to Z = 105 (tone notes run 45..108). Digits
                                ;   are the first ten letters; space and ':' are silent
BRF_MID     = 18                ; the screen's middle cell of 37: the space
                                ;   after every colon there, so the three lines
                                ;   make a column (the user, 2026-12-01)
BRF_ILINE   = 22                ; its first line (of three, two apart): the
                                ;   middle of the 50
BRF_TLINE   = 41                ; the briefing's first line, under the picture (..315):
                                ;   five, EVERY OTHER line (41 43 45 47 49), flush left
BRF_PFLINE  = 0                 ; PUSH FIRE, the top line - on the picture, in the text
                                ;   layer (the user, 2026-12-02): line 49 is free for text

brief_frame:
        lda     SCR_PH
        asl     a
        tax
        jmp     (@ph,x)
@ph:    .addr   @p0, @p1, @p2, @p3, @p4, @p5, @p6

@p0:    lda     BRFNEW                  ; 0: which level - the select's pick,
        beq     :+                      ;   or the one the tunnel set
        lda     LSEL
        bra     @lev
:       lda     CURLEV
        sec
        sbc     #LV_FIRST
        bcs     @lev
        ldx     #FE_NEXTSECTOR          ; a test level: no screens, straight in
        jmp     set_state_field         ;   (a tail JMP - overlay.s)
@lev:   sta     SC_PTRL
        tax                             ; the picture's table, out of its bank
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
        ldx     SC_PTRL                 ; the briefing, out of its bank (brief_text.s)
        lda     BRT_LO,x
        sta     T0
        lda     BRT_HI,x
        sta     T1
        lda     #$80 | BRT_BANK
        jsr     API_CART_BANK
        ldy     #0
:       lda     (T0),y
        sta     BRF_TXT,y
        iny
        cpy     #BRT_LEN
        bne     :-
        lda     #$80 | LVL_BANK         ; ...and the level's ZONE, out of levels.s
        jsr     API_CART_BANK
        ldx     SC_PTRL
        lda     a:LVL_ZONE + LV_FIRST,x
        sta     SC_PTRH
        pla
        jsr     API_CART_BANK
        lda     #VR_BLIND_ON
        jsr     API_GPU_VREG
        jsr     API_GPU_CLEARBG
        jmp     @next

@p1:    jsr     @tick                   ; 1: the clear has landed - the text
        bcs     :+                      ;   screen is up from the next frame
        rts
:
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        lda     #<BRF_INFO              ; the text screen's clock (the title's
        sta     PF_WAITL                ;   PUSH FIRE wait - the title sets it
        lda     #>BRF_INFO              ;   again whenever it is shown)
        sta     PF_WAITH
        stz     SCR_BI                  ; nothing typed yet
        jmp     @next

@p2:    lda     SC_PTRL                 ; 2: the WIN (past 5-3, the tunnel's) has
        cmp     #LV_COUNT               ;   no CHAPTER / LEVEL / LOCATION screen:
        bcs     @pic                    ;   its picture at once
        jsr     brf_open                   ; CHAPTER c, LEVEL n, LOCATION
        lda     SC_PTRL
        ldx     #LS_CHAPS - 1
        sec
:       inx                             ; X = LS_CHAPS + level / 3
        sbc     #3
        bcs     :-
        lda     #BRF_ILINE
        jsr     @text
        lda     SC_PTRL
        clc
        adc     #LS_LEV
        tax
        lda     #BRF_ILINE + 2
        jsr     @text
        lda     SC_PTRH
        clc
        adc     #LS_ZONES - 1
        tax
        lda     #BRF_ILINE + 4
        jsr     @text                   ; C set: the whole text is on the screen
        bcs     @hold
        jsr     brf_adv                    ; still typing
        bra     @fi
@hold:  lda     PF_WAITL                ; typed - held a while...
        bne     :+
        dec     PF_WAITH
:       dec     PF_WAITL
        lda     PF_WAITL
        ora     PF_WAITH
        beq     @pic
@fi:    ldx     JOYPORT                 ; ...or FIRE at any time, its edge consumed so the
        lda     JOY1_PRESS,x            ;   picture's PUSH FIRE wants a press of
        and     #JOY_FIRE               ;   its own
        beq     @ret
        eor     JOY1_PRESS,x
        sta     JOY1_PRESS,x
@pic:   lda     #VR_BLIND_ON            ; dark, and the picture armed
        jsr     API_GPU_VREG
        ldx     #ART_BRF
        jsr     art_arm
        bra     @next                   ; (SCR_T clear: art_step's replay flag)

@p3:    jsr     art_step                ; 3: the bands
        bcs     @ret
        bra     @next

@p4:    bra     @next                   ; 4: (the level's name is on the text screen
                                        ;   before - not repeated under the picture)

@p5:    jsr     @tick                   ; 5: all of it has landed - shown
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        stz     SCR_BI                  ; the briefing: nothing typed yet
@next:  inc     SCR_PH
        stz     SCR_T
@ret:   rts

@tick:  inc     SCR_T                   ; C SET once SETTLE frames have passed
        lda     SCR_T
        cmp     #SETTLE
        rts

@text:  jsr     ls_args                 ; string X on line A - the image layer,
        ldy     #$FF                    ;   drawn every frame - its colon on cell
:       iny                             ;   BRF_MID - 1, so the space after it is
        lda     (T0),y                  ;   on the screen's middle cell
        cmp     #':'
        bne     :-
        tya                             ; BRF_MID - 1 - (the colon's place)
        eor     #$FF
        sec
        adc     #BRF_MID - 1
        sta     OS_ARG+0                ; (the place of the WHOLE string: the typed
:       iny                             ;   part starts where it will end up)
        lda     (T0),y
        bne     :-                      ; Y = its length
        jmp     brf_typed

@p6:    jsr     brf_open                   ; 6: the briefing typed - five lines, from the
        ldx     #0                      ;   left - and PUSH FIRE from the start
@ln:    lda     brf_ll,x
        sta     T0
        lda     brf_lh,x
        sta     T1
        ldy     #$FF
:       iny
        lda     (T0),y
        bne     :-                      ; Y = the line's length
        stz     OS_ARG+0
        stz     OS_ARG+2
        txa
        asl     a                       ; every other line
        clc
        adc     #BRF_TLINE
        sta     OS_ARG+1
        phx
        jsr     brf_typed
        plx
        ror     SC_PTRH                 ; (the zone is spent) C of the last line kept
        inx
        cpx     #BRT_LINES
        bne     @ln
        asl     SC_PTRH                 ; C: all of it is typed
        bcs     @pf
        jsr     brf_adv
@pf:    lda     FRAME                   ; PUSH FIRE, 32 frames lit, 32 dark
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
        beq     @r6
        lda     JOY1_PRESS,x            ; consume the edge, or the press that
        and     #<~JOY_FIRE             ;   ends the screen also fires the gun
        sta     JOY1_PRESS,x
        lda     SC_PTRL                 ; THE WIN: the game is over, won - back to
        cmp     #LV_COUNT               ;   the title, the way the demo's loops
        bcc     :+                      ;   come back (no intro: SCR_SKIP)
        bne     @lost                   ;   (the WIN ends in level LV_COUNT; a loss
        sta     HOFLV                   ;   left its level in HOFLV, over_wait)
@lost:  jsr     hof_qualify             ; a place on the board: the sign-up first
        bcc     @title
        jsr     hof_insert
        lda     #SC_HOFENT
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
        stz     HOFPOS
        lda     #ART_HOF
        sta     HOFPIC
        rts
@title: lda     #1
        sta     SCR_SKIP
        lda     #SC_INTRO
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
        rts
:       lda     BRFNEW
        beq     :+
        stz     BRFNEW
        jmp     scr_newgame             ; a new game (title_frame's way in)
:       ldx     #FE_NEXTSECTOR          ; the next level - a tail JMP, never a
        jmp     set_state_field         ;   jsr (overlay.s)
@r6:    rts

; The typewriter, shared by the start screens and the HALL OF FAME sign-up:
; brf_open once a frame (a character more on the first frame of each BRF_CHAR),
; brf_typed per line, brf_adv at the end of the frame.
brf_open:  lda     SCR_T                   ; typing: a character more on the first frame of
        bne     :+                      ;   each BRF_CHAR. It stops at 255, which is
        inc     SCR_BI                  ;   more than any text has: a wrap would
        bne     :+                      ;   type it all again
        dec     SCR_BI
:       lda     SCR_BI                  ; SCR_BE: the characters still to show, from
        sta     SCR_BE                  ;   the line about to be drawn on
        rts

brf_adv:   inc     SCR_T                   ; ...and on to the next frame of it
        lda     SCR_T
        cmp     #BRF_CHAR
        bcc     :+
        stz     SCR_T
:       rts

brf_typed: clc                             ; (T0/T1 the string, Y its length, OS_ARG+0..2
        lda     SCR_BE                  ; characters left to show; none: not even drawn
        beq     @rts                    ;   (C clear: the text is not all there)
        tya
        eor     #$FF
        sec
        adc     SCR_BE                  ; A = left - length, C: this line is shown whole
        php
        bcs     :+
        ldy     SCR_BE                  ; typing is on this line: show that many,
        lda     #0                      ;   and nothing is left for the next
:       sta     SCR_BE
        ora     SCR_T                   ; the newest character is this line's last shown
        bne     :+                      ;   when nothing is left: beep it, on the first
        dey                             ;   frame of its turn
        lda     (T0),y
        iny
        phy
        jsr     brf_beep
        ply
:       lda     #0                      ; the first Y characters, into SC_BUF
        sta     SC_BUF,y
:       dey
        bmi     :+
        lda     (T0),y
        sta     SC_BUF,y
        bra     :-
:       lda     #<SC_BUF
        sta     OS_ARG+3
        lda     #>SC_BUF
        sta     OS_ARG+4
        jsr     API_GPU_VTEXT
        plp
@rts:   rts

; brf_beep - A = a character just typed: its beep on the effects PSG's tone voice 0.
; A letter is a semitone above the one before (BEEP_BASE + c - 'A'), a digit the
; letter of its own number (0 = A, ...); a space, the colon - anything
; below '0' or between '9' and 'A' - is silence. Clobbers A, X, Y.
brf_beep:
        cmp     #'0'
        bcc     @r
        cmp     #'9' + 1
        bcc     @dig
        sbc     #'A'                    ; (C set: it was >= '9' + 1)
        bcc     @r                      ; ':' and the like
        bra     @go
@dig:   sbc     #'0' - 1                ; (C is clear here, so one more is taken: A = n)
@go:    clc
        adc     #BEEP_BASE
        sta     BEEPQ+2
        stz     BEEPQ+0                 ; a tone program of one step
        lda     #BEEP_LEN
        sta     BEEPQ+1
        lda     #BEEP_VOL
        sta     BEEPQ+3
        lda     #$FF
        sta     BEEPQ+4
        lda     #<BEEPQ
        ldx     #>BEEPQ
        ldy     #0
        jmp     API_SFX_PLAY_PTR
@r:     rts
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
@cp:    lda     (T0)                    ; past the end of the text the window
        cmp     #SC_TERM                ;   is blank: it runs ONCE a title (the
        beq     @sp                     ;   user - the demo would cut a second
        inc     T0                      ;   round short), T0 staying on SC_TERM
        bne     @put
        inc     T1
        .byte   $2C                     ; (bit abs: over the space)
@sp:    lda     #' '
@put:   sta     SC_BUF,y
        iny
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
        lda     SC_PTRL
        sta     T0
        lda     SC_PTRH
        sta     T1
        lda     (T0)
        cmp     #SC_TERM
        beq     @nw                     ; at the end it stays there: all blank
        inc     SC_PTRL
        bne     @nw
        inc     SC_PTRH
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
