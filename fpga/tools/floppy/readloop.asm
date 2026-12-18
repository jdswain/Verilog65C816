********************************************************************************
* readloop - READ ID on drive 0 over and over, both motor lines on, for a      *
* logic analyser: trigger on INDEX (J4 pin 8) falling; a READ ID is always     *
* waiting on the disk then (but for 12 ms after one that never ended, while   *
* the controller is reset, and 90 ms after each one that did)                 *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; a q on the serial     *
* port, or about 10 minutes, ends it with the motors off. Reads only.          *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3010  4 SENSE INTERRUPT STATUS after the last reset                       *
*   $3020  RECALIBRATE twice: ST0 PCN ST0 PCN (20 00 20 00)                    *
*   $3080  READ IDs started (16 bit)                                           *
*   $3082  ones that never ended in 1 s (16 bit)                               *
*   $3084  ones that ended normally: a sector header read (16 bit)             *
*   $3086  ones that ended abnormally (16 bit)                                 *
*   $3090  the last abnormal result: ST0 ST1 ST2 C H R N                       *
*   $3098  the last normal result                                              *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	scc_bctl  = $0820	;RR0 with the pointer at 0: bit 0 a character
	scc_bdata = $0821
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off
	chunk = res+$f2		;100 ms waits left for this READ ID
	budget = res+$f4	;100 ms units left in the run (16 bit)
	done = res+$f6		;not 0: stop after this READ ID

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
	lda #$70
	sta budget
	lda #$17
	sta budget+1		;6000: about 10 minutes

	;; drive 0, both motor lines on; the controller reset and set up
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

loop	lda done
	beq lp0
	jmp finish
lp0	inc res+$80
	bne lp1
	inc res+$81
lp1	ldx #0
lp2	stz res+$a0,x
	inx
	cpx #8
	bne lp2
	lda #$4a		;READ ID, MFM, head 0, drive 0
	jsr fcmd
	lda #0
	jsr fcmd
	lda #10
	sta chunk
lp3	ldx #100
	jsr waitres
	php
	jsr spend
	plp
	bcc lp5
	dec chunk
	bne lp3

	;; never ended: counted, and the controller reset
	inc res+$82
	bne lp4
	inc res+$83
lp4	jsr reinit
	bra loop

lp5	ldy #$a0
	jsr fres
	lda res+$a0
	and #$c0
	bne lp7
	inc res+$84
	bne lp6
	inc res+$85
lp6	ldx #$98
	jsr copy7
	bra lp9
lp7	inc res+$86
	bne lp8
	inc res+$87
lp8	ldx #$90
	jsr copy7
lp9	ldx #90
	jsr delayms
	jmp loop

finish	lda #$04		;motors off, the gate off
	sta dor
	plb
	plp
	rtl

;;; One 100 ms unit of the run gone; done set when the run is over or a key
;;; came. X and Y kept.
spend	lda budget
	bne sp1
	dec budget+1
sp1	dec budget
	lda budget
	ora budget+1
	bne sp2
	sta done
	inc done
sp2	lda scc_bctl
	and #1
	beq sp3
	lda scc_bdata
	and #$df
	cmp #$51		;only q: closing the port sends a stray byte
	bne sp3
	inc done
sp3	rts

;;; The READ ID result at res+$A0 to res+X, 7 bytes
copy7	ldy #$a0
cp1	lda res,y
	sta res,x
	inx
	iny
	cpy #$a7
	bne cp1
	rts

;;; RECALIBRATE drive 0, then wait for its seek end
recal	lda #$07
	jsr fcmd
	lda #0
	jsr fcmd
	jmp waitseek

;;; After a RECALIBRATE: SENSE INTERRUPT STATUS each ms until it answers,
;;; 3 s at most. ST0 and PCN at res+$F8 (80 00: it never did).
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
