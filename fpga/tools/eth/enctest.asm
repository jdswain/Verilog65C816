********************************************************************************
* enctest - the carrier's ENC424J600 (Ethernet, select 5, $0850) in PHY       *
* loopback: no cable or network needed. Starts the chip as OS16's Enc does    *
* (EUDAST 1234h held, CLKRDY, ETHRST), prints its ID and MAC, puts the MAC   *
* in full duplex and the PHY in loopback at 100 Mbit/s, then sends 32        *
* broadcast frames of 60 to 1455 bytes from 0000h, each received back        *
* through the ring at 3000h and compared byte by byte, the CPU moving every *
* byte. Then the same 32 again by the SoC's DMA channel 2: each frame built *
* at $02:0000 and streamed into the chip by the channel, and received into   *
* $02:8000 (zeroed first, by the CPU) by the channel, the two compared in    *
* memory. Ends with an ETHRST.                                               *
*                                                                              *
* For the pass running (each pass starts them again):                         *
*   $3000  frames good          $3001  frames bad (bytes wrong, or count)    *
*   $3002  frames not received  $3003  sends not finished                    *
*   $3005  channel 2 copies not done in time                                 *
*   $3004  1: the chip never held 1234h, 2: no CLKRDY, 3: ETHRST failed      *
********************************************************************************

	include "mon-fixes/65816.asm"

	section "text"
	org=$2000

	ethlo  = $0850		;write: the latch, 7E00h + byte
	ethdat = $0851		;the byte at the latched address
	ethhi  = $0852		;write: the latch, 7F00h + byte
	scc_actl  = $0822
	scc_adata = $0823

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
;;; the ring from 3000h, the filters, frames to 1518, the MAC in full duplex
	stz wd
	lda #$30
	sta wd+1
	lda #ERXST
	jsr rputw
	lda #$fe
	sta wd
	lda #$5f
	sta wd+1
	lda #ERXTAIL
	jsr rputw
	lda #$59		;CRCEN, RUNTEN, UCEN, BCEN
	sta wd
	stz wd+1
	lda #ERXFCON
	jsr rputw
	lda #$ee		;1518
	sta wd
	lda #$05
	sta wd+1
	lda #MAMXFL
	jsr rputw
	lda #$33		;4033h: DEFER, PADCFG 001, TXCRCEN, FULDPX
	sta wd
	lda #$40
	sta wd+1
	lda #MACON2
	jsr rputw
	lda #$15		;the gap for full duplex
	sta wd
	stz wd+1
	lda #MABBIPG
	jsr rputw
;;; PHCON1 6100h: PLOOPBK, SPD100, PFULDPX (no autonegotiation)
	stz phr
	stz phv
	lda #$61
	sta phv+1
	jsr setphy
	ldx #10
	jsr delayms
	ldx #s_phcon-strs
	jsr puts
	stz phr
	jsr getphy
	jsr putw
	ldx #s_crlf-strs
	jsr puts
	lda #RXEN
	sta rv
	lda #ECON1
	jsr rset
	stz rp
	lda #$30
	sta rp+1
	stz mode
	jsr onepass
	inc mode
	jsr onepass
	lda #$10		;ETHRST: the chip as it was
	sta rv
	lda #ECON2
	jsr rset
	ldx #s_done-strs
	jsr puts
	plb
	plp
	rtl

;;; a pass of Frames frames, by the CPU or channel 2 (mode), and its summary
onepass	ldx #s_cpu-strs
	lda mode
	beq pa1
	ldx #s_dma-strs
pa1	jsr puts
	stz res
	stz res+1
	stz res+2
	stz res+3
	stz res+5
	lda #60
	sta flen
	stz flen+1
	stz kk
;;; each frame: sent, received, compared; 45 bytes longer each time
frame	jsr send
	jsr recv
	rep #$20
	longa = on
	lda flen
	clc
	adc #45
	sta flen
	sep #$20
	longa = off
	inc kk
	lda kk
	cmp #Frames
	bne frame
	ldx #s_sum-strs
	jsr puts
	lda res
	jsr puthex8
	ldx #s_sum2-strs
	jsr puts
	lda res+1
	jsr puthex8
	ldx #s_sum3-strs
	jsr puts
	lda res+2
	jsr puthex8
	ldx #s_sum4-strs
	jsr puts
	lda res+3
	jsr puthex8
	lda mode
	beq pa2
	ldx #s_sum5-strs
	jsr puts
	lda res+5
	jsr puthex8
