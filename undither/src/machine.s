; UNDITHER.TTP - the second part: the TT made to look like an ST
;
; Three things stand between the program and the TT's video hardware.
;
; The MMU. TOS runs a TT with the 68030's MMU on, mapping the top 16MB of
; addresses onto the bottom 16MB in 32K pages, and keeping the hardware
; out of the data cache. We put our own tree in its place with 1K pages,
; the same but for three things:
;
;   - The 1K at $FF8000 is a page of RAM (io_page). The video registers
;     are in it: the screen's address, the ST's 16 colours, and the
;     resolution, the ST's at $FF8260 and the TT's at $FF8262. The program
;     and TOS read and write them there and nothing happens, and we
;     read what they wrote.
;   - $FDxxxxxx is $00xxxxxx again (HW), so we can still reach the real
;     registers.
;   - ST RAM has a descriptor for each 1K, and the 68030 sets a bit in
;     it when the page is written to. That is how we know which rows of
;     the screen to look at.
;
; The vectors. VBR points at a table of our own, where every vector
; jumps through the one at the usual address but two: the VBL, and
; illegal instruction. A program can put what it likes at $70. Our VBL
; routine changes the address the interrupt will return to, so that we
; come after the program's own VBL routine, not before: by then it has
; set the colours for the frame, and it is not kept waiting for us.
; There we are an illegal instruction, which puts us in supervisor mode
; with the interrupt as the program's routine left it. A VBL that comes
; while we are still drawing is passed straight on.
;
; The registers. Each frame, work reads what the program has asked for.
; ST low is ours: the TT is put in TT low showing our screen, with 256
; colours made from the program's 16. Any other mode is passed on to the
; real registers as it is.

HW		equ	$fd000000

; Descriptors
PAGE		equ	1
TABLE		equ	2
NOCACHE		equ	$40
WRITTEN		equ	4			; bit: this page has been written to

TOS_TC		equ	$80f04445		; TOS's own: 32K pages

MAX_CHUNKS	equ	56			; of 256K: 14MB of ST RAM
IO_DESCRIPTOR	equ	($ff8000-$fc0000)/1024*4

; In supervisor mode: puts everything in place. Sets installed if it
; did.
install:
	movem.l	d2-d7/a2-a6,-(sp)
	move.w	sr,-(sp)
	ori.w	#$0700,sr
	movec	vbr,d0				; in use? By us, perhaps
	tst.l	d0
	bne	.out
	tst.b	mmu_taken
	bne	.out
	movec	cacr,d0
	move.l	d0,old_cacr
	pmove	tc,old_tc
	pmove	crp,old_crp
	move.l	old_tc,d0			; on, and not as TOS sets it:
	bpl.s	.free				;   someone else's
	cmpi.l	#TOS_TC,d0
	beq.s	.free
	st	mmu_taken
	bra	.out
.free:	bsr	tree
	bsr	registers
	pmove	no_tc,tc
	pmove	our_crp,crp
	pmove	our_tc,tc
	move.l	old_cacr,d0			; nothing cached from before
	ori.w	#$0808,d0
	movec	d0,cacr

	; Is it translating? Something written to our screen is read
	; back through the other address. An emulator without an MMU
	; has a bus error here.
	move.l	8.w,d7
	movea.l	sp,a6
	move.l	#.fault,8.w
	movea.l	tt_screen,a0
	move.l	#'UNDI',(a0)
	adda.l	#HW,a0
	cmpi.l	#'UNDI',(a0)
	beq.s	.works
.fault:	movea.l	a6,sp
	move.l	d7,8.w
	st	mmu_failed
	pmove	no_tc,tc
	pmove	old_crp,crp
	pmove	old_tc,tc
	bra.s	.out

.works:	move.l	d7,8.w
	lea	vectors,a0
	lea	stubs(pc),a1
	move.w	#255,d0
