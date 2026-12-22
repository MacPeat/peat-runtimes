# Reuse the official, checksum-pinned universal SDK already used by the FEX build.
# Expand in the scratch directory. Nothing is installed in /Library/Frameworks.
field() { jq -er ".gstreamer.$1" "$root/inputs-arm64.json"; }
version=$(field version)
cd "$work/build"
for kind in runtime devel; do
    url=$(field "${kind}_url")
    fetch "$url" "$(field "${kind}_sha256")"
    pkgutil --expand "$cache/${url##*/}" "gst-$kind"
done
framework="$work/build/GStreamer.framework"
libroot="$framework/Versions/1.0"
unpack() { python3 "$root/gstreamer/unpkg.py" "$@"; }
unpack "gst-runtime/osx-framework-$version-universal.pkg" "$framework"
for component in $(field 'components[]'); do
    unpack "gst-runtime/$component-$version-universal.pkg" "$libroot"
    licenses="gst-devel/$component-devel-$version-universal.pkg"
    if [[ -d $licenses ]]; then unpack "$licenses" "$libroot" './share/licenses/*'; fi
done
cp gst-runtime/Resources/license.txt "$libroot/share/licenses/gstreamer-installer-license.txt"
python3 "$root/gstreamer/prune.py" "$framework" --thin-x86_64
