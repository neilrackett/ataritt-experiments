; GO.TOS - runs the command line in GO.INF
;
; Hatari can start a program as it boots, but not give it a command line.
; This is started instead: it reads GO.INF from the same folder, a line
; with a program's name and what to pass it, and runs that. make tt uses
; it to start UNDITHER.TTP with a program or a picture.

	section	text

start:
	movea.l	4(sp),a5
	lea	stack,sp
	move.l	$c(a5),d0
	add.l	$14(a5),d0
	add.l	$1c(a5),d0
	addi.l	#$100,d0
	move.l	d0,-(sp)
	pea	(a5)
	clr.w	-(sp)
	move.w	#$4a,-(sp)			; Mshrink
	trap	#1
	lea	12(sp),sp

	clr.w	-(sp)
	pea	inf(pc)
	move.w	#$3d,-(sp)			; Fopen
	trap	#1
	addq.l	#8,sp
	move.l	d0,d3
	bmi.s	.exit
	pea	line
	pea	250.w
	move.w	d3,-(sp)
	move.w	#$3f,-(sp)			; Fread
	trap	#1
	lea	12(sp),sp
	move.l	d0,d4
	bmi.s	.exit
	move.w	d3,-(sp)
	move.w	#$3e,-(sp)			; Fclose
	trap	#1
	addq.l	#4,sp

	lea	line,a0				; the name, to the first space
	clr.b	0(a0,d4.w)
	movea.l	a0,a1
.name:	move.b	(a1)+,d0
	cmpi.b	#' ',d0
	bhi.s	.name
	clr.b	-1(a1)
	lea	tail+1,a2			; the rest, to the end of the line
	moveq	#0,d1
	cmpi.b	#' ',d0
	bne.s	.run
.tail:	move.b	(a1)+,d0
	cmpi.b	#' ',d0
	blo.s	.run
	move.b	d0,(a2)+
	addq.b	#1,d1
	bra.s	.tail
.run:	clr.b	(a2)
	move.b	d1,tail
	clr.l	-(sp)
	pea	tail
	pea	line
	clr.w	-(sp)
	move.w	#$4b,-(sp)			; Pexec
	trap	#1
	lea	16(sp),sp
.exit:	clr.w	-(sp)
	trap	#1

inf:	dc.b	'GO.INF',0
	even

	section	bss

line:	ds.b	256
tail:	ds.b	256
	ds.b	2048
stack:
