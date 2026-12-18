********************************************************************************
* fmtv - FORMAT TRACK with a read back: drive 0's 1.44M disk, cylinders $2F80 *
* up to (not including) $2F81, both heads, 18 sectors of 512 (R 1-18 in      *
* order), gap $6C, filler 00, the IDs by DMA channel 1. Each track is read    *
* back whole (READ DATA R1-18 by DMA into $4000) and formatted again if that  *
* fails, 6 tries; stops at a track that never reads. After a timeout the       *
* controller is reset, then RECALIBRATE and SEEK again (its cylinder count is *
* 0 after a reset; the head is not). Prints "done" at the end, motors off.    *
*                                                                              *
*   $3020  RECALIBRATE twice: ST0 PCN ST0 PCN, then ST3, $3025 FF: protected   *
*   $3028  the last RECALIBRATE: ST0 PCN, then ST3                             *
*   $302C  the SEEK that failed: ST0 PCN                                       *
*   $3030  tracks done (16 bit), $3032 formats done (16 bit)                   *
*   $3100  each track (cylinder by cylinder, head 0 then 1), 16 bytes: the     *
*          last FORMAT's ST0 ST1 ST2 C H R N (+7 FF: it never ended), +8 the   *
*          formats it took, +9 the last READ's ST0 ST1 ST2 C H R N            *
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
	scc_bctl  = $0820	;RR0 with the pointer at 0: bit 2 transmit empty
	scc_bdata = $0821
	fcyl = $2f80
	ecyl = $2f81
	res  = $3000
	dorv = res+$f1		;the DOR, the gate off
	rptr = res+$f4		;the track's record (16 bit)
	tcyl = res+$f6
	thd  = res+$f7
	ttry = res+$f2
	trec = res+$fb
	tbl  = $3e00		;the IDs: C H R N a sector
	buf  = $4000		;a track read back (9216 bytes)

	longa = off
	longi = on

start	php
	sei
	phb
	lda #0
	pha
	plb			;data bank 0
	ldx #0
clr	stz res,x
	inx
	cpx #$c00
	bne clr
	stz res+2		;drive 0
	ldx #$100
	stx rptr

	lda #$34
	sta dorv
	jsr reinit
	jsr spec
	ldx #500
	jsr delayms		;the motor up to speed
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
	jsr sds
	sta res+$24
	and #$40
	beq go0
	lda #$ff
	sta res+$25
	jmp fin			;write protected
go0	lda res+$22
	cmp #$20
	beq go1
	jmp fin			;not at track 0
go1	lda fcyl
	sta tcyl

cyl	lda tcyl
	cmp ecyl
	bne cy1
	jmp fin
cy1	jsr seekt
	bcs cy8
	stz thd
	jsr dotrack
	bcs cy9
	lda #1
	sta thd
	jsr dotrack
	bcs cy9
	inc tcyl
	bra cyl
cy8	lda res+$f8
	sta res+$2c
	lda res+$f9
	sta res+$2d
cy9	jmp fin

fin	jsr recal
	lda res+$f8
	sta res+$28
	lda res+$f9
	sta res+$29
	jsr sds
	sta res+$2a
	lda #$04		;motors off, the gate off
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

;;; SEEK head 0 to tcyl, 20 ms to settle: carry set if it failed
seekt	lda #$0f
	jsr fcmd
	lda #0
	jsr fcmd
	lda tcyl
	jsr fcmd
	jsr waitseek
	lda res+$f9
	cmp tcyl
	bne sk8
	lda res+$f8
	and #$c0
	bne sk8
	ldx #20
	jsr delayms
	clc
	rts
sk8	sec
	rts

;;; After a timeout: the controller reset, then the head back to tcyl
recover	lda dorv
	sta dor			;the gate off
	stz chan+8
	jsr reinit
	jsr spec
	jsr recal
	jmp seekt

;;; Track tcyl, thd formatted until it reads back, 6 tries; its record
;;; filled and rptr on to the next: carry set if it never read
dotrack	lda #6
	sta ttry
