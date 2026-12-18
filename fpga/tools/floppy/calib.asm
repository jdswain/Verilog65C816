* calib - waitres's count against the clock: "a", waitres 10000 with the FDC
* idle (never a result phase), "b", waitres 20000, "c"

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800
	msr  = fdc+4
	scc_bctl  = $0820
	scc_bdata = $0821

	longa = off
	longi = on

start	php
	sei
	lda #'a'
	jsr putc
	ldx #10000
	jsr waitres
	lda #'b'
	jsr putc
	ldx #20000
	jsr waitres
	lda #'c'
	jsr putc
	plp
	rtl

;;; A character out on the serial port
putc	pha
pc1	lda scc_bctl
	and #$04
	beq pc1
	pla
	sta scc_bdata
	rts

;;; Until the result phase (MSR RQM, DIO, busy), X ms at most: carry set if
;;; it never came. Y kept.
waitres	phy
wr1	ldy #1000
wr2	lda msr
	and #$d0
	cmp #$d0
	beq wr3
	dey
	bne wr2
	dex
	bne wr1
	ply
	sec
	rts
wr3	ply
	clc
	rts

