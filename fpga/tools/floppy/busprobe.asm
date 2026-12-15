********************************************************************************
* busprobe - every external bus slot read and written over and over, for a     *
* scope or logic analyser on J11: each '138 output, RD#, WR#, A3-A0, D7-D0     *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; any key on the serial *
* port returns to MiniMon. Before go, with sm:                                 *
*   $2002  the slots to visit, bit n for slot n (default $7B: 0,1,3-6; slot 7 *
*          is the DS12C887, whose registers the writes would change: $FB only *
*          without it fitted)                                                  *
*   $2003  0 reads only, 1 reads then writes (default 1)                       *
* Slot 2 is never visited: the FPGA's own SCC, MiniMon's console, answers      *
* there and the bus never sees it.                                             *
*                                                                              *
* Each pass, for each slot n in the mask: 16 reads, A3-A0 = 0 to 15, then 16   *
* writes to the same, the data n*16+A (so D6-D4 = n, D3-D0 = A). About 20 us a *
* slot. The pass count (16 bit) is at $3002 on return.                         *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	extc      = $0340		;write bit 0: hold RES asserted to the cards
	window    = $0800		;slot n at $0800+n*16, A3-A0 the low nibble
	scc_actl  = $0822		;RR0 with the pointer at 0: bit 0 a character
	scc_adata = $0823
	work      = $3000		;the slots left this pass
	passes    = $3002

	longa = off
	longi = on

;;; Entered by MiniMon's go: native, A 8 bit, X and Y 16 bit, a long call.
start	bra begin
mask	data.b $7b
wmode	data.b $01

begin	php
	phb
	lda #0
	pha
	plb			;data bank 0
	stz extc		;the cards out of reset
	stz passes
	stz passes+1

again	lda mask
	and #$fb		;never slot 2
	sta work
	ldx #0			;X = n*16, the slot's first register
slot	lsr work
	bcc after

	phx			;16 reads, A3-A0 = 0 to 15
	ldy #16
rd	lda window,x
	inx
	dey
	bne rd
	plx

	lda wmode
	beq after
	phx			;16 writes, the data n*16+A
	ldy #16
wr	txa
	sta window,x
	inx
	dey
	bne wr
	plx

after	rep #$20
	longa = on
	txa
	clc
	adc #16
	tax
	sep #$20
	longa = off
	cpx #$80
	bne slot

	rep #$20
	longa = on
	inc passes
	sep #$20
	longa = off
	lda scc_actl		;a key on the serial port ends it
	and #1
	beq again
	lda scc_adata		;the key taken, so MiniMon doesn't see it

	plb
	plp
	rtl