.stub:	move.l	a1,(a0)+
	addq.l	#6,a1
	dbf	d0,.stub
	lea	vectors,a0
	move.l	#returned,4*4(a0)
	move.l	#vbl,28*4(a0)
	movec	a0,vbr
	tst.b	no_caches
	beq.s	.cached
	move.l	#$0808,d0			; both emptied, and off
	movec	d0,cacr
.cached:
	st	pass_force
	st	installed
.out:	move.w	(sp)+,sr
	movem.l	(sp)+,d2-d7/a2-a6
	rts

; In supervisor mode: takes it all away again, leaving the real
; registers as the program left the ones it could see.
remove:
	movem.l	d2-d7/a2-a6,-(sp)
	move.w	sr,-(sp)
	ori.w	#$0700,sr
	tst.b	installed
	beq.s	.out
	moveq	#0,d0
	movec	d0,vbr
	tst.b	converting
	beq.s	.pass
	bsr	leave
.pass:	bsr	read_base
	st	pass_force
	bsr	passthrough
	pmove	no_tc,tc
	pmove	old_crp,crp
	pmove	old_tc,tc
	move.l	old_cacr,d0
	ori.w	#$0808,d0
	movec	d0,cacr
	sf	installed
.out:	move.w	(sp)+,sr
	movem.l	(sp)+,d2-d7/a2-a6
	rts

; Builds the tree. Each level is a table of longs: an address and, in
; the low bits, what it is the address of.
tree:
	movea.l	tables,a0
	move.l	a0,d0
	addi.l	#15,d0
	andi.w	#$fff0,d0
	movea.l	d0,a0				; a long for each 16MB
	lea	1024(a0),a1			; for each 256K of the first
	lea	256(a1),a2			; for each 1K of its last 256K
	lea	1024(a2),a3			; and for each 1K of ST RAM
	move.l	a0,our_crp+4
	move.l	a3,ram_pages

	movea.l	a0,a4				; as TOS has it: the bottom half
	moveq	#PAGE,d0			;   where it is
	moveq	#$80-1,d1
.low:	move.l	d0,(a4)+
	addi.l	#$01000000,d0
	dbf	d1,.low
	ori.b	#NOCACHE,d0			; the rest too, but for cards on
	moveq	#$f0-$80-1,d1			;   the VME bus: never cached
.high:	move.l	d0,(a4)+
	addi.l	#$01000000,d0
	dbf	d1,.high
	moveq	#PAGE+NOCACHE,d0		; and the last 256MB is the
	moveq	#15,d1				;   first again
.top:	move.l	d0,(a4)+
	addi.l	#$01000000,d0
	dbf	d1,.top
	move.l	a1,d0
	ori.b	#TABLE,d0
	move.l	d0,(a0)				; the first 16MB in more detail
	move.l	d0,$ff*4(a0)			;   and again at the top
	move.l	#PAGE+NOCACHE,$fd*4(a0)		;   and again for us: HW

	movea.l	a1,a4				; RAM and ROM, then the last
	moveq	#PAGE,d0			;   megabyte, which is hardware
	moveq	#60-1,d1
.first:	move.l	d0,(a4)+
	addi.l	#$40000,d0
	dbf	d1,.first
	ori.b	#NOCACHE,d0
	moveq	#4-1,d1
.last:	move.l	d0,(a4)+
	addi.l	#$40000,d0
	dbf	d1,.last

	move.l	st_top,d1			; ST RAM, to the next 256K
	addi.l	#$3ffff,d1
	moveq	#18,d0
	lsr.l	d0,d1
	cmpi.w	#MAX_CHUNKS,d1
	bls.s	.chunks
	moveq	#MAX_CHUNKS,d1
.chunks:
	move.l	d1,d2
	lsl.l	d0,d2
	cmp.l	st_top,d2
	bls.s	.limit
	move.l	st_top,d2
