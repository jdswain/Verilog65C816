********************************************************************************
* enclink - the carrier's ENC424J600 on a cable: started as OS16's Enc does,  *
* the PHY advertising PHANA from $3100 (05E1h, 10/100 with pause, if 0) and   *
* renegotiating (PHCON1 1200h). Then for 20 s it looks at PHYLNK every 100   *
* ms and prints a line at each change: the time in tenths (hex), and when    *
* up, PHSTAT3 (bits 4-2 SPDDPX: 6 100 full, 5 10 full, 2 100 half, 1 10     *
* half) and PHANLPA (the partner's abilities), when down PHSTAT1 (bit 2      *
* LLSTAT, bit 5 ANDONE). Ends with the ups, the downs and the tenths up.     *
* Leaves the chip running, so the jack's LED A shows the link.               *
*                                                                              *
* PHANA 0061h offers 10 Mbit/s only: set it with "sm 3100 61 00" before go.  *
*                                                                              *
*   $3004  1: the chip never held 1234h, 2: no CLKRDY, 3: ETHRST failed      *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	ethlo  = $0850		;write: the latch, 7E00h + byte
	ethdat = $0851		;the byte at the latched address
	ethhi  = $0852		;write: the latch, 7F00h + byte
	scc_bctl  = $0820
	scc_bdata = $0821

	ETXST    = $00
	ETXLEN   = $02
	ERXST    = $04
	ERXTAIL  = $06
	ETXSTAT  = $12
	EUDAST   = $16
	ESTAT    = $1a
	ECON1    = $1e
	ERXFCON  = $34
	MACON2   = $42
	MABBIPG  = $44
	MAMXFL   = $4a
	MICMD    = $52
	MIREGADR = $54
	MAADR3   = $60
	MAADR2   = $62
	MAADR1   = $64
	MIWR     = $66
	MIRD     = $68
	MISTAT   = $6a
	ECON2    = $6e
	EIDLED   = $74
	EGPDATA  = $80
	ERXDATA  = $82
	EGPWRPT  = $88
	ERXRDPT  = $8a
	RXEN     = $01
	TXRTS    = $02
	Frames   = 32
	ch2      = $0420		;DMA channel 2: ADDR +0..+2, COUNT +4..+6, CTRL +8, STATUS +9

	res  = $3000
	rp   = res+$20		;the next frame's record in the ring (16)
	kk   = res+$22		;the frame's number
	flen = res+$24		;its length, no CRC (16)
	pv   = res+$26		;the payload's next byte
	wd   = res+$28		;a word to or from a register (16)
	tmp  = res+$2a
	rv   = res+$2b		;a byte for rset
	bad  = res+$2c		;bytes wrong in this frame (16)
	phv  = res+$2e		;a PHY register's value (16)
	phr  = res+$30		;a PHY register
	mode = res+$32		;0: the CPU moves the bytes, 1: channel 2
	dmaw = res+$34		;polls until the channel's DONE, the last copy (16)
	dmaa = res+$50		;the channel's address (24)
	macb = res+$38		;the MAC, 6 bytes
	last = res+$60		;PHYLNK as last seen
	ups  = res+$61
	downs = res+$62
	upt  = res+$64		;tenths of a second up (16)
	tick = res+$66		;tenths since the start (16)
	adv  = $3100		;PHANA to advertise, 0: 05E1h (set before go)
	dtx  = $020000		;channel 2's frame to send
	drx  = $028000		;and the frame it receives
	hdr  = res+$40		;the record's 8 bytes: next, count, RSV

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
	ldx #s_hello-strs
	jsr puts
;;; the bus: EUDAST 1234h written until it holds
	ldy #1000
st1	lda #$34
	sta wd
	lda #$12
	sta wd+1
	lda #EUDAST
	jsr rputw
	lda #EUDAST
	jsr rgetw
	lda wd
	cmp #$34
	bne st2
	lda wd+1
	cmp #$12
	beq st3
st2	dey
	bne st1
	lda #1
	jmp fail
;;; CLKRDY, ESTAT bit 12
st3	ldy #10000
st4	lda #ESTAT+1
	jsr rget
	and #$10
	bne st5
	dey
	bne st4
	lda #2
	jmp fail
;;; ETHRST, 25 us, EUDAST back to 0; then 256 us for the PHY
st5	lda #$10
	sta rv
	lda #ECON2
	jsr rset
	ldx #1
	jsr delayms
	lda #EUDAST
	jsr rgetw
	lda wd
	ora wd+1
	beq st6
	lda #3
	jmp fail
st6	ldx #2
	jsr delayms
	ldx #s_id-strs
	jsr puts
	lda #EIDLED
	jsr rgetw
	jsr putw
	ldx #s_mac-strs
	jsr puts
	lda #MAADR1
	jsr rgetw
	lda wd
	sta macb
	lda wd+1
	sta macb+1
	lda #MAADR2
	jsr rgetw
	lda wd
	sta macb+2
	lda wd+1
	sta macb+3
	lda #MAADR3
	jsr rgetw
	lda wd
	sta macb+4
	lda wd+1
	sta macb+5
	ldx #0
st7	lda macb,x
	jsr puthex8
	inx
	cpx #6
	bne st7
	ldx #s_crlf-strs
	jsr puts
;;; autonegotiation, as Enc.Start: PHANA from $3100 (05E1h if 0)
	lda adv
	ora adv+1
	bne lk0
	lda #$e1
	sta adv
	lda #$05
	sta adv+1
