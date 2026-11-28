; UNDITHER.TTP - the third part: the program's ST low screen, drawn on
; our TT low one
;
; A TT low screen has eight planes where the ST's has four. Each ST row
; is drawn on two TT lines, 400 of the TT's 480, with the ST's planes
; as the low four. The high four are zero, which leaves the ST's colour
; as it is, except where there is dithering. There they are the pixel's
; colour XORed with the other colour of the dither, and the palette
; (machine.s) has the mix of the two at that number.
;
; Dithering is looked for in two rows at a time, 32 pixels at once. A
; cell is a pixel and the one to its right, over the two below them,
; where each is the colour of the one diagonally below and not of the
; one straight below: two colours in a chequerboard. As many cells side
; by side as the -1, -2 and -3 options ask for (run) is dithering, and
; all their pixels are marked. A marked pixel's other colour is the one
; below it, and for the row below, the one above.
;
; This much is kept for each of the screen's 200 rows:
;
;   last     the program's screen, as we last drew it. A row of the
;            program's that differs has changed.
;   planes   the same with the four planes apart, 40 bytes each, and a
;            long of zero after each for the pixels past the right edge
;   pairs    for a row and the row below it, the high four planes that
;            the two have in common: the marked pixels' colours XORed,
;            in the TT's order
;   flags    what is still to be done for the row
;   plain    whether it was last drawn with no dithering, when its high
;            planes are zero on the TT's screen and can be left alone
;
; scan finds the rows that have changed and copies them, and convert
; then draws them, as many a frame as the budget allows. scan isn't
; called again until all are drawn, so what is on the screen is always
; one picture, never part of one and part of the next.
;
; Which rows scan looks at comes from the MMU: the 68030 sets a bit in
; the descriptor of each 1K page that is written to (machine.s), so a
; screen that isn't being drawn on costs next to nothing.

PLANE		equ	44
ROW		equ	4*PLANE

PAIR		equ	0			; flags: this row and the next are
						;   to be looked at for dithering
DRAW		equ	1			;   and this row is to be drawn

DIFFER		equ	44			; a row of differ1: 40, and 4 of zero
FOUR_BYTES	equ	160+2*200*160+2*(200*DIFFER+4)

SWEEP		equ	8			; rows looked at each frame, written
						;   to or not: all 200 in 25 frames

; Finds the rows of the program's screen that have changed.
scan:
	move.l	v_base,d0
	movea.l	d0,a0
	moveq	#10,d1
	move.l	d0,d2
	lsr.l	d1,d2
	move.l	d2,first_page
	move.l	d0,d3
	addi.l	#ST_BYTES-1,d3
	lsr.l	d1,d3
	sub.l	d2,d3

	; Which of its pages have been written to? The 68030 sets the bit
	; in memory, behind its own data cache, so the cache is emptied
	; first, and nothing may write to the screen until we have read
	; and cleared them all.
	move.w	sr,-(sp)
	ori.w	#$0700,sr
	movec	cacr,d4
	ori.w	#$0800,d4
	movec	d4,cacr
	movea.l	ram_pages,a1
	lea	(a1,d2.l*4),a1
	lea	written,a2
	moveq	#0,d4
.page:	bclr	#WRITTEN,3(a1)
	sne	d5
	move.b	d5,(a2)+
	or.b	d5,d4
	addq.l	#4,a1
	dbf	d3,.page
	tst.b	d4
	beq.s	.pages
	pflusha					; or the 68030 won't set the
.pages:	move.w	(sp)+,sr			;   bit again

	cmp.l	last_base,d0			; another screen: all of it
	sne	d7
	move.l	d0,last_base
	or.b	force_all,d7
	or.b	d7,d4

	; A few rows are looked at whatever the pages say, further down
	; the screen each time. A disk can put a picture straight into
	; memory with no instruction writing it, and the 68030 knows
	; nothing of that. With nothing written, they are the only rows.
	move.w	sweep,d5
	moveq	#0,d6
	move.w	#200,scan_end
	tst.b	d4
	bne.s	.rows
	move.w	d5,d6
	move.w	d5,d0
	addq.w	#SWEEP,d0
	move.w	d0,scan_end
