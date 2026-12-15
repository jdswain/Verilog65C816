********************************************************************************
* steptest - drive 0's head out to cylinder 79 and back, 40 times (about 40 s), *
* both motor lines on, 6 ms steps (250 kbit/s rate); track 0     *
* checked at each end. Returns to MiniMon with the motors off.                 *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3020  round trips (16 bit)                                                *
*   $3022  times track 0 was on at 79 (16 bit, 0)                              *
*   $3024  times track 0 was off at 0 (16 bit, 0)                              *
*   $3026  seeks that never ended (16 bit, 0)                                  *
*   $3028  RECALIBRATE first: ST0 PCN (20 00)                                  *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	scc_actl  = $0822	;RR0 with the pointer at 0: bit 0 a character
	scc_adata = $0823
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off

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
	lda #$34		;motors A and B, drive 0
	sta dorv
	jsr reinit
	lda #2
	sta ccr			;250 kbit/s: SRT D = 6 ms steps
	jsr recal
	lda res+$f8
	sta res+$28
	lda res+$f9
	sta res+$29

trip	lda #79
	jsr seekto
	jsr sds
	and #$10
	beq tr1
	rep #$20
	longa = on
	inc res+$22
	sep #$20
	longa = off
tr1	lda #0
	jsr seekto
	jsr sds
	and #$10
	bne tr2
	rep #$20
	longa = on
	inc res+$24
	sep #$20
	longa = off
tr2	rep #$20
	longa = on
	inc res+$20
	sep #$20
	longa = off
	lda res+$20		;40 round trips
	cmp #40
	bne trip

	lda #$04		;motors off
	sta dor
	plb
	plp
	rtl

;;; SEEK drive 0 to cylinder A and wait for its end; counts a timeout
seekto	pha
	lda #$0f
	jsr fcmd
	lda #0
	jsr fcmd
	pla
	jsr fcmd
	jsr waitseek
	lda res+$f8
	cmp #$80
	bne st1
	rep #$20
	longa = on
	inc res+$26
	sep #$20
	longa = off
st1	rts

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
