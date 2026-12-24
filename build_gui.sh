#!/bin/sh
# Builds the GUI with plain fpc against an installed LCL (gtk2).
# With a normal Lazarus install, prefer:  lazbuild gui/OpenWP.lpi
#
# Defaults to the fpcupdeluxe install in ~/fpcupdeluxe/fpcupdeluxe.  Override:
#   FPCUP_DIR    root of an fpcupdeluxe install (fpc/ and lazarus/ inside)
#   LAZARUS_DIR  Lazarus source tree with built LCL units
#   FPC          compiler command; when unset, fpcup's fpc is run with its own
#                fpc.cfg (-n ignores system-wide configs, as fpcup's fpc.sh does)
set -e
cd "$(dirname "$0")"
FPCUP="${FPCUP_DIR:-$HOME/fpcupdeluxe/fpcupdeluxe}"
L="${LAZARUS_DIR:-$FPCUP/lazarus}"
T=x86_64-linux
if [ -z "$FPC" ]; then
  FPC_BIN="$FPCUP/fpc/bin/$T"
  if [ -x "$FPC_BIN/fpc" ] && [ -f "$FPC_BIN/fpc.cfg" ]; then
    FPC="$FPC_BIN/fpc -n @$FPC_BIN/fpc.cfg"
  else
    FPC=fpc
  fi
fi
if [ ! -d "$L/lcl/units/$T/gtk2" ]; then
  echo "No gtk2 LCL units in $L/lcl/units/$T (set LAZARUS_DIR)" >&2
  exit 1
fi
mkdir -p build bin
$FPC -Mobjfpc -Sh -vewnh -vm5024 -dLCL -dLCLgtk2 \
  -Fu"$L/lcl/units/$T" -Fu"$L/lcl/units/$T/gtk2" \
  -Fu"$L/components/lazutils/lib/$T" \
  -Fu"$L/components/freetype/lib/$T" \
  -Fusrc/core -Fugui -Fisrc/core -FUbuild -FEbin gui/OpenWP.lpr
# The translations next to the program, where it looks for them.
mkdir -p bin/languages
cp languages/*.po bin/languages/