.rows:	move.w	d6,d0
	mulu	#160,d0
	adda.l	d0,a0
	lea	last,a1
	adda.l	d0,a1
	move.w	d6,d0
	mulu	#ROW,d0
	lea	planes,a2
	adda.l	d0,a2
	lea	flags,a3
	adda.w	d6,a3
	lea	written,a5
.row:	tst.b	d7
	bne.s	.look
	move.w	d6,d0
	sub.w	d5,d0
	cmpi.w	#SWEEP,d0
	blo.s	.look
	move.l	a0,d0				; the page it starts in
	lsr.l	d1,d0
	sub.l	first_page,d0
	tst.b	(a5,d0.l)
	bne.s	.look
	move.l	a0,d0				;   and ends in
	addi.l	#159,d0
	lsr.l	d1,d0
	sub.l	first_page,d0
	tst.b	(a5,d0.l)
	beq	.next
.look:	tst.b	force_all
	bne.s	.changed
	movea.l	a0,a4
	movea.l	a1,a6
	moveq	#39,d0
.same:	cmpm.l	(a4)+,(a6)+
	dbne	d0,.same
	beq.s	.next

.changed:
	movea.l	a0,a4				; keep it, and its planes apart
	movea.l	a1,a6
	move.l	a2,-(sp)
	moveq	#19,d0
.keep:	move.l	(a4)+,d2
	move.l	d2,(a6)+
	move.l	(a4)+,d3
	move.l	d3,(a6)+
	move.w	d2,PLANE(a2)
	swap	d2
	move.w	d2,(a2)+
	move.w	d3,3*PLANE-2(a2)
	swap	d3
	move.w	d3,2*PLANE-2(a2)
	dbf	d0,.keep
	movea.l	(sp)+,a2
	tst.b	one_in_four
	beq.s	.kept
	bsr	differences
.kept:

	bset	#DRAW,(a3)			; it is to be drawn, and so are
	bne.s	.below				;   the rows above and below:
	addq.w	#1,rows_pending			;   their dithering may change
.below:	cmpi.w	#199,d6
	beq.s	.above
	bset	#PAIR,(a3)
	bset	#DRAW,1(a3)
	bne.s	.above
	addq.w	#1,rows_pending
.above:	tst.w	d6
	beq.s	.next
	bset	#PAIR,-1(a3)
	bset	#DRAW,-1(a3)
	bne.s	.next
	addq.w	#1,rows_pending

.next:	lea	160(a0),a0
	lea	160(a1),a1
	lea	ROW(a2),a2
	addq.l	#1,a3
	addq.w	#1,d6
	cmp.w	scan_end,d6
	bne	.row
	sf	force_all
	addq.w	#SWEEP,d5
	cmpi.w	#200,d5
	blo.s	.swept
	moveq	#0,d5
.swept:	move.w	d5,sweep
	rts

; Draws rows that are waiting, from where it last stopped, until none
; are left or the frame's budget is spent.
convert:
	move.w	budget,d7
	move.w	cursor,d6
	lea	flags,a6
.row:	tst.w	rows_pending
	beq.s	.done
	btst	#DRAW,(a6,d6.w)
	beq.s	.next
	tst.w	d6				; its dithering, with the row
	beq.s	.below				;   above
	bclr	#PAIR,-1(a6,d6.w)
	beq.s	.below
	move.w	d6,d0
	subq.w	#1,d0
	bsr	pair
.below:	cmpi.w	#199,d6				;   and the row below
	beq.s	.draw
	bclr	#PAIR,(a6,d6.w)
	beq.s	.draw
	move.w	d6,d0
	bsr	pair
.draw:	move.w	d6,d0
	bsr	draw
	bclr	#DRAW,(a6,d6.w)
	subq.w	#1,rows_pending
	subq.w	#1,d7
	bne.s	.next
	addq.w	#1,d6
	cmpi.w	#200,d6
	bne.s	.done
	moveq	#0,d6
.done:	move.w	d6,cursor
	rts
