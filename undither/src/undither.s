; UNDITHER.TTP - runs an ST low res program on a TT in TT low res, and
; turns its dithering into colours
;
; An ST low screen has 16 colours, and pictures made for it get more by
; dithering: two colours in a chequerboard for the one between them. A TT
; has 256 colours in TT low. This shows an ST low screen there, with
; every chequerboard it finds as the colour it stands for.
;
;   UNDITHER.TTP GAME.PRG    runs the program
;   UNDITHER.TTP TITLE.PI1   shows a Degas or NEOchrome picture, until a
;                            key is pressed
;   UNDITHER.TTP             stays in memory until the TT is reset: any
;                            program that sets ST low is then shown this
;                            way, the desktop in ST low included
;
; Options come first:
;
;   -1 -2 -3   how wide a chequerboard must be to count: one, two or
;              three steps of it side by side. One if not given: that
;              finds the most, and softens some diagonal lines too.
;              -2 and -3 leave those lines alone, and find less.
;   -fN        redraw at most N of the screen's 200 rows a frame: 100
;              if not given. Fewer leaves more of the 68030 for the
;              program, and more keeps up with a screen that is all
;              changing.
;   -c         run the program with the 68030's caches off
;   -q         find the other common dither too: one pixel in four of a
;              second colour, as programs that dither a picture down to
;              16 colours make. Those come out flat, and chequerboards
;              then come out at half their contrast, not flat: there is
;              room in 256 colours for one or the other. It is slower.
;
; The program is not changed, and does not know. It sets the screen's
; address, the resolution and the 16 colours as it would on an ST, and
; draws four planes there. What makes that work is in machine.s: the
; 68030's MMU puts a page of RAM where the video registers are, so what
; the program writes to them is kept and not obeyed, and the vectors are
; moved with VBR, so a program that takes them all over still leaves us
; the VBL. Each frame convert.s looks for the rows of the program's
; screen that have changed and draws them on a screen of our own, the
; one the TT is really showing.
;
; This is the first part: the command line, the picture, and running
; the program.

PHYSTOP		equ	$42e
COOKIES		equ	$5a0

ST_BYTES	equ	32000
TT_LINE		equ	320			; bytes
TT_BYTES	equ	TT_LINE*480
TT_TOP		equ	40*TT_LINE		; 400 lines, in the middle

FILE_BYTES	equ	128+ST_BYTES		; the longer kind: NEOchrome

	mc68000					; until we know it's a TT

	section	text

start:
	movea.l	4(sp),a5			; basepage
	lea	stack,sp
	move.l	$c(a5),d0			; keep only what we use
	add.l	$14(a5),d0
	add.l	$1c(a5),d0
	addi.l	#$100,d0
	move.l	d0,keep
	move.l	d0,-(sp)
	pea	(a5)
	clr.w	-(sp)
	move.w	#$4a,-(sp)			; Mshrink
	trap	#1
	lea	12(sp),sp

	bsr	options
	lea	usage(pc),a0
	tst.b	bad_option
	bne	give_up

	pea	machine(pc)
	move.w	#38,-(sp)			; Supexec
	trap	#14
	addq.l	#6,sp
	lea	not_tt(pc),a0
	tst.b	is_tt
	beq	give_up

	mc68030

	bsr	screen_memory
	lea	no_memory(pc),a0
	beq	give_up
	bsr	more_memory
	lea	no_memory(pc),a0
	beq	give_up

	tst.b	have_name
	beq	resident

	tst.b	is_picture
	beq.s	.mode
	bsr	load_picture
	lea	no_picture(pc),a0
	bne	give_up

.mode:	move.w	#4,-(sp)			; Getrez
	trap	#14
	addq.l	#2,sp
	move.w	d0,old_mode
	beq.s	.low
	moveq	#0,d0
	bsr	set_mode
.low:	pea	install
	move.w	#38,-(sp)
	trap	#14
	addq.l	#6,sp
	tst.b	installed
	bne.s	.go
	bsr	old_mode_back
	bra	not_installed

.go:	moveq	#0,d7
	tst.b	is_picture
	beq.s	.run
	bsr	show
	bra.s	.over
.run:	clr.l	-(sp)				; our own environment
	pea	tail
	pea	name
	clr.w	-(sp)				; load and go
	move.w	#$4b,-(sp)			; Pexec
	trap	#1
	lea	16(sp),sp
	move.l	d0,d7

.over:	pea	remove
	move.w	#38,-(sp)
	trap	#14
	addq.l	#6,sp
	bsr	old_mode_back
	tst.l	d7
	bpl.s	.exit
	lea	no_program(pc),a0		; Pexec couldn't
	bra	give_up
