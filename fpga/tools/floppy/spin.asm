********************************************************************************
* spin - drive 0 selected and both motor lines on, for a look and a scope:    *
* the motor turning, the LED, INDEX on J4 pin 8 (a few ms low, 5 times a      *
* second at 300 rpm with a disk in)                                            *
*                                                                              *
* Loaded at $2000 with MiniMon's ld, run with "go 2000"; a key on the serial   *
* port, or 10 minutes, ends it with the motors off.                             *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	dor       = $0802
	scc_bctl  = $0820		;RR0 with the pointer at 0: bit 0 a character
	scc_bdata = $0821

	longa = off
	longi = on

start	php
	sei
	phb
	lda #0
	pha
	plb
	lda #$34		;motors A and B, out of reset, drive 0, the gate off
	sta dor
	ldx #60000		;10 ms each: 10 minutes
sp1	lda scc_bctl
	and #1
	bne sp2
	phx
	ldx #10
	jsr delayms
	plx
	dex
	bne sp1
	bra sp3
sp2	lda scc_bdata
sp3	lda #$04		;motors off
	sta dor
	plb
	plp
	rtl

;;; X milliseconds, roughly
delayms	phy
dm3	ldy #8100
dm4	dey
	bne dm4
	dex
	bne dm3
	ply
	rts