.next:	addq.w	#1,d6
	cmpi.w	#200,d6
	bne.s	.row
	moveq	#0,d6
	bra.s	.row

; One plane of 32 pixels of two rows, for pair. d6 gathers the pixels
; that can't be the top left of a cell, d7 those that differ from the
; one below.
cell	macro
	move.l	\1(a0),d0			; the upper row
	move.l	ROW+\1(a0),d1			;   and the lower
	move.l	\1+4(a0),d2
	add.l	d2,d2				; with the next long's first
	move.l	d0,d3				;   pixel, each a pixel to the
	addx.l	d3,d3				;   left
	move.l	ROW+\1+4(a0),d2
	add.l	d2,d2
	move.l	d1,d2
	addx.l	d2,d2
	eor.l	d1,d3				; the one to the right isn't
	or.l	d3,d6				;   the one below
	eor.l	d0,d2				; or this isn't the one below
	or.l	d2,d6				;   that
	eor.l	d1,d0
	or.l	d0,d7
	endm

; One plane of 32 pixels of a pair's high planes: where marked (d3),
; the two rows XORed. A long of a plane is a word of each of two
; columns of 16 pixels.
mixed	macro
	move.l	\1*PLANE(a0),d0
	move.l	ROW+\1*PLANE(a0),d1
	eor.l	d1,d0
	and.l	d3,d0
	move.w	d0,8+\1*2(a3)
	swap	d0
	move.w	d0,\1*2(a3)
	endm

; One plane of 32 pixels, for four: the two rows XORed at the odd
; pixels (d4), which is what the odd row's low planes are XORed with,
; and the same for the pixels beside them (d5 and d7), which goes into
; the pair's high planes with it.
filled	macro
	move.l	\1*PLANE(a0),d0
	move.l	\1*PLANE(a1),d1
	eor.l	d1,d0
	and.l	d4,d0
	move.l	\1*PLANE+4(a0),d1		; the odd pixels of the next long
	move.l	\1*PLANE+4(a1),d2
	eor.l	d2,d1
	and.l	4(a4),d1
	move.l	d0,d2
	add.l	d1,d1
	addx.l	d2,d2
	and.l	d5,d2
	move.l	\1*PLANE-4(a0),d1		;   and of the one before
	move.l	\1*PLANE-4(a1),d3
	eor.l	d3,d1
	and.l	-12(a4),d1
	move.l	d0,d3
	lsr.l	#1,d1
	roxr.l	#1,d3
	and.l	d7,d3
	or.l	d0,d2
	or.l	d3,d2
	or.w	d2,8+\1*2(a5)
	swap	d2
	or.w	d2,\1*2(a5)
	move.w	d0,8+\1*2(a6)
	swap	d0
	move.w	d0,\1*2(a6)
	endm

; Looks for dithering in row d0 and the row below it.
pair:
	movem.l	d6-d7/a6,-(sp)
	move.w	d0,pair_row
	move.w	d0,d1
	mulu	#ROW,d0
	lea	planes,a0
	adda.l	d0,a0
	move.w	d1,d0
	mulu	#160,d0
	lea	pairs,a3
	adda.l	d0,a3
	lea	dithered,a4
	adda.w	d1,a4

	; The cells: a bit for each pixel that is the top left of one
	lea	cells,a2
	lea	vertical,a1
	moveq	#0,d4				; any at all?
	moveq	#9,d5
.long:	move.l	(a0),d0				; where the rows are the same
	cmp.l	ROW(a0),d0			;   there are none
	bne.s	.differ
	move.l	PLANE(a0),d0
	cmp.l	ROW+PLANE(a0),d0
	bne.s	.differ
	move.l	2*PLANE(a0),d0
	cmp.l	ROW+2*PLANE(a0),d0
	bne.s	.differ
	move.l	3*PLANE(a0),d0
	cmp.l	ROW+3*PLANE(a0),d0
	bne.s	.differ
	clr.l	(a2)+
	clr.l	(a1)+
	bra	.next
.differ:
	moveq	#0,d6
	moveq	#0,d7
	cell	0
	cell	PLANE
	cell	2*PLANE
	cell	3*PLANE
	move.l	d7,(a1)+			; fours wants this too
	not.l	d6
	and.l	d6,d7
	move.l	d7,(a2)+
	or.l	d7,d4