.exit:	move.w	d7,-(sp)
	move.w	#$4c,-(sp)			; Pterm
	trap	#1

; No program was named: stay, and show whatever sets ST low.
resident:
	pea	install
	move.w	#38,-(sp)
	trap	#14
	addq.l	#6,sp
	tst.b	installed
	beq.s	not_installed
	pea	staying(pc)
	move.w	#9,-(sp)			; Cconws
	trap	#1
	addq.l	#6,sp
	clr.w	-(sp)
	move.l	keep,-(sp)
	move.w	#$31,-(sp)			; Ptermres
	trap	#1

; install said no: the vectors were not where TOS has them, or the MMU
; did not do as it was told.
not_installed:
	lea	no_vectors(pc),a0
	tst.b	mmu_taken
	beq.s	.failed
	lea	mmu_in_use(pc),a0
.failed:
	tst.b	mmu_failed
	beq.s	give_up
	lea	no_mmu(pc),a0

; Says why not (a0), waits for a key and leaves.
give_up:
	pea	(a0)
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	pea	any_key(pc)
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	move.w	#7,-(sp)			; Crawcin
	trap	#1
	addq.l	#2,sp
	move.w	#1,-(sp)
	move.w	#$4c,-(sp)
	trap	#1

; Back to the mode we were started in, if that wasn't ST low.
old_mode_back:
	move.w	old_mode,d0
	bne.s	set_mode
	rts

; Sets the screen mode d0, where the screen already is.
set_mode:
	move.w	d0,-(sp)
	pea	-1.w
	pea	-1.w
	move.w	#5,-(sp)			; Setscreen
	trap	#14
	lea	12(sp),sp
	rts

	mc68000

; Reads the command line: the options, then the program's or picture's
; name, then what is left, which is the program's own command line.
options:
	lea	$80(a5),a0
	moveq	#0,d0
	move.b	(a0)+,d0
	cmpi.w	#126,d0
	bls.s	.length
	moveq	#126,d0
.length:
	clr.b	0(a0,d0.w)
.next:	bsr	.blanks
	cmpi.b	#'-',(a0)
	bne.s	.name
	addq.l	#1,a0
	moveq	#0,d0
	move.b	(a0)+,d0
	cmpi.b	#'1',d0
	blo.s	.bad
	cmpi.b	#'3',d0
	bhi.s	.letter
	subi.b	#'0',d0
	move.w	d0,run
	bra.s	.next
.letter:
	ori.b	#$20,d0				; the desktop sends capitals
	cmpi.b	#'c',d0
	bne.s	.four
	st	no_caches
	bra.s	.next
.four:	cmpi.b	#'q',d0
	bne.s	.rows
	st	one_in_four
	bra	.next
.rows:	cmpi.b	#'f',d0
	bne.s	.bad
	moveq	#0,d1
.digit:	moveq	#0,d0
	move.b	(a0),d0
	subi.b	#'0',d0
	cmpi.b	#9,d0
	bhi.s	.number
	addq.l	#1,a0
	mulu	#10,d1
	add.w	d0,d1
	cmpi.w	#200,d1
	bls.s	.digit
	move.w	#200,d1
	bra.s	.digit
.number:
	tst.w	d1
	beq.s	.bad
	move.w	d1,budget
	bra.s	.next
.bad:	st	bad_option
	rts

.name:	tst.b	(a0)
	beq.s	.done
	st	have_name
	lea	name,a1
.letters:
	move.b	(a0)+,d0
	beq.s	.ended
	cmpi.b	#' ',d0
	beq.s	.named
	move.b	d0,(a1)+
	bra.s	.letters
.ended:	subq.l	#1,a0
.named:	clr.b	(a1)

	move.l	a1,d0				; a picture, by its name?
	subi.l	#name,d0
	subq.l	#4,d0
	blt.s	.tail
	move.b	-4(a1),d0
	lsl.w	#8,d0
	move.b	-3(a1),d0
	swap	d0
	move.b	-2(a1),d0
	lsl.w	#8,d0
	move.b	-1(a1),d0
	andi.l	#$ffdfdfdf,d0			; in capitals
	cmpi.l	#'.NEO',d0
	seq	is_neo
	beq.s	.picture
	cmpi.l	#'.PI1'&$ffdfdfdf,d0
	bne.s	.tail
.picture:
	st	is_picture

.tail:	bsr	.blanks
	lea	tail+1,a1
	moveq	#0,d1
.rest:	move.b	(a0)+,(a1)+
	beq.s	.counted
	addq.b	#1,d1
	bra.s	.rest
.counted:
	move.b	d1,tail
.done:	rts

.blanks:
	cmpi.b	#' ',(a0)
	bne.s	.found
	addq.l	#1,a0
	bra.s	.blanks
.found:	rts

