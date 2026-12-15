#!/bin/zsh
# Wait for the board's USB port to go and come back (a power-up), catch
# MiniMon, run a program at $2000 and dump memory with dm:
#   repower.sh prog.hex ["dm 3000 80" ...]
# holdboot.out is written to the current directory.
H=${0:A:h}
T=$H/..
W=.
prog=$1; shift
P=/Applications/GowinIDE.app/Contents/Resources/Gowin_EDA/Programmer/bin

python3 -c "
import glob,time,sys
for i in range(1200):
    if not glob.glob('/dev/cu.usbserial-*'): print(time.strftime('%T'),'port gone'); break
    time.sleep(0.5)
else: sys.exit('port never went')
for i in range(1800):
    if len(glob.glob('/dev/cu.usbserial-*'))>=2: print(time.strftime('%T'),'port up'); sys.exit(0)
    time.sleep(0.5)
sys.exit('port never came back')" || exit 1
perl -e 'select undef,undef,undef,2'

: > $W/holdboot.out
(python3 $T/holdboot.py 120 > $W/holdboot.out 2>&1 &)
perl -e 'select undef,undef,undef,1'
cd $P && perl -e 'alarm 120; exec @ARGV' ./programmer_cli --device GW2AR-18C --operation_index 1 2>&1 | tr '\r' '\n' | grep -viE 'programing:|programming\.\.\.|^\s*$' | tail -1
for i in $(seq 1 30); do grep -q 'MiniMon: at the prompt\|no prompt' $W/holdboot.out && break; perl -e 'select undef,undef,undef,1'; done
tail -1 $W/holdboot.out
grep -q 'MiniMon: at the prompt' $W/holdboot.out || exit 1

perl -e 'alarm 60; exec @ARGV' python3 $T/mload.py $prog 2000 || exit 1
perl -e 'alarm 90; exec @ARGV' python3 $H/rungo.py 2000 80
perl -e 'alarm 10; exec @ARGV' python3 $T/board.py send "" > /dev/null 2>&1
for a in "$@"; do
  perl -e 'alarm 30; exec @ARGV' python3 $T/board.py send "$a" 2>&1
done