.next:	addq.l	#4,a0
	dbf	d5,.long
	lea	-40(a0),a0

	tst.l	d4
	bne.s	.some
	tst.b	one_in_four
	beq.s	.none
	lea	chequered,a1			; no pixel marked, for fours
	moveq	#9,d0
.unmarked:
	clr.l	(a1)+
	dbf	d0,.unmarked
.none:	tst.b	(a4)				; none: and none before?
	beq	.done
	sf	(a4)
	moveq	#160/4-1,d0
.clear:	clr.l	(a3)+
	dbf	d0,.clear
	bra	.done

	; The cells that start a run of them, and the pixels of those
	; runs: one more than there are cells, on both rows
.some:	st	(a4)
	clr.l	(a2)				; nothing past the right edge
	lea	cells,a2
	lea	chequered,a1
	moveq	#0,d5				; marks from the long before
	moveq	#9,d7
.runs:	move.l	(a2)+,d0
	bne.s	.cells
	move.l	d5,d3
	moveq	#0,d5
	bra.s	.marked
.cells:	move.l	(a2),d1
	move.l	d0,d2
	move.w	run,d6
	bra.s	.count
.and:	add.l	d1,d1				; and a cell to the right, and
	addx.l	d2,d2				;   another...
	and.l	d2,d0
.count:	subq.w	#1,d6
	bne.s	.and
	move.l	d0,d3
	or.l	d5,d3
	moveq	#0,d5
	moveq	#0,d1
	move.w	run,d6
.mark:	lsr.l	#1,d0				; the pixel to the right, and
	roxr.l	#1,d1				;   the next...
	or.l	d0,d3
	or.l	d1,d5				; some in the next long
	subq.w	#1,d6
	bne.s	.mark
.marked:
	move.l	d3,(a1)+
	bne.s	.mix
	clr.l	(a3)+
	clr.l	(a3)+
	clr.l	(a3)+
	clr.l	(a3)+
	bra.s	.on
.mix:	mixed	0
	mixed	1
	mixed	2
	mixed	3
	lea	16(a3),a3
.on:	addq.l	#4,a0
	dbf	d7,.runs
.done:	tst.b	one_in_four
	beq.s	.out
	bsr	fours
.out:	movem.l	(sp)+,d6-d7/a6
	rts

; One plane of 32 pixels of a row, for differences: d4 gathers the
; pixels that differ from the next, d5 those that differ from the next
; but one.
differs	macro
	move.l	\1(a2),d0
	move.l	\1+4(a2),d1
	move.l	d0,d2
	add.l	d1,d1
	addx.l	d2,d2
	move.l	d2,d3
	add.l	d1,d1
	addx.l	d3,d3
	eor.l	d0,d2
	or.l	d2,d4
	eor.l	d0,d3
	or.l	d3,d5
	endm

; With -q, for a row that has changed (d6, its planes at a2): which of
; its pixels differ from the next, and from the next but one. fours
; goes by these, for the pair above the row and the pair below.
differences:
	movem.l	d0-d7/a0-a2,-(sp)
	mulu	#DIFFER,d6
	movea.l	differ1,a0
	adda.l	d6,a0
	movea.l	differ2,a1
	adda.l	d6,a1
	moveq	#9,d7
.long:	moveq	#0,d4
	moveq	#0,d5
	differs	0
	differs	PLANE
	differs	2*PLANE
	differs	3*PLANE
	move.l	d4,(a0)+
	move.l	d5,(a1)+
	addq.l	#4,a2
	dbf	d7,.long
	movem.l	(sp)+,d0-d7/a0-a2
	rts

; With -q, the other dither: one pixel in four of a second colour. In
; a pair of rows that is a row of one colour (the level row) over or
; under a row with the second colour at every other pixel (the odd row,
; and the odd pixels). Four pixels of that is a window, and all eight
; pixels of a window are marked, where pair hasn't marked a chequerboard.
; All eight are shown as one colour, three parts of the first to one of
; the second, which is where the palette (machine.s) has the first
; colour with the second as its other. So the odd pixels are given the
; first colour: what to XOR into their low planes is kept apart, a row
; for each pair and each way up.
;
; This does the pair pair has just done, once each way up.
fours:
	move.w	pair_row,d0
	mulu	#ROW,d0
	lea	planes,a0			; the level row's planes: the upper
	adda.l	d0,a0
	lea	ROW(a0),a1			;   and the odd row's
	move.w	pair_row,d0
	mulu	#DIFFER,d0
	movea.l	differ1,a2
	adda.l	d0,a2
	lea	DIFFER(a2),a3
	movea.l	differ2,a4
	lea	DIFFER(a4,d0.l),a4
	move.w	pair_row,d0
	lea	flipped_down,a5
	adda.w	d0,a5
	move.l	a5,flipped
	mulu	#160,d0
	movea.l	flips_down,a6
	adda.l	d0,a6
	bsr	four

	move.w	pair_row,d0			; and with the level row below
	mulu	#ROW,d0
	lea	planes,a1
	adda.l	d0,a1
	lea	ROW(a1),a0
	move.w	pair_row,d0
	mulu	#DIFFER,d0
	movea.l	differ1,a3
	adda.l	d0,a3
	lea	DIFFER(a3),a2
	movea.l	differ2,a4
	adda.l	d0,a4
	move.w	pair_row,d0
	lea	flipped_up,a5
	adda.w	d0,a5
	move.l	a5,flipped
	mulu	#160,d0
	movea.l	flips_up,a6
	adda.l	d0,a6

; One way up. a0 and a1 are the planes of the level row and the odd row,
; a2 where the level row's pixels differ from the next, a3 and a4 where
; the odd row's differ from the next and the next but one, and a6 where
; the odd pixels' low planes go.
four:
	movem.l	a0-a1/a6,-(sp)

	; The windows, then their pixels, then which of those are odd
	lea	vertical,a0
	lea	chequered,a1
	lea	windows,a5
	moveq	#0,d5				; marks from the long before
	moveq	#0,d6				; any at all?
	moveq	#9,d7
.find:	move.l	(a2)+,d0			; the level row: four the same
	not.l	d0
	move.l	(a2),d1
	not.l	d1
	move.l	d0,d3
	move.l	d0,d2
	add.l	d1,d1
	addx.l	d2,d2
	and.l	d2,d3
	add.l	d1,d1
	addx.l	d2,d2
	and.l	d2,d3
	move.l	(a4)+,d0			; the odd row: each as the next
	not.l	d0				;   but one, twice
	move.l	(a4),d1
	not.l	d1
	and.l	d0,d3
	add.l	d1,d1
	addx.l	d0,d0
	and.l	d0,d3
	and.l	(a3)+,d3			;   and not as the next
	move.l	(a0)+,d0			; one of the odd row's first two
	move.l	(a0),d1				;   is the level row's colour
	move.l	d0,d2
	add.l	d1,d1
	addx.l	d2,d2
	and.l	d0,d2
	not.l	d2
	and.l	d2,d3
	tst.w	d7				; all four on the screen
	bne.s	.inside
	andi.b	#$f8,d3
.inside:
	move.l	d3,d1				; the four pixels of each
	or.l	d5,d1
	moveq	#0,d5
	moveq	#0,d2
	lsr.l	#1,d3
	roxr.l	#1,d2
	or.l	d3,d1
	or.l	d2,d5
	lsr.l	#1,d3
	roxr.l	#1,d2
	or.l	d3,d1
	or.l	d2,d5
	lsr.l	#1,d3
	roxr.l	#1,d2
	or.l	d3,d1
	or.l	d2,d5
	move.l	(a1)+,d2			; a chequerboard comes first
	not.l	d2
	and.l	d2,d1
	move.l	d1,(a5)+
	or.l	d1,d6
	and.l	d0,d1				; the odd pixels: they differ from
	move.l	d1,(a5)+			;   the level row's
	dbf	d7,.find
	movem.l	(sp)+,a0-a1/a6

	movea.l	flipped,a5
	tst.l	d6
	bne.s	.some
	tst.b	(a5)				; none: and none before?
	beq.s	.done
	sf	(a5)
	moveq	#160/4-1,d0
