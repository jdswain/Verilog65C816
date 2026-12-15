********************************************************************************
* inttest - the 82077AA's INT through U9 and JP8 onto the card IRQ# line,      *
* drive 0, both motor lines on                                                 *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; returns in about     *
* 2 s, the motors off, the ROM mapped back at $E000. Moves the head only.      *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3010  4 SENSE INTERRUPT STATUS after the reset                            *
*   $301C  SEEK to 20 (gate off, polled): ST0 PCN (20 14)                      *
*  Polled: the line seen through ISTAT, interrupts off                         *
*   $3020  gate off, idle: $0340, ISTAT, IMASK (00, bit 3 clear, FF)           *
*   $3023  gate on, idle: $0340, ISTAT (00, bit 3 clear)                       *
*   $3026  RECALIBRATE from 20, gate on: ms until ISTAT bit 3 (16 bit), then   *
*          $0340, ISTAT, MSR at that moment (01, bit 3 set, 81 or 80);         *
*          $302B FF if it never came in 3 s                                    *
*   $302C  SENSE INTERRUPT STATUS: ST0 PCN (20 00), then $0340 and ISTAT       *
*          (00, bit 3 clear: the INT cleared)                                  *
*  Taken: a real IRQ, only the card line unmasked                              *
*   $3040  IMASK as found; $3041 the IRQ vector read back with the RAM in      *
*   $3043  in the handler: ISTAT, $0340, MSR; $3046 interrupts taken (1)       *
*   $3048  ms from SEEK to 10 until the handler ran (16 bit); $304A FF: none   *
*          in 3 s; $304B FF: the vector didn't read back, nothing tried        *
*   $304C  SENSE INTERRUPT STATUS after: ST0 PCN (20 0A); $304E ISTAT then    *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	sysc  = $0300		;bit 0: 1 the boot ROM at $E000, 0 the SDRAM under it
	extc  = $0340		;read bit 0: a card is asserting IRQ#
	ist   = $0440		;ISTAT: bit 3 the cards' IRQ#
	imask = $0441		;1 = that source reaches IRQ
	irqv  = $ffee		;the native IRQ vector
	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off
	ms   = res+$f4		;a wait's ms (16 bit)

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
	stz res+2		;drive 0

	lda #$34		;motors on, drive 0, the gate off
	sta dorv
	jsr reinit
	jsr recal
	lda #20
	jsr seekto
	lda res+$f8
	sta res+$1c
	lda res+$f9
	sta res+$1d

	;; polled: idle with the gate off, then on
	lda extc
	sta res+$20
	lda ist
	sta res+$21
	lda imask
	sta res+$22
	lda dorv
	ora #$08
	sta dor
	ldx #2
	jsr delayms
	lda extc
	sta res+$23
	lda ist
	sta res+$24

	;; RECALIBRATE with the gate on: INT at its end, onto the card line
	lda #$07
	jsr fcmd
	lda res+2
	jsr fcmd
	jsr waitist
	lda ms
	sta res+$26
	lda ms+1
	sta res+$27
	lda extc
	sta res+$28
	lda ist
	sta res+$29
	lda msr
	sta res+$2a
	bcc pi1
	lda #$ff
	sta res+$2b
pi1	jsr sense
	lda res+$f8
	sta res+$2c
	lda res+$f9
	sta res+$2d
	lda extc
	sta res+$2e
	lda ist
	sta res+$2f
	lda dorv
	sta dor			;the gate off

	;; taken: the vector in the SDRAM under the ROM, only the card line
	;; unmasked, the RAM mapped in just for the wait
	lda imask
	sta res+$40
	lda #$08
	sta imask
	ldx #handler
	stx irqv		;writes always go to the SDRAM
	stz sysc		;the SDRAM at $E000
	ldx irqv
	stx res+$41
	cpx #handler
	beq tk1
	lda #1
	sta sysc		;the ROM back
	lda #$ff
	sta res+$4b
	bra tk4
tk1	lda dorv
	ora #$08
	sta dor			;the gate on
	lda #$0f		;SEEK to 10
	jsr fcmd
	lda res+2
	jsr fcmd
	lda #10
	jsr fcmd
	stz ms
	stz ms+1
	cli
tk2	lda res+$46
	bne tk3
	ldx #1
	jsr delayms
	inc ms
	bne tk5
	inc ms+1
tk5	lda ms+1
	cmp #$0c		;about 3 s
	bne tk2
	lda #$ff
	sta res+$4a
tk3	sei
	lda dorv
	sta dor			;the gate off (the handler did, if it ran)
	lda #1
	sta sysc		;the ROM back
	lda ms
	sta res+$48
	lda ms+1
	sta res+$49
	ldx #300
	jsr delayms		;the seek's end, if there was no interrupt
	jsr sense
	lda res+$f8
	sta res+$4c
	lda res+$f9
	sta res+$4d
	lda ist
	sta res+$4e
tk4	lda res+$40
	sta imask

	;; the head back to 0, the motors off
	jsr recal
	lda #$04
	sta dor
	plb
	plp
	rtl

;;; The IRQ: what it saw, then the gate off, which takes INT off the line
handler	pha
	lda ist
	sta res+$43
	lda extc
	sta res+$44
	lda msr
	sta res+$45
	lda dorv
	sta dor
	inc res+$46
	pla
	rti

;;; Until ISTAT bit 3 (the card line), about 3 s at most: carry clear if it
;;; came; the ms it took in ms
waitist	stz ms
	stz ms+1
wi1	ldy #4000
wi2	lda ist
	and #$08
	bne wi3
	dey
	bne wi2
	inc ms
	bne wi4
	inc ms+1
wi4	lda ms+1
	cmp #$0c
	bne wi1
	sec
	rts
wi3	clc
	rts

;;; SEEK drive 0 to cylinder A, then wait for its end (the gate off: polled)
seekto	pha
	lda #$0f
	jsr fcmd
	lda res+2
	jsr fcmd
	pla
	jsr fcmd
	jmp waitseek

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
