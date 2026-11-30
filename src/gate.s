; =============================================================================
; gate.s - the exit gate, the mission that opens it, and SECTOR COMPLETED
; =============================================================================
; design_technical.md 3.3 always said a level is left through something that
; OPENS, not by switching the wrap off: the world keeps wrapping, and flying
; into the gate is what ends the sector. This is that something.
;
;   CLOSED     nothing of it exists on the screen, the radar or the edge. Once
;              a frame the mission is checked (gate_check): what it asks is
;              levels.s's LVL_MISN / LVL_MPAR, one of the MS_* below - copied
;              out of the level bank into GTMIS / GTMPR when the sector loads.
;   OPEN       the mission is done: EXIT GATE OPEN on the message bar, and from
;              that frame the gate is drawn where levels.s put it, a triangle marks
;              it on the radar, and while it is off the screen the enemy
;              arrow's own sprite points at it from the edge.
;   ARRIVED    the ship's centre reaches the middle of the X: SC_SECTOR, a
;              whole-frame screen like the intro's (screens.s). It is a
;              PLACEHOLDER - SECTOR COMPLETED on black - for the tunnel flight
;              that will stand between two sectors (open_questions A5, H1). FIRE
;              loads the next sector: the score, the ships and the Saturnium in
;              the hold carry over, everything else is level_begin's
;              (gameover.s).
;
; THE GATE IS AN ENEMY'S SHAPE, NOT AN ENEMY. Its outline is the appearance
; EA_GATE in enemies.s, so it is drawn, edited and ANIMATED with
; tools/enemy_editor.py exactly like a UFO - parts, frames, a playlist, a hold
; - and gate_body below is foe_body's loop without the foe. It never moves: its
; ANGLE is its own spin (GATE_SPIN, 0 = none) minus the camera's heading, which
; is what keeps a thing that is fixed in the world fixed on a turning screen,
; the same composition a spider riding a rock uses.
;
; GATE_DOT picks the primitive, which is still open: 1 = $4C DOT_POLYGON,
; dotted and half-res; 0 = $4E POLYGON16, solid and full-res, like the rocks
; (fixed decision 39). The SIZE does not change with it - the dotted builder
; takes its centre and scale halved - so the X is what the editor shows either
; way, at most +/-127 full-res px from its centre.
;
; FAR AND NEAR. The gate may be anywhere on the torus, and view_xform is only
; safe on a delta whose rotation still fits 16 bits. So a delta past +/-$3FFF
; on either axis is halved first (it keeps its direction, which is all the
; arrow wants of a gate that far away) and then doubled back up after the
; rotation until it is certain to land off the screen at the widest zoom: at
; >= $3C00 units on one axis it is >= 480 px out at 2x, and no edge is that far
; from the ship. A near gate goes through the plain road a UFO takes.
;
; WHERE IT LIVES. The code is CODE6 (FIELDRAM), except sector_frame - a
; screen, not field simulation, so it moved to UICODE/SCREENRAM (overlay.s,
; open_questions.md H1). Its state is under the window behind shield.s's, so
; everything here but sector_frame runs inside cart_frame's win_off bracket -
; do_gate is called from it, gate_load from level_begin, which runs inside it
; too.
; =============================================================================

MS_ROCKS    = 0                 ; LVL_MISN: every rock of classes 0..LVL_MPAR
                                ;   gone (0 = the 192s) - rocks_left's RKLIVE
MS_FOES     = 1                 ; ...every enemy the level placed is dead
MS_BOTH     = 3                 ; ...the rocks AND the enemies: both goals
MS_OPEN     = 2                 ; ...nothing: the gate stands open from the start

GATE_DOT    = 1                 ; 1 = DOT_POLYGON, 0 = POLYGON16 - see the header
GATE_SPIN   = -(65536 / 12) / (EN_GATE_AN * EN_GATE_AHOLD)
                                ; its own turn, 1/256 brad a frame (0 = none;
                                ;   256 is a full turn in 256 frames, ~4.2 s).
                                ;   The spiral's 30 degrees (EA_GATE: each triangle
                                ;   is the next one in turned 30, so the zoom turns it)
                                ;   once more per playlist cycle, so the new outer
                                ;   triangle never lands where the last one did.
                                ;   Negative: the GPU's angle turns against the twist
GATE_IN     = 48 * 16           ; the ship is IN when its centre is within this
                                ;   many world units of the gate's on both axes:
                                ;   48 px at 1:1, the middle of the X
GATE_GR     = 192               ; draw cull margin, full-res px round the screen:
                                ;   the gate's reach, 127 * sqrt(2) at any angle;
                                ;   the base's (base.s) is 154 from its centre
GATE_RX     = RAD_RH - 8        ; the radar mark's reach, position-high-byte units:
                                ;   92 -> 23 cells, and the mark's +/-2 keeps it
                                ;   inside the 25 the box holds
GTR_N       = 9                 ; dots in the radar's triangle

        .assert (2 * GATE_IN) .MOD 256 = 0, error, "gate.s: the arrival test compares the high byte of P + GATE_IN only"
        .assert (GATE_RX >> RAD_SH) + 2 <= RAD_SCR, error, "gate.s: the radar mark would reach outside the radar's box"
        .assert 2 * GATE_RX <= 254, error, "gate.s: d*d = f(2d) needs 2d to index QS"

; --- SECTOR COMPLETED, the placeholder ------------------------------------------
.if DEMO
SEC_LINE    = 22                ; the first of the ending's lines, rows 22/24/26
SEC_LINES   = 3                 ; ...there are three, and PUSH FIRE is the fourth
SEC_PFLINE  = 30                ; PUSH FIRE, a blank row below the last
SEC_PFCOL   = (37 - (sec_s2_end - sec_s2 - 1)) / 2
SEC_MINSAY  = 12                ; frames before SPK_BUSY is believed
SEC_GAP     = 30                ; the breath between two lines, 0.5 s
.else
SEC_LINE    = 24                ; the screen's middle text row
SEC_COL     = (37 - (sec_s1_end - sec_s1 - 1)) / 2
SEC_PFLINE  = 27                ; PUSH FIRE, a blank row below it
SEC_PFCOL   = (37 - (sec_s2_end - sec_s2 - 1)) / 2
SEC_ARM     = 90                ; frames before FIRE counts, ~1.5 s: the shot a
                                ;   player was firing as they flew in cannot
                                ;   skip the screen
.endif

; --- state: under the window, behind shield.s ----------------------------------
GTON        = SHLD_END + 1      ; 0 closed, 1 open
GTXL        = SHLD_END + 2      ; where it stands, world 16-bit
GTXH        = SHLD_END + 3
GTYL        = SHLD_END + 4
GTYH        = SHLD_END + 5
GTAST       = SHLD_END + 6      ; its playlist step, like FOEAST...
GTACD       = SHLD_END + 7      ; ...and the frames left on it, like FOEACD
GTANL       = SHLD_END + 8      ; its own angle, 8.8 brad
GTANH       = SHLD_END + 9
GTFAR       = SHLD_END + 10     ; nonzero: the delta was halved (see the header)
                                ; SHLD_END + 11 is spare
GTDX       = SHLD_END + 12     ; the radar's delta, high bytes, signed
GTDY        = SHLD_END + 13
GTJ         = SHLD_END + 14     ; gate_body: the part...
GTROW       = SHLD_END + 15     ; ...and the frame's first row in EN_PLO/EN_PHI
GTRX        = SHLD_END + 16     ; the radar X's centre, half-res
GTRY        = SHLD_END + 17
GTRB        = SHLD_END + 18     ; ONE DOT_PIXELS: the count, then GTR_N pairs
GBAP        = GTRB + 1 + 2 * GTR_N  ; gb_draw's appearance (EA_*)...
GBST        = GBAP + 1              ; ...the playlist step it shows...
GBAN        = GBAP + 2              ; ...its own angle, brad...
GBSH        = GBAP + 3              ; ...and 1 to halve the scale (the gate's
                                    ;   ...or 2: SOLID - POLYGON16 at full-res, as
                                    ;   the rocks are drawn (freight.s's freighter)
                                    ;   numbers are full-res px), 0 not (the
                                    ;   base's are half-res units)
GBMK        = GBAP + 4              ; ...and which parts to draw, bit j = part j:
                                    ;   $FF for the gate, the base's live segments
GTMIS       = GBMK + 1          ; the sector's mission and its parameter, copied
GTMPR       = GBMK + 2          ;   out of levels.s's bank once, by gate_load:
                                ;   gate_check reads them every frame
GATE_END    = GTMPR + 1
        .assert GATE_END <= SHAPES_AT, error, "gate.s: past the RAM under the window"

        .pushseg
        .segment "CODE6"

; -----------------------------------------------------------------------------
; gate_load - level_begin, after load_foes: the gate closed, where CURLEV says.
; -----------------------------------------------------------------------------
; LOADER CODE (loader.s): run in the window, in the level tables' own bank, so
; LVL_* is read straight and nothing under the window is read back - the
; mission's two bytes come from the table again, not from GTMIS / GTMPR, the
; gate's step from EN_GATE_AHOLD and not EN_AHOLD (SHAPES), and GTON is stored,
; never inc'd.
; -----------------------------------------------------------------------------
        .pushseg
        .segment "LDCODE"
gate_load:
        ldx     CURLEV
        lda     LVL_GTXL,x
        sta     GTXL
        lda     LVL_GTXH,x
        sta     GTXH
        lda     LVL_GTYL,x
        sta     GTYL
        lda     LVL_GTYH,x
        sta     GTYH
        lda     LVL_MPAR,x
        sta     GTMPR
        lda     LVL_MISN,x
        sta     GTMIS
        ldy     #$00                    ; the radar follows the mission: rocks
        cmp     #MS_ROCKS               ;   only when it asks for them (MS_ROCKS,
        beq     :+                      ;   MS_BOTH), and only classes 0..MPAR -
        cmp     #MS_BOTH                ;   see radar.s, RADCL
        bne     @rcl
:       ldy     LVL_MPAR,x
        iny
@rcl:   sty     RADCL
        stz     GTAST
        stz     GTANL
        stz     GTANH
        ldy     #$00                    ; closed...
        cmp     #MS_OPEN                ; ...but MS_OPEN is open from the first
        bne     :+                      ;   frame, quietly - the level's own line
        iny                             ;   is on the bar
:       sty     GTON
        lda     #EN_GATE_AHOLD
        sta     GTACD
        rts
        .popseg

; -----------------------------------------------------------------------------
; gate_open - the mission is done. Also the trainer's door (trainer.s).
; -----------------------------------------------------------------------------
gate_open:
        lda     GTON
        bne     :+
        inc     GTON
        lda     #IM_GATE
        jmp     indicate_msg            ; tail
:       rts

; -----------------------------------------------------------------------------
; gate_check - C SET when this sector's mission is done.
; -----------------------------------------------------------------------------
gate_check:
        lda     GTMIS                   ; the sector's own copy - see gate_load
        beq     @rocks                  ; MS_ROCKS
        cmp     #MS_FOES
        beq     @foes
        cmp     #MS_BOTH
        beq     @both
        sec                             ; MS_OPEN, or a type nothing knows:
        rts                             ;   open rather than a sector with no exit
@rocks: ldy     GTMPR                   ; classes MPAR down to 0, all empty
:       lda     RKLIVE,y
        bne     @no
        dey
        bpl     :-
        sec
        rts
@both:  jsr     @rocks                  ; the rocks first; C clear = not yet, and
        bcs     @foes                   ;   that C comes straight back out
        rts
@foes:  lda     RSVN                    ; one still held back - in the reserve
        ora     GHN                     ;   or a ghost - is one still to kill
        bne     @no
        ldx     NFOE                    ; FOEST 0 is dead or never filled
        beq     @yes
:       dex
        lda     FOEST,x
        bne     @no
        txa
        bne     :-
@yes:   sec
        rts
@no:    clc
        rts

; -----------------------------------------------------------------------------
; do_gate - once a frame, inside the bracket, after cam_arrow.
; -----------------------------------------------------------------------------
do_gate:
        lda     GTON
        bne     @open
        jsr     gate_check
        bcs     :+
        rts                             ; closed, and it stays closed
:       jsr     gate_open

@open:  dec     GTACD                   ; the playlist, as foe_think_all ages a
        bne     @spin                   ;   foe's: a step holds EN_AHOLD frames
        ldy     #EA_GATE
        lda     EN_AHOLD,y
        sta     GTACD
        inc     GTAST
        lda     GTAST
        cmp     EN_AN,y
        bcc     @spin
        stz     GTAST
@spin:  clc
        lda     GTANL
        adc     #<GATE_SPIN
        sta     GTANL
        lda     GTANH
        adc     #>GATE_SPIN
        sta     GTANH

        sec                             ; P = gate - ship, and the wrap is free
        lda     GTXL
        sbc     SHXL
        sta     PXL
        lda     GTXH
        sbc     SHXH
        sta     PXH
        sec
        lda     GTYL
        sbc     SHYL
        sta     PYL
        lda     GTYH
        sbc     SHYH
        sta     PYH

        jsr     gate_arrive
        bcc     :+
        rts                             ; flown in: the screen takes over
:       jsr     gate_radar              ; the radar X, off the high bytes

        stz     GTFAR                   ; |P| past $3FFF on either axis: halve
        lda     PXH                     ;   (see FAR AND NEAR). A high byte in
        clc                             ;   $C0..$3F plus $40 stays positive
        adc     #$40
        bmi     @far
        lda     PYH
        clc
        adc     #$40
        bpl     @xf
@far:   inc     GTFAR
        lda     PXH
        cmp     #$80
        ror     PXH
        ror     PXL
        lda     PYH
        cmp     #$80
        ror     PYH
        ror     PYL
@xf:    jsr     view_xform
        lda     GTFAR
        bne     @norm
        jsr     zoom_fb
        jsr     gate_body               ; near: draw it, if it is on the screen
        bra     @arrow

@norm:  lda     VXH                     ; far: doubled until one axis is past
        bpl     :+                      ;   $3C00 - off every edge at any zoom,
        eor     #$FF                    ;   and still clear of zoom_fb's
:       cmp     #$3C                    ;   rounding add at $7FF8
        bcs     @big
        lda     VYH
        bpl     :+
        eor     #$FF
:       cmp     #$3C
        bcs     @big
        asl     VXL
        rol     VXH
        asl     VYL
        rol     VYH
        bra     @norm
@big:   jsr     zoom_fb

@arrow: jsr     ship_hidden             ; no ship drawn, nothing to point from
        bcs     @ret
        lda     CAMT                    ; an enemy arrow may be up: the two
        beq     :+                      ;   blink in turn, the gate's dark on
        lda     FRAME                   ;   the enemy's lit phase (cam_arrow)
        sec
        sbc     CAMTF
        and     #ARW_BLINK
        beq     @ret
:       jmp     arrow_fb                ; tail - it draws only if FX/FY is off
@ret:   rts                             ;   the screen

; -----------------------------------------------------------------------------
; gate_arrive - C SET when the ship has flown into the gate, and the screen is
; SC_SECTOR from the next frame. |P| < GATE_IN on both axes: P + GATE_IN read
; unsigned is below 2 * GATE_IN, whose low byte is 0.
; -----------------------------------------------------------------------------
gate_arrive:
        lda     SHIPGONE                ; a wreck does not arrive
        ora     GSTATE
        bne     @no
        clc
        lda     PXL
        adc     #<GATE_IN
        lda     PXH
        adc     #>GATE_IN
        cmp     #>(2 * GATE_IN)
        bcs     @no
        clc
        lda     PYL
        adc     #<GATE_IN
        lda     PYH
        adc     #>GATE_IN
        cmp     #>(2 * GATE_IN)
        bcs     @no
        lda     #SE_TELEPORT            ; the ship's own jump, the one shimmer
        jsr     sfx_fire                ;   the game already has for "gone"
        lda     #SC_TUNNEL              ; both builds fly the tunnel (alpha v0.7); the demo's
                                        ;   tunnel ends on SECTOR COMPLETED (tunnel.s @leave)
        sta     SCR_STATE
        stz     SCR_PH
        stz     SCR_T
        sec
        rts
@no:    clc
        rts

; -----------------------------------------------------------------------------
; gate_body - one polygon per part of EA_GATE, at FX/FY, if it is near enough
; the screen to show. foe_body's loop, with the gate's own step and angle.
; -----------------------------------------------------------------------------
gb_off: rts
gate_body:
        lda     #EA_GATE                ; the gate's own: its appearance, its step,
        sta     GBAP                    ;   its spin, and half scale
        lda     GTAST
        sta     GBST
        lda     GTANH
        sta     GBAN
        lda     #$01
        sta     GBSH
        lda     #$FF
        sta     GBMK
gb_draw:                                ; ...and base.s comes in here with its own
        clc                             ; FX + GR read unsigned below
        lda     FXL                     ;   400 + 2GR: on the screen, or near
        adc     #<GATE_GR               ;   enough that an arm reaches onto it
        tax
        lda     FXH
        adc     #>GATE_GR
        cpx     #<(400 + 2 * GATE_GR)
        sbc     #>(400 + 2 * GATE_GR)
        bcs     gb_off
        clc
        lda     FYL
        adc     #<GATE_GR
        tax
        lda     FYH
        adc     #>GATE_GR
        cpx     #<(300 + 2 * GATE_GR)
        sbc     #>(300 + 2 * GATE_GR)
        bcs     gb_off

        ldy     GBAP                    ; the frame's first row, as foe_anim
        lda     EN_ABASE,y
        clc
        adc     GBST
        tax
        lda     EN_ANIM,x
        clc
        adc     EN_RBASE,y
        sta     GTROW
        stz     GTJ
@part:  lsr     GBMK                    ; a part the mask has dropped is not drawn
        bcs     :+
        jmp     @next
:       lda     GTROW
        clc
        adc     GTJ
        tay
        lda     EN_PLO,y
        sta     SHPL
        lda     EN_PHI,y
        sta     SHPH
.if GATE_DOT
        lda     GBSH                    ; GBSH 2: SOLID, full-res - POLYGON16 as
        cmp     #$02                    ;   the rocks are drawn (freight.s)
        beq     @full
        lda     FXH                     ; the centre and the scale halved:
        cmp     #$80                    ;   DOT_POLYGON is half-res, and its
        ror     a                       ;   offsets are half-res px
        sta     PBUF+1
        lda     FXL
        ror     a
        sta     PBUF+0
        lda     FYH
        cmp     #$80
        ror     a
        sta     PBUF+3
        lda     FYL
        ror     a
        sta     PBUF+2
        lda     ZEASH
        ldx     GBSH
        beq     :+
        lsr     a
:       bra     @scl
@full:
.endif
        lda     FXL
        sta     PBUF+0
        lda     FXH
        sta     PBUF+1
        lda     FYL
        sta     PBUF+2
        lda     FYH
        sta     PBUF+3
        lda     ZEASH
@scl:   sta     PBUF+5                  ; SCALE
        lda     GBAN                    ; ANGLE: its own, and the camera's
        sec
        sbc     HEAD
        sta     PBUF+4
        ldy     #$00
        lda     (SHPL),y                ; N, OPEN bit and all
        sta     PBUF+6
        and     #$7F
        asl     a
        tax                             ; 2K bytes of offsets follow it
        ldy     #$01
@cp:    lda     (SHPL),y
        sta     PBUF+6,y
        iny
        dex
        bne     @cp
        lda     #<PBUF
        sta     OS_ARG+0
        lda     #>PBUF
        sta     OS_ARG+1
.if GATE_DOT
        lda     GBSH
        cmp     #$02
        beq     :+
        jsr     API_GPU_DOTPOLYGON
        bra     @next
:
.endif
        jsr     API_GPU_POLYGON16
@next:  inc     GTJ
        ldy     GBAP
        lda     GTJ
        cmp     EN_PN,y
        bcs     :+
        jmp     @part
:       rts

; -----------------------------------------------------------------------------
; gate_radar - a triangle on the radar where the gate is, while it is in reach.
; -----------------------------------------------------------------------------
; radar_plot's own mapping and round test, on the same high bytes, so the gate is
; on the radar exactly as a rock or an enemy is: inside the catchment, steady, and
; outside it not at all. (The catchment is GATE_RX and not RAD_RH: the mark is
; five dots wide and the box holds the last one only for a centre 2 cells in.)
; Its own DOT_PIXELS, ahead of the radar's lists in the command list, and
; nothing while the instrument is down.
; -----------------------------------------------------------------------------
gate_radar:
        lda     GTXH
        ldy     GTYH
        jsr     gr_pos
        bcc     :+
        rts
:       lda     #GTR_N                  ; the mark: GTR_N dots round its centre
        ldx     #GTR_N - 1
; gr_mark - A = N dots, X = the last of them in GX_DX/GX_DY: that mark on the
; radar at GTRX/GTRY, one DOT_PIXELS. The gate's triangle, and the 2x2 square
; (GSQ_X) the freighter's and the field's tower's marks are.
gr_mark:
        sta     GTRB
        asl     a
        tay                             ; the last dot's y byte
@pt:    lda     GTRY
        clc
        adc     GX_DY,x
        sta     GTRB,y
        dey
        lda     GTRX
        clc
        adc     GX_DX,x
        sta     GTRB,y
        dex
        dey
        bne     @pt
        lda     #<GTRB
        sta     OS_ARG+0
        lda     #>GTRB
        sta     OS_ARG+1
        jmp     API_GPU_DOTPIXELS       ; tail

; -----------------------------------------------------------------------------
; gr_pos - A / Y = a world position's high bytes -> GTRX/GTRY, where it is on
; the radar. Carry CLEAR: draw it. Carry SET: the instrument is down, or it is
; out of reach (radar_plot's round test, against GATE_RX) and is not on the radar
; at all. The gate's mark and the base's (base.s) both go through here.
; -----------------------------------------------------------------------------
gr_pos:
        ldx     RADDOWN
        beq     :+
        sec
        rts
:       sec
        sbc     SHXH
        jsr     @fix
        sta     GTDX
        tya
        sec
        sbc     SHYH
        jsr     @fix
        sta     GTDY

        lda     GTDX                    ; dx^2 + dy^2 against GATE_RX^2, off
        jsr     @sq                     ;   the quarter-square table
        sta     GTRX                    ;   (GTRX/GTRY as the sum's scratch)
        sty     GTRY
        lda     GTDY
        jsr     @sq
        clc
        adc     GTRX
        sta     GTRX
        tya
        adc     GTRY
        cmp     #>(GATE_RX * GATE_RX)
        bcc     @in
        bne     @out
        lda     GTRX
        cmp     #<(GATE_RX * GATE_RX)
        bcc     @in
        beq     @in                     ; the rim is inside
@out:   sec
        rts

@in:    ldx     GTDX                    ; the rotation - radar_plot's, line for
        ldy     GTDY                    ;   line
        clc
        lda     ROTC_F,x
        adc     ROTS_F,y
        lda     ROTC_I,x
        adc     ROTS_I,y
        clc
        adc     #RAD_ROUND
        .repeat RAD_SH
        cmp     #$80
        ror     a
        .endrepeat
        sta     GTRY
        sec
        lda     ROTC_F,y
        sbc     ROTS_F,x
        lda     ROTC_I,y
        sbc     ROTS_I,x
        clc
        adc     #RAD_ROUND
        .repeat RAD_SH
        cmp     #$80
        ror     a
        .endrepeat
        clc
        adc     #RADCX
        sta     GTRX
        sec
        lda     #RADCY
        sbc     GTRY
        sta     GTRY

        clc
        rts

; A = a signed high-byte delta; -128 has no magnitude in a byte, so it is -127.
@fix:   cmp     #$80
        bne     :+
        inc     a
:       rts

; A = a signed byte d: A/Y = d*d, low/high, as f(2|d|).
@sq:    bpl     :+
        eor     #$FF
        inc     a
:       asl     a
        tax
        lda     QSL,x
        ldy     QSH,x
        rts

; The mark: a small SOLID triangle, apex UP the player's screen and never
; turned - rows of 1, 3 and 5 half-res dots, the middle row on the gate's own
; point. Written in FRAMEBUFFER axes like everything the GPU is handed (TATE:
; fb x runs down the screen, fb y to the left), so the apex is -1 on fb x.
; ...and behind it, GSQ_N more: a 2x2 square, the freighter's and the tower's.
GX_DX:  .byte   <-1, 0, 0, 0, 1, 1, 1, 1, 1
        .byte   <-1, <-1, 0, 0
GX_DY:  .byte   0, 1, 0, <-1, 2, 1, 0, <-1, <-2
        .byte   <-1, 0, <-1, 0
GSQ_N       = 4
GSQ_X       = GTR_N + GSQ_N - 1     ; gr_mark's X for the square
        .assert GX_DY - GX_DX = GTR_N + GSQ_N, error, "gate.s: GTR_N no longer counts the mark's dots"
        .assert GSQ_N <= GTR_N, error, "gate.s: GTRB holds GTR_N dots"

        .segment "MSGDATA"          ; was CODE6 - see hud_game.s's
                                    ;   msg_open/msg_close
IM_GATE_S:  .byte   "EXIT GATE OPEN", 0
        .segment "UICODE"               ; SCREEN, not FIELD (overlay.s,
                                        ;   open_questions.md H1): SC_SECTOR is
                                        ;   a screen like the title, not field
                                        ;   simulation, and scr_frame (also
                                        ;   UICODE) dispatches to it directly -
                                        ;   it used to be CODE6, which meant
                                        ;   SCREEN and FIELD had to be resident
                                        ;   together for as long as SECTOR
                                        ;   COMPLETED was up

; -----------------------------------------------------------------------------
; sector_frame - the whole frame while SCR_STATE is SC_SECTOR (screens.s).
; -----------------------------------------------------------------------------
; The intro's opening, and then text on the IMAGE, reissued every frame: black,
; SECTOR COMPLETED, and after SEC_ARM frames a blinking PUSH FIRE that loads
; the next sector. THIS SCREEN IS THE SEAM THE TUNNEL GOES INTO: when the
; flight between sectors exists, it is this state's frame, and FIRE here
; becomes the tunnel's end.
; -----------------------------------------------------------------------------
.if DEMO
sector_frame:
        lda     SCR_PH
        bne     @p1
        lda     #VR_BLIND_ON            ; step 0: dark, and the field, the radar
        jsr     API_GPU_VREG            ;   ring and the HUD off the background
        jsr     API_GPU_CLEARBG
        jmp     @next
@p1:    cmp     #1                      ; step 1: the clear's replay lands
        bne     @p2
        lda     SCR_T                   ; the first frame here asks again: coming out
        bne     :+                      ;   of the tunnel the engine's reload ran long, and a
        lda     #VR_BLIND_ON            ;   late frame is dropped by the GPU, clear and all
        jsr     API_GPU_VREG            ;   (the cockpit stayed on the background)
        jsr     API_GPU_CLEARBG
:       inc     SCR_T
        lda     SCR_T
        cmp     #SETTLE
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        stz     SC_PTRL                 ; no line shown yet...
        stz     SC_PTRH                 ; ...and no frames counted
        jmp     @next

; Step 2, the ending of the demo. SC_PTRL = the lines now on the screen, SC_PTRH
; = frames counted in the current phase, SCR_T = the phase:
;   0 start the next line's voice and count it as shown   (n < SEC_LINES)
;   1 that line is being spoken: wait for SPK_BUSY to clear
;   2 a short breath before the next line
;   3 all of it has been said: PUSH FIRE, the idle clock, and FIRE listens
@p2:    jsr     @lines                  ; the lines up so far, every frame
        lda     SCR_T
        beq     @start
        cmp     #1
        beq     @speak
        cmp     #2
        beq     @breath
        jmp     @armed

@start: jsr     end_say                 ; the voice and the words start together
        inc     SC_PTRL
        stz     SC_PTRH
        lda     #1
        sta     SCR_T
        rts

@speak: lda     SC_PTRH                 ; SPK_BUSY is not trusted until the voice
        cmp     #SEC_MINSAY             ;   has had a few frames to start
        bcs     :+
        inc     SC_PTRH
        rts
:       lda     SPK_BUSY
        bne     @ret
        stz     SC_PTRH
        lda     #2
        sta     SCR_T
@ret:   rts

@breath: inc    SC_PTRH
        lda     SC_PTRH
        cmp     #SEC_GAP
        bcc     @ret
        stz     SC_PTRH
        lda     SC_PTRL
        cmp     #SEC_LINES
        bcs     @done
        stz     SCR_T                   ; the next line
        rts
@done:  lda     #3                      ; all said: the idle clock starts
        sta     SCR_T
        lda     #<IDLE_FRAMES
        sta     PF_WAITL
        lda     #>IDLE_FRAMES
        sta     PF_WAITH
        rts

@armed: lda     FRAME                   ; PUSH FIRE, 32 frames lit, 32 dark
        and     #$20
        bne     @fire
        lda     #SEC_PFCOL
        ldx     #SEC_PFLINE
        ldy     #SEC_LINES
        jsr     @text
@fire:  ldx     JOYPORT
        lda     JOY1_PRESS,x
        and     #JOY_FIRE
        beq     @idle
        lda     JOY1_PRESS,x            ; consume the edge, or the press that
        and     #<~JOY_FIRE             ;   ends the screen also fires the gun
        sta     JOY1_PRESS,x
        bra     @intro
@idle:  lda     PF_WAITL                ; no FIRE: 10 s, then the title anyway
        bne     :+
        dec     PF_WAITH
:       dec     PF_WAITL
        lda     PF_WAITL
        ora     PF_WAITH
        bne     @ret
@intro: lda     #SC_INTRO               ; the demo loops: intro_frame runs its
        sta     SCR_STATE               ;   dark-and-clear steps (screens.s), and
        stz     SCR_PH                  ;   with SCR_SKIP set goes on to the
        stz     SCR_T                   ;   title, not the logo - the intro is
        lda     #1                      ;   power-on's only
        sta     SCR_SKIP
        rts

@next:  inc     SCR_PH
        stz     SCR_T
        rts

; The lines shown so far, SC_PTRL of them, rows SEC_LINE + 2 * i.
@lines: ldy     #0
:       cpy     SC_PTRL
        bcs     @lr
        phy
        lda     end_col,y
        pha
        tya
        asl     a
        clc
        adc     #SEC_LINE
        tax
        pla
        jsr     @text                   ; (Y = which string, as it is)
        ply
        iny
        bra     :-
@lr:    rts

; A = cell, X = line, Y = which string.
@text:  sta     OS_ARG+0
        stx     OS_ARG+1
        stz     OS_ARG+2
        lda     end_lo,y
        sta     OS_ARG+3
        lda     end_hi,y
        sta     OS_ARG+4
        jmp     API_GPU_VTEXT

; end_say - the voice for line SC_PTRL, out of the message bank (speech.s).
end_say:
        jsr     msg_open
        ldx     SC_PTRL
        lda     SPK_END_LO,x            ; read INSIDE the bracket, as spk_speak does
        sta     OS_ARG+4
        lda     SPK_END_HI,x
        sta     OS_ARG+5
        lda     #VOICE_CHIP
        sta     OS_ARG+0
        lda     #VOICE_TEMPO
        sta     OS_ARG+1
        lda     #VOICE_VOL
        sta     OS_ARG+2
        lda     #VOICE_SCALE
        sta     OS_ARG+3
        jsr     API_SPK_SAY             ; it copies the string out of the window
        jmp     msg_close

; The text MUST be what tools/mkspeech.py ENDING says. Three lines, centred; the
; pointer tables are indexed by line, and the push-fire string is the fourth.
end_lo:     .byte   <end_s0, <end_s1, <end_s2, <sec_s2
end_hi:     .byte   >end_s0, >end_s1, >end_s2, >sec_s2
end_col:    .byte   (37 - (end_s1 - end_s0 - 1)) / 2
            .byte   (37 - (end_s2 - end_s1 - 1)) / 2
            .byte   (37 - (end_s2_end - end_s2 - 1)) / 2

end_s0:     .byte   "SECTOR CLEARED", 0
end_s1:     .byte   "THANK YOU FOR PLAYING", 0
end_s2:     .byte   "ESCAPE FROM SATURN ALPHA", 0
end_s2_end:
sec_s2:     .byte   "PUSH FIRE", 0
sec_s2_end:
        .assert SEC_LINES = 3 && SPK_END_N = SEC_LINES, error, "gate.s: the ending's text and tools/mkspeech.py's ENDING disagree on the number of lines"
.else
sector_frame:
        lda     SCR_PH
        bne     @p1
        lda     #VR_BLIND_ON            ; step 0: dark, and the field, the radar
        jsr     API_GPU_VREG            ;   ring and the HUD off the background
        jsr     API_GPU_CLEARBG
        bra     @next
@p1:    cmp     #1                      ; step 1: the clear's replay lands
        bne     @p2
        inc     SCR_T
        lda     SCR_T
        cmp     #SETTLE
        bcc     @ret
        lda     #VR_BLIND_OFF
        jsr     API_GPU_VREG
        bra     @next

@p2:    lda     #SEC_COL                ; step 2: the words, every frame
        ldx     #SEC_LINE
        ldy     #$00
        jsr     @text
        lda     SCR_T
        cmp     #SEC_ARM
        bcs     @armed
        inc     SCR_T
        rts
@armed: lda     FRAME                   ; PUSH FIRE, 32 frames lit, 32 dark
        and     #$20
        bne     @fire
        lda     #SEC_PFCOL
        ldx     #SEC_PFLINE
        ldy     #$01
        jsr     @text
@fire:  ldx     JOYPORT
        lda     JOY1_PRESS,x
        and     #JOY_FIRE
        beq     @ret
        lda     JOY1_PRESS,x            ; consume the edge, or the press that
        and     #<~JOY_FIRE             ;   ends the screen also fires the gun
        sta     JOY1_PRESS,x            ;   on the next sector's first frame
        ldx     CURLEV                  ; the next sector - and after 5-3 round
        inx                             ;   to 1-1, the campaign's first
        cpx     #NLEVELS                ;   (levels.s LV_FIRST)
        bcc     :+
        ldx     #LV_FIRST
:       stx     CURLEV
        ldx     #FE_NEXTSECTOR          ; NOT jsr level_begin here: this frame
        jmp     set_state_field         ;   is still UICODE, about to be
                                        ;   overwritten by set_state_field's own
                                        ;   cart_load - a tail JMP, never a jsr
                                        ;   (overlay.s has the full account).
                                        ;   It sets SCR_STATE, loads CODE5/
                                        ;   CODE6, clears BGDONE and runs
                                        ;   level_begin, then rts's to
                                        ;   cart_frame on our behalf
@ret:   rts

@next:  inc     SCR_PH
        stz     SCR_T
        rts

; A = cell, X = line, Y = which string.
@text:  sta     OS_ARG+0
        stx     OS_ARG+1
        stz     OS_ARG+2
        lda     sec_lo,y
        sta     OS_ARG+3
        lda     sec_hi,y
        sta     OS_ARG+4
        jmp     API_GPU_VTEXT

sec_lo:     .byte   <sec_s1, <sec_s2
sec_hi:     .byte   >sec_s1, >sec_s2

sec_s1:     .byte   "SECTOR COMPLETED", 0
sec_s1_end:
sec_s2:     .byte   "PUSH FIRE", 0
sec_s2_end:
.endif

        .popseg
