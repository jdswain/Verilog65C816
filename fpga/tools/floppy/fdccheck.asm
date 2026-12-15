********************************************************************************
* fdccheck - the 82077AA in slot 0, PC-AT register set, its answers left in   *
* memory at $3000; no drive needed, the motors and drive selects stay off      *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; returns to MiniMon.   *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3010  registers 0-7 as found                                              *
*   $3018  registers 0-7 after a hardware reset (the bus's RES)                *
*   $3020  MSR after DOR = $04 (expect $80), $3021 the polls it took (16 bit)  *
*   $3030  four SENSE INTERRUPT STATUS 10 ms on, 4 bytes each (expect C0 00,  *
*          C1 00, C2 00, C3 00; a lone 80 is "no interrupt pending")           *
*   $3040  VERSION (expect 90)                                                 *
*   $3050  DUMPREG after SPECIFY A5 5B: bytes 5, 6 = A5 5B                     *
*   $3060  DUMPREG after SPECIFY 5A A4: bytes 5, 6 = 5A A4                     *
*   $3070  MSR at the end (expect 80)                                          *
* DOR's DMA gate (bit 3) stays off, so INT and DRQ stay off the bus.           *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	extc = $0340		;write bit 0: hold RES asserted to the cards
	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2
	msr  = fdc+4
	fifo = fdc+5
	res  = $3000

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
	cpx #$100
	bne clr

	;; the registers as found
	ldx #0
rd1	lda fdc,x
	sta res+$10,x
	inx
	cpx #8
	bne rd1

	;; a hardware reset: RES held about 1 ms, then the registers again
	lda #1
	sta extc
	ldx #1
	jsr delayms
	stz extc
	ldx #1
	jsr delayms
	ldx #0
rd2	lda fdc,x
	sta res+$18,x
	inx
	cpx #8
	bne rd2

	;; out of the software reset, DMA gate off: wait for RQM
	lda #$04
	sta dor
	ldx #0
w1	lda msr
	bmi w1ok
	inx
	bne w1
w1ok	sta res+$20
	stx res+$21

	;; the four reset interrupts, one SENSE INTERRUPT STATUS each, once the
	;; drive poll (every 1-4 ms with the data rate) has raised them
	ldx #10
	jsr delayms
	ldy #$30
	lda #$08
	jsr fcmd
	jsr fres
	ldy #$34
	lda #$08
	jsr fcmd
	jsr fres
	ldy #$38
	lda #$08
	jsr fcmd
	jsr fres
	ldy #$3c
	lda #$08
	jsr fcmd
	jsr fres

	;; VERSION
	ldy #$40
	lda #$10
	jsr fcmd
	jsr fres

	;; SPECIFY A5 5B, then DUMPREG; SPECIFY 5A A4, DUMPREG: each data line
	;; both ways, written and read back
	lda #$03
	jsr fcmd
	lda #$a5
	jsr fcmd
	lda #$5b
	jsr fcmd
	ldy #$50
	lda #$0e
	jsr fcmd
	jsr fres
	lda #$03
	jsr fcmd
	lda #$5a
	jsr fcmd
	lda #$a4
	jsr fcmd
	ldy #$60
	lda #$0e
	jsr fcmd
	jsr fres

	lda msr
	sta res+$70

	plb
	plp
	rtl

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

;;; The result phase into res+Y on, 16 bytes at most: ends when the FDC is
;;; ready for a command again.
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
dm1	ldy #8100
dm2	dey
	bne dm2
	dex
	bne dm1
	ply
	rts
