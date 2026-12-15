********************************************************************************
* dskchg - drive 0's disk-changed line (DSKCHG, DIR bit 7), which OS16's      *
* Floppy takes, set, to mean the disk was taken out. Prints the DIR byte      *
* after a recalibrate, then after a step out and back (with a disk in, bit 7  *
* should now be clear); then each change of bit 7 while you take the disk    *
* out and put it back. While the bit is set, the head steps out and back      *
* each second, which should clear it once a disk is in again. Any key ends   *
* it. Reads the line and steps the head only.                                 *
*                                                                              *
*   $3000  0: command bytes not taken, 1: the last of them                    *
*   $3004  how many times bit 7 went from clear to set                       *
*   $3005  how many times it went from set to clear                          *
*                                                                              *
* A line that never sets (not wired, or no pull-up) or never clears (stuck,  *
* or the drive gives READY on pin 34) is not one Floppy can use.              *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800
	dor  = fdc+2
	msr  = fdc+4
	fifo = fdc+5
	ccr  = fdc+7
	dir  = fdc+7		;read: bit 7 the selected drive's DSKCHG
	scc_actl  = $0822
	scc_adata = $0823
	res  = $3000
	dorv = res+$f1
	tcyl = res+$f6
	last = res+$f0		;bit 7 as last seen
	tick = res+$e0		;ms since the last step (16 bit)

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
	stz res+2		;drive 0
	lda #$34		;motors, /RESET, drive 0 (as Floppy)
	sta dorv
	jsr reinit
	ldx #500
	jsr delayms
	ldx #s_hello-strs
	jsr puts
	jsr recal
	ldx #s_recal-strs
	jsr puts
	jsr showdir
	jsr step
	ldx #s_step-strs
	jsr puts
	jsr showdir
	ldx #s_now-strs
	jsr puts
	lda dir
	and #$80
	sta last
	stz tick
	stz tick+1

loop	ldx #1
	jsr delayms
	lda scc_actl		;a key: RR0 bit 0
	and #$01
	bne quit
	lda dir
	and #$80
	cmp last
	beq lp2
	sta last
	cmp #0
	beq lp1
	inc res+4
	ldx #s_set-strs
	jsr puts
	bra lp2
lp1	inc res+5
	ldx #s_clear-strs
	jsr puts
lp2	lda last
	beq loop
	rep #$20
	longa = on
	inc tick
	lda tick
	cmp #1000
	sep #$20
	longa = off
	bcc loop
	stz tick
	stz tick+1
	jsr step
	ldx #s_stepped-strs
	jsr puts
	jsr showdir
	jmp loop

quit	lda scc_adata		;the key, taken
	jsr recal
	lda #$04		;motors off
	sta dor
	ldx #s_done-strs
	jsr puts
	plb
	plp
	rtl

;;; the head out to cylinder 1 and back: step pulses, which clear DSKCHG
;;; with a disk in
step	lda #1
	jsr seekc
	lda #0
	jmp seekc

;;; "DIR xx", then a new line
showdir	lda dir
	jsr puthex8
	ldx #s_crlf-strs
	jmp puts

;;; the string at strs+X, to its 0
puts	lda strs,x
	beq ps9
	jsr putc
	inx
	bra puts
ps9	rts

;;; A in hex
puthex8	pha
	lsr a
	lsr a
	lsr a
	lsr a
	jsr puthexnib
	pla
	and #$0f
puthexnib cmp #$0a
	bcc phn_dig
	adc #$36
	bra phn_out
phn_dig	adc #$30
phn_out	jmp putc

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

strs
s_hello	text.0 "dskchg: drive 0's disk-changed line, DIR bit 7",$0d,$0a
s_recal	text.0 "after a recalibrate: DIR "
s_step	text.0 "after a step out and back: DIR "
s_now	text.0 "now take the disk out and put it back; any key ends",$0d,$0a
s_set	text.0 "set: the disk taken out (or none in)",$0d,$0a
s_clear	text.0 "clear: a disk in, the head stepped",$0d,$0a
s_stepped text.0 "stepped: DIR "
s_done	text.0 "done",$0d,$0a
s_crlf	text.0 $0d,$0a
