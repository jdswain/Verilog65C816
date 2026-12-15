********************************************************************************
* secio - read, write or verify a list of sectors of the 1.44M floppy in       *
* drive 0 (82077AA, slot 0), a sector to a command, its bytes by DMA channel  *
* 1, both motor lines on                                                       *
*                                                                              *
* Loaded at $2000 with MiniMon's ld (mload, which also does "go 2000"),       *
* with its parameters; prints "done" on the serial port at the end, the       *
* motors off.                                                                  *
*                                                                              *
*  Parameters:                                                                 *
*   $2F00  0 read, 1 write, 2 verify (read each into $3800, compared with      *
*          memory)                                                             *
*   $2F02  sectors in the list (16 bit, at most 512)                          *
*   $2F04  the memory of the first (24 bit); each next is 512 on               *
*   $3400  the list: each sector's LBA (16 bit)                                *
*  Results:                                                                    *
*   $2F10  sectors that failed after 6 tries (16 bit), $2F12 stries again (16)  *
*   $2F14  ST3 (40: write protected), $2F15 FF: protected, nothing written     *
*   $2F16  sectors that differed (verify, 16 bit), $2F18 sectors done (16)    *
*   $2F20  RECALIBRATE twice: ST0 PCN ST0 PCN (20 00 20 00)                    *
*   $3A00  each sector's status: 00 ok, EE differed, FF timed out, else ST1   *
*   $3000  the subroutines' scratch: $3000 timeouts, $3040 the last result    *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	ccr  = fdc+7		;write: the data rate
	chan = $0410		;DMA channel 1: ADDR +0, COUNT +4, CTRL +8, STATUS +9
	scc_actl  = $0822	;RR0 with the pointer at 0: bit 2 transmit empty
	scc_adata = $0823
	res  = $3000		;the subroutines' scratch
	dorv = res+$f1		;the DOR, the gate off
	prm  = $2f00
	sop   = prm
	scount = prm+2
	sbase = prm+4
	sidx  = prm+$30		;the sector in hand (16 bit)
	saddr = prm+$34		;its memory (24 bit)
	stries = prm+$38
	scyl  = prm+$39
	shead = prm+$3a
	srec  = prm+$3b
	scmd  = prm+$3d
	slp   = prm+$3e		;the sector's offset in the list (16 bit)
	slbas = $3400
	sscr  = $3800
	sstat = $3a00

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
	ldx #$10
clr2	stz prm,x
	inx
	cpx #$100
	bne clr2
	ldx #0
clr3	stz sstat,x
	inx
	cpx #$200
	bne clr3
	stz res+2		;drive 0

	lda #$34		;both motor lines, drive 0, the gate off
	sta dorv
	jsr setup
	jsr recal
	lda res+$f8
	sta prm+$20
	lda res+$f9
	sta prm+$21
	jsr recal
	lda res+$f8
	sta prm+$22
	lda res+$f9
	sta prm+$23
	jsr sds
	sta prm+$14
	lda sop
	cmp #1
	bne go1
	lda prm+$14
	and #$40
	beq go1
	lda #$ff
	sta prm+$15		;write protected: nothing written
	jmp finish
go1	ldx #500
	jsr delayms		;the motor up to speed

	ldx #0
	stx sidx
	stx slp
	ldx sbase
	stx saddr
	lda sbase+2
	sta saddr+2

next	ldx sidx
	cpx scount
	bne nx1
	jmp finish
nx1	lda #6
	sta stries
	jsr chs

again	jsr xfer
	bcc good
	ldx sidx
	sta sstat,x
	ldx prm+$12
	inx
	stx prm+$12
	ldx #37			;a failure ends on an index pulse: the next
	jsr delayms		;try from elsewhere in the turn (R1's ID comes
	dec stries		;2.5 ms after it, before the FDC is ready)
	bne again
	ldx prm+$10		;failed: on to the next
	inx
	stx prm+$10
	bra step

