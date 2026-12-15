********************************************************************************
* msrtime - the 82077AA's MSR read back to back (about 1 us apart, 64 reads)  *
* right after FIFO accesses, to see how long it shows its old state           *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; returns at once,    *
* the motors off.                                                              *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3010  4 SENSE INTERRUPT STATUS after the reset                            *
*   $3100  MSR x64 right after writing SENSE INTERRUPT STATUS ($08)            *
*   $3140  its result, read with pauses (80: none pending)                     *
*   $3180  MSR x64 right after writing SPECIFY's first byte ($03)              *
*   $31C0  MSR x64 right after writing its second ($DF)                        *
*   $3200  MSR x64 right after writing its last ($03): no result phase         *
*   $3240  RECALIBRATE, then 300 ms, then SENSE INTERRUPT STATUS written:      *
*          MSR x64 right after reading its first result byte                   *
*   $3280  the first byte (ST0), $3281 the second (PCN), read with a pause     *
*   $32C0  MSR x64 right after reading the second                              *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off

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

	;; SENSE INTERRUPT STATUS written, MSR at once
	jsr ready
	lda #$08
	sta fifo
	ldy #$100
	jsr sample
	jsr pause
	jsr pause
	ldy #$140
	jsr fres

	;; SPECIFY, a byte at a time, MSR at once after each
	jsr ready
	lda #$03
	sta fifo
	ldy #$180
	jsr sample
	jsr ready
	lda #$df
	sta fifo
	ldy #$1c0
	jsr sample
	jsr ready
	lda #$03
	sta fifo
	ldy #$200
	jsr sample

	;; RECALIBRATE; its SENSE INTERRUPT STATUS's result read, MSR at once
	jsr pause
	lda #$07
	jsr fcmd
	lda #0
	jsr fcmd
	ldx #300
	jsr delayms
	lda #$08
	jsr fcmd
	jsr pause
	jsr pause
	lda fifo
	sta res+$280
	ldy #$240
	jsr sample
	jsr pause
	lda fifo
	sta res+$281
	ldy #$2c0
	jsr sample

	lda #$04		;motors off
	sta dor
	plb
	plp
	rtl

;;; Until MSR shows RQM with DIO clear (ready for a command byte); X kept
ready	phx
	ldx #0
rd1	lda msr
	and #$c0
	cmp #$80
	beq rd2
	dex
	bne rd1
	inc res+0
rd2	plx
	rts

;;; MSR 64 times, as fast as it reads, into res+Y on
sample	ldx #64
sa1	lda msr
	sta res,y
	iny
	dex
	bne sa1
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