dt1	ldy rptr
	lda res+8,y
	inc a
	sta res+8,y
	ldx res+$32
	inx
	stx res+$32
	jsr ftrack
	bcs dt8
	jsr rtrack
	bcc dt9
dt8	dec ttry
	bne dt1
	sec
	bra dt10
dt9	ldx res+$30
	inx
	stx res+$30
	clc
dt10	php
	ldy rptr
	ldx #16
dt11	iny
	dex
	bne dt11
	sty rptr
	plp
	rts

;;; FORMAT TRACK of cylinder tcyl, head thd, its result at the record:
;;; carry set if it failed
ftrack	ldx #0			;the IDs
	lda #1
	sta trec
ft1	lda tcyl
	sta tbl,x
	inx
	lda thd
	sta tbl,x
	inx
	lda trec
	sta tbl,x
	inx
	lda #2
	sta tbl,x
	inx
	inc trec
	lda trec
	cmp #19
	bne ft1
	stz chan+8		;stopped
	lda #1
	sta chan+9		;DONE cleared
	stz chan
	lda #>tbl
	sta chan+1
	stz chan+2
	lda #72
	sta chan+4
	stz chan+5
	stz chan+6
	lda #$07		;memory to device, TC, EN
	sta chan+8
	lda dorv
	ora #$08
	sta dor			;the gate on
	stz ccr			;500 kbit/s
	lda #$4d		;FORMAT TRACK, MFM
	jsr fcmd
	lda thd
	asl a
	asl a
	jsr fcmd
	lda #2			;512 a sector
	jsr fcmd
	lda #18			;sectors
	jsr fcmd
	lda #$6c		;gap 3
	jsr fcmd
	lda #0			;filler
	jsr fcmd
	ldx #1500		;about 1.2 s (waitres counts about 0.815 ms)
	jsr waitres
	ldy rptr
	bcs ft8
	jsr fres
	lda dorv
	sta dor			;the gate off
	stz chan+8
	ldy rptr
	lda res,y		;ST0: ended normally?
	and #$c0
	bne ft9
	clc
	rts
ft8	lda #$ff
	sta res+7,y
	jsr recover
ft9	sec
	rts

;;; READ DATA R1-18 of cylinder tcyl, head thd into buf, its result at the
;;; record +9: carry set if it failed
rtrack	stz chan+8
	lda #1
	sta chan+9
	stz chan
	lda #>buf
	sta chan+1
	stz chan+2
	stz chan+4
	lda #$24		;9216 bytes
	sta chan+5
	stz chan+6
	lda #$05		;device to memory, TC, EN
	sta chan+8
	lda dorv
	ora #$08
	sta dor
	stz ccr
	lda #$46		;READ DATA, MFM
	jsr fcmd
	lda thd
	asl a
	asl a
	jsr fcmd
	lda tcyl
	jsr fcmd
	lda thd
	jsr fcmd
	lda #1
	jsr fcmd
	lda #2
	jsr fcmd
	lda #18
	jsr fcmd
	lda #$1b
	jsr fcmd
	lda #$ff
	jsr fcmd
	ldx #1500
	jsr waitres
	bcs rt8
	ldy rptr
	iny
	iny
	iny
	iny
	iny
	iny
	iny
	iny
	iny
	jsr fres
	lda dorv
	sta dor
	stz chan+8
	ldy rptr
	lda res+9,y
	and #$c0
	bne rt9
	clc
	rts
rt8	jsr recover
rt9	sec
	rts

;;; SPECIFY 6 ms steps, HUT F, HLT 1, DMA (after reinit's 3 ms, non-DMA)
spec	lda #$03
	jsr fcmd
	lda #$af
	jsr fcmd
	lda #$02
	jmp fcmd

;;; A character out on the serial port
putc	pha
pc1	lda scc_bctl
	and #$04
	beq pc1
	pla
	sta scc_bdata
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