good	ldx sidx
	stz sstat,x
	lda sop
	cmp #2
	bne step
	jsr compare
	bcc step
	ldx sidx
	lda #$ee
	sta sstat,x
	ldx prm+$16
	inx
	stx prm+$16

step	ldx prm+$18
	inx
	stx prm+$18
	ldx sidx
	inx
	stx sidx
	ldx slp
	inx
	inx
	stx slp
	lda saddr+1		;saddr on 512
	clc
	adc #2
	sta saddr+1
	bcc st1
	inc saddr+2
st1	jmp next

finish	lda #$04		;motors off, the gate off
	sta dor
	stz chan+8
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

;;; The sector's LBA (list at slp) as cylinder, shead and sector (18 a
;;; track, 2 heads)
chs	ldy slp
	ldx slbas,y		;X = the LBA
	ldy #0			;Y = the cylinder
ch1	cpx #36
	bcc ch3
	phy
	ldy #36
ch2	dex
	dey
	bne ch2
	ply
	iny
	bra ch1
ch3	sty scyl			;(its high byte into shead, set next)
	stz shead
	cpx #18
	bcc ch5
	ldy #18
ch4	dex
	dey
	bne ch4
	inc shead
ch5	inx
	stx srec			;(its high byte into srec+1)
	rts

;;; One READ or WRITE DATA of the sector, its bytes by DMA, TC on the last:
;;; carry clear if it ended normally; else carry set, A = ST1 (FF: timed out)
xfer	stz chan+8		;stopped
	lda #1
	sta chan+9		;DONE cleared
	lda sop
	cmp #2
	beq xf1
	lda saddr
	sta chan
	lda saddr+1
	sta chan+1
	lda saddr+2
	sta chan+2
	bra xf2
xf1	stz chan		;verify: into sscr
	lda #$38
	sta chan+1
	stz chan+2
xf2	stz chan+4
	lda #2
	sta chan+5
	stz chan+6		;512 bytes
	lda #$46		;READ DATA
	ldx #$05		;device to memory, TC, EN
	ldy sop
	cpy #1
	bne xf3
	lda #$45		;WRITE DATA
	ldx #$07		;memory to device, TC, EN
xf3	sta scmd
	txa
	sta chan+8
	lda dorv
	ora #$08
	sta dor			;the gate on
	lda scmd
	jsr fcmd
	lda shead
	asl a
	asl a
	jsr fcmd
	lda scyl
	jsr fcmd
	lda shead
	jsr fcmd
	lda srec
	jsr fcmd
	lda #2
	jsr fcmd
	lda srec
	jsr fcmd
	lda #$1b
	jsr fcmd
	lda #$ff
	jsr fcmd
	ldx #2000
	jsr waitres
	bcs xf9
	ldy #$40
	jsr fres
	lda dorv
	sta dor			;the gate off
	stz chan+8
	lda res+$40
	and #$c0
	bne xf8
	clc
	rts
xf8	lda res+$41
	bne xf7
	lda #$fe
xf7	sec
	rts
xf9	lda dorv
	sta dor
	stz chan+8
	jsr setup		;timed out: the controller reset, and the head
	jsr recal		;to track 0 (the reset leaves its count at 0)
	lda #$ff
	sec
	rts

;;; sscr against the sector's memory: carry clear if the same
compare	ldy saddr		;Y = its address in the bank
	lda saddr+2
	pha
	plb			;its bank
	ldx #0
cp1	lda.l $003800,x
	cmp $0000,y
	bne cp2
	iny
	inx
	cpx #512
	bne cp1
	lda #0
	pha
	plb
	clc
	rts
cp2	lda #0
	pha
	plb
	sec
	rts

;;; The controller reset and set up, then SPECIFY for DMA
setup	jsr reinit
	lda #$03
	jsr fcmd
	lda #$df
	jsr fcmd
	lda #$02
	jmp fcmd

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