pa2	ldx #s_crlf-strs
	jmp puts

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

;;; frame kk, flen bytes, written at 0000h and sent: six FFs, the MAC,
;;; 88B5h, then the payload: kk, then each byte kk + 1 more than the last.
;;; By the CPU, or (mode 1) built at dtx and streamed in by channel 2
send	lda mode
	beq sc0
	jmp sdd
sc0	stz wd
	stz wd+1
	lda #EGPWRPT
	jsr rputw
	lda #EGPDATA
	sta ethlo
	ldx #6
sd1	lda #$ff
	sta ethdat
	dex
	bne sd1
	ldx #0
sd2	lda macb,x
	sta ethdat
	inx
	cpx #6
	bne sd2
	lda #$88
	sta ethdat
	lda #$b5
	sta ethdat
	rep #$20
	longa = on
	lda flen
	sec
	sbc #14
	tax
	sep #$20
	longa = off
	lda kk
	sta pv
sd3	lda pv
	sta ethdat
	sec
	adc kk
	sta pv
	dex
	bne sd3
sdtx	stz wd
	stz wd+1
	lda #ETXST
	jsr rputw
	lda flen
	sta wd
	lda flen+1
	sta wd+1
	lda #ETXLEN
	jsr rputw
	lda #TXRTS
	sta rv
	lda #ECON1
	jsr rset
	ldx #0
sd4	lda #ECON1
	jsr rget
	and #TXRTS
	beq sd5
	inx
	cpx #50000
	bne sd4
	inc res+3
sd5	rts

sdd	ldx #0
sdd1	lda #$ff
	sta.l dtx,x
	inx
	cpx #6
	bne sdd1
	ldy #0
sdd2	lda macb,y
	sta.l dtx,x
	inx
	iny
	cpy #6
	bne sdd2
	lda #$88
	sta.l dtx,x
	inx
	lda #$b5
	sta.l dtx,x
	inx
	lda kk
	sta pv
sdd3	lda pv
	sta.l dtx,x
	sec
	adc kk
	sta pv
	inx
	cpx flen
	bne sdd3
	stz wd
	stz wd+1
	lda #EGPWRPT
	jsr rputw
	lda #EGPDATA
	sta ethlo
	stz dmaa
	stz dmaa+1
	lda #$02
	sta dmaa+2
	lda #$02		;DIR: memory to the chip
	jsr dmago
	jmp sdtx

;;; channel 2 on the latched window: ADDR dmaa, COUNT flen, CTRL EN with A's
;;; DIR, no IE; then its DONE waited for (polls in dmaw), stopped if late
dmago	pha
	stz ch2+8
	lda dmaa
	sta ch2
	lda dmaa+1
	sta ch2+1
	lda dmaa+2
	sta ch2+2
	lda flen
	sta ch2+4
	lda flen+1
	sta ch2+5
	stz ch2+6
	lda #1			;DONE cleared
	sta ch2+9
	pla
	ora #1			;EN
	sta ch2+8
	ldx #0
dg1	lda ch2+9
	and #1
	bne dg2
	inx
	cpx #50000
	bne dg1
	inc res+5
	stz ch2+8
dg2	stx dmaw
	rts

;;; the frame back: its record at rp, its bytes compared with send's, then
;;; let go (PKTDEC, ERXTAIL); a line printed for it
recv	ldx #0
rc0	stz hdr,x
	inx
	cpx #8
	bne rc0
	stz bad
	stz bad+1
	ldx #0
rc1	lda #ESTAT		;PKTCNT
	jsr rget
	bne rc2
	inx
	cpx #50000
	bne rc1
	inc res+2
	ldx #s_none-strs
	jmp fline
rc2	lda rp
	sta wd
	lda rp+1
	sta wd+1
	lda #ERXRDPT
	jsr rputw
	lda #ERXDATA
	sta ethlo
	ldx #0
rc3	lda ethdat
	sta hdr,x
	inx
	cpx #8
	bne rc3
	lda mode
	beq rc3a
	jmp rcd
rc3a	ldx #6
rc4	lda ethdat
	cmp #$ff
	beq rc5
	jsr wrong
rc5	dex
	bne rc4
	ldx #0
rc6	lda ethdat
	cmp macb,x
	beq rc7
	jsr wrong
rc7	inx
	cpx #6
	bne rc6
	lda ethdat
	cmp #$88
	beq rc8
	jsr wrong
