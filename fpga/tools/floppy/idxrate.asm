********************************************************************************
* idxrate - idxtime at the data rate in $2FFF (0 500k, 2 250k): how long     *
* commands that end on index pulses take, on drive 0:                          *
* 16 READ IDs on cylinder 3 head 0 (no IDs: MA after two index pulses), then  *
* 16 READ DATAs of sector $20 on cylinder 2 head 0 (none: ND after two). Each *
* should take 200-400 ms if every index pulse is seen. Reads only.            *
*                                                                              *
*   $3100  the READ IDs, 4 bytes each: ST0 ST1, waitres counts (16 bit, about  *
*          0.815 ms each; FFFF never ended)                                    *
*   $3200  the READ DATAs, the same                                            *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800
	dor  = fdc+2
	msr  = fdc+4
	fifo = fdc+5
	ccr  = fdc+7
	chan = $0410
	scc_actl  = $0822
	scc_adata = $0823
	rate = $2fff		;the data rate: 0 500k, 2 250k
	res  = $3000
	dorv = res+$f1
	cnt  = res+$f2
	tcyl = res+$f6
	tkind = res+$f7		;0 READ ID, 1 READ DATA
	trec = res+$fb		;the record's offset in res (16 bit)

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
	cpx #$300
	bne clr
	stz res+2
	lda #$34
	sta dorv
	jsr reinit
	ldx #500
	jsr delayms
	jsr recal
	jsr recal

	lda #3
	jsr seekc
	stz tkind
	ldx #$100
	jsr batch
	lda #2
	jsr seekc
	lda #1
	sta tkind
	ldx #$200
	jsr batch

	jsr recal
	lda #$04
	sta dor
	lda #'d'
	jsr putc
	lda #'o'
	jsr putc
	lda #'n'
	jsr putc
	lda #'e'
	jsr putc
	lda #$0d
	jsr putc
	lda #$0a
	jsr putc
	plb
	plp
	rtl

;;; SEEK head 0 to cylinder A, then 20 ms to settle
seekc	sta tcyl
	lda #$0f
	jsr fcmd
	lda #0
	jsr fcmd
	lda tcyl
	jsr fcmd
	jsr waitseek
	ldx #20
	jmp delayms

;;; 16 of the command tkind, the records from res+X on
batch	stx trec
	lda #16
	sta cnt
ba1	lda rate
	sta ccr
	lda tkind
	bne ba2
	lda #$4a		;READ ID, head 0
	jsr fcmd
	lda #0
	jsr fcmd
	bra ba3
ba2	lda #$46		;READ DATA C H R N EOT GPL DTL
	jsr fcmd
	lda #0
	jsr fcmd
	lda tcyl
	jsr fcmd
	lda #0
	jsr fcmd
	lda #$20
	jsr fcmd
	lda #2
	jsr fcmd
	lda #$20
	jsr fcmd
	lda #$1b
	jsr fcmd
	lda #$ff
	jsr fcmd
ba3	ldx #3000
	jsr waitres
	bcs ba8
	stx res+$fe		;the count left
	ldy #$40
	jsr fres
	ldy trec
	lda res+$40
	sta res,y
	lda res+$41
	sta res+1,y
	rep #$20
	longa = on
	lda #3000
	sec
	sbc res+$fe
	sta res+2,y
	sep #$20
	longa = off
	bra ba9
ba8	ldy trec
	lda #$ff
	sta res+2,y
	sta res+3,y
	jsr reinit
ba9	ldy trec
	iny
	iny
	iny
	iny
	sty trec
	dec cnt
	beq ba10
	jmp ba1
ba10	rts

;;; A character out on the serial port
putc	pha
pc1	lda scc_actl
	and #$04
	beq pc1
	pla
	sta scc_adata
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