.limit:	subi.l	#ST_BYTES,d2
	move.l	d2,last_screen			; a screen can't be above this
	move.w	d1,d3
	movea.l	a1,a4
	move.l	a3,d0
	ori.b	#TABLE,d0
	subq.w	#1,d1
.ram:	move.l	d0,(a4)+
	addi.l	#1024,d0
	dbf	d1,.ram
	movea.l	a3,a4
	moveq	#PAGE,d0
	lsl.w	#8,d3
	subq.w	#1,d3
.pages:	move.l	d0,(a4)+
	addi.l	#1024,d0
	dbf	d3,.pages

	move.l	a2,d0				; the hardware's 256K
	ori.b	#TABLE,d0
	move.l	d0,63*4(a1)
	movea.l	a2,a4
	move.l	#$fc0000+PAGE+NOCACHE,d0
	move.w	#255,d1
.io:	move.l	d0,(a4)+
	addi.l	#1024,d0
	dbf	d1,.io
	lea	io_ram,a4			; but for the video registers
	move.l	a4,d0
	addi.l	#1023,d0
	andi.w	#$fc00,d0
	move.l	d0,io_page
	ori.b	#PAGE+NOCACHE,d0
	move.l	d0,IO_DESCRIPTOR(a2)
	rts

; Starts the page of RAM as the registers it will stand for.
registers:
	movea.l	io_page,a0
	move.w	#255,d0
.clear:	clr.l	(a0)+
	dbf	d0,.clear
	movea.l	io_page,a0
	move.b	$ffff8201.w,d0
	move.b	d0,$201(a0)
	move.b	d0,$205(a0)			; and where it's reading from
	move.b	$ffff8203.w,d0
	move.b	d0,$203(a0)
	move.b	d0,$207(a0)
	move.b	$ffff820d.w,d0
	move.b	d0,$20d(a0)
	move.b	d0,$209(a0)
	move.b	#2,$20a(a0)			; 50Hz, for what it's worth
	lea	$ffff8240.w,a1
	lea	$240(a0),a2
	moveq	#15,d0
.colour:
	move.w	(a1)+,(a2)+
	dbf	d0,.colour
	move.w	$ffff8262.w,d0
	move.w	d0,$262(a0)
	move.w	d0,last62
	lsr.w	#8,d0
	andi.w	#7,d0
	move.w	d0,v_mode
	cmpi.w	#2,d0				; one of the ST's modes?
	bls.s	.st
	moveq	#3,d0				; no: one it can't be set to
.st:	move.b	d0,$260(a0)
	move.b	d0,last60
	rts

; Every vector but ours goes on to the one at the usual address.
stubs:
n	set	0
	rept	256
	dc.w	$4ef0,$01e1,n			; jmp ([n.w])
n	set	n+4
	endr

; The VBL. The routine at $70 will return to after, not to what was
; interrupted, unless we are still waiting for the last one to.
vbl:
	tas	vbl_waiting
	bne.s	.still
.ours:	move.l	2(sp),vbl_return
	move.l	#after,2(sp)
	clr.b	vbl_lost
.on:	jmp	([$70.w])
.still:	tst.b	vbl_working
	bne.s	.on
	addq.b	#1,vbl_lost			; it never came back? A program
	cmpi.b	#4,vbl_lost			;   may throw the return away
	blo.s	.on
	bra.s	.ours

after:	illegal

returned:
	cmpi.l	#after,2(sp)
	beq.s	.ours
	jmp	([$10.w])
.ours:	move.l	vbl_return,2(sp)
	st	vbl_working
	move.l	sp,work_sp
	lea	work_stack,sp
	movem.l	d0-d7/a0-a6,-(sp)
	bsr	work
	movem.l	(sp)+,d0-d7/a0-a6
	ori.w	#$0700,sr
	movea.l	work_sp,sp
	sf	vbl_working
	sf	vbl_waiting
	rte

; Once a frame: sees what the program wants shown, and shows it.
work:
	bsr	read_base
	bsr	mode
	tst.w	v_mode
	bne.s	.pass
	tst.b	converting
	bne.s	.ours
	bsr	enter
