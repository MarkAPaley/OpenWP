#!/bin/sh
# Copies what the Windows builds need beside OpenWP.exe into the lazbuild
# output folders: libhunspell.dll for the target, the dict folder (the
# en_US dictionary) and the languages folder (the translations).  Run after building the Windows modes; a target whose
# DLL or output folder is missing is skipped with a note.
set -e
cd "$(dirname "$0")/.."
for T in i386-win32 x86_64-win64; do
  DEST="bin/$T"
  if [ ! -d "$DEST" ]; then
    echo "skipped $T: no $DEST (build that mode first)"
    continue
  fi
  if [ ! -f "windows/$T/libhunspell.dll" ]; then
    echo "skipped $T: no windows/$T/libhunspell.dll (see windows/build_hunspell_dll.sh)"
    continue
  fi
  cp "windows/$T/libhunspell.dll" "$DEST/"
  mkdir -p "$DEST/dict"
  cp windows/dict/*.aff windows/dict/*.dic "$DEST/dict/"
  mkdir -p "$DEST/languages"
  cp languages/*.po "$DEST/languages/"
  echo "staged $DEST"
done
