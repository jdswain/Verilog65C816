********************************************************************************
* drvtest4 - motor A only (BootManager's DOR); a floppy drive on the 82077AA (slot 0),    *
* its answers at $3000, sector 1 of track 0 at $4000 (polled) and $4200      *
* (DMA), its size (N) taken from the header READ ID found                    *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; returns to MiniMon    *
* in about 3 s (10 s with no disk), the motor off. Drive 0 is tried first,     *
* then drive 1 (a straight cable puts a PC drive there). Reads only.           *
*                                                                              *
*   $3000  timeouts (MSR never ready), $3001 the last command that timed out   *
*   $3002  the drive found (0, 1; FF: neither found track 0)                   *
*   $3010  4 SENSE INTERRUPT STATUS after the last reset (C0 00 ... C3 00)     *
*   $3020  drive 0, RECALIBRATE twice: ST0 PCN ST0 PCN (20 00: at track 0;     *
*          70: track 0 never seen, no drive)                                   *
*   $3028  drive 1, the same, if drive 0 wasn't found                          *
*   $3030  SEEK to 20: ST0 PCN (20 14), SEEK to 0: ST0 PCN (20 00)             *
*   $3034  DIR before the seeks, $3035 after (bit 7: disk changed; a seek      *
*          with a disk in clears it), $3036 ST3 before, $3037 ST3 after        *
*          (ST3: 40 write protected, 10 track 0, 04 head 1, 03 the drive)      *
*   $3038  ST3 at cylinder 20 (track 0 off: 28), $3039 DIR there              *
*   $3040  READ ID at 500 kbit/s (1.44M): ST0 ST1 ST2 C H R N; +7 FF: it      *
*          never ended (no index pulses: no disk or no motor)                  *
*   $3048  READ ID at 250 kbit/s (720K), $3050 at 1 Mbit/s (2.88M)            *
*   $3058  the data rate (CCR) whose READ ID worked, FF none                   *
*   $3060  READ DATA C0 H0 R1 polled: ST0-N (EOT = 1 and no TC, so 40 80 00:  *
*          ended at EOT), $3068 the bytes read (16 bit, 0200), $306A FF timed  *
*          out                                                                 *
*   $3070  READ DATA C0 H0 R1 by DMA channel 1, TC on the last byte: ST0-N     *
*          (00 00 00), $3078 the count left (3 bytes, 0), $307B its STATUS,    *
*          $307C bytes that differ from the polled read (16 bit), $307E FF    *
*          timed out                                                           *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	extc = $0340		;write bit 0: hold RES asserted to the cards
	fdc  = $0800		;slot 0, A2-A0 the register
	dor  = fdc+2		;motors 7-4, DMA gate 3, /RESET 2, drive 1-0
	msr  = fdc+4		;RQM 7, DIO 6, non-DMA 5, busy 4, drives seeking 3-0
	fifo = fdc+5
	dir  = fdc+7		;read: bit 7 disk changed
	ccr  = fdc+7		;write: the data rate
	chan = $0410		;DMA channel 1: ADDR +0, COUNT +4, CTRL +8, STATUS +9
	res  = $3000
	tmo  = res+$f0		;scratch
	dorv = res+$f1		;the DOR, the gate off
	nsz  = res+$f2		;the sector size code (N) READ ID found
	len  = res+$f4		;its bytes (16 bit)
	buf1 = $4000
	buf2 = $4200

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
	ldx #0
	lda #$a5
pat	sta buf1,x		;both buffers $A5: a byte never read shows
	inx
	cpx #$400
	bne pat

	;; drive 0: motor A, out of reset; the controller reset and set up
	lda #$14
	sta dorv
	jsr reinit

	;; RECALIBRATE twice (an 80-track drive can need two)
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
	and #$ff
	bne drv1
	lda res+$22
	and #$f0
	cmp #$20		;seek end, normal: at track 0
	beq found

	;; drive 1: motor B
drv1	lda #1
	sta res+2
	lda #$25
	sta dorv
	sta dor
	jsr recal
	lda res+$f8
	sta res+$28
	lda res+$f9
	sta res+$29
	jsr recal
	lda res+$f8
	sta res+$2a
	lda res+$f9
	sta res+$2b
	and #$ff
	bne none
	lda res+$2a
	and #$f0
	cmp #$20
	beq found
none	lda #$ff
	sta res+2
	jmp finish

	;; the head out to 20 and back: the steps can be heard
found	lda dir
	sta res+$34
	jsr sds
	sta res+$36
	lda #$0f
	jsr fcmd
	lda res+2
	jsr fcmd
	lda #20
	jsr fcmd
	jsr waitseek
	lda res+$f8
	sta res+$30
	lda res+$f9
	sta res+$31
	jsr sds			;at 20: track 0 must be off
	sta res+$38
	lda dir
	sta res+$39
	lda #$0f
	jsr fcmd
	lda res+2
	jsr fcmd
	lda #0
	jsr fcmd
	jsr waitseek
	lda res+$f8
	sta res+$32
	lda res+$f9
	sta res+$33
	lda dir
	sta res+$35
	jsr sds
	sta res+$37

	;; the motor up to speed, then READ ID at each data rate
	ldx #500
	jsr delayms
	lda #0
	ldy #$40
	jsr readid
	lda #2
	ldy #$48
	jsr readid
	lda #3
	ldy #$50
	jsr readid

	lda #$ff
	sta res+$58
	ldx #$40
	lda #0
	jsr okid
	bcc gotrate
	ldx #$48
	lda #2
	jsr okid
	bcc gotrate
	ldx #$50
	lda #3
	jsr okid
	bcc gotrate
	jmp finish
gotrate	sta res+$58
	sta ccr
	lda res+6,x		;N from that READ ID
	and #3
	sta nsz
	lda #0
	xba			;B clear, so TAX takes N alone
	lda nsz
	tax
	lda lenlo,x
	sta len
	lda lenhi,x
	sta len+1

	;; READ DATA of C0 H0 R1, polled: each byte as MSR asks for it
	jsr rdcmd
	ldx #0
	lda #30			;about 2 s
	sta tmo
	ldy #0
pr1	lda msr
	bpl pr3
	bit #$20
	beq pr4			;out of the execution phase: the result
	lda fifo
	cpx #$200
	bcs pr2
	sta buf1,x
pr2	inx
	bra pr1
pr3	dey
	bne pr1
	dec tmo
	bne pr1
	stx res+$68
	lda #$ff
	sta res+$6a
	jsr reinit
	lda res+$58
	sta ccr
	bra viadma
pr4	stx res+$68
	ldy #$60
	jsr fres

	;; READ DATA again by DMA channel 1 into buf2, TC on its last byte; the
	;; gate on through it, so DRQ (and INT) reach the bus; DMA mode
viadma	lda #$03
	jsr fcmd
	lda #$df
	jsr fcmd
	lda #$02
	jsr fcmd
	stz chan+8		;stopped
	lda #$00
	sta chan
	lda #$42
	sta chan+1
	stz chan+2		;$00:4200
	lda len
	sta chan+4
	lda len+1
	sta chan+5
	stz chan+6		;the sector's bytes
	lda #$05
	sta chan+8		;TC, device to memory, EN
	lda dorv
	ora #$08
	sta dor
	jsr rdcmd
	ldx #2000
	jsr waitres
	bcc dm1
	lda #$ff
	sta res+$7e
	lda dorv
	sta dor
	jsr reinit
	bra dm2
dm1	ldy #$70
	jsr fres
	lda dorv
	sta dor			;the gate off
dm2	lda chan+4
	sta res+$78
	lda chan+5
	sta res+$79
	lda chan+6
	sta res+$7a
	lda chan+9
	sta res+$7b
	stz chan+8

	;; the two reads compared
	ldx #0
	ldy #0
cm1	lda buf1,x
	cmp buf2,x
	beq cm2
	iny
cm2	inx
	cpx len
	bne cm1
	sty res+$7c

finish	lda #$04		;motors off, the gate off
	sta dor
	plb
	plp
	rtl

;;; The bytes in a sector of size code N (0-3)
lenlo	data.b $80,$00,$00,$00
lenhi	data.b $00,$01,$02,$04

;;; READ DATA, MFM, of C0 H0 R1 (size nsz), EOT 1
rdcmd	lda #$46
	jsr fcmd
	lda res+2
	jsr fcmd
	lda #0
	jsr fcmd
	lda #0
	jsr fcmd
	lda #1
	jsr fcmd
	lda nsz
	jsr fcmd
	lda #1
	jsr fcmd
	lda #$1b
	jsr fcmd
	lda #$ff
	jmp fcmd

;;; Carry clear if the READ ID at res+X ended normally; A kept.
okid	pha
	lda res+7,x
	bne ok1
	lda res,x
	and #$c0
	bne ok1
	pla
	clc
	rts
ok1	pla
	sec
	rts

;;; READ ID at data rate A (CCR), head 0: its result at res+Y; res+Y+7 = FF
;;; if it never ended, and the controller reset.
readid	sta ccr
	lda #$4a
	jsr fcmd
	lda res+2
	jsr fcmd
	ldx #3000
	jsr waitres
	bcs ri1
	jmp fres
ri1	lda #$ff
	sta res+7,y
	jmp reinit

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
