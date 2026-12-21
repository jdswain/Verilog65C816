# Floppy and external-bus test programs

Programs written while bringing up the 65-16 carrier's 82077AA floppy
controller (card slot 0) and its DMA channel 1. Each runs under MiniMon:
it is loaded at `$2000` with `ld` (`../mload.py`), run with `go 2000`, and
leaves its results in memory for `dm`, or prints `done`.

Assemble in a work directory, not here, with the monitor's definitions on
the include path:

```sh
F=~/Developer/micro/65/Verilog65C816/fpga
as -I $F/rom -o secio.hex $F/tools/floppy/secio.asm
```

The scripts write their output to the current directory, and read the
`.hex` files they need (`secio.hex`, `fmtv.hex`) from it, so run them from
that work directory too. Each program's header lists where its results
are.

Catch MiniMon after a reset with `../holdboot.py`: the boot ROM listens
for a CR in its first fifth of a second. Only one program may have the
serial port open at a time: start `waitdone.py` or `serlog.py` only after
`mload.py` has finished.

## Programs

| Program | What it does |
|---|---|
| `secio` | reads, writes or verifies a list of sectors of a 1.44M disk, one command a sector, by DMA; retries after 37 ms; recalibrates after a reset. Driven by `mkrun.py` |
| `fmtv` | FORMAT TRACK, then reads the whole track back and formats again if that fails (6 tries). Driven by `fvrun.py`, shown by `fvshow.py` |
| `fmt`, `fmt1` | FORMAT TRACK only; `fmt` has per-cylinder options at `$2F90` (1: no TC, 2: FIFO off) |
| `drvtest`, `drvtest2`-`4` | a drive's first answers: recalibrate, READ ID, sector 1 polled and by DMA. The versions differ in the motor lines (`4`: motor A only, as BootManager) and in taking N from the READ ID |
| `fdccheck` | the controller's registers and reset, no drive needed |
| `busprobe` | every external-bus slot read and written over and over, for a scope or logic analyser on J11 |
| `inttest` | the controller's INT through U9 and JP8 onto the cards' IRQ# line |
| `drvmap` | SEEK and READ ID along a list of (cylinder, head) pairs at `$2F80` |
| `idsweep` | 24 READ IDs on each head of cylinder 0, at the data rate in `$2FFF` |
| `idxtime`, `idxrate` | how long commands that end on index pulses take (200-400 ms if every pulse is seen); `idxrate` at the data rate in `$2FFF` |
| `readloop` | READ ID over and over, for a logic analyser triggered on INDEX |
| `steptest` | the head out to cylinder 79 and back, 40 times |
| `slowrecal` | three RECALIBRATEs at the slowest step rate |
| `spin` | drive 0 selected, the motors on, until a key: for the LED, the motor and INDEX |
| `dskchg` | drive 0's disk-changed line (DIR bit 7), printed after a recalibrate and a step, then at each change as the disk is taken out and put back; steps each second while it is set. OS16's `Floppy` needs it to set when a disk is taken out and clear on a step with one in |
| `msrtime` | MSR read back to back after FIFO accesses |
| `calib` | `waitres`'s count against the clock (0.815 ms a count) |
| `rdtime` | 1M reads of one address, for timing the bus from the host |

## Scripts

| Script | What it does |
|---|---|
| `mkrun.py out.hex op base lbas [blob]` | one `secio` run: `secio.hex` plus its parameters (op `read`, `write` or `verify`) |
| `mkruns.py old.img new.img` | the sectors of `new.img` that differ from `old.img` (the disk now), as runs of 512 (`img-lbasK.txt`, `img-blobK.bin`) |
| `imgrun.py first last` | writes runs `first` to `last` with `secio`, verifying each |
| `fvrun.py out.hex a b` | an `fmtv` run for cylinders `a` up to `b` |
| `fvshow.py hdr.bin trk.bin first` | `fmtv`'s results, from `dm` dumps |
| `dmread.py addr len out` | memory out of the board with `dm`, to a file |
| `waitdone.py [secs]` | waits for `done` on the serial port |
| `rungo.py addr [secs]` | `go addr`, then waits for the prompt |
| `calrun.py` | runs `calib` and times its marks |
| `serlog.py out secs` | the serial port to a file, each line timed |
| `repower.sh prog.hex ["dm a n" ...]` | waits for a power-up, catches MiniMon, runs `prog.hex` and dumps memory |

Writing a disk image from MiniMon:

```sh
python3 $T/floppy/mkruns.py disk-now.img new.img    # the runs, here
as -I $F/rom -o secio.hex $F/tools/floppy/secio.asm
python3 $T/floppy/imgrun.py 0 5                       # runs 0 to 5
```

(`T` is `$F/tools`.)
