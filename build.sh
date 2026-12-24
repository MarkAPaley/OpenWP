#!/bin/sh
# Builds and runs the test suite and the console demo with plain FPC.
# Requires Free Pascal 3.2 or later (fcl-xml, fcl-fpcunit and paszlib units).
#
# Defaults to the fpcupdeluxe compiler in ~/fpcupdeluxe/fpcupdeluxe.  Override:
#   FPCUP_DIR    root of an fpcupdeluxe install (fpc/ inside)
#   FPC          compiler command; when unset, fpcup's fpc is run with its own
#                fpc.cfg (-n ignores system-wide configs, as fpcup's fpc.sh
#                does), or plain fpc from the PATH when there is no fpcup
set -e
cd "$(dirname "$0")"
FPCUP="${FPCUP_DIR:-$HOME/fpcupdeluxe/fpcupdeluxe}"
if [ -z "$FPC" ]; then
  FPC_BIN="$FPCUP/fpc/bin/x86_64-linux"
  if [ -x "$FPC_BIN/fpc" ] && [ -f "$FPC_BIN/fpc.cfg" ]; then
    FPC="$FPC_BIN/fpc -n @$FPC_BIN/fpc.cfg"
  else
    FPC=fpc
  fi
fi
mkdir -p build bin
FLAGS="-Mobjfpc -Sh -vewnh -vm5024 -Fusrc/core -Fisrc/core -Futests -Fitests -FUbuild -FEbin"
if [ "$1" = "debug" ]; then FLAGS="$FLAGS -gh -gl"; fi
$FPC $FLAGS tests/TestRunner.lpr
$FPC $FLAGS demo/RevealDemo.lpr
$FPC $FLAGS demo/MakeSample.lpr
$FPC $FLAGS demo/MakeLorem.lpr
$FPC $FLAGS demo/LayoutBench.lpr
$FPC $FLAGS demo/ExportPdfDemo.lpr
$FPC $FLAGS demo/OdfConvert.lpr
$FPC $FLAGS demo/MakeLabels.lpr
echo "--- running tests"
./bin/TestRunner --all --format=plain
