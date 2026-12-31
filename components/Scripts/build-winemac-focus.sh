#!/bin/zsh
# Build the focus-fixed winemac.so for the Sikarugir Wine 10.0 engines as an engine component:
# dist/winemac-focus-<tag>.tar.xz holds winemac.so at its top level, and the manifest lays it over
# engine/lib/wine/x86_64-unix/winemac.so once the Wine archive has unpacked (order 1).
# Sikarugir 10.0_8 already skips the synthetic WM_MOUSEACTIVATE, retains GOT_FOCUS in
# makeFocused: and delivers windowDidBecomeKey: even when Wine made the window key.
# Only the Retina resolution fix remains. Verify both the file and instruction before editing.
# Usage: Scripts/build-winemac-focus.sh [tag]   -> prints the archive's sha256 and size
set -euo pipefail
cd "$(dirname "$0")/.."
TAG="${1:-$(date +%Y%m%d)}"
WINE_URL=$(plutil -extract url raw -o - sikarugir.json)
WINE_SHA=$(plutil -extract sha256 raw -o - sikarugir.json)
MAC_SHA=40ac732abaa0a44716d944cc9982c04bcc56c0a206b66c313fe7cc3837404f94
OUT=dist/winemac-focus; rm -rf "$OUT"; mkdir -p "$OUT" dist

# The engine installer's download cache has the archive on any Mac that installed the default engine.
ARCHIVE="$HOME/Library/Application Support/Highball/downloads/${WINE_URL##*/}"
if [[ ! -f "$ARCHIVE" || "$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)" != "$WINE_SHA" ]]; then
  ARCHIVE=dist/${WINE_URL##*/}
  [[ -f "$ARCHIVE" ]] || curl -fL --retry 3 -o "$ARCHIVE" "$WINE_URL"
fi
[[ "$(shasum -a 256 "$ARCHIVE" | cut -d' ' -f1)" == "$WINE_SHA" ]] || { echo "the Wine archive's checksum is not $WINE_SHA" >&2; exit 1; }

tar -xJf "$ARCHIVE" -C "$OUT" wswine.bundle/lib/wine/x86_64-unix/winemac.so
SRC="$OUT/wswine.bundle/lib/wine/x86_64-unix/winemac.so"
[[ "$(shasum -a 256 "$SRC" | cut -d' ' -f1)" == "$MAC_SHA" ]] || { echo "winemac.so is not the build these offsets were read from" >&2; exit 1; }

python3 - "$SRC" "$OUT/winemac.so" <<'EOF'
import sys
b = bytearray(open(sys.argv[1], 'rb').read())
# (file offset, bytes there now, bytes written, what it does). __TEXT maps at address 0, so a file
# offset is also the address a disassembler prints.
EDITS = [
    (0x24ff1, '41d3e6', '0f1f00',
     'macdrv_GetDeviceCaps: shll %cl,%r14d (HORZRES/VERTRES doubled when retina_on) becomes a 3-byte nop, so a retina process sees the same size as GetSystemMetrics (athei fa43d6db2, highball#261)'),
]
for off, old, new, why in EDITS:
    old_b, new_b = bytes.fromhex(old), bytes.fromhex(new)
    assert len(old_b) == len(new_b), f'{off:#x}: an edit must keep the length'
    found = bytes(b[off:off + len(old_b)])
    if found != old_b:
        sys.exit(f'{off:#x}: expected {old}, found {found.hex()}')
    b[off:off + len(new_b)] = new_b
    print(f'{off:#x}  {old} -> {new}  {why}')
open(sys.argv[2], 'wb').write(b)
EOF

# Ad-hoc, like the original, under the original's identifier.
ID=$(codesign -dv "$SRC" 2>&1 | sed -n 's/^Identifier=//p')
codesign -f -s - -i "$ID" "$OUT/winemac.so"
codesign -v "$OUT/winemac.so"
COPYFILE_DISABLE=1 tar -C "$OUT" -cJf "dist/winemac-focus-$TAG.tar.xz" winemac.so
echo "winemac.so sha256 $(shasum -a 256 "$OUT/winemac.so" | cut -d' ' -f1)"
echo "dist/winemac-focus-$TAG.tar.xz sha256 $(shasum -a 256 "dist/winemac-focus-$TAG.tar.xz" | cut -d' ' -f1) size $(stat -f %z "dist/winemac-focus-$TAG.tar.xz")"
