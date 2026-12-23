#!/bin/bash
# Run in a fresh scratch directory. --check only fetches the renderer and headers.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
cache=${CACHE:-"$PWD/downloads"}
llvm=$PWD/llvm
version=$(cat "$here/version")
name=peat-dxmt-$version
stage=$PWD/stage/renderers/dxmt
export LC_ALL=C TZ=UTC COPYFILE_DISABLE=1 MACOSX_DEPLOYMENT_TARGET=14.0
export CC=/usr/bin/clang CXX=/usr/bin/clang++ CC_FOR_BUILD=/usr/bin/clang CXX_FOR_BUILD=/usr/bin/clang++
export SOURCE_DATE_EPOCH=1796711275
if (( $# > 1 )) || [[ -n ${1:-} && $1 != --check ]]; then
    echo "Usage: build.sh [--check]" >&2
    exit 2
fi
[[ $cache == /* && $version =~ ^[0-9]+[.][0-9]+([.][0-9]+)?-r[1-9][0-9]*(-dev-[0-9a-f]{12})?$ ]]
mkdir -p "$cache"
mkdir src logs
archives=()
while IFS=$'\t' read -r project url hash; do
    case "$project" in
        dxmt) dir=src/dxmt ;;
        nvapi) dir=src/dxmt/external/nvapi ;;
        directx) dir=src/dxmt/include/native/directx ;;
        llvm|llvm-darwin|wine) [[ ${1:-} != --check ]] || continue; dir=src/$project ;;
        *) echo "Unexpected DXMT input: $project" >&2; exit 1 ;;
    esac
    file="$project-${url##*/}"
    case "$file" in *.tar.xz|*.tar.gz) ;; *) file=$file.tar.gz ;; esac
    [[ $hash =~ ^[0-9a-f]{64}$ && $url == https://* ]]
    if [[ ! -f $cache/$file ]]; then
        curl -q --fail --silent --show-error --location --retry 3 --proto '=https' --proto-redir '=https' \
            -o "$cache/$file.part" "$url"
        echo "$hash  $cache/$file.part" | shasum -a 256 -c -
        mv "$cache/$file.part" "$cache/$file"
    else
        echo "$hash  $cache/$file" | shasum -a 256 -c -
    fi
    # Link only the LLVM project's prebuilt Intel archives. Keep the matching
    # LLVM source and licence for distribution, without building any of it.
    if [[ $project == llvm-darwin ]]; then
        root=clang+llvm-15.0.7-x86_64-apple-darwin21.0
        mkdir "$llvm"
        tar -xf "$cache/$file" -C "$llvm" --strip-components=1 \
            "$root/include/llvm" "$root/include/llvm-c" "$root/lib/libLLVM*.a"
        grep -qx '#define LLVM_VERSION_STRING "15.0.7"' "$llvm/include/llvm/Config/llvm-config.h"
        lipo -verify_arch x86_64 "$llvm/lib/libLLVMPasses.a"
        continue
    fi
    # Wine supplies build tools and import libraries. Never ship this Wine distribution.
    if [[ $project != wine ]]; then archives+=("$file"); fi
    if [[ $project == llvm ]]; then
        llvm_archive="$cache/$file"
        continue
    fi
    mkdir -p "$dir"
    tar -xf "$cache/$file" -C "$dir" --strip-components=1
done < "$here/sources.tsv"

# Check the entire series before compiling. git apply rejects mismatched context.
(
    cd src/dxmt
    # git apply silently skips paths outside a surrounding checkout's subdirectory.
    # Treat this extracted tree as standalone even in a developer's build folder.
    GIT_CEILING_DIRECTORIES=$(cd .. && pwd -P)
    export GIT_CEILING_DIRECTORIES
    for patch in "$here"/patches/*.patch; do
        echo "Applying ${patch##*/}"
        git apply --whitespace=error "$patch"
    done
    # Source archives have no git describe. Keep the HUD and logs tied to this build.
    grep -q '@VCS_TAG@' version.h.in
    sed "s/@VCS_TAG@/v$version/" version.h.in > version.h.peat
    mv version.h.peat version.h.in
)
[[ ${1:-} != --check ]] || exit 0

run_logged() {
    local log=$1
    shift
    "$@" > "$log" 2>&1 || { tail -n 75 "$log" >&2; return 1; }
}

for bits in 64 32; do
    options=(-Denable_d3d12=false)
    if [[ $bits == 64 ]]; then
        options+=(-Denable_nvapi=true -Denable_nvngx=true "-Dnative_llvm_path=$llvm")
    fi
    echo "Building $name (win$bits)"
    run_logged "logs/setup$bits.log" meson setup "build$bits" src/dxmt \
        --cross-file "$PWD/src/dxmt/build-win$bits.txt" --buildtype=release --wrap-mode=nodownload \
        --prefix "$PWD/install" --strip -Dwine_install_path="$PWD/src/wine" \
        -Dcpp_link_args=-Wl,--no-insert-timestamp -Dc_link_args=-Wl,--no-insert-timestamp \
        "${options[@]}"
    run_logged "logs/compile$bits.log" ninja -C "build$bits" -j "${JOBS:-6}"
    run_logged "logs/install$bits.log" meson install -C "build$bits" --no-rebuild
done

mkdir -p "$stage"/wine/{x86_64-windows,i386-windows,x86_64-unix} "$stage/licenses" dist
for arch in x86_64 i386; do
    cp "install/$arch-windows"/{d3d10core,d3d11,dxgi,winemetal}.dll "$stage/wine/$arch-windows/"
done
cp install/x86_64-windows/{nvapi64,nvngx}.dll "$stage/wine/x86_64-windows/"
cp install/x86_64-unix/winemetal.so "$stage/wine/x86_64-unix/"
"$here/verify.sh" "$stage/wine"
cp "$here"/{README.md,version,sources.tsv} "$stage/"
cp src/dxmt/{LICENSE,LICENSE.OLD,COPYING.LIB,src/util/dxvk.LICENSE} "$stage/licenses/"
cp src/dxmt/include/native/directx/COPYING.MinGW-w64.txt "$stage/licenses/"
cp src/dxmt/external/nvapi/License.txt "$stage/licenses/NVAPI.txt"
tar -xOf "$llvm_archive" llvm-project-15.0.7.src/llvm/LICENSE.TXT > "$stage/licenses/LLVM.txt"
tar -cJf "dist/$name.tar.xz" --uid 0 --gid 0 --uname root --gname wheel -C stage renderers
tar -cf "dist/$name-sources.tar" --uid 0 --gid 0 --uname root --gname wheel \
    -C "$here" build.sh verify.sh README.md version sources.tsv patches \
    -C "$cache" "${archives[@]}"
cd dist
shasum -a 256 "$name.tar.xz" "$name-sources.tar" | tee SHA256SUMS