.clear:	clr.l	(a6)+
	dbf	d0,.clear
.done:	rts

	; The second colour, for every pixel of the windows: the odd
	; pixels have it, and the pixels between take it from the odd
	; pixel to the right if the level row runs on to there (d5), or
	; else from the left (d7)
.some:	st	(a5)
	lea	dithered,a5
	adda.w	pair_row,a5
	st	(a5)
	move.w	pair_row,d0
	mulu	#160,d0
	lea	pairs,a5
	adda.l	d0,a5
	lea	-40(a2),a2
	lea	vertical,a3
	lea	windows,a4
	moveq	#0,d6				; the level row, in the long before
.fill:	move.l	(a4)+,d3			; in a window
	move.l	(a4)+,d4			; and odd
	move.l	(a2)+,d0
	not.l	d0
	tst.l	d3
	bne.s	.marked
	move.l	d0,d6
	clr.l	(a6)+
	clr.l	(a6)+
	clr.l	(a6)+
	clr.l	(a6)+
	bra	.next
.marked:
	move.l	(a3),d1
	not.l	d1
	and.l	d3,d1				; in a window and not odd
	move.l	4(a4),d2
	move.l	d4,d5
	add.l	d2,d2
	addx.l	d5,d5
	and.l	d1,d5
	and.l	d0,d5
	move.l	-12(a4),d2
	move.l	d4,d7
	lsr.l	#1,d2
	roxr.l	#1,d7
	and.l	d1,d7
	move.l	d5,d2
	not.l	d2
	and.l	d2,d7
	move.l	d0,d2
	lsr.l	#1,d6
	roxr.l	#1,d2
	and.l	d2,d7
	move.l	d0,d6
	filled	0
	filled	1
	filled	2
	filled	3
	lea	16(a6),a6
.next:	addq.l	#4,a0
	addq.l	#4,a1
	addq.l	#4,a3
	lea	16(a5),a5
	cmpa.l	#windows+80,a4
	bne	.fill
	rts

; Draws row d0 on its two lines of the TT's screen.
draw:
	move.w	d0,d1
	mulu	#160,d0
	lea	last,a0
	adda.l	d0,a0
	lea	pairs,a3			; its pair with the row below
	adda.l	d0,a3
	lea	-160(a3),a4			;   and with the row above
	move.w	d1,d0
	mulu	#2*TT_LINE,d0
	movea.l	tt_screen,a1
	adda.l	d0,a1
	lea	TT_TOP(a1),a1
	lea	TT_LINE(a1),a2
	lea	dithered,a5
	move.b	(a5,d1.w),d0
	or.b	-1(a5,d1.w),d0
	lea	plain,a5
	bne.s	.dithered
	moveq	#19,d3
	tas	(a5,d1.w)			; were its high planes zero
	bne.s	.low				;   already?
	moveq	#0,d2
.plain:	move.l	(a0)+,d0
	move.l	(a0)+,d1
	move.l	d0,(a1)+
	move.l	d1,(a1)+
	move.l	d2,(a1)+
	move.l	d2,(a1)+
	move.l	d0,(a2)+
	move.l	d1,(a2)+
	move.l	d2,(a2)+
	move.l	d2,(a2)+
	dbf	d3,.plain
	rts
.low:	move.l	(a0)+,d0			; then only the ST's planes
	move.l	(a0)+,d1
	move.l	d0,(a1)+
	move.l	d1,(a1)+
	addq.l	#8,a1
	move.l	d0,(a2)+
	move.l	d1,(a2)+
	addq.l	#8,a2
	dbf	d3,.low
	rts
.dithered:
	sf	(a5,d1.w)
	tst.b	one_in_four
	bne.s	.fours
	; The two pairs a row is in may say different things of a pixel.
	; What the pair above says stands, and the pair below is asked
	; only where that says nothing.
	moveq	#19,d5