.ours:	bsr	palette
	move.l	v_base,d0
	cmp.l	last_screen,d0			; not in ST RAM: not a screen
	bhi.s	.done
	tst.w	rows_pending			; one picture at a time
	bne.s	.rows
	bsr	scan
.rows:	bsr	convert
.done:	rts
.pass:	tst.b	converting
	beq	passthrough
	bsr	leave
	bra	passthrough

; Where the program's screen is.
read_base:
	moveq	#0,d0
	move.b	$ffff8201.w,d0
	lsl.l	#8,d0
	move.b	$ffff8203.w,d0
	lsl.l	#8,d0
	move.b	$ffff820d.w,d0
	bclr	#0,d0
	move.l	d0,v_base
	rts

; Which mode it is in. On a TT the ST's register and the TT's are two
; ways to the same three bits. Here they are two bytes of RAM, so
; whichever has changed is the one that was written, and the other is
; made to agree. In one of the TT's own modes the ST's register is kept
; at 3, which no program sets, so that setting any ST mode is a change.
mode:
	move.w	$ffff8262.w,d1
	moveq	#3,d0
	and.b	$ffff8260.w,d0
	cmp.b	last60,d0
	beq.s	.tt
	move.b	d0,last60
	move.w	d0,d2
	lsl.w	#8,d2
	andi.w	#$f8ff,d1
	or.w	d2,d1
	move.w	d1,$ffff8262.w
	bra.s	.set
.tt:	cmp.w	last62,d1
	beq.s	.same
	move.w	d1,d0
	lsr.w	#8,d0
	andi.w	#7,d0
	moveq	#3,d2
	cmpi.w	#2,d0
	bhi.s	.st
	move.w	d0,d2
.st:	move.b	d2,$ffff8260.w
	move.b	d2,last60
.set:	move.w	d1,last62
	move.w	d0,v_mode
.same:	rts

; ST low has been set: the TT goes to TT low, showing our screen.
enter:
	st	converting
	movea.l	#HW+$ff8400,a0			; the TT's colours, to put back
	lea	old_palette,a1
	move.w	#255,d0
.save:	move.w	(a0)+,(a1)+
	dbf	d0,.save
	movea.l	tt_screen,a0
	move.w	#TT_BYTES/16-1,d0
.clear:	clr.l	(a0)+
	clr.l	(a0)+
	clr.l	(a0)+
	clr.l	(a0)+
	dbf	d0,.clear
	lea	flags,a0			; nothing waiting to be drawn,
	lea	plain,a1			;   and no dithering on screen
	moveq	#200/4-1,d0
.flags:	clr.l	(a0)+
	move.l	#-1,(a1)+
	dbf	d0,.flags
	clr.w	rows_pending
	clr.w	cursor
	st	force_all			; every row is new
	st	force_palette
	move.l	tt_screen,d0
	bsr	set_base
	move.w	#$0700,HW+$ff8262		; TT low
	rts

; Another mode has been set: no longer ours.
leave:
	sf	converting
	lea	old_palette,a0
	movea.l	#HW+$ff8400,a1
	move.w	#255,d0
.back:	move.w	(a0)+,(a1)+
	dbf	d0,.back
	st	pass_force
	rts

; Tells the TT where the screen is: d0.
set_base:
	move.l	d0,d1
	swap	d1
	move.b	d1,HW+$ff8201
	move.l	d0,d1
	lsr.w	#8,d1
	move.b	d1,HW+$ff8203
	move.b	d0,HW+$ff820d			; last: the others clear it
	rts

; Not ST low: the real registers are given what the program wrote.
passthrough:
	move.w	$ffff8262.w,d0
	tst.b	pass_force
	bne.s	.mode
	cmp.w	real62,d0
	beq.s	.base
.mode:	move.w	d0,real62
	move.w	d0,HW+$ff8262
