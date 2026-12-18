# 65-16 Tasks

What we know still needs doing on the 65-16 board, its FPGA, and OS16 on
it. Written 2026-12-14, after the first boot from floppy on real hardware.
OS16's long-term backlog stays in `OS16/doc/OS16_ToDo.md`; this list is the
bring-up work and what it turned up.

## Now: BASIC on the board

Found on 2026-12-15. The black screen after `basic` was not the display.
Two tracks of the disk (cylinders 77 and 78, head 0) each carried a
second, stale sector header, left from a format made while INDEX was
unreliable (before R17 was fixed). Depending on timing, the controller
read the stale copy: block 2776 failed its CRC, and block 2822 came back as
zeros. The loader took the short read of `BasicImage.816` as zeros, read an
entry point of 0, and ran `Load` as the module's body with bank 0 as its
argument. That zeroed bank 0 (the I/O page, the kernel's variables) and
copied BASIC to `$00:1400`. The zeroed palette is why the screen stayed
black after a reset, until the bitstream was reloaded. The tracks were
re-formatted and rewritten on 2026-12-15 (all 160 tracks swept: no others).

- [x] **Type `basic` on the repaired disk.** Works (2026-12-15): BasicImage
  read whole (entry 7E72), BASIC in bank $39, 2 MB of user memory at
  $3A0000, no read errors. The kernel was sent over serial (scratchpad
  `bus/fdboot.py`); the disk's own `Kernel.img` still predates the loader
  fix.
- [x] **The loader fix kept.** `ModuleManager` refuses a module whose
  code read came up short or whose file ended early ("Cannot read X.816
  whole") instead of running offset 0. OS16 f83876f.
- [x] **The diagnostics dropped**: no per-module load line, no bank
  report; `Floppy` reports a block only once its tries are spent.
- [ ] **A sector-header check tool.** `idscyl`/`idsall` (READ ID sweeps of
  a cylinder, scratchpad `bus/ids`) belong in `fpga/tools/floppy`; `fmtv`
  should READ ID the whole track after a format and refuse extra headers.
- [ ] **Check the busy pointer on the board.** The hourglass appears after
  1 s without the interface asking for an event; tune that threshold on
  real hardware.
- [x] **The cache's invalidation** (`cache.v`) keeps one pending report,
  and a second would replace it. It cannot come: the blitter and DMA share
  the memory-master port, whose writes `sdram_burst.v` ends at least 6
  cycles apart (measured), and a report is acted on within 2 (4 if a line
  fill ends meanwhile). `sim/tb_cache.v` now fails if a report ever
  arrives while one is pending, and has 16 back-to-back master writes over
  cached lines while the CPU reads them (2026-12-16).
- [ ] **`fdboot.py`** (kernel over serial, the floppy as the boot volume)
  is worth an option in `tools/serialboot.py`: kernel changes then need no
  disk rewrite.

## Floppy

- [ ] **Whole-track reads and disk changes: written, to try on the
  board.** Reads got one sector per turn of the disk (about 2.5 KB/s; 84 s
  for the kernel, about 170 s more for the desktop). In OS16 f83876f
  (pushed):
  - the kernel's `Floppy` driver reads a track at a time into four track
    buffers per drive (least recently used replaced, from the
    `MemoryManager`). No time limit (Jason, 2026-12-16): a buffer is filled
    only by a whole track read without error; a write goes to the disk,
    then into the buffer holding its track; a failed write drops that
    buffer (not on a protected disk); a disk taken out drops them all.
  - What is known of a disk (density, head, buffers) is the drive's, not
    the driver's. The disk-changed line (DIR bit 7) is read before and
    after every transfer; a driver serves the disk it first used and fails
    with `errChanged` (new in `BlockDriver`, with `Changed`) once that
    disk is out. `Volumes` unmounts such a volume by itself, writing
    nothing, and makes a new driver (the root stays mounted, its I/O
    failing). Jason's model: automatic unmounting, writes flushed, a
    floppy-only system the rare case.
  - Tests: `FloppyTest` (random reads and writes through two drivers,
    checked block by block; catches a missing write-through) and
    `SwapTest` (em16 `-swap1`, new in a scratch 65Tools: the volume
    unmounted by itself, old driver refused, the new disk read from disk
    not buffers, neither image written). `GCTest`'s "a bank on" now
    checks only that the block is past the bank's end (where the heap
    goes on moved with the kernel's size).
  - `BootManager` reads a track at a time into one buffer at `$10:0000`;
    built into scratchpad `mousefix/soc816-trk.fs` (RES=1024, clean ROM).
  - On the board, first: `fpga/tools/floppy/dskchg` from MiniMon. Bit 7
    must set when the disk is taken out and clear on a step with one in.
    If it never sets (R21, or not wired) a swap goes unseen; if it never
    clears (or the drive gives READY on pin 34) the kernel will not read
    the drive. Then load `soc816-trk.fs` to SRAM, write
    `board-floppy12.img` (runs in scratchpad `bus/run12`, 2824 sectors),
    time the boot to the Terminal, and take the disk out and put it back
    under the Terminal (the serial port says "the disk in FD0 was taken
    out"; the root's reads then fail, by design).
  - A retry stops once the disk is out: a try with no disk can wait 2 s,
    and a disk put in meanwhile must not get the block. Full suite 87/87
    before that last change; the floppy, file system and volume tests
    after it.
- [x] **The board image was full** (one cluster free, `mem` left out).
  Spelling's dictionary (241 KB) went in because Edit imports Spelling,
  but only Write needs it. `mkfloppy -D` now leaves it out, and the apps
  volume (`try-apps`, `board-apps`, the board floppy) uses it:
  `board-floppy11.img` has `mem` back and 239 KB free. Without a
  dictionary, Spelling takes every word as right. OS16 f83876f. The
  fonts (272 KB) are the next largest.
- [ ] **Harden the controller handling** (BootManager and `Floppy`):
  - probe 500 kbit/s first when finding the density;
  - bound every wait;
  - on a hang, reset the controller and then recalibrate. A reset sets
    the cylinder count to 0 without moving the head, and an implied seek
    then drives the head inward.
- [ ] **Write through OS16 on the board.** So far only the test program
  (`secio`) has written; the kernel's `WriteBlock` has not.
- [ ] **Disk changes.** Written (above): the driver reads DSKCHG, and
  Volumes unmounts by itself. To check on the board with `dskchg`.
- [ ] **Other densities.** 720K (250 kbit/s) and 2.88M (1 Mbit/s) disks
  are untested on the board.
- [ ] **Drives X and Y do not boot; the Panasonic does.** The failing
  boot logged on 2026-12-14 ran the current debug ROM: the Nano stays
  powered over USB, so its SRAM bitstream survives drive swaps. Every read
  of sector 0 ended in "missing address mark" at 250, 500 and 1000 kbit/s:
  the drive saw no sector headers at all. The suspect is the density
  select on pin 2 (see JP1 below). Try pin 2 tied to ground and left
  floating, then check each drive from MiniMon: INDEX timing (`idxtime`,
  which also shows 300 or 360 rpm), seeks with READ ID (`drvmap`), and
  reading the boot sectors (`secio` verify). Jason has more drives to try.

- [x] **On the board, 2026-12-16** (soc816-trk.fs, board-floppy12 then
  kernels over serial): the boot ROM loads the kernel in 11 s (was 81).
  Found and fixed (OS16 c65e97e):
  - the desktop read 176 tracks with 4 buffers per drive (the FAT, the
    root and directories far out on tracks 52 and 55 evicted for every
    module): 16 buffers, each the disk's track size, read 76 (36 s);
  - an empty SCSI slot reads $FF, so SCSIManager's probe claimed every
    card interrupt once Volumes had scanned: it now checks the 53C80
    answers (TCR written and read back) before installing it;
  - drive 1 absent: RECALIBRATE ends in equipment check (ST0 71), and a
    READ ID of it never ends (MSR 70, no index pulses), which jammed the
    controller and hung Disk Tool. Equipment check twice now means no
    drive, and a command with no result resets the controller.
  Disk Tool then opened at once. That kernel is on a new disk as
  board-floppy13, written at the right rate (below): the kernel in 11 s,
  the desktop about 10 s later.
- [x] **Disk Tool did not start** on board-floppy13's first boot: not a
  bug. Startup.txt names only the Terminal and the Workspace.
- [ ] **The keyboard is dead after boot** until it is unplugged and
  plugged in again; the mouse works. ADB, with the bitstream from the
  mousefix tree (soc816-trk.fs, flashed), whose `adb_host.v` has the
  other session's SRQ change (uncommitted). 2026-12-17: intermittent; it
  worked for the last few boots. Perhaps power: ADB runs on +5V, and a
  low +5V has faked a stuck ADB before. On the next failure, measure TP1.
- [ ] **A cold power-up did not find the kernel** on the floppy (once,
  2026-12-16, U15 just fitted): the boot ROM tried for 54 s and went to
  MiniMon, though the disk then read perfectly from MiniMon and a reload
  booted it. Perhaps the disk was not in, or the drive not ready at power
  on: InitFDC turns the motors on and reads sector 0 at once, a few tries.
  Watch the next cold starts; if it happens again, wait for the drive.
- [ ] **The 53C80 and the ENC424J600 on the board, 2026-12-16.**
  - SCSI: the 53C80 answers (TCR written and read back). With F1 missing,
    the terminators had no TERMPWR and pulled every line low (CSB 7F);
    with F1 fitted each data and control line drives and reads back, the
    parity bit right. No disk yet (one is on its way).
  - Ethernet: R45 (AD<14:9> pull-up) was open, so every address landed in
    the packet RAM (writes to ESTAT stuck). Resoldered, the registers read
    their reset values; device ID 001, rev 1, MAC 8C:71:12:8D:B0:F3.
    `enctest` (`fpga/tools/eth`): PHY loopback, 32 frames
    of 60-1455 bytes by the CPU and 32 by DMA channel 2 both ways, every
    byte right. Channel 2's first run on the board.
  - **Y1 and Y2 were swapped**: the 82077AA had 25 MHz (floppy at 521
    kbit/s), the ENC 24 MHz (100 Mbit/s up 0.65 s, down 1.3 s, over and
    over; 10 Mbit/s held). Swapped back, 100 Mbit/s full duplex holds.
    Disks the board wrote before may not read in other drives (the USB
    floppy's read errors). The old boot disk's cylinders 76-79 would not
    format; a new disk formatted all 160 tracks.
  - Jack LEDs: LED A (amber) has its anode on pin 12, as drawn; it lit
    once R38 was resoldered. LED B (green, pins 9-10) does not light
    either way round on a diode test: an open LED or joint. Hardware.md's
    "check the LED polarity" can then be closed for A. 2026-12-17: LED B
    is dead in the jack. With EIDLED's LBCFG at 0001 (always on) the
    ENC's pin 9 gives 3.3 V at both ends of R39 (180R, no bridge), so no
    current flows; on the diode test J12 pins 10-9 read 0.84 V one way and
    OL the other, against LED A's lit 1.9 V. OS16 614edf0 sets LED A for
    100 Mbit/s and LED B for the link and its frames. 2026-12-18: LED B
    is reversed, not dead. A new J12 did the same. Out of the board, the
    old jack's green LED lights with its anode on pin 9: the jack's LEDs
    both have their anodes on the outer pins (9 and 12), but the
    schematic draws B with its anode on 10 and grounds 9. The 0.84 V was
    the ENC pin's clamp diode through R39, not the LED. The old jack's
    green LED, soldered the right way round on the back of the board
    (anode to pin 10, cathode to pin 9), works. A board issue (below).
  - U15 fitted. Its first test showed no IRQ# from the ENC's /INT; after
    probing it passed five of five (a marginal joint, probably: reflow U15,
    check JP11 seats). The probing also reset the ENC once. 2026-12-17:
    no IRQ# again, five of five: /INT (ENC pin 24) and U15 pin 2 at 0 V,
    pin 4 at 3.3 V. Pin 3 (GND) was not soldered: 0 V at the pad, 2.4 V on
    the lead. Reflowed: this Mac's pings answered in 4.7-7 ms over Wi-Fi
    (the router's 2-3.5 ms), and the board's ping of the router a steady
    3 ms.
- [x] **OS16's network on the board, 2026-12-16** (board-net2: BASIC,
  Hello, Control Panel and httpd left off to fit, Disk Tool too, for room).
  - **No frames at 100 Mbit/s.** The link comes up 100 full (the switch
    agrees), but the ENC receives nothing, not even CRC errors; at 10
    Mbit/s (PHANA 0061h) it took 107 frames in 10 s, all good. Figure 2-5
    is followed (6.8 nF in series with TPIN, 49.9R to 10 nF), so suspect a
    fitted part: R43/R44 open or wrong (the receiver would see twice the
    signal), C35-C37. Check U13 pins 16-17: about 100R, power off.
    2026-12-17: fixed by resoldering those Rs and Cs. encrx at 05E1h: link
    100 full (PHSTAT3 1058), 144 frames in 10 s, no CRC errors. The
    network disk now has board-net3 (OS16 93ae39f: 10/100, both fixes;
    Edit's /Library/Edit/Settings, written by OS16, carried over). `net`
    now shows the speed too ("link up, 100 Mbit/s, full duplex"; OS16
    2500c33).
  - **The DMA checksum's byte order.** EDMACS is in network order (7E10h
    the high byte; DS39935C's {89h, ABh, CDh}: A9h, 53h), and so is its
    seed. Enc wrote and read it the other way, as em16's model has it, so
    every UDP datagram failed (ip received 399, udp bad 399) and ours went
    out wrong (DHCP never answered). Fixed in Enc (GetCS, PutCS; OS16
    93ae39f) and in em16's EmEth (65Tools b365fb4); with it, at 10
    Mbit/s: DHCP bound, ping, a share of tahi mounted (not writable: its
    permissions?).
  - **A warm restart halted OS16**: "IRQ held, nothing claims it: ISTAT
    08". The ENC has no reset line, so it keeps its interrupt across a
    reload or reset, and nothing claims it until Enc loads.
    InterruptManager.Init now clears its INTIE first (OS16 93ae39f).
  - Ping took 2 ms to 1 s while the interrupt did not reach IRQ# (the
    net process woke on its 1 s poll); retest now it does. With it working
    (2026-12-16): a steady 20 ms to the router, while the board answered
    this Mac's pings in about 4.5 ms over Wi-Fi and em16's ping tool
    measures 3 ms: the 20 ms is not explained, but after U15's ground
    was reflowed it was 3 ms (perhaps the joint was already failing).
    Without it (2026-12-17, U15 pin 3): pings at 0.5 s queue up and are
    answered one a second, as a queued transmit starts only when Poll
    sees the last one done.
- [ ] **U18 (SN74LV27A, the RTC's select glue) smoked** when the Ethernet
  parts were fitted. The PCB checks out (nets match the 74x27 pinout,
  +5V on 14, GND on 7, outputs drive only inputs; KiCad DRC: no shorts).
  Check the part's marking (U16, a 74HC74, is also SOIC-14: in U18's
  place its pin 5 Q drives a grounded pad), bridges at 4-5 and 9-10-11,
  pads 14-7 with it off. Ethernet does not need U18; remove the dead one,
  whose inputs share A0, ~WR and ~SEL7 with the floppy controller.

## Kernel follow-ups from the lock work

- [ ] **SmbFS's share lock** is hand-rolled. It takes over a lock whose
  owner has ended, but process numbers are reused, so a new process can
  inherit it. Move it to `ProcessManager.Lock`.
- [ ] **Drivers without locks:** SCSI (`SCSIManager`, `SCSIDisk`), the SD
  card, and the network interfaces. `Volumes` probes disks directly
  while FatFS may be using the same bus.
- [ ] **ModuleManager's window.** While an import's body runs, the
  loader's lock is let go. In that time another process could drop a
  module the half-loaded one has already resolved but not yet counted.
  The window is narrow; close it.
- [ ] **em16 floppy timing.** Add an option, like `-scsitiming`, so that
  transfers take real time and races show up in the suite (LoadRace
  passes today only because I/O never sleeps). em16 is shared: build it in
  scratch and coordinate the swap.
- [ ] **Lock waiters poll** every tick or two instead of being woken.
  That is fine for disks; revisit if a lock gets busy.
- [ ] **`Out` from two processes interleaves** (an existing bug). Lock
  reports can mix with other output.

## ROM and FPGA

- [ ] **Clean boot ROM.** Remove the debug prints from the BootManager
  copy in the mousefix tree, keep the retry changes, and build the ROM.
- [ ] **Bitstream at 1024x768.** The fpga Makefile defaults to
  `RES=640`, which garbles the screen on this board: build with
  `make bit RES=1024`, or change the default.
- [ ] **Flash** the clean ROM and bitstream (programmer op 9), only with
  Jason's go-ahead. Flashed 2026-12-16, with it: soc816-trk.fs (the
  whole-track boot ROM, its debug prints still in). Flash again once the
  clean ROM is built.
- [ ] **Reset delay.** After a reset, MiniMon comes up only after about
  4 minutes unless a CR arrives in the first 0.2 s (`holdboot.py`).
  Shorten it now that the floppy boots.
- [ ] **Timing:** `sys_clk` 41.3 MHz meets 40.5 MHz. `clk_pix5p` has
  TNS -7.039 ns on its 4 serializer paths, which are known; keep an eye on
  it.
- [ ] **Samsung monitor** blanks under graphics and blit traffic (a TV
  holds). Parked; the next idea is 54 MHz reduced blanking. On 2026-12-14
  the flashing came back for one boot cycle and stopped when OS16 locked
  up, which fits traffic as the trigger: drawing stops when OS16 does.
  Since then the board drives a small LCD with a Realtek (RTD) controller
  board: note whether it flashes too. 2026-12-17: it does, sometimes, so
  this is not the Samsung alone.
- [ ] **Sparkle**: small dots on the screen, most noticeable on a black
  background (the LCD, 2026-12-17). Dots like these are usually TMDS bit
  errors, from a marginal link or serializer timing (`clk_pix5p`'s TNS,
  above); the same cause could drop the sync and flash the screen black.
- [ ] **OS16 locked up** on that same boot (old kernel, `board-floppy5`;
  which bitstream is not known). Nothing was logged. The serial port is
  now logged across power cycles (scratchpad `bus/live/`), so the next
  lockup shows any trap or lock report.

## Board and PCB

### Board issues: the next revision

Design faults and additions for the next carrier PCB. Add to it as they
turn up.

- [ ] **Inverted mini-DIN connectors.** J1 (ADB) is mirrored, measured
  1-2 and 3-4. J2 and J3 (serial) are the same, measured 2026-12-18: J2's
  pin 7 is GND. The library is fixed, the PCB is not (below).
- [ ] **JP1 has no inverted DENSEL** (below).
- [ ] **J12's green LED is reversed.** The HR911105A has its LED anodes
  on the outer pins, 9 and 12. The schematic's symbol draws LED B with
  its anode on pin 10, so the board grounds the anode (pin 9) and drives
  the cathode through R39. Swap pins 9 and 10 (fix the symbol). REV B
  has a green LED soldered the right way round on the back.
- [ ] **Add an LCD power connector.**
- [ ] **Add sound.**

### Fitting and checks

- [ ] **Floppy pull-ups.** R17 (INDEX) needed resoldering. Inspect R18
  (TRK0), R19 (WP), R20 (RDATA) and R21 (DSKCHG) for the same fault.
- [ ] **JP1, "DENSEL polarity", has no inverted signal.** Pin 1 is the
  82077AA's DENSEL (U1.49), pin 2 goes to the floppy's pin 2, and pin 3
  is `~DENSEL`, which nothing drives. So pin 2 can only be DENSEL or
  floating; a drive that needs the other level for high density gets
  nothing. Add the inverter (or a pull-down option) in the next revision.
- [ ] **Mirrored mini-DIN footprints.** J1 (ADB) is mirrored 1-2 and 3-4.
  J2 and J3 (serial) are mirrored too, 1-2, 3-5, 4-7 and 6-8: pins 4 and
  7 are centred on the jack's face, but their legs are not. The library
  is fixed but the PCB is not; fix them in the next PCB revision. On REV
  B, a jack fitted on the bottom side, still facing the edge, mirrors its
  legs back: J3 is refitted that way, J2 not yet.
- [ ] **The final board** carries the FPGA (4 layers, 180 x 150 mm); see
  `docs/Hardware.md`.

## Board bring-up still to do

- [ ] **Test a SCSI disk.** The 53C80 and the terminated bus check out
  from MiniMon (2026-12-16); the disk is in the post. Then Volumes, Disk
  Tool and SCSIDisk on it, and DMA channel 0.
- [x] **The serial console on the carrier** works (2026-12-18), on J3,
  channel B. The line drivers (U9-U12) and JP6 are fitted. J3 is refitted
  on the bottom side (above); J2 is not, so OS16, MiniMon and the test
  tools moved the console to channel B. The cable is a Mini-DIN-8 plug to
  a DE9 female, for an FTDI USB serial cable: plug 3 TxD- to DE9 2, 5
  RxD- to 3, 4 GND and 8 RxD+ to 5, 1 HSKo to 8 CTS, 2 HSKi to 7 RTS, 7
  GPi to 4 DTR, 6 TxD+ open. With the real SCC (`SCC_EMU=0`, loaded to
  SRAM) and `BOARD_PORT` on the adapter: "OS16 boot" at reset, and a
  serial boot (serialboot.py) loaded MiniMon's 247 records in 22.5 s and
  ran the new kernel and Payload.
  - [ ] Flash a real-SCC bitstream, and write the new kernel to the
    floppy: the one there still prints on channel A.
  - [ ] Rockwell Forth (`ForthConsole-T20K.asm`) and Business Basic
    (`basic/console.asm`) still use channel A: move them to B for the
    carrier. The emulated SCC follows them to A.
  - [ ] Refit J2 on the bottom side too, for channel A.
- [x] **Soft power** works (2026-12-18). With JP4's shunt out, the supply
  stays off when the Pico's input comes on, the power key turns it on,
  and holding the key for 4 s turns it off (the FPGA's off burst on the
  Nano's LED pin). JP5 stays on when running without USB, so the key
  powers the Nano too; take it out when USB is plugged in. Two faults on
  the way, both Q2:
  - Q2's source pin was not soldered: the latch set, but `PS_ON#` stayed
    at 4.8 V.
  - After that rework, Q2 was shorted drain to source: the supply came
    on with its input, and the off burst cleared the latch (U16 pin 5 at
    0 V) without turning it off. A new 2N7002 cured both.
- [ ] **Power off from software.** Nothing in OS16 uses `$0480` yet. It
  needs a Shut Down that closes the files and then writes `$A5` to
  `$0482`, and the power key's `PRESSED` interrupt to offer it. The
  software off has not been tried from MiniMon either, though the 4 s
  hold uses the same burst.
- [ ] **Complete and test the RTC.** The DS12C887 on select 7, with U18
  (SN74LV27A) as its glue: replace the one that smoked (see above), then
  OS16's `Clock` and `RtcTest` on the board.

## Commits and housekeeping

- [x] **em16 `-swap0`/`-swap1`**: 65Tools da4a62d, pushed 2026-12-16;
  `bin/em16` swapped (os16-3a's ok), the old one `bin/em16.before-swap`.
- [x] **The OS16 work committed**: f83876f (2026-12-16), full suite
  87/87, a fresh clone built; pushed 2026-12-16 with the six Write
  commits under it (Jason's go-ahead). It held:
  - motors `$30` and `Result` waiting for RQM;
  - floppy retries (BootManager and `Floppy`) and their docs;
  - `LoadRace` and `LockTest`;
  - the locks (`ProcessManager`, `Files`, `FatFS`, `Volumes`,
    `ModuleManager`, `Floppy`) and the busy pointer, with their docs.
- [x] **`OS16_ToDo.md` updated** in f83876f:
  - "Reentrant modules" is mostly done; what is left is the drivers above
    and SmbFS.
  - "WAI in the idle process" looks done already: `Idle` calls
    `InterruptManager.Wait`.
- [x] **Save the bus test programs.** Moved 2026-12-14 to `fpga/tools/floppy`
  (its README lists them, `dskchg` among them), with `holdboot.py` in
  `fpga/tools`; committed 2026-12-16. Their `.lst` listings are ignored.
- [ ] **The MiniMon `console.asm` / `adb_host.v` mouse fix** belongs to
  another session and is uncommitted there. Leave it to that session.

## Later

- [ ] Blitter anti-aliased text (2-bit coverage plus a table in the
  PATTERN registers); deferred 2026-10-29.
