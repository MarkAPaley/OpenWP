#!/bin/sh
# Installs a Linux build for the current user, run by the Lazarus "Linux"
# build modes after linking:
#
#     sh tools/install_local.sh <built program>
#
# The program goes to ~/.local/bin/openwp and the translations to
# ~/.local/share/openwp/languages, where the program looks for them
# (<program folder>/../share/openwp/languages; see src/core/uilanguage.pas).
# They are also put next to the built program (<program folder>/languages),
# for the copy the IDE runs.  The sample documents go to
# ~/.local/share/openwp/samples, for Help > Open sample document (see
# src/core/samplefiles.pas).
set -e
[ -n "$1" ] && [ -f "$1" ] || { echo "usage: $0 <built program>" >&2; exit 1; }
ROOT=$(cd "$(dirname "$0")/.." && pwd)
install -D -m 755 "$1" "$HOME/.local/bin/openwp"
mkdir -p "$HOME/.local/share/openwp/languages"
install -m 644 "$ROOT"/languages/*.po "$HOME/.local/share/openwp/languages/"
mkdir -p "$HOME/.local/share/openwp/samples"
install -m 644 "$ROOT"/samples/* "$HOME/.local/share/openwp/samples/"
mkdir -p "$(dirname "$1")/languages"
# cp, not install: the project may be on a drive (NTFS, say) whose files
# take no permission changes.
cp -f "$ROOT"/languages/*.po "$(dirname "$1")/languages/"