.base:	move.l	v_base,d0
	tst.b	pass_force
	bne.s	.moved
	cmp.l	real_base,d0
	beq.s	.colours
.moved:	move.l	d0,real_base
	bsr	set_base
.colours:
	lea	$ffff8240.w,a0
	lea	st_palette,a1
	movea.l	#HW+$ff8240,a2
	moveq	#15,d0
.colour:
	move.w	(a0)+,d1
	tst.b	pass_force
	bne.s	.write
	cmp.w	(a1),d1
	beq.s	.next
.write:	move.w	d1,(a1)
	move.w	d1,(a2)
.next:	addq.l	#2,a1
	addq.l	#2,a2
	dbf	d0,.colour
	sf	pass_force
	rts

; ST low: makes the TT's 256 colours from the program's 16, when those
; have changed. Colour x*16+a is the ST's colour a mixed with its colour
; a XOR x, so the first 16 are the ST's own. With -q it is three parts of
; a to one of the other, for convert.s to show one pixel in four with.
palette:
	lea	$ffff8240.w,a0
	lea	st_palette,a1
	tst.b	force_palette
	bne.s	.new
	moveq	#15,d0
.same:	cmpm.w	(a0)+,(a1)+
	dbne	d0,.same
	beq	.done
.new:	sf	force_palette
	lea	$ffff8240.w,a0
	lea	st_palette,a1
	lea	pure,a2
	moveq	#15,d0
.pure:	move.w	(a0)+,d1
	move.w	d1,(a1)+
	move.w	d1,d2				; as a TT reads an ST's colour:
	andi.w	#$777,d1			;   the top bit of each four is
	add.w	d1,d1				;   the lowest
	andi.w	#$888,d2
	lsr.w	#3,d2
	or.w	d2,d1
	move.w	d1,(a2)+
	dbf	d0,.pure
	movea.l	#HW+$ff8400,a0
	lea	pure,a1
	lea	mixes(pc),a2
	tst.b	one_in_four
	beq.s	.even
	lea	uneven(pc),a2
.even:	moveq	#0,d0
.mix:	moveq	#15,d1
	and.w	d0,d1
	move.w	d0,d2
	lsr.w	#4,d2
	eor.w	d1,d2
	move.w	(a1,d1.w*2),d3
	move.w	(a1,d2.w*2),d4
	moveq	#0,d5
	moveq	#2,d6				; blue, green, then red
.gun:	moveq	#15,d1
	and.w	d3,d1
	lsl.w	#4,d1
	moveq	#15,d2
	and.w	d4,d2
	or.w	d2,d1
	or.b	(a2,d1.w),d5
	ror.w	#4,d5
	lsr.w	#4,d3
	lsr.w	#4,d4
	dbf	d6,.gun
	lsr.w	#4,d5
	move.w	d5,(a0)+
	addq.b	#1,d0
	bne.s	.mix
.done:	rts

; Two levels of a gun, mixed. Not the level halfway between: a monitor's
; light is not in proportion to the level, and a chequerboard of two
; levels gives the eye half of each one's light, which is nearer the
; brighter of them. This is that level, for a monitor with a gamma of
; 2.2: ((x^2.2 + y^2.2) / 2)^(1/2.2).
mixes:
	dc.b	0,1,1,2,3,4,4,5,6,7,7,8,9,9,10,11
	dc.b	1,1,2,2,3,4,4,5,6,7,7,8,9,10,10,11
	dc.b	1,2,2,3,3,4,5,5,6,7,7,8,9,10,10,11
	dc.b	2,2,3,3,4,4,5,5,6,7,8,8,9,10,10,11
	dc.b	3,3,3,4,4,5,5,6,6,7,8,8,9,10,11,11
	dc.b	4,4,4,4,5,5,6,6,7,7,8,9,9,10,11,11
	dc.b	4,4,5,5,5,6,6,7,7,8,8,9,10,10,11,12
	dc.b	5,5,5,5,6,6,7,7,8,8,9,9,10,11,11,12
	dc.b	6,6,6,6,6,7,7,8,8,9,9,10,10,11,11,12
	dc.b	7,7,7,7,7,7,8,8,9,9,10,10,11,11,12,12
	dc.b	7,7,7,8,8,8,8,9,9,10,10,11,11,12,12,13
	dc.b	8,8,8,8,8,9,9,9,10,10,11,11,12,12,13,13
	dc.b	9,9,9,9,9,9,10,10,10,11,11,12,12,13,13,14
	dc.b	9,10,10,10,10,10,10,11,11,11,12,12,13,13,14,14
	dc.b	10,10,10,10,11,11,11,11,11,12,12,13,13,14,14,15
	dc.b	11,11,11,11,11,11,12,12,12,12,13,13,14,14,15,15