.mix:	move.l	(a0)+,d0
	move.l	d0,(a1)+
	move.l	d0,(a2)+
	move.l	(a0)+,d0
	move.l	d0,(a1)+
	move.l	d0,(a2)+
	move.l	(a4)+,d0
	move.l	(a4)+,d1
	move.l	d0,d2				; a word for the 16 pixels:
	or.l	d1,d2				;   which has it anything for?
	move.l	d2,d3
	swap	d3
	or.l	d3,d2
	not.l	d2
	move.l	(a3)+,d3
	and.l	d2,d3
	or.l	d3,d0
	move.l	d0,(a1)+
	move.l	d0,(a2)+
	move.l	(a3)+,d3
	and.l	d2,d3
	or.l	d3,d1
	move.l	d1,(a1)+
	move.l	d1,(a2)+
	dbf	d5,.mix
	rts

	; With -q the odd pixels of each pair have their low planes
	; changed as well
.fours:	move.l	a6,-(sp)
	move.w	d1,d0
	mulu	#160,d0
	movea.l	flips_down,a5
	lea	-160(a5,d0.l),a5
	movea.l	flips_up,a6
	adda.l	d0,a6
	moveq	#19,d5
.four:	move.l	(a5)+,d0
	or.l	(a6)+,d0
	move.l	(a0)+,d1
	eor.l	d0,d1
	move.l	d1,(a1)+
	move.l	d1,(a2)+
	move.l	(a5)+,d0
	or.l	(a6)+,d0
	move.l	(a0)+,d1
	eor.l	d0,d1
	move.l	d1,(a1)+
	move.l	d1,(a2)+
	move.l	(a4)+,d0
	move.l	(a4)+,d1
	move.l	d0,d2
	or.l	d1,d2
	move.l	d2,d3
	swap	d3
	or.l	d3,d2
	not.l	d2
	move.l	(a3)+,d3
	and.l	d2,d3
	or.l	d3,d0
	move.l	d0,(a1)+
	move.l	d0,(a2)+
	move.l	(a3)+,d3
	and.l	d2,d3
	or.l	d3,d1
	move.l	d1,(a1)+
	move.l	d1,(a2)+
	dbf	d5,.four
	movea.l	(sp)+,a6
	rts

	section	bss

first_page:	ds.l	1			; of the program's screen
last_base:	ds.l	1			; where it was when last scanned
rows_pending:	ds.w	1			; rows still to be drawn
cursor:		ds.w	1			;   and the next to look at
sweep:		ds.w	1			; the first row scan looks at anyway
scan_end:	ds.w	1			;   and where it stops
force_all:	ds.b	1			; take every row as changed
		even
cells:		ds.l	11
vertical:	ds.l	12			; where a pair's rows differ
chequered:	ds.l	10			;   and are marked as chequerboard
flipped:	ds.l	1			; four: the flag for its flips
pair_row:	ds.w	1
		ds.l	2			; four: nothing off the left edge
windows:	ds.l	20			;   the pixels in windows, and
		ds.l	2			;   the odd ones, for each long
written:	ds.b	36			; the screen's pages: written to?
flags:		ds.b	200
plain:		ds.b	200			; rows drawn with no dithering:
						;   their high planes are zero
		ds.b	1			; no dithering above the top row
dithered:	ds.b	200			; rows with any, with the one below
		even
		ds.b	160			; nor any colours to mix
pairs:		ds.b	200*160
last:		ds.b	ST_BYTES
flipped_down:	ds.b	200			; -q: pairs with any odd pixels in
flipped_up:	ds.b	200			;   the lower row, and the upper

; These four are only wanted with -q, and are taken then (more_memory):
; FOUR_BYTES for them all, with a row of nothing before flips_down for
; the top row's pair above, and a long of nothing after each of the
; other two.
flips_down:	ds.l	1			; the odd pixels of each pair's
flips_up:	ds.l	1			;   lower row, and upper: the colour
						;   they have XORed with the other
differ1:	ds.l	1			; where each row's pixels differ
differ2:	ds.l	1			;   from the next, and the next but
						;   one
planes:		ds.b	200*ROW
		ds.b	8

	section	text