lk0	lda #4
	sta phr
	lda adv
	sta phv
	lda adv+1
	sta phv+1
	jsr setphy
	stz phr			;PHCON1 1200h: ANEN, RENEG
	stz phv
	lda #$12
	sta phv+1
	jsr setphy
	ldx #s_head-strs
	jsr puts
	lda adv+1
	jsr puthex8
	lda adv
	jsr puthex8
	ldx #s_crlf-strs
	jsr puts
	stz last
	stz ups
	stz downs
	stz upt
	stz upt+1
	stz tick
	stz tick+1
;;; each 100 ms: PHYLNK; a line when it changes
lk1	ldx #100
	jsr delayms
	lda #ESTAT+1
	jsr rget
	and #1
	beq lk2
	rep #$20
	longa = on
	inc upt
	sep #$20
	longa = off
lk2	cmp last
	beq lk4
	sta last
	pha
	ldx #s_at-strs
	jsr puts
	lda tick+1
	jsr puthex8
	lda tick
	jsr puthex8
	pla
	beq lk3
	inc ups
	ldx #s_up-strs
	jsr puts
	lda #$1f
	ldx #s_st3-strs
	jsr showphy
	lda #5
	ldx #s_lpa-strs
	jsr showphy
	ldx #s_crlf-strs
	jsr puts
	bra lk4
lk3	inc downs
	ldx #s_down-strs
	jsr puts
	lda #1
	ldx #s_st1-strs
	jsr showphy
	ldx #s_crlf-strs
	jsr puts
lk4	rep #$20
	longa = on
	inc tick
	lda tick
	cmp #200		;20 s
	sep #$20
	longa = off
	bne lk1
	ldx #s_ups-strs
	jsr puts
	lda ups
	jsr puthex8
	ldx #s_downs-strs
	jsr puts
	lda downs
	jsr puthex8
	ldx #s_upt-strs
	jsr puts
	lda upt+1
	jsr puthex8
	lda upt
	jsr puthex8
	ldx #s_of-strs
	jsr puts
	ldx #s_done-strs
	jsr puts
	plb
	plp
	rtl

fail	sta res+4
	ldx #s_fail-strs
	jsr puts
	lda res+4
	jsr puthex8
	ldx #s_crlf-strs
	jsr puts
	plb
	plp
	rtl

;;; the string at strs+X, then PHY register A in hex
showphy	sta phr
	jsr puts
	jsr getphy
	jmp putw

;;; the register at 7E00h + A into A
rget	sta ethlo
	lda ethdat
	rts

;;; the word at 7E00h + A into wd
rgetw	sta tmp
	sta ethlo
	lda ethdat
	sta wd
	lda tmp
	inc a
	sta ethlo
	lda ethdat
	sta wd+1
	rts

;;; wd into the word at 7E00h + A, low byte first
rputw	sta tmp
	sta ethlo
	lda wd
	sta ethdat
	lda tmp
	inc a
	sta ethlo
	lda wd+1
	sta ethdat
	rts

;;; rv into 7F00h + A, the Bit Set alias of 7E00h + A: its bits set
rset	sta ethhi
	lda rv
	sta ethdat
	rts

;;; wd in hex, high byte first
putw	lda wd+1
	jsr puthex8
	lda wd
	jmp puthex8

;;; PHY register phr := phv (MIREGADR, MIWR, then MISTAT's BUSY)
setphy	lda phr
	sta wd
	lda #1
	sta wd+1
	lda #MIREGADR
	jsr rputw
	lda phv
	sta wd
	lda phv+1
	sta wd+1
	lda #MIWR
	jsr rputw
	jmp phywait

;;; PHY register phr into wd (MIREGADR, MICMD's MIIRD, BUSY, MIRD)
getphy	lda phr
	sta wd
	lda #1
	sta wd+1
	lda #MIREGADR
	jsr rputw
	lda #1
	sta wd
	stz wd+1
	lda #MICMD
	jsr rputw
	jsr phywait
	lda #MIRD
	jsr rgetw
	lda wd
	sta phv
	lda wd+1
	sta phv+1
	stz wd
	stz wd+1
	lda #MICMD
	jsr rputw
	lda phv
	sta wd
	lda phv+1
	sta wd+1
	rts

;;; until MISTAT's BUSY clears, 10000 looks at most
phywait	ldx #10000
pw1	lda #MISTAT
	jsr rget
	and #1
	beq pw2
	dex
	bne pw1
pw2	rts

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

;;; A character out on the serial port
putc	pha
pc1	lda scc_bctl
	and #$04
	beq pc1
	pla
	sta scc_bdata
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
s_hello	text.0 "enclink: the ENC424J600's link, each 100 ms for 20 s",$0d,$0a
s_id	text.0 "EIDLED "
s_mac	text.0 ", MAC "
s_head	text.0 "autonegotiating, PHANA "
s_at	text.0 "at "
s_up	text.0 " up  "
s_down	text.0 " down"
s_ups	text.0 "ups "
s_downs	text.0 ", downs "
s_upt	text.0 ", up for "
s_of	text.0 " of 00C8 tenths",$0d,$0a
s_estat	text.0 "ESTAT "
s_st1	text.0 " PHSTAT1 "
s_lpa	text.0 " PHANLPA "
s_ane	text.0 " PHANE "
s_st3	text.0 " PHSTAT3 "
s_fail	text.0 "the chip failed: "
s_done	text.0 "done",$0d,$0a
s_crlf	text.0 $0d,$0a