rc8	lda ethdat
	cmp #$b5
	beq rc9
	jsr wrong
rc9	rep #$20
	longa = on
	lda flen
	sec
	sbc #14
	tax
	sep #$20
	longa = off
	lda kk
	sta pv
rc10	lda ethdat
	cmp pv
	beq rc11
	jsr wrong
rc11	lda pv
	sec
	adc kk
	sta pv
	dex
	bne rc10
rcrel	lda #$01		;PKTDEC, ECON1 bit 8
	sta rv
	lda #ECON1+1
	jsr rset
	rep #$20
	longa = on
	lda hdr			;the next record; ERXTAIL two before it
	sta rp
	cmp #$3000
	bne rc12
	lda #$6000
rc12	sec
	sbc #2
	sta wd
	lda flen		;the count: the frame and its CRC
	clc
	adc #4
	cmp hdr+2
	beq rc13
	inc bad
rc13	sep #$20
	longa = off
	lda #ERXTAIL
	jsr rputw
	lda bad
	ora bad+1
	bne rc14
	lda hdr+4		;RSV bit 23: received OK
	bmi rc15
rc14	inc res+1
	ldx #s_bad-strs
	bra fline
rc15	inc res
	ldx #s_ok-strs
	jmp fline
;;; channel 2: the frame into drx, zeroed first, then compared with dtx
rcd	ldx #0
rcd1	lda #0
	sta.l drx,x
	inx
	cpx flen
	bne rcd1
	stz dmaa
	lda #$80
	sta dmaa+1
	lda #$02
	sta dmaa+2
	lda #ERXDATA		;the window again: rcd1 touched nothing of the chip
	sta ethlo
	lda #0			;DIR: the chip to memory
	jsr dmago
	ldx #0
rcd2	lda.l drx,x
	cmp.l dtx,x
	beq rcd3
	jsr wrong
rcd3	inx
	cpx flen
	bne rcd2
	jmp rcrel

;;; the frame's line: its number, length, the count and RSV it came back
;;; with, ETXSTAT, the bytes wrong, then the string at strs+X
fline	phx
	ldx #s_frame-strs
	jsr puts
	lda kk
	jsr puthex8
	ldx #s_len-strs
	jsr puts
	lda flen+1
	jsr puthex8
	lda flen
	jsr puthex8
	ldx #s_cnt-strs
	jsr puts
	lda hdr+3
	jsr puthex8
	lda hdr+2
	jsr puthex8
	ldx #s_rsv-strs
	jsr puts
	lda hdr+5
	jsr puthex8
	lda hdr+4
	jsr puthex8
	ldx #s_tx-strs
	jsr puts
	lda #ETXSTAT
	jsr rgetw
	jsr putw
	ldx #s_wrong-strs
	jsr puts
	lda bad+1
	jsr puthex8
	lda bad
	jsr puthex8
	lda mode
	beq fl1
	ldx #s_dmaw-strs
	jsr puts
	lda dmaw+1
	jsr puthex8
	lda dmaw
	jsr puthex8
fl1	plx
	jsr puts
	ldx #s_crlf-strs
	jmp puts

;;; one more byte wrong
wrong	rep #$20
	longa = on
	inc bad
	sep #$20
	longa = off
	rts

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
pc1	lda scc_actl
	and #$04
	beq pc1
	pla
	sta scc_adata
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
s_hello	text.0 "enctest: the ENC424J600 in PHY loopback",$0d,$0a
s_id	text.0 "EIDLED "
s_mac	text.0 ", MAC "
s_phcon	text.0 "PHCON1 "
s_frame	text.0 "frame "
s_len	text.0 " len "
s_cnt	text.0 " count "
s_rsv	text.0 " rsv "
s_tx	text.0 " txstat "
s_wrong	text.0 " wrong "
s_ok	text.0 " ok"
s_bad	text.0 " BAD"
s_none	text.0 " not received"
s_sum	text.0 "good "
s_sum2	text.0 ", bad "
s_sum3	text.0 ", not received "
s_sum4	text.0 ", sends not finished "
s_fail	text.0 "the chip failed: "
s_done	text.0 "done",$0d,$0a
s_cpu	text.0 "by the CPU",$0d,$0a
s_dma	text.0 "by DMA channel 2",$0d,$0a
s_sum5	text.0 ", copies not done "
s_dmaw	text.0 " polls "
s_crlf	text.0 $0d,$0a
