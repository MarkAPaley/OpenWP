#!/bin/bash
# Builds the Linux release of OpenWP and packs it as an AppImage:
#   bin/OpenWP-<version>-x86_64.AppImage
#
# The AppImage holds the program, the GTK2 libraries it uses (so it also runs
# where GTK2 is no longer installed), libhunspell and the en_US dictionary for
# the spell checker, the icon, a desktop entry and the licence texts.  It is
# built on this computer, so it runs on distributions with the same or a newer
# glibc.
#
# Usage:  ./make_appimage.sh [--no-build]
#   --no-build   pack the existing bin/x86_64-linux/OpenWP instead of building
#                it first with lazbuild ("Linux WPO Pass1" then "Pass2")
#
# Needs linuxdeploy (https://github.com/linuxdeploy/linuxdeploy/releases):
# on the PATH, in ~/.local/bin, or named by LINUXDEPLOY.  Other overrides:
#   FPCUP_DIR    root of an fpcupdeluxe install (default ~/fpcupdeluxe/fpcupdeluxe)
#   LAZBUILD     lazbuild command (default: fpcup's, else lazbuild on the PATH)
#   HUNSPELL_LIB libhunspell to bundle (default: found with ldconfig)
#   UPDATE_INFORMATION  update information embedded in the AppImage, telling
#                AppImageUpdate where the next version is (default: the
#                latest GitHub release of MarkAPaley/OpenWP).  With it,
#                bin/OpenWP-<version>-x86_64.AppImage.zsync is written too,
#                for publish-release.sh to upload.  Set it empty for neither.
set -euo pipefail
cd "$(dirname "$0")"

BUILD=1
for A in "$@"; do
  case "$A" in
    --no-build) BUILD=0 ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $A (try --help)" >&2; exit 1 ;;
  esac
done

die() { echo "make_appimage: $*" >&2; exit 1; }

VERSION=$(sed -n "s/^ *AppVersion *= *'\([^']*\)'.*/\1/p" src/core/appinfo.pas)
[ -n "$VERSION" ] || die "AppVersion not found in src/core/appinfo.pas"
EXE=bin/x86_64-linux/OpenWP
APPDIR=build/AppDir
OUT="bin/OpenWP-$VERSION-x86_64.AppImage"

# ---- linuxdeploy ----
LD="${LINUXDEPLOY:-}"
if [ -z "$LD" ]; then
  for C in linuxdeploy linuxdeploy-x86_64.AppImage \
           "$HOME/.local/bin/linuxdeploy" "$HOME/.local/bin/linuxdeploy-x86_64.AppImage"; do
    if command -v "$C" >/dev/null 2>&1; then LD=$(command -v "$C"); break; fi
  done
fi
[ -n "$LD" ] && [ -x "$LD" ] || die "linuxdeploy not found (set LINUXDEPLOY or put it in ~/.local/bin)"
# linuxdeploy is itself an AppImage; without FUSE it can unpack and run.
if [ ! -e /dev/fuse ]; then export APPIMAGE_EXTRACT_AND_RUN=1; fi

# ---- build ----
if [ "$BUILD" = 1 ]; then
  FPCUP="${FPCUP_DIR:-$HOME/fpcupdeluxe/fpcupdeluxe}"
  if [ -n "${LAZBUILD:-}" ]; then
    LB=($LAZBUILD)
  elif [ -x "$FPCUP/lazarus/lazbuild" ]; then
    # Long options only: a short one breaks lazbuild's argument parsing.
    LB=("$FPCUP/lazarus/lazbuild" "--lazarusdir=$FPCUP/lazarus" "--pcp=$FPCUP/config_lazarus")
  elif command -v lazbuild >/dev/null 2>&1; then
    LB=(lazbuild)
  else
    die "lazbuild not found (set LAZBUILD or FPCUP_DIR, or use --no-build)"
  fi
  for MODE in "Linux WPO Pass1" "Linux WPO Pass2"; do
    echo "== lazbuild $MODE"
    "${LB[@]}" "--bm=$MODE" --build-all gui/OpenWP.lpi > build/lazbuild.log 2>&1 ||
      { tail -30 build/lazbuild.log >&2; die "lazbuild $MODE failed (see build/lazbuild.log)"; }
  done
fi
[ -x "$EXE" ] || die "no $EXE (build the Linux release first, or drop --no-build)"

# ---- AppDir ----
echo "== AppDir in $APPDIR"
rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin/dict" "$APPDIR/usr/share/doc/openwp"
cp "$EXE" "$APPDIR/usr/bin/OpenWP"

# The spell checker looks for libhunspell.so and a dict folder next to the
# program before it tries the system (src/core/hunspell.pas).
HL="${HUNSPELL_LIB:-}"
if [ -z "$HL" ]; then
  # (awk stops at the first match; "|| true" because ldconfig then gets SIGPIPE)
  HL=$(ldconfig -p 2>/dev/null | awk '/libhunspell-1\.[0-9]+\.so\.0 .*x86-64/ {print $NF; exit}' || true)
fi
if [ -n "$HL" ] && [ -f "$HL" ]; then
  cp -L "$HL" "$APPDIR/usr/bin/libhunspell.so"
  echo "   bundled $HL"
else
  echo "   note: no libhunspell found; the spell checker will need the system's" >&2
fi
cp windows/dict/*.aff windows/dict/*.dic "$APPDIR/usr/bin/dict/"
# Translations of the program's text, looked for next to it
# (src/core/uilanguage.pas).
mkdir -p "$APPDIR/usr/bin/languages"
cp languages/*.po "$APPDIR/usr/bin/languages/"

cp LICENSE docs/LICENSE-*.txt docs/PRIVACY.md "$APPDIR/usr/share/doc/openwp/"
# linuxdeploy copies each bundled library's licence (its Debian package's
# /usr/share/doc/<package>/copyright) into the AppDir, but its dpkg-query
# lookup fails for libpcre.so.3 and libselinux.so.1, which it finds under
# /lib, so their licences are put in here.  libpcre3's BSD licence asks for
# its notice to go with binary copies; libselinux1 is public domain.
for PKG in libpcre3 libselinux1; do
  if [ -f "/usr/share/doc/$PKG/copyright" ]; then
    mkdir -p "$APPDIR/usr/share/doc/$PKG"
    cp "/usr/share/doc/$PKG/copyright" "$APPDIR/usr/share/doc/$PKG/"
  else
    echo "   warning: no /usr/share/doc/$PKG/copyright -- its licence is not in the AppImage" >&2
  fi
done
mkdir -p "$APPDIR/usr/share/doc/openwp/samples"
cp samples/* "$APPDIR/usr/share/doc/openwp/samples/"

DESKTOP=build/openwp.desktop
cat > "$DESKTOP" <<'EOF'
[Desktop Entry]
Type=Application
Name=OpenWP
GenericName=Word Processor
Comment=A word processor that shows its codes
Exec=OpenWP %f
Icon=openwp
Terminal=false
Categories=Office;WordProcessor;
Keywords=word processor;WordPerfect;reveal codes;
StartupNotify=true
MimeType=application/x-openwp;
EOF
# The .owp file type the entry claims, for AppImage integration tools
# (Gear Lever, appimaged) to install with the entry.  Keep it the same as
# OwpMimeTypeXml in src/core/desktopentry.pas, which File > Create desktop
# shortcut writes.
mkdir -p "$APPDIR/usr/share/mime/packages"
cat > "$APPDIR/usr/share/mime/packages/openwp.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-openwp">
    <comment>OpenWP document</comment>
    <sub-class-of type="application/zip"/>
    <generic-icon name="x-office-document"/>
    <glob pattern="*.owp"/>
  </mime-type>
</mime-info>
EOF
cp assets/OpenWP.png build/openwp.png
cp assets/OpenWP.svg build/openwp.svg

# ---- pack ----
# linuxdeploy copies in the libraries the program and libhunspell use, apart
# from the ones every desktop system has (glibc, X11, fontconfig, ...).
echo "== linuxdeploy"
rm -f "$OUT" "$OUT.zsync"
"$LD" --appdir "$APPDIR" \
    --executable "$APPDIR/usr/bin/OpenWP" \
    --desktop-file "$DESKTOP" \
    --icon-file build/openwp.png --icon-file build/openwp.svg \
    > build/linuxdeploy.log 2>&1 ||
  { tail -30 build/linuxdeploy.log >&2; die "linuxdeploy failed (see build/linuxdeploy.log)"; }

# The LCL (gtk2extra.inc) also opens GDK by its unversioned development
# name.  Without this link that finds the system's GDK where the GTK2
# development package is installed, and two GDKs in one process break
# ("cannot register existing type 'GdkScreen'").
[ -f "$APPDIR/usr/lib/libgdk-x11-2.0.so.0" ] ||
  die "linuxdeploy did not bundle libgdk-x11-2.0.so.0 (see build/linuxdeploy.log)"
ln -sf libgdk-x11-2.0.so.0 "$APPDIR/usr/lib/libgdk-x11-2.0.so"

# With update information the plugin embeds it and writes $OUT.zsync (some
# versions write it in the current folder instead).
UPDATE_INFO="${UPDATE_INFORMATION-gh-releases-zsync|MarkAPaley|OpenWP|latest|OpenWP-*-x86_64.AppImage.zsync}"
ZSYNC_NAME="$(basename "$OUT").zsync"
rm -f "$ZSYNC_NAME"
ARCH=x86_64 LINUXDEPLOY_OUTPUT_VERSION="$VERSION" LDAI_OUTPUT="$OUT" \
  LDAI_UPDATE_INFORMATION="$UPDATE_INFO" UPDATE_INFORMATION="$UPDATE_INFO" \
  "$LD" --appdir "$APPDIR" --output appimage >> build/linuxdeploy.log 2>&1 ||
  { tail -30 build/linuxdeploy.log >&2; die "linuxdeploy failed (see build/linuxdeploy.log)"; }
[ -f "$OUT" ] || die "linuxdeploy finished but $OUT is missing (see build/linuxdeploy.log)"
chmod +x "$OUT"
if [ -n "$UPDATE_INFO" ]; then
  [ -f "$ZSYNC_NAME" ] && mv -f "$ZSYNC_NAME" "$OUT.zsync"
  [ -f "$OUT.zsync" ] || die "linuxdeploy finished but $OUT.zsync is missing (see build/linuxdeploy.log)"
  echo "== made $OUT.zsync"
fi
echo "== made $OUT ($(du -h "$OUT" | cut -f1))"