; With -q: three parts of the first level to one of the second.
uneven:
	dc.b	0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8
	dc.b	1,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8
	dc.b	2,2,2,2,3,3,4,4,5,5,6,6,7,7,8,8
	dc.b	3,3,3,3,3,4,4,4,5,5,6,6,7,7,8,8
	dc.b	4,4,4,4,4,4,5,5,5,6,6,7,7,8,8,9
	dc.b	4,4,4,5,5,5,5,6,6,6,7,7,8,8,8,9
	dc.b	5,5,5,5,6,6,6,6,7,7,7,8,8,8,9,9
	dc.b	6,6,6,6,6,7,7,7,7,8,8,8,9,9,9,10
	dc.b	7,7,7,7,7,7,8,8,8,8,9,9,9,10,10,10
	dc.b	8,8,8,8,8,8,8,9,9,9,9,10,10,10,11,11
	dc.b	9,9,9,9,9,9,9,9,10,10,10,10,11,11,11,12
	dc.b	10,10,10,10,10,10,10,10,10,11,11,11,11,12,12,12
	dc.b	11,11,11,11,11,11,11,11,11,11,12,12,12,12,13,13
	dc.b	11,11,11,11,12,12,12,12,12,12,12,13,13,13,13,14
	dc.b	12,12,12,12,12,12,13,13,13,13,13,13,14,14,14,14
	dc.b	13,13,13,13,13,13,13,14,14,14,14,14,14,15,15,15

	section	data

no_tc:	dc.l	0
our_tc:	dc.l	$80a08680			; on: 1K pages, and 8, 6 and 8
						;   bits for the three levels
our_crp:
	dc.l	$80000002,0			; the tree: longs, at...

	section	bss

old_tc:		ds.l	1
old_crp:	ds.l	2
old_cacr:	ds.l	1
ram_pages:	ds.l	1			; the descriptors of ST RAM's pages
io_page:	ds.l	1			; the RAM at $FF8000
last_screen:	ds.l	1
v_base:		ds.l	1			; the screen the program set
real_base:	ds.l	1			;   and the last we passed on
vbl_return:	ds.l	1
work_sp:	ds.l	1
v_mode:		ds.w	1			; the mode it set: 0 is ST low
last62:		ds.w	1			; the TT's register when last seen
real62:		ds.w	1			;   and as last passed on
last60:		ds.b	1			; the ST's
installed:	ds.b	1
mmu_failed:	ds.b	1			; why not
converting:	ds.b	1			; in ST low: the TT is in TT low
pass_force:	ds.b	1
force_palette:	ds.b	1
vbl_waiting:	ds.b	1			; for the VBL routine to return
vbl_working:	ds.b	1			; it has, and we're drawing
vbl_lost:	ds.b	1
		even
st_palette:	ds.w	16			; the program's colours
pure:		ds.w	16			;   as the TT has them
old_palette:	ds.w	256
vectors:	ds.l	256
tables:		ds.l	1			; the tree: more_memory took it
io_ram:		ds.b	2*1024
		ds.b	8192
work_stack:

	section	text