; In supervisor mode: is this a TT, and how much ST RAM has it?
machine:
	move.l	PHYSTOP.w,st_top
	move.l	COOKIES.w,d0
	beq.s	.done
	movea.l	d0,a0
.jar:	move.l	(a0)+,d0
	beq.s	.done
	move.l	(a0)+,d1
	cmpi.l	#'PMMU',d0			; a program that has the MMU
	bne.s	.model				;   says so with this
	st	mmu_taken
.model:	cmpi.l	#'_MCH',d0
	bne.s	.jar
	swap	d1
	cmpi.w	#2,d1
	seq	is_tt
	bra.s	.jar
.done:	rts

	mc68030

; Takes the screen the TT will show from the top of ST RAM, as far from
; the program as it can be: the largest free block is taken in two parts
; and the lower one given back. Z set if there isn't the room.
screen_memory:
	clr.w	-(sp)				; ST RAM only
	pea	-1.w				; how much, in one piece?
	move.w	#$44,-(sp)			; Mxalloc
	trap	#1
	addq.l	#8,sp
	move.l	d0,d3
	subi.l	#TT_BYTES+16,d3
	blt.s	.none
	andi.w	#$fffc,d3
	moveq	#0,d4
	tst.l	d3
	beq.s	.top
	clr.w	-(sp)
	move.l	d3,-(sp)
	move.w	#$44,-(sp)
	trap	#1
	addq.l	#8,sp
	move.l	d0,d4
.top:	clr.w	-(sp)
	pea	TT_BYTES+16
	move.w	#$44,-(sp)
	trap	#1
	addq.l	#8,sp
	tst.l	d0
	beq.s	.low
	addi.l	#15,d0				; the TT's screen address has no
	andi.w	#$fff0,d0			;   low three bits
.low:	move.l	d0,tt_screen
	tst.l	d4
	beq.s	.none
	move.l	d4,-(sp)
	move.w	#$49,-(sp)			; Mfree
	trap	#1
	addq.l	#6,sp
.none:	tst.l	tt_screen
	rts

; The rest of what we need, from TT RAM where there is some, and no more
; of it than this TT and these options call for, as a program that loads
; there itself may need nearly all of 4MB: the MMU's tables, which go by
; how much ST RAM there is, and with -q the rows that convert.s keeps for
; it. Z set if there isn't the room.
more_memory:
	move.l	st_top,d0
	addi.l	#$3ffff,d0
	moveq	#18,d1
	lsr.l	d1,d0
	cmpi.w	#MAX_CHUNKS,d0
	bls.s	.chunks
	moveq	#MAX_CHUNKS,d0
.chunks:
	moveq	#10,d1
	lsl.l	d1,d0
	addi.l	#16+1024+256+1024,d0
	bsr	.take
	move.l	d0,tables
	beq.s	.done
	tst.b	one_in_four
	beq.s	.enough
	move.l	#FOUR_BYTES,d0
	bsr	.take
	tst.l	d0
	beq.s	.done
	movea.l	d0,a0				; nothing there to start with
	move.w	#FOUR_BYTES/4-1,d1
.clear:	clr.l	(a0)+
	dbf	d1,.clear
	addi.l	#160,d0				; and a row of nothing before
	move.l	d0,flips_down			;   the first
	addi.l	#200*160,d0
	move.l	d0,flips_up
	addi.l	#200*160,d0
	move.l	d0,differ1
	addi.l	#200*DIFFER+4,d0
	move.l	d0,differ2
.enough:
	moveq	#1,d0
.done:	rts
.take:	move.l	d0,-(sp)
	move.w	#$48,-(sp)			; Malloc
	trap	#1
	addq.l	#6,sp
	rts

; Reads the picture and finds its colours and its screen. Z set if it
; is one we can show: ST low, and not packed.
load_picture:
	pea	FILE_BYTES
	move.w	#$48,-(sp)			; Malloc
	trap	#1
	addq.l	#6,sp
	move.l	d0,picture
	bne.s	.room
	moveq	#-1,d0
	rts
.room:	clr.w	-(sp)
	pea	name
	move.w	#$3d,-(sp)			; Fopen
	trap	#1
	addq.l	#8,sp
	move.l	d0,d3
	bmi.s	.done
	move.l	picture,-(sp)
	pea	FILE_BYTES
	move.w	d3,-(sp)
	move.w	#$3f,-(sp)			; Fread
	trap	#1
	lea	12(sp),sp
	move.l	d0,d4
	move.w	d3,-(sp)
	move.w	#$3e,-(sp)			; Fclose
	trap	#1
	addq.l	#4,sp
	movea.l	picture,a0
	tst.b	is_neo
	bne.s	.neo
	cmpi.l	#34+ST_BYTES,d4			; Degas: mode, colours, screen
	blt.s	.bad
	tst.w	(a0)+
	bne.s	.bad
	move.l	a0,picture_colours
	lea	32(a0),a0
	bra.s	.good
