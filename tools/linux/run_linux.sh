#!/bin/bash
# Runs the demo's unattended autotest on Linux and prints its log.
#   bash tools/linux/run_linux.sh <folder with the Linux build: the program GMRollback and assets/> [seconds=300]
# Build it in GameMaker (Create Executable, as a zip) or with Igor, and unpack it. It needs a desktop: the game opens a window.
D="${1:?folder of the build}"; SAVE="$HOME/.config/GMRollback"
rm -f "$SAVE"/gmrollback_autotest_* "$D"/gmrollback_autotest_*
cd "$D" || exit 2
export DISPLAY="${DISPLAY:-:0}"
GMROLLBACK_AUTOTEST=1 LD_LIBRARY_PATH="$PWD/assets:/opt/gmrunner-libs:$LD_LIBRARY_PATH" timeout -k 5 "${2:-300}" ./GMRollback > "$SAVE.runner.log" 2>&1 </dev/null
echo "exit code: $?"
LOG="$SAVE/gmrollback_autotest_log.txt"; [ -f "$LOG" ] || LOG="./gmrollback_autotest_log.txt"     # started from its own folder, it writes there
cat "$LOG"
grep -q "RESULT=PASS" "$LOG"
