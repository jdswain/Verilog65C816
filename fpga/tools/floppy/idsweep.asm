********************************************************************************
* idsweep - the sector headers of cylinder 0 on drive 0, both motor lines on: *
* 24 READ IDs at each head, at the data rate in $2FFF (0 500k, 2 250k, 3 1M) *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; returns in about     *
* 10 s, the motors off. Reads only.                                            *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3020  RECALIBRATE twice: ST0 PCN ST0 PCN (20 00 20 00)                    *
*   $3100  head 0: 24 READ IDs, 8 bytes each: ST0 ST1 ST2 C H R N, +7 FF if it *
*          never ended                                                         *
*   $3200  head 1, the same                                                    *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	rate = $2fff
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off
	cnt  = res+$f2		;READ IDs left
	hd   = res+$f3		;the head, as READ ID's second byte (0 or 4)

	longa = off
	longi = on

;;; Entered by MiniMon's go: native, A 8 bit, X and Y 16 bit, a long call.
start	php
	sei
	phb
	lda #0
	pha
	plb			;data bank 0
	ldx #0
clr	stz res,x
	inx
	cpx #$300
	bne clr
	stz res+2		;drive 0

	lda #$34
	sta dorv
	jsr reinit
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
	ldx #500
	jsr delayms		;the motor up to speed

	stz hd
	ldy #$100
	jsr sweep
	lda #4
	sta hd
	ldy #$200
	jsr sweep

	lda #$04		;motors off, the gate off
	sta dor
	plb
	plp
	rtl

;;; 24 READ IDs at head hd, the results from res+Y on
sweep	lda #24
	sta cnt
sw1	lda rate
	sta ccr
	lda #$4a
	jsr fcmd
	lda hd
	jsr fcmd
	ldx #1000
	jsr waitres
	bcs sw2
	phy
	jsr fres
	ply
	bra sw3
sw2	lda #$ff
	sta res+7,y
	jsr reinit
sw3	iny			;Y on 8 (tya/tay would take B as its high byte)
	iny
	iny
	iny
	iny
	iny
	iny
	iny
	dec cnt
	bne sw1
	rts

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