.neo:	cmpi.l	#FILE_BYTES,d4			; NEOchrome: the colours are
	blt.s	.bad				;   4 bytes in, the screen 128
	tst.w	2(a0)
	bne.s	.bad
	addq.l	#4,a0
	move.l	a0,picture_colours
	lea	124(a0),a0
.good:	move.l	a0,picture_screen
	moveq	#0,d0
	rts
.bad:	moveq	#-1,d0
.done:	rts

; Shows the picture as an ST program would: its colours with Setpalette,
; and its 32000 bytes copied to the screen.
show:
	pea	clear(pc)
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	lea	old_colours,a3
	moveq	#0,d3
.old:	move.w	#-1,-(sp)
	move.w	d3,-(sp)
	move.w	#7,-(sp)			; Setcolor: what is it now?
	trap	#14
	addq.l	#6,sp
	move.w	d0,(a3)+
	addq.w	#1,d3
	cmpi.w	#16,d3
	bne.s	.old
	move.l	picture_colours,-(sp)
	move.w	#6,-(sp)			; Setpalette
	trap	#14
	addq.l	#6,sp
	move.w	#2,-(sp)			; Physbase
	trap	#14
	addq.l	#2,sp
	movea.l	d0,a1
	movea.l	picture_screen,a0
	move.w	#ST_BYTES/4-1,d0
.copy:	move.l	(a0)+,(a1)+
	dbf	d0,.copy
	move.w	#7,-(sp)			; Crawcin
	trap	#1
	addq.l	#2,sp
	pea	old_colours
	move.w	#6,-(sp)
	trap	#14
	addq.l	#6,sp
	pea	clear(pc)
	move.w	#9,-(sp)
	trap	#1
	addq.l	#6,sp
	move.w	#37,-(sp)			; Vsync: the colours are set
	trap	#14				;   in the VBL
	addq.l	#2,sp
	rts

	include	"machine.s"
	include	"convert.s"

usage:	dc.b	'UNDITHER: ST low res on a TT, with its dithering',13,10
	dc.b	'turned into colours.',13,10,10
	dc.b	'  undither [-1|-2|-3] [-q] [-fN] [-c]',13,10
	dc.b	'           program',13,10,10
	dc.b	'-1 to -3: how wide a chequerboard counts',13,10
	dc.b	'-fN: redraw N rows a frame at most',13,10
	dc.b	'-c: caches off',13,10
	dc.b	'-q: one pixel in four as well',13,10
	dc.b	'Or a .PI1 or .NEO picture to show, or',13,10
	dc.b	'nothing, to stay in memory.',13,10,0
not_tt:	dc.b	'UNDITHER needs a TT.',13,10,0
no_memory:
	dc.b	'UNDITHER needs 150K of ST RAM free.',13,10,0
no_vectors:
	dc.b	'UNDITHER is here already, or another',13,10
	dc.b	'program has moved the vectors.',13,10,0
mmu_in_use:
	dc.b	'Another program is using the 68030''s',13,10
	dc.b	'MMU.',13,10,0
no_mmu:	dc.b	'The 68030''s MMU did not do as it was',13,10
	dc.b	'told. Is this an emulator with its MMU',13,10
	dc.b	'turned off?',13,10,0
no_picture:
	dc.b	'Not an ST low picture, unpacked.',13,10,0
no_program:
	dc.b	'UNDITHER could not run that.',13,10,0
staying:
	dc.b	'UNDITHER: ST low res is now undithered.',13,10,0
any_key:
	dc.b	'Press a key.',13,10,0
clear:	dc.b	27,'E',27,'f',0			; clear, and no cursor
	even

	section	data

run:	dc.w	1				; steps of chequerboard that count
budget:	dc.w	100				; rows redrawn a frame, at most

	section	bss

keep:		ds.l	1			; bytes of us, for Ptermres
st_top:		ds.l	1			; where ST RAM ends
tt_screen:	ds.l	1			; the screen the TT shows
picture:	ds.l	1			; the file, as read
picture_colours: ds.l	1
picture_screen:	ds.l	1
old_mode:	ds.w	1
old_colours:	ds.w	16
bad_option:	ds.b	1
have_name:	ds.b	1
is_picture:	ds.b	1
is_neo:		ds.b	1
is_tt:		ds.b	1
mmu_taken:	ds.b	1			; by another program
no_caches:	ds.b	1
one_in_four:	ds.b	1			; -q
name:		ds.b	128
tail:		ds.b	130
		even
		ds.b	4096
stack:
