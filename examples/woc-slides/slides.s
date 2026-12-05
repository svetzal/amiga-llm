; slides.s: the World of Commodore slideshow about the expressive piano
; (EXP-004 on the A500, EXP-006 on the A3500). 640x400 interlaced, 4
; bitplanes (16 colours), text laid out and drawn by the CPU from 2-bit
; glyph sets and a slide text file. Started from retro-explorer-amiga's
; hires-slideshow lab.
;
; Runs from the Shell or from its Workbench icon. A left click shows the
; next slide; a right click fades out and returns to Workbench.
;
; Sources (Hardware Reference Manual, ADCD 2.1 web edition, read 2026-12-04):
; node0069 HIRES bit 15, LACE bit 2, hires allows 4 planes; node0068 BPU;
; node0072 hires DDFSTRT $3C / DDFSTOP $D4; node0071 NTSC DIWSTRT $2C81,
; DIWSTOP $F4C1; node0074 interlace modulo; node005C one copper list per
; field; node0045 VPOSR bit 15 LOF; node014A CIA-A PA6 = port 0 fire (left
; mouse button), active low.
;
; Screen layout: interleaved planes. Row r, plane p starts at
; screen + r*320 + p*80. A field shows every second row, so the modulo is
; 3*80 (other planes) + 320 (other field's row) = 560.
; Colour index = family*4 + level: planes 0-1 hold the anti-aliasing level,
; planes 2-3 hold the ink family.

CUSTOM   equ $dff000
VPOSR    equ $004
DMACON   equ $096
COP1LCH  equ $080
COP1LCL  equ $082
COPJMP1  equ $088
DIWSTRT  equ $08e
DIWSTOP  equ $090
DDFSTRT  equ $092
DDFSTOP  equ $094
BPL1PTH  equ $0e0
BPLCON0  equ $100
BPLCON1  equ $102
BPLCON2  equ $104
BPL1MOD  equ $108
BPL2MOD  equ $10a
COLOR00  equ $180
COLOR04  equ $188
POTGOR   equ $016
DMACONR  equ $002
CIAAPRA  equ $bfe001

Forbid      equ -132
Permit      equ -138
FindTask    equ -294
GetMsg      equ -372
ReplyMsg    equ -378
WaitPort    equ -384
CloseLibrary equ -414
OpenLibrary equ -552
LoadView    equ -222          ; graphics.library
WaitTOF     equ -270          ; graphics.library

; NDU 3.1 dos/dosextens.i and graphics/gfxbase.i: TC_SIZE 92, MP_SIZE 34,
; LIB_SIZE 34.
pr_MsgPort  equ 92
pr_CLI      equ 172
gb_ActiView equ 34
gb_copinit  equ 38

ROW      equ 320              ; bytes per screen row, all four planes
PLANEW   equ 80               ; bytes per plane row (640 pixels)
HEIGHT   equ 400
SCREENSZ equ ROW*HEIGHT
BANDS    equ 25               ; copper gradient bands, 8 field lines each
HOLD     equ 1200             ; frames a slide stays (NTSC fields: 20 s)

KEYY     equ 350              ; keyboard footer
KEYH     equ 42

LINECOL  equ 7                ; gold, under the title

        section code,CODE
start:
        move.l  sp,entry_sp
        move.l  4.w,a6
        sub.l   a1,a1
        jsr     FindTask(a6)
        move.l  d0,a4
        tst.l   pr_CLI(a4)
        bne.s   .shell
        lea     pr_MsgPort(a4),a0     ; from Workbench: take its startup message
        jsr     WaitPort(a6)
        lea     pr_MsgPort(a4),a0
        jsr     GetMsg(a6)
        move.l  d0,wb_msg
.shell: lea     gfx_name,a1
        moveq   #0,d0
        jsr     OpenLibrary(a6)
        move.l  d0,gfx_base
        move.l  d0,a6
        move.l  gb_ActiView(a6),old_view
        sub.l   a1,a1
        jsr     LoadView(a6)          ; no system view: graphics stops loading copper lists
        jsr     WaitTOF(a6)
        jsr     WaitTOF(a6)
        move.l  4.w,a6
        jsr     Forbid(a6)
        lea     CUSTOM,a5
        move.w  DMACONR(a5),old_dma
        move.w  #$0020,DMACON(a5)     ; no sprites
        move.w  #$8380,DMACON(a5)     ; DMA, bitplanes and copper on

        bsr     parse_slides
        bsr     build_lists
        moveq   #0,d0
        bsr     set_fade              ; start black
        bsr     wait_frame

        moveq   #0,d7                 ; d7 = current slide
.slide:
        move.w  d7,d0
        bsr     render_slide
        moveq   #1,d6
.in:    move.w  d6,d0
        bsr     set_fade
        bsr     wait_frame
        addq.w  #1,d6
        cmp.w   #16,d6
        bne.s   .in
        move.w  #HOLD-1,d6
.hold:  bsr     wait_frame
        btst    #10,POTGOR(a5)        ; right button (port 0 pin 9), 0 while pressed
        beq.s   quit
        bsr     mouse_click
        bne.s   .out
        dbra    d6,.hold
.out:   moveq   #14,d6
.fo:    move.w  d6,d0
        bsr     set_fade
        bsr     wait_frame
        dbra    d6,.fo
        addq.w  #1,d7
        cmp.w   nslides,d7
        blo.s   .slide
        moveq   #0,d7
        bra.s   .slide

; ---------------------------------------------------------------------------
; quit: fade out, give the display back to the system, and end. The
; Workbench message is replied under Forbid, so Workbench cannot unload this
; program before it has returned.
quit:   moveq   #14,d6
.fo:    move.w  d6,d0
        bsr     set_fade
        bsr     wait_frame
        dbra    d6,.fo
        move.l  gfx_base,a6
        move.l  gb_copinit(a6),COP1LCH(a5)
        move.w  d0,COPJMP1(a5)
        move.w  old_dma,d0
        or.w    #$8000,d0
        move.w  d0,DMACON(a5)
        move.l  4.w,a6
        jsr     Permit(a6)
        move.l  gfx_base,a6
        move.l  old_view,a1
        jsr     LoadView(a6)
        jsr     WaitTOF(a6)
        jsr     WaitTOF(a6)
        move.l  a6,a1
        move.l  4.w,a6
        jsr     CloseLibrary(a6)
        move.l  wb_msg,d0
        beq.s   .end
        jsr     Forbid(a6)
        move.l  d0,a1
        jsr     ReplyMsg(a6)
.end:   move.l  entry_sp,sp
        moveq   #0,d0
        rts

; ---------------------------------------------------------------------------
; mouse_click: Z clear when the left button went down since the last call.
mouse_click:
        btst    #6,CIAAPRA            ; PA6 is 0 while pressed
        seq     d0
        move.b  mouse_prev,d1
        move.b  d0,mouse_prev
        not.b   d1
        and.b   d1,d0                 ; pressed now and not before
        rts

; ---------------------------------------------------------------------------
; wait_frame: wait for line 2 of a new field, copy the faded colours into
; both lists, then restart the copper on the list for this field.
wait_frame:
        movem.l d0-d2/a0-a2,-(sp)
.w:     move.l  VPOSR(a5),d0          ; wait for line $F8 or later: below the picture
        and.l   #$1ff00,d0
        cmp.l   #$0f800,d0
        blo.s   .w
        lea     cur_pal,a0
        lea     list_a+PALOFF+2,a1
        lea     list_b+PALOFF+2,a2
        moveq   #15,d1
.p:     move.w  (a0),(a1)
        move.w  (a0)+,(a2)
        addq.l  #4,a1
        addq.l  #4,a2
        dbra    d1,.p
        lea     cur_grad+2,a0
        lea     list_a+GRADOFF+6,a1
        lea     list_b+GRADOFF+6,a2
        moveq   #BANDS-2,d1
.g:     move.w  (a0),(a1)
        move.w  (a0),4(a1)
        move.w  (a0),(a2)
        move.w  (a0)+,4(a2)
        lea     12(a1),a1
        lea     12(a2),a2
        dbra    d1,.g
.top:   move.l  VPOSR(a5),d0          ; then for lines 0-$1F of the next field
        and.l   #$1ff00,d0
        cmp.l   #$02000,d0
        bhs.s   .top
        btst    #0,VPOSR+1(a5)        ; V8 again: the long read takes VPOSR and
        bne.s   .top                  ; VHPOSR one after the other, and line $FF
                                      ; to $100 between them reads as line 0
        lea     list_a,a0
        tst.w   VPOSR(a5)             ; LOF in bit 15
        bmi.s   .set
        lea     list_b,a0
.set:   move.l  a0,COP1LCH(a5)
        move.w  d0,COPJMP1(a5)
        movem.l (sp)+,d0-d2/a0-a2
        rts

; ---------------------------------------------------------------------------
; set_fade: d0 = 0..15. Scales each 4-bit component by d0/15 into cur_pal
; and cur_grad.
set_fade:
        movem.l d0-d5/a0-a1,-(sp)
        move.w  d0,d5
        lea     base_pal,a0
        lea     cur_pal,a1
        moveq   #16-1,d4
.p:     move.w  (a0)+,d0
        bsr.s   scale
        move.w  d0,(a1)+
        dbra    d4,.p
        lea     base_grad,a0
        lea     cur_grad,a1
        moveq   #BANDS-1,d4
.g:     move.w  (a0)+,d0
        bsr.s   scale
        move.w  d0,(a1)+
        dbra    d4,.g
        move.w  cur_grad,cur_pal      ; colour 0 and 4 start the gradient
        move.w  cur_grad,cur_pal+8
        movem.l (sp)+,d0-d5/a0-a1
        rts
scale:  ; d0 = $0RGB, d5 = level 0..15 -> d0 scaled
        moveq   #0,d1
        moveq   #2,d2
.c:     move.w  d0,d3
        and.w   #$f,d3
        mulu    d5,d3
        divu    #15,d3
        ror.w   #4,d1
        or.w    d3,d1
        lsr.w   #4,d0
        dbra    d2,.c
        ror.w   #8,d1                 ; $GB0R -> $0RGB
        move.w  d1,d0
        rts

; ---------------------------------------------------------------------------
; build_lists: write both copper lists. List A shows even rows, list B the
; odd rows (one screen row later). Each list sets everything before line $2C.
PALOFF  equ 17*4              ; offset of the COLOR00 move
GRADOFF equ PALOFF+16*4       ; first gradient band
build_lists:
        lea     list_a,a0
        move.l  #screen,d0
        bsr.s   build_one
        lea     list_b,a0
        move.l  #screen+ROW,d0
build_one:
        move.l  #$008e2c81,(a0)+      ; DIWSTRT
        move.l  #$0090f4c1,(a0)+      ; DIWSTOP
        move.l  #$0092003c,(a0)+      ; DDFSTRT hires
        move.l  #$009400d4,(a0)+      ; DDFSTOP hires
        move.l  #$0100c204,(a0)+      ; BPLCON0: HIRES, 4 planes, COLOR, LACE
        move.l  #$01020000,(a0)+      ; BPLCON1
        move.l  #$01040000,(a0)+      ; BPLCON2
        move.l  #$01080000+3*PLANEW+ROW,(a0)+ ; BPL1MOD 560
        move.l  #$010a0000+3*PLANEW+ROW,(a0)+ ; BPL2MOD 560
        move.w  #BPL1PTH,d1
        moveq   #3,d2
.pt:    move.w  d1,(a0)+
        swap    d0
        move.w  d0,(a0)+
        addq.w  #2,d1
        move.w  d1,(a0)+
        swap    d0
        move.w  d0,(a0)+
        addq.w  #2,d1
        add.l   #PLANEW,d0
        dbra    d2,.pt
        move.w  #COLOR00,d1
        moveq   #15,d2
.c:     move.w  d1,(a0)+
        clr.w   (a0)+
        addq.w  #2,d1
        dbra    d2,.c
        move.w  #$2c+8,d1
        moveq   #BANDS-2,d2
.b:     move.w  d1,d0
        lsl.w   #8,d0
        or.w    #$07,d0
        move.w  d0,(a0)+
        move.w  #$fffe,(a0)+
        move.l  #COLOR00<<16,(a0)+
        move.l  #COLOR04<<16,(a0)+
        addq.w  #8,d1
        dbra    d2,.b
        move.l  #$fffffffe,(a0)+
        rts

; ---------------------------------------------------------------------------
; parse_slides: record the start of each "# " line.
parse_slides:
        lea     slides,a0
        lea     slide_tab,a1
        moveq   #0,d0
.line:  tst.b   (a0)
        beq.s   .end
        cmp.b   #'#',(a0)
        bne.s   .skip
        move.l  a0,(a1)+
        addq.w  #1,d0
.skip:  move.b  (a0)+,d1
        beq.s   .end2
        cmp.b   #10,d1
        bne.s   .skip
        bra.s   .line
.end2:  subq.l  #1,a0
.end:   move.w  d0,nslides
        rts

next_line: ; a0 -> start of the next line (or the terminating 0)
.s:     move.b  (a0)+,d0
        beq.s   .z
        cmp.b   #10,d0
        bne.s   .s
        rts
.z:     subq.l  #1,a0
        rts

; ---------------------------------------------------------------------------
; render_slide: d0 = slide index. The screen is black while this runs.
render_slide:
        movem.l d0-d7/a0-a4,-(sp)
        move.w  d0,d7
        bsr     clear_screen
        lea     slide_tab,a0
        move.w  d7,d0
        lsl.w   #2,d0
        move.l  (a0,d0.w),a4          ; a4 = "# title"
        lea     2(a4),a0
        lea     font_title,a2
        moveq   #32,d0
        moveq   #18,d1
        moveq   #1,d2                 ; gold
        bsr     draw_text
        move.w  #32,d0
        move.w  #64,d1
        move.w  #576,d2
        moveq   #3,d3
        moveq   #LINECOL,d4
        bsr     fill_rect
        bsr     draw_counter
        move.l  a4,a0
        bsr     next_line
        move.w  #82,d6                ; d6 = y
.ln:    move.b  (a0),d0
        beq     .done
        cmp.b   #'#',d0
        beq     .done
        cmp.b   #10,d0
        bne.s   .nb
        addq.l  #1,a0
        bra.s   .ln
.nb:    cmp.b   #'*',d0
        bne.s   .nbul
        movem.l a0,-(sp)
        moveq   #38,d0
        move.w  d6,d1
        add.w   #11,d1
        moveq   #7,d2
        moveq   #7,d3
        moveq   #7,d4
        bsr     fill_rect
        move.l  (sp),a0
        addq.l  #2,a0
        lea     font_body,a2
        moveq   #56,d0
        move.w  d6,d1
        moveq   #0,d2
        bsr     draw_text
        movem.l (sp)+,a0
        add.w   #32,d6
        bra.s   .nl
.nbul:  cmp.b   #'!',d0
        bne.s   .plain
        addq.w  #6,d6
        movem.l a0,-(sp)
        moveq   #32,d0
        move.w  d6,d1
        move.w  #576,d2
        moveq   #46,d3
        moveq   #8,d4
        bsr     fill_rect
        move.l  (sp),a0
        addq.l  #2,a0
        lea     font_big,a2
        bsr     measure_text
        lsr.w   #1,d0
        neg.w   d0
        add.w   #320,d0
        move.w  d6,d1
        addq.w  #6,d1
        moveq   #2,d2
        move.l  (sp),a0
        addq.l  #2,a0
        bsr     draw_text
        movem.l (sp)+,a0
        add.w   #58,d6
        bra.s   .nl
.plain: movem.l a0,-(sp)
        lea     font_body,a2
        moveq   #32,d0
        move.w  d6,d1
        moveq   #0,d2
        bsr     draw_text
        movem.l (sp)+,a0
        add.w   #32,d6
.nl:    bsr     next_line
        bra     .ln
.done:  move.w  d7,d0
        bsr     draw_keyboard
        movem.l (sp)+,d0-d7/a0-a4
        rts

; draw_counter: "n / N" right-aligned at x 608 in the small font. d7 = slide.
draw_counter:
        lea     numbuf,a0
        move.w  d7,d0
        addq.w  #1,d0
        bsr.s   put_num
        move.b  #' ',(a0)+
        move.b  #'/',(a0)+
        move.b  #' ',(a0)+
        move.w  nslides,d0
        bsr.s   put_num
        clr.b   (a0)
        lea     numbuf,a0
        lea     font_small,a2
        bsr     measure_text
        neg.w   d0
        add.w   #608,d0
        moveq   #36,d1
        moveq   #0,d2
        lea     numbuf,a0
        bra     draw_text
put_num: ; d0 = 0..99 -> one or two digits at (a0)+
        ext.l   d0
        divu    #10,d0
        tst.w   d0
        beq.s   .one
        add.b   #'0',d0
        move.b  d0,(a0)+
.one:   swap    d0
        add.b   #'0',d0
        move.b  d0,(a0)+
        rts

; draw_keyboard: an 88-key keyboard (52 white keys, 12 pixels each), with
; one white key in gold to show progress through the slides. d0 = slide.
draw_keyboard:
        movem.l d0-d7,-(sp)
        mulu    #51,d0
        move.w  nslides,d1
        subq.w  #1,d1
        divu    d1,d0
        move.w  d0,d7                 ; d7 = gold key
        moveq   #8,d0
        move.w  #KEYY,d1
        move.w  #624,d2
        moveq   #KEYH,d3
        moveq   #12,d4                ; ivory
        bsr     fill_rect
        move.w  d7,d0
        mulu    #12,d0
        add.w   #9,d0
        move.w  #KEYY,d1
        moveq   #11,d2
        moveq   #KEYH,d3
        moveq   #7,d4                 ; gold
        bsr     fill_rect
        moveq   #1,d5
.gap:   move.w  d5,d0
        mulu    #12,d0
        addq.w  #8,d0
        move.w  #KEYY,d1
        moveq   #1,d2
        moveq   #KEYH,d3
        moveq   #14,d4
        bsr     fill_rect
        addq.w  #1,d5
        cmp.w   #52,d5
        bne.s   .gap
        moveq   #0,d5                 ; white key index, 0 = A0
        moveq   #0,d6                 ; letter 0..6 = A..G
.blk:   cmp.w   #1,d6                 ; no black key after B or E
        beq.s   .nk
        cmp.w   #4,d6
        beq.s   .nk
        move.w  d5,d0
        addq.w  #1,d0
        mulu    #12,d0
        addq.w  #4,d0                 ; 8 + 12*(i+1) - 4
        move.w  #KEYY,d1
        moveq   #8,d2
        moveq   #26,d3
        moveq   #15,d4
        bsr     fill_rect
.nk:    addq.w  #1,d6
        cmp.w   #7,d6
        bne.s   .n7
        moveq   #0,d6
.n7:    addq.w  #1,d5
        cmp.w   #51,d5
        bne.s   .blk
        movem.l (sp)+,d0-d7
        rts

; ---------------------------------------------------------------------------
clear_screen:
        movem.l d0-d7/a0-a3,-(sp)
        lea     screen+SCREENSZ,a0
        moveq   #0,d0
        moveq   #0,d1
        moveq   #0,d2
        moveq   #0,d3
        moveq   #0,d4
        moveq   #0,d5
        moveq   #0,d6
        move.l  d0,a1
        move.l  d0,a2
        move.l  d0,a3
        move.w  #SCREENSZ/40-1,d7     ; 10 longs a pass
.c:     movem.l d0-d6/a1-a3,-(a0)
        dbra    d7,.c
        movem.l (sp)+,d0-d7/a0-a3
        rts

; fill_rect: d0 x, d1 y, d2 width, d3 height, d4 colour index (0-15).
fill_rect:
        movem.l d0-d7/a0-a2,-(sp)
        move.w  d0,d5
        add.w   d2,d5
        subq.w  #1,d5                 ; d5 = last x
        mulu    #ROW,d1
        lea     screen,a0
        add.l   d1,a0
        move.w  d0,d1
        lsr.w   #4,d1
        add.w   d1,d1
        add.w   d1,a0                 ; a0 = first word of row y, plane 0
        moveq   #-1,d6
        and.w   #15,d0
        lsr.w   d0,d6                 ; d6.w = first-word mask
        move.w  d5,d0
        and.w   #15,d0
        moveq   #15,d7
        sub.w   d0,d7
        moveq   #-1,d0
        lsl.w   d7,d0
        move.w  d0,d7                 ; d7.w = last-word mask
        lsr.w   #4,d5
        add.w   d5,d5
        sub.w   d1,d5
        lsr.w   #1,d5                 ; d5 = words - 1
        subq.w  #1,d3
.row:   move.l  a0,a1
        moveq   #0,d2                 ; plane
.pl:    move.l  a1,a2
        btst    d2,d4
        sne     d1                    ; d1.b = $ff when the bit is set
        move.w  d5,d0
        bne.s   .multi
        move.w  d6,d0
        and.w   d7,d0
        bsr.s   .apply
        bra.s   .np
.multi: move.w  d6,d0
        bsr.s   .apply
        move.w  d5,d0
        subq.w  #2,d0
        bmi.s   .last
.mid:   tst.b   d1
        beq.s   .mz
        move.w  #$ffff,(a2)+
        bra.s   .mn
.mz:    clr.w   (a2)+
.mn:    dbra    d0,.mid
.last:  move.w  d7,d0
        bsr.s   .apply
.np:    lea     PLANEW(a1),a1
        addq.w  #1,d2
        cmp.w   #4,d2
        bne.s   .pl
        lea     ROW(a0),a0
        dbra    d3,.row
        movem.l (sp)+,d0-d7/a0-a2
        rts
.apply: tst.b   d1
        beq.s   .clr
        or.w    d0,(a2)+
        rts
.clr:   not.w   d0
        and.w   d0,(a2)+
        rts

; measure_text: a0 string (ends at a byte below 32), a2 font -> d0 width.
measure_text:
        movem.l d1/a0,-(sp)
        moveq   #0,d0
.m:     moveq   #0,d1
        move.b  (a0)+,d1
        cmp.b   #32,d1
        blo.s   .e
        sub.w   #32,d1
        mulu    #10,d1
        add.w   6+6(a2,d1.w),d0       ; advance
        bra.s   .m
.e:     movem.l (sp)+,d1/a0
        rts

; draw_text: a0 string, a2 font, d0 x, d1 y (top row), d2 family 0-3.
; Returns d0 = x after the text.
draw_text:
        movem.l d1-d7/a0-a6,-(sp)
        move.w  d2,d7
        move.w  d1,a6                 ; keep y
.ch:    moveq   #0,d3
        move.b  (a0)+,d3
        cmp.b   #32,d3
        blo.s   .end
        sub.w   #32,d3
        mulu    #10,d3
        lea     6(a2,d3.w),a3
        move.w  4(a3),d5              ; words per row
        beq.s   .adv
        movem.l d0/a0/a3,-(sp)
        move.l  a2,a4
        add.l   (a3),a4               ; glyph data
        add.w   8(a3),d0              ; x + xoff
        move.w  a6,d1
        bsr.s   draw_glyph
        movem.l (sp)+,d0/a0/a3
.adv:   add.w   6(a3),d0
        bra.s   .ch
.end:   movem.l (sp)+,d1-d7/a0-a6
        rts

; draw_glyph: a4 data, a2 font (height), d0 x, d1 y, d5 words, d7 family.
draw_glyph:
        mulu    #ROW,d1
        lea     screen,a1
        add.l   d1,a1
        move.w  d0,d1
        lsr.w   #4,d1
        add.w   d1,d1
        add.w   d1,a1                 ; a1 = destination word, plane 0
        and.w   #15,d0
        neg.w   d0
        add.w   #16,d0                ; d0 = left shift 16 - (x & 15)
        move.w  (a2),d1
        subq.w  #1,d1                 ; rows - 1
        subq.w  #1,d5                 ; words - 1
.row:   move.l  a1,a3
        move.w  d5,d2
.wd:    moveq   #0,d3
        move.w  (a4)+,d3
        lsl.l   d0,d3                 ; level bit 0
        moveq   #0,d4
        move.w  (a4)+,d4
        lsl.l   d0,d4                 ; level bit 1
        move.l  d3,d6
        or.l    d4,d6                 ; ink mask
        or.l    d3,(a3)
        or.l    d4,PLANEW(a3)
        btst    #0,d7
        beq.s   .c2
        or.l    d6,2*PLANEW(a3)
        bra.s   .p3
.c2:    not.l   d6
        and.l   d6,2*PLANEW(a3)
        not.l   d6
.p3:    btst    #1,d7
        beq.s   .c3
        or.l    d6,3*PLANEW(a3)
        bra.s   .nx
.c3:    not.l   d6
        and.l   d6,3*PLANEW(a3)
.nx:    addq.l  #2,a3
        dbra    d2,.wd
        lea     ROW(a1),a1
        dbra    d1,.row
        rts

; ---------------------------------------------------------------------------
        section data,DATA
; Families: 0 white on the gradient, 1 gold on the gradient, 2 white on the
; panel, 3 the keyboard (ivory, greys, black). Levels 1-2 mix ink and the
; ground (gradient middle $123).
base_pal:
        dc.w    $123,$667,$abb,$fff
        dc.w    $123,$653,$a83,$fb3
        dc.w    $246,$689,$bbc,$fff
        dc.w    $eed,$998,$444,$000
base_grad: ; colour 0 and 4 per band of 8 field lines, top to bottom
        dc.w    $236,$236,$235,$235,$225,$225,$224,$224,$124,$124
        dc.w    $123,$123,$113,$113,$112,$112,$012,$012,$011,$011
        dc.w    $001,$001,$001,$001,$001
gfx_name:  dc.b "graphics.library",0
        even
font_title: incbin "title.fnt"
        even
font_body:  incbin "body.fnt"
        even
font_big:   incbin "big.fnt"
        even
font_small: incbin "small.fnt"
        even
slides:     incbin "slides.txt"
        even

        section vars,BSS
nslides:   ds.w 1
entry_sp:  ds.l 1
wb_msg:    ds.l 1
gfx_base:  ds.l 1
old_view:  ds.l 1
old_dma:   ds.w 1
slide_tab: ds.l 64
cur_pal:   ds.w 16
cur_grad:  ds.w BANDS
numbuf:    ds.b 16
mouse_prev: ds.b 1

        section chip,BSS_C
list_a:    ds.b 512
list_b:    ds.b 512
screen:    ds.b SCREENSZ
