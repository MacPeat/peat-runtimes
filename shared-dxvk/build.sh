#!/bin/bash
# Run from a fresh macOS scratch directory. See README.md for prerequisites.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
work=$PWD
cache=${CACHE:-"$work/downloads"}
jobs=${JOBS:-6}
version=1.10.3-async-r1
name=peat-dxvk-$version
stage="$work/stage/renderers"
export LC_ALL=C TZ=UTC COPYFILE_DISABLE=1 SOURCE_DATE_EPOCH=1797897600
mkdir -p "$cache"
mkdir src build stage dist logs
mkdir -p "$stage"/{dxvk,d9vk}/wine

# Keep the original, checksummed archives so the same build can run offline.
archives=()
while IFS=$'\t' read -r project url hash; do
    file="$project-${url##*/}.tar.gz"
    archives+=("$file")
    if [[ ! -f $cache/$file ]]; then
        curl -q --fail --location --retry 3 --proto '=https' --proto-redir '=https' -o "$cache/$file.part" "$url"
        echo "$hash  $cache/$file.part" | shasum -a 256 -c -
        mv "$cache/$file.part" "$cache/$file"
    else
        echo "$hash  $cache/$file" | shasum -a 256 -c -
    fi
    case "$project" in
        SPIRV-Headers) dir=src/d9vk/include/spirv ;;
        Vulkan-Headers) dir=src/d9vk/include/vulkan ;;
        *) dir="src/$project" ;;
    esac
    mkdir -p "$dir"
    tar -xf "$cache/$file" --strip-components=1 -C "$dir"
done < "$here/sources.tsv"

patch -d src/DXVK-macOS -p1 < "$here/d3d10-wine-dxgi.patch"

# Some MinGW-w64 releases use a different typedef for the same query result.
if ! printf '#include <d3d9.h>\nD3DDEVINFO_RESOURCEMANAGER x;\n' | \
    x86_64-w64-mingw32-gcc -x c -fsyntax-only - 2>logs/d3d9-types.log; then
    patch -d src/d9vk -p1 < "$here/d9vk-mingw.patch"
fi

compile() {
    local project=$1 bits=$2 nine=$3 eleven=$4 build="build/$1-$2"
    meson setup "$build" "src/$project" --cross-file "$work/src/$project/build-win$bits.txt" \
        --buildtype=release --wrap-mode=nodownload -Dcpp_link_args=-Wl,--no-insert-timestamp \
        -Denable_dxgi=false -Denable_d3d9="$nine" -Denable_d3d10="$eleven" -Denable_d3d11="$eleven"
    ninja -C "$build" -j "$jobs"
}

# WINEDLLPATH needs Wine's builtin marker at offset 0x40 in the PE DOS stub.
stage_dll() {
    local source=$1 symbol=$3 folder="$stage/$2/wine/$arch-windows"
    local dll="$folder/${source##*/}" info="logs/$arch-${source##*/}.txt"
    mkdir -p "$folder"
    "$target-strip" --strip-unneeded -o "$dll" "$source"
    [[ $(od -An -tu4 -j60 -N4 "$dll") -ge 81 ]]
    printf 'Wine builtin DLL\0' | dd of="$dll" bs=1 seek=64 conv=notrunc 2>/dev/null
    "$target-objdump" -fp "$dll" > "$info"
    grep -q "file format $format$" "$info"
    grep -q " $symbol$" "$info"
    if grep -Ei 'DLL Name: (libgcc|libstdc\+\+|libwinpthread|metalvulkan)' "$info"; then
        echo "Unexpected dependency in $dll" >&2
        exit 1
    fi
}

for bits in 64 32; do
    if [[ $bits == 64 ]]; then
        arch=x86_64 target=x86_64-w64-mingw32 format=pei-x86-64
    else
        arch=i386 target=i686-w64-mingw32 format=pei-i386
    fi
    for project in DXVK-macOS d9vk; do
        nine=false eleven=true
        if [[ $project == d9vk ]]; then nine=true eleven=false; fi
        log="logs/$project-$bits.log"
        echo "Compiling $project ($arch)"
        compile "$project" "$bits" "$nine" "$eleven" > "$log" 2>&1
    done
    stage_dll "build/DXVK-macOS-$bits/src/d3d10/d3d10core.dll" dxvk D3D10CoreCreateDevice
    stage_dll "build/DXVK-macOS-$bits/src/d3d11/d3d11.dll" dxvk D3D11CreateDevice
    stage_dll "build/d9vk-$bits/src/d3d9/d3d9.dll" d9vk Direct3DCreate9
done

for role in dxvk d9vk; do
    project=DXVK-macOS
    if [[ $role == d9vk ]]; then project=d9vk; fi
    dir="$stage/$role"
    printf '%s\n' "$version" > "$dir/version"
    cp "$here/README.md" "$here/sources.tsv" "src/$project/LICENSE" "$dir/"
    cp "src/$project/include/openvr/LICENSE" "$dir/LICENSE-OpenVR"
    cp src/d9vk/include/spirv/LICENSE "$dir/LICENSE-SPIRV-Headers"
    cp src/d9vk/include/vulkan/LICENSE.md "$dir/LICENSE-Vulkan-Headers.md"
    cp -R src/d9vk/include/vulkan/LICENSES "$dir/"
done
cp "$here/d3d10-wine-dxgi.patch" "$stage/dxvk/"
cp "$here/d9vk-mingw.patch" "$stage/d9vk/"

# Only the two overlays are installed. Distribute complete source inputs separately.
find stage -exec touch -t 202612220000 {} +
tar -cJf "dist/$name.tar.xz" --uid 0 --gid 0 --uname root --gname wheel -C stage renderers
tar -cf "dist/$name-sources.tar" --uid 0 --gid 0 --uname root --gname wheel \
    -C "$here" build.sh d3d10-wine-dxgi.patch d9vk-mingw.patch README.md sources.tsv \
    -C "$cache" "${archives[@]}"
cd dist
shasum -a 256 "$name.tar.xz" "$name-sources.tar" | tee SHA256SUMS
