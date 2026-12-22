#!/bin/bash
# Verify a relocated tree without Homebrew or previously registered GStreamer plugins.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
fw=$(cd "$1" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
media="$fw/GStreamer.framework/Versions/1.0"
test -s "$media/share/licenses/gstreamer-installer-license.txt"
test ! -e "$fw/renderer"
test ! -e "$fw/SikarugirSdk.framework"
test ! -e "$fw/libMoltenVK.dylib"
find "$fw" -type f \( -name '*.dylib' -o -name 'gst-*' \) -print0 | while IFS= read -r -d '' file; do
    [[ $(lipo -archs "$file") == x86_64 ]] || { echo "Wrong architecture: $file"; exit 1; }
    codesign --verify "$file"
    otool -L "$file" | awk 'NR > 1 {print $1}' | while read -r dep; do
        case "$dep" in
            /usr/lib/*|/System/*) ;;
            @loader_path/*) test -f "$(dirname "$file")/${dep#@loader_path/}" ;;
            @rpath/*) test -f "$(dirname "$file")/${dep#@rpath/}" || test -f "$media/lib/${dep#@rpath/}" ;;
            *) echo "Unexpected dependency $dep in $file" >&2; exit 1 ;;
        esac
    done
done
# Load both media ABIs and check decoder registration under Rosetta or on Intel.
clang -arch x86_64 "$here/verify.c" -o "$tmp/load"
(cd "$fw" && env -i HOME="$tmp" "$tmp/load")
export GST_PLUGIN_SYSTEM_PATH="$media/lib/gstreamer-1.0" GST_PLUGIN_PATH=
export GST_PLUGIN_SCANNER="$media/libexec/gstreamer-1.0/gst-plugin-scanner" GST_REGISTRY="$tmp/registry"
"$media/bin/gst-inspect-1.0" avdec_h264 >/dev/null
"$media/bin/gst-inspect-1.0" qtdemux >/dev/null
"$media/bin/gst-inspect-1.0" -b | tee "$tmp/blocked"
grep -q 'Total count: 0 blacklisted files' "$tmp/blocked"
echo 'Verified x86_64 support libraries and GStreamer plugins.'
