********************************************************************************
* drvmap - drive 0's head stepped out cylinder by cylinder, a READ ID at each *
* (500 kbit/s), 6 ms steps, both motor lines on; stops at the first READ ID   *
* that fails or finds another cylinder, then RECALIBRATEs. Reads only.        *
*                                                                              *
*   $2F80  the (cylinder, head) pairs to visit, $FF ends                       *
*   $3020  RECALIBRATE twice: ST0 PCN ST0 PCN, then ST3                        *
*   $3028  the last RECALIBRATE: ST0 PCN, then ST3                             *
*   $3030  pairs visited                                                       *
*   $3100  each: C H, SEEK's ST0 PCN, READ ID's ST0 ST1 ST2 C H R N, FF if it  *
*          never ended (16 bytes)                                              *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	plist = $2f80
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off
	pidx = res+$f4		;the pair in hand, as its offset (16 bit)
	tcyl = res+$f6
	thd  = res+$f7

	longa = off
	longi = on

start	php
	sei
	phb
	lda #0
	pha
	plb			;data bank 0
	ldx #0
clr	stz res,x
	inx
	cpx #$400
	bne clr
	stz res+2		;drive 0

	lda #$34
	sta dorv
	jsr reinit
	jsr slow
	ldx #500
	jsr delayms		;the motor up to speed
	jsr recal
	lda res+$f8
	sta res+$20
	lda res+$f9
	sta res+$21
	jsr recal
	lda res+$f8
	sta res+$22
	lda res+$f9
	sta res+$23
	jsr sds
	sta res+$24
	lda res+$22
	cmp #$20
	beq go0
	jmp fin			;not at track 0: no further
go0

	ldx #0
	stx pidx
	ldy #$100		;Y = the record
pr1	ldx pidx
	lda plist,x
	cmp #$ff
	bne pr0
	jmp fin
pr0
	sta tcyl
	sta res,y
	lda plist+1,x
	sta thd
	sta res+1,y
	inx
	inx
	stx pidx
	inc res+$30
	lda #$0f		;SEEK
	jsr fcmd
	lda thd
	asl a
	asl a
	jsr fcmd
	lda tcyl
	jsr fcmd
	phy
	jsr waitseek
	ply
	lda res+$f8
	sta res+2,y
	lda res+$f9
	sta res+3,y
	ldx #20
	jsr delayms		;the head settled
	stz ccr
	lda #$4a		;READ ID
	jsr fcmd
	lda thd
	asl a
	asl a
	jsr fcmd
	ldx #1000
	jsr waitres
	bcs pr8
	iny
	iny
	iny
	iny
	phy
	jsr fres
	ply
	dey
	dey
	dey
	dey
	lda res+4,y		;ST0: ended normally?
	and #$c0
	bne prx
	lda res+7,y		;the cylinder it found
	cmp tcyl
	bne prx
	ldx #16			;on to the next record (tay would take B as
pr2	iny			;Y's high byte)
	dex
	bne pr2
	jmp pr1
prx	jmp fin
pr8	lda #$ff
	sta res+11,y
	jsr reinit
	jsr slow

fin	jsr recal
	lda res+$f8
	sta res+$28
	lda res+$f9
	sta res+$29
	jsr sds
	sta res+$2a
	lda #$04		;motors off
	sta dor
	plb
	plp
	rtl

;;; SPECIFY 6 ms steps, HUT F, HLT 1, non-DMA (after reinit's 3 ms)
slow	lda #$03
	jsr fcmd
	lda #$af
	jsr fcmd
	lda #$03
	jmp fcmd

;;; RECALIBRATE the drive, then wait for its seek end
recal	lda #$07
	jsr fcmd
	lda res+2
	jsr fcmd
	jmp waitseek

;;; SENSE DRIVE STATUS: A = ST3
sds	lda #$04
	jsr fcmd
	lda res+2
	jsr fcmd
	phy
	stz res+$fa
	ldy #$fa
	jsr fres
	ply
	lda res+$fa
	rts

;;; After a RECALIBRATE or SEEK: SENSE INTERRUPT STATUS each ms until it
;;; answers, 3 s at most. ST0 and PCN at res+$F8 (80 00: it never did).
waitseek ldx #3000
ws1	phx
	ldx #1
	jsr delayms
	jsr sense
	plx
	lda res+$f8
	cmp #$80
	bne ws2
	dex
	bne ws1
ws2	rts

;;; SENSE INTERRUPT STATUS into res+$F8, $F9 ($80 alone: none pending)
sense	stz res+$f8
	stz res+$f9
	phy
	lda #$08
	jsr fcmd
	ldy #$f8
	jsr fres
	ply
	rts

;;; The controller reset (the motor bits kept), its four reset interrupts
;;; taken, then implied seek, FIFO on, polling off, 3 ms steps, non-DMA,
;;; 500 kbit/s
reinit	lda dorv
	and #$fb
	sta dor
	ldx #1
	jsr delayms
	lda dorv
	sta dor
	ldx #10
	jsr delayms
	phy
	ldy #$10
	lda #$08
	jsr fcmd
	jsr fres
	lda #$08
	jsr fcmd
	jsr fres
	lda #$08
	jsr fcmd
	jsr fres
	lda #$08
	jsr fcmd
	jsr fres
	ply
	lda #$13
	jsr fcmd
	lda #0
	jsr fcmd
	lda #$50
	jsr fcmd
	lda #0
	jsr fcmd
	lda #$03
	jsr fcmd
	lda #$df
	jsr fcmd
	lda #$03
	jsr fcmd
	stz ccr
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

;;; A = a command byte: wait for RQM with DIO clear, then write it.
fcmd	pha
	ldx #0
fc1	lda msr
	and #$c0
	cmp #$80
	beq fc2
	inx
	bne fc1
	pla
	sta res+1
	inc res+0
	rts
fc2	pla
	sta fifo
	jmp pause

;;; The result phase into res+Y on, to the next 16-byte boundary at most:
;;; ends when the FDC is ready for a command again.
fres	ldx #0
fr1	lda msr
	and #$c0
	cmp #$c0
	beq fr2
	cmp #$80
	beq fr3
	inx
	bne fr1
	inc res+0
fr3	rts
fr2	lda fifo
	sta res,y
	jsr pause
	iny
	tya
	and #$0f
	bne fres
	rts

;;; About 25 us, for MSR to settle after a FIFO access (5 cycles a loop at
;;; 40.5 MHz); X and Y kept.
pause	phy
	ldy #200
pa1	dey
	bne pa1
	ply
	rts

;;; X milliseconds, roughly
delayms	phy
dm3	ldy #8100
dm4	dey
	bne dm4
	dex
	bne dm3
	ply
	rts
