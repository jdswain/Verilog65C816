********************************************************************************
* rdtime - 1M reads of the address at $2002 (16 bit, bank 0), for timing the *
* bus from the host: go 2000, then time to the prompt                          *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	longa = off
	longi = on

start	bra begin
target	data.b $04,$08
begin	php
	sei
	phb
	lda #0
	pha
	plb
	ldy target
	lda #16
	sta $30f0
o1	ldx #0
i1	lda 0,y
	dex
	bne i1
	dec $30f0
	bne o1
	plb
	plp
	rtl
