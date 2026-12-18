********************************************************************************
* scc.asm - the serial port for the test ROMs                                  *
*                                                                              *
* Channel B of the Z85C30 SCC at $0820, the carrier's J3 (OS16's console), or  *
* the FPGA's emulation of it (SCC_EMU=1, rtl/scc_85c30.v). Include it after    *
* the org; call scc_init before the first character, with an 8 bit             *
* accumulator. It does not touch the index registers, so either width will do. *
********************************************************************************

	scc_bctl   = $0820		;channel B control: RR0 with the pointer at 0
	scc_bdata  = $0821		;channel B data

	ser_status = scc_bctl
	ser_data   = scc_bdata
	ser_rxrdy  = $01		;RR0: receive character available
	ser_txrdy  = $04		;RR0: transmit buffer empty

	;; Writes register/value pairs to channel B's control port. The time
	;; constant is for 115200 baud from a 7.3728 MHz clock on PCLK and
	;; RTxC; the emulated SCC runs at 115200 whatever is written.
scc_init lda ser_status		;puts the pointer back to 0
	lda #9
	sta scc_bctl
	lda #$c0		;WR9: hardware reset
	sta scc_bctl
	lda #4
	sta scc_bctl
	lda #$44		;WR4: x16 clock, 1 stop bit, no parity
	sta scc_bctl
	lda #3
	sta scc_bctl
	lda #$c0		;WR3: receive 8 bits
	sta scc_bctl
	lda #5
	sta scc_bctl
	lda #$60		;WR5: transmit 8 bits
	sta scc_bctl
	lda #11
	sta scc_bctl
	lda #$50		;WR11: clocks from the BRG
	sta scc_bctl
	lda #12
	sta scc_bctl
	lda #0			;WR12: time constant, low
	sta scc_bctl
	lda #13
	sta scc_bctl
	lda #0			;WR13: time constant, high
	sta scc_bctl
	lda #14
	sta scc_bctl
	lda #$01		;WR14: BRG on, clocked from RTxC
	sta scc_bctl
	lda #3
	sta scc_bctl
	lda #$c1		;WR3: receiver on
	sta scc_bctl
	lda #5
	sta scc_bctl
	lda #$ea		;WR5: transmitter on, DTR and RTS asserted
	sta scc_bctl
	rts
