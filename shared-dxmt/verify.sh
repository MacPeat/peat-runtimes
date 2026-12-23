#!/bin/bash
# Check the files Peat actually installs. Run before creating the distribution.
set -euo pipefail
export LC_ALL=C
root=$1
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT

verify_dll() {
    local file="$root/$arch-windows/$1.dll" report="$logs/$arch-$1.txt"
    echo "Checking $file"
    "$target-objdump" -fp "$file" > "$report"
    grep -q "file format $format$" "$report"
    grep -Fq " $2" "$report"
    printf 'Wine builtin DLL\0' | cmp - <(dd if="$file" bs=1 skip=64 count=17 2>/dev/null)
    if grep -Ei 'DLL Name: (libgcc|libstdc\+\+|libwinpthread)' "$report"; then
        echo "Unexpected external MinGW runtime in $file" >&2
        exit 1
    fi
}

for arch in x86_64 i386; do
    if [[ $arch == x86_64 ]]; then
        target=x86_64-w64-mingw32 format=pei-x86-64
        verify_dll nvapi64 nvapi_QueryInterface
        verify_dll nvngx NVSDK_NGX_D3D11_CreateFeature
    else
        target=i686-w64-mingw32 format=pei-i386
    fi
    verify_dll dxgi CreateDXGIFactory1
    verify_dll d3d10core D3D10CoreCreateDevice
    verify_dll d3d11 D3D11CreateDevice
    verify_dll winemetal WMTCopyAllDevices
done

bridge="$root/x86_64-unix/winemetal.so"
lipo "$bridge" -verify_arch x86_64
nm -gU "$bridge" > "$logs/exports"
grep -q ' ___wine_unix_call_funcs$' "$logs/exports"
grep -q ' ___wine_unix_call_wow64_funcs$' "$logs/exports"
otool -L "$bridge" > "$logs/dependencies"
grep -q '@rpath/winemac.so ' "$logs/dependencies"
grep -q '@rpath/ntdll.so ' "$logs/dependencies"
if grep -Ev '(^[^[:space:]]|^[[:space:]]+(@rpath/|/System/Library/|/usr/lib/))' "$logs/dependencies"; then
    echo "Unexpected non-system dependency in $bridge" >&2
    exit 1
fi
echo "Verified both Windows architectures and the x86_64 Wine Metal bridge."
