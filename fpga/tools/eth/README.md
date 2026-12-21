# Ethernet test programs

These programs were written while bringing up the 65-16 carrier's ENC424J600 (select 5, `$0850`) and the SoC's DMA channel 2. Each one runs under MiniMon and is built and loaded like the floppy programs (`../floppy/README.md`):

```sh
F=~/Developer/micro/65/Verilog65C816/fpga
as -I $F/rom -o enctest.hex $F/tools/eth/enctest.asm
python3 $F/tools/mload.py enctest.hex 2000
```

`mload.py` returns after a pause in the output. `enclink` prints only when the link changes, so read the rest of its output with `../floppy/serlog.py`.

| Program | What it does | Needs a cable? |
|---|---|---|
| `enctest` | Starts the chip as OS16's `Enc` does, then prints the device ID and the MAC. With the PHY in loopback at 100 Mbit/s it sends 32 broadcast frames of 60 to 1455 bytes and compares each one received byte by byte. The CPU moves the bytes in the first 32 frames; DMA channel 2 moves them both ways in the next 32. | No |
| `enclink` | Starts autonegotiation, then logs every change in the link for 20 s, with the speed and duplex, and finishes with a count of ups and downs. It takes the PHANA to advertise from `$3100`. | Yes |

On 2026-12-16 the board's results were:
- `enctest`: all 64 frames good.
- `enclink`: a link at 100 Mbit/s full duplex that held. That was only after the swapped 24 and 25 MHz crystals were corrected: with the ENC on 24 MHz, the link came up at 100 Mbit/s for 0.65 s and then dropped, over and over.
