#!/bin/bash
# Keep the layout used by both engines' existing @rpath entries and Peat's linkRuntime.
set -euo pipefail
export COPYFILE_DISABLE=1
work=$1
here=$(cd "$(dirname "$0")" && pwd)
build="$work/build"
stage=$(mktemp -d "$build/stage.XXXXXXXX")
fw="$stage/frameworks"
media="$fw/GStreamer.framework/Versions/1.0"
mkdir -p "$fw/licenses" "$stage/sources"
# Only the relocatable runtime directories. Ignore SDK headers, settings, caches and broken symlinks.
for dir in bin lib libexec share/licenses; do
    mkdir -p "$media/$dir"
    cp -R "$build/GStreamer.framework/Versions/1.0/$dir/" "$media/$dir/"
done
ln -s 1.0 "$fw/GStreamer.framework/Versions/Current"

# Use each library's ABI name, independent of upstream version symlinks.
# Dependencies of a library built here must come from the same directory or macOS.
relocate() {
    local file=$1 to=$2 id out dep
    id=$(otool -D "$file" | tail -1)
    out="$to/${id##*/}"
    cp -fL "$file" "$out"
    chmod 755 "$out"
    local args=(-id "@rpath/${id##*/}")
    while read -r dep; do
        case "$dep" in
            /usr/lib/*|/System/*) ;;
            "$build"/*) args+=(-change "$dep" "@loader_path/${dep##*/}") ;;
            *) echo "Unexpected dependency $dep in $file" >&2; exit 1 ;;
        esac
    done < <(otool -L "$file" | awk 'NR > 2 {print $1}')
    install_name_tool "${args[@]}" "$out"
    codesign --force --sign - --timestamp=none "$out"
}

for name in inotify.0 SDL2-2.0.0 freetype.6 png16.16 gmp.10 nettle.9 hogweed.7 tasn1.6 unistring.5 idn2.0 gnutls.30; do
    relocate "$build/prefix/lib/lib$name.dylib" "$fw"
done
# GStreamer's libav plugin and Wine 10 use ABI 61. Replace the matching SDK
# copies in place so they load the same libraries. Wine 11 needs ABI 63.
for name in avcodec.61 avformat.61 avutil.59 swresample.5 swscale.8; do
    relocate "$build/ffmpeg7/lib/lib$name.dylib" "$media/lib"
done
for name in avcodec.63 avformat.63 avutil.61 swresample.7 swscale.10; do
    relocate "$build/ffmpeg9/lib/lib$name.dylib" "$fw"
done

cp "$here/sources.tsv" "$fw/licenses/"
cp "$here/README.md" "$fw/licenses/BUILD.md"
jq '.gstreamer' "$here/../inputs-arm64.json" > "$fw/licenses/gstreamer.json"
while read -r name url digest; do
    file="${CACHE:-$work/downloads}/${url##*/}"
    echo "$digest  $file" | shasum -a 256 -c -
    cp "$file" "$stage/sources/"
    [[ $name != nasm ]] || continue
    (cd "$build/src/$name"
     shopt -s nullglob
     mkdir "$fw/licenses/$name"
     cp -R COPYING* LICENSE* docs/FTL.TXT* "$fw/licenses/$name/")
done < "$here/sources.tsv"
cp "$here/sources.tsv" "$stage/sources/"
"$here/verify.sh" "$fw"
cd "$work/dist"
name=peat-runtime-x86_64-v1
owner=(--uid 0 --gid 0 --uname root --gname wheel)
XZ_OPT=-4 tar -cJf "$name.tar.xz" "${owner[@]}" -C "$stage" frameworks
tar -cf "$name-sources.tar" "${owner[@]}" -C "$stage" sources
shasum -a 256 "$name.tar.xz" "$name-sources.tar" > SHA256SUMS
cat SHA256SUMS
