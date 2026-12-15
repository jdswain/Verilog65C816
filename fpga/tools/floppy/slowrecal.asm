********************************************************************************
* slowrecal - drive 0's head back out at the slowest step rate (32 ms a step: *
* 250 kbit/s, SRT 0), three RECALIBRATEs, each up to 8 s                       *
*                                                                              *
*   $3020  each RECALIBRATE: ST0 PCN ST3 (20 00 3x: at track 0; 70: never)    *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800
	dor  = fdc+2
	msr  = fdc+4
	fifo = fdc+5
	ccr  = fdc+7
	res  = $3000
	dorv = res+$f1
	n3   = res+$f2

	longa = off
	longi = on

start	php
	sei
	phb
	lda #0
	pha
	plb
	ldx #0
clr	stz res,x
	inx
	cpx #$100
	bne clr
	stz res+2
	lda #$34
	sta dorv
	jsr reinit
	lda #2
	sta ccr			;250 kbit/s: step times doubled
	lda #$03		;SPECIFY: SRT 0 (32 ms), HUT F, HLT 1, non-DMA
	jsr fcmd
	lda #$0f
	jsr fcmd
	lda #$03
	jsr fcmd
	ldx #500
	jsr delayms
	ldy #$20
	lda #3
	sta n3
rc1	phy
	lda #$07
	jsr fcmd
	lda res+2
	jsr fcmd
	jsr slowseek
	ply
	lda res+$f8
	sta res,y
	iny
	lda res+$f9
	sta res,y
	iny
	phy
	jsr sds
	ply
	sta res,y
	iny
	iny
	dec n3
	bne rc1
	lda #$04
	sta dor
	plb
	plp
	rtl

;;; SENSE INTERRUPT STATUS each 10 ms until it answers, 8 s at most
slowseek ldx #800
ss1	phx
	ldx #10
	jsr delayms
	jsr sense
	plx
	lda res+$f8
	cmp #$80
	bne ss2
	dex
	bne ss1
ss2	rts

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
