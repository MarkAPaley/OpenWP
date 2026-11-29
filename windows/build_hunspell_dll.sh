#!/bin/sh
# Builds libhunspell.dll for 32-bit and 64-bit Windows with the mingw-w64
# cross compiler, as one self-contained file each (the C++ runtime linked
# in statically, so no libstdc++/libgcc DLLs are needed beside it).
#
#   windows/build_hunspell_dll.sh /path/to/hunspell-1.7.2
#
# The source is the release tarball from
#   https://github.com/hunspell/hunspell/releases/download/v1.7.2/hunspell-1.7.2.tar.gz
#   (sha256 11ddfa39afe28c28539fe65fc4f1592d410c1e9b6dd7d8a91ca25d85e9ec65b8)
# Its configure script is not needed: the library is compiled directly.
#
# The compilers are found on the PATH as i686-w64-mingw32-g++-win32 and
# x86_64-w64-mingw32-g++-win32 (Debian/Ubuntu packages
# g++-mingw-w64-i686-win32 and g++-mingw-w64-x86-64-win32), or in the folder
# MINGW_BIN when it is set.
#
# Output: windows/i386-win32/libhunspell.dll and
#         windows/x86_64-win64/libhunspell.dll
set -e
SRC="$1"
if [ -z "$SRC" ] || [ ! -f "$SRC/src/hunspell/hunspell.cxx" ]; then
  echo "usage: $0 /path/to/hunspell-source" >&2
  exit 1
fi
OUT="$(cd "$(dirname "$0")" && pwd)"
LIB="$SRC/src/hunspell"
FILES="affentry affixmgr csutil filemgr hashmgr hunspell hunzip phonet replist suggestmgr"

build() {
  CXX="$1"; DEST="$2"
  if [ -n "$MINGW_BIN" ]; then CXX="$MINGW_BIN/$CXX"; fi
  mkdir -p "$DEST"
  SOURCES=""
  for F in $FILES; do SOURCES="$SOURCES $LIB/$F.cxx"; done
  # shellcheck disable=SC2086
  "$CXX" -O2 -shared -DBUILDING_LIBHUNSPELL -I"$LIB" $SOURCES \
    -static-libgcc -static-libstdc++ -Wl,-Bstatic -s \
    -o "$DEST/libhunspell.dll"
  echo "built $DEST/libhunspell.dll"
}

build i686-w64-mingw32-g++-win32 "$OUT/i386-win32"
build x86_64-w64-mingw32-g++-win32 "$OUT/x86_64-win64"
