#!/bin/bash
# Run in a new scratch directory, on macOS with Xcode and pkg-config.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
work=$PWD
cache=${CACHE:-"$work/downloads"}
jobs=${JOBS:-6}
prefix="$work/build/prefix"
mkdir -p "$cache" "$work/build/src" "$work/logs" "$prefix/lib" "$work/dist"
export LC_ALL=C MACOSX_DEPLOYMENT_TARGET=13.0
export lt_cv_sys_max_cmd_len=131072
export SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export CC="clang -arch x86_64" CXX="clang++ -arch x86_64"
export CPPFLAGS="-I$prefix/include" CFLAGS="-O2 -arch x86_64" CXXFLAGS="-O2 -arch x86_64"
export LDFLAGS="-L$prefix/lib -arch x86_64 -Wl,-headerpad_max_install_names"
export PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig:$prefix/share/pkgconfig"
export PKG_CONFIG_PATH= PATH="$prefix/bin:$PATH"

fetch() {
    local url=$1 digest=$2 file="$cache/${1##*/}"
    if [[ ! -f $file ]]; then
        curl -q --fail --location --retry 3 --proto '=https' --proto-redir '=https' -o "$file.part" "$url"
        echo "$digest  $file.part" | shasum -a 256 -c -
        mv "$file.part" "$file"
    else
        echo "$digest  $file" | shasum -a 256 -c -
    fi
}

source_tree() {
    local name=$1 url digest
    url=$(awk -v n="$name" '$1 == n {print $2}' "$here/sources.tsv")
    digest=$(awk -v n="$name" '$1 == n {print $3}' "$here/sources.tsv")
    [[ -n $url && ${#digest} == 64 ]]
    fetch "$url" "$digest"
    mkdir "$work/build/src/$name"
    cd "$work/build/src/$name"
    tar -xf "$cache/${url##*/}" --strip-components=1
}

configure() {
    ./configure --prefix="$prefix" --build=x86_64-apple-darwin --host=x86_64-apple-darwin "$@"
}
install_lib() {
    make -j"$jobs"
    make install
}

# Wine 10 and 11 link different FFmpeg ABIs. Keep each in its own build prefix.
ffmpeg() {
    ./configure --prefix="$work/build/$1" --arch=x86_64 --target-os=darwin \
        --cc="$CC" --cxx="$CXX" --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS" \
        --enable-shared --disable-static --disable-programs --disable-doc --disable-debug \
        --disable-autodetect --disable-network --disable-avdevice --disable-avfilter \
        --disable-encoders --disable-muxers --disable-hwaccels --enable-zlib \
        --disable-iconv --disable-securetransport --disable-videotoolbox
    install_lib
}

build() {
    source_tree "$1"
    case $1 in
        nasm) configure; make -j"$jobs" nasm; mkdir -p "$prefix/bin"; cp nasm "$prefix/bin/" ;;
        ffmpeg*) ffmpeg "$1" ;;
        # New SDKs expose fdclosedir even when the deployment target lacks it.
        inotify) ac_cv_func_fdclosedir=no configure --disable-static; install_lib ;;
        sdl2)
            cmake -S . -B out -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=x86_64 \
                -DCMAKE_INSTALL_PREFIX="$prefix" -DSDL_STATIC=OFF -DSDL_SHARED=ON -DSDL_TEST=OFF -DSDL_CCACHE=OFF
            cmake --build out -j "$jobs"
            cmake --install out ;;
        libpng) configure --disable-static; install_lib ;;
        freetype)
            LIBPNG_CFLAGS="-I$prefix/include/libpng16" LIBPNG_LIBS="-L$prefix/lib -lpng16 -lz" \
                configure --disable-static --with-png=yes --with-brotli=no --with-harfbuzz=no --with-bzip2=no
            install_lib ;;
        gmp) ABI=64 configure --disable-static --disable-assembly; install_lib ;;
        nettle) configure --disable-static --enable-shared --disable-assembler --disable-documentation; install_lib ;;
        libtasn1) configure --disable-static --disable-doc --disable-gcc-warnings; install_lib ;;
        libunistring) configure --disable-static --disable-dependency-tracking; install_lib ;;
        libidn2) configure --disable-static --disable-doc --disable-nls --with-libunistring-prefix="$prefix"; install_lib ;;
        gnutls)
            configure --disable-static --disable-doc --disable-tests --disable-tools --disable-nls \
                --disable-cxx --without-p11-kit --without-tpm --without-tpm2 \
                --without-brotli --without-zstd --without-zlib
            install_lib ;;
        *) echo "Unknown component $1" >&2; exit 1 ;;
    esac
}

if [[ $# == 0 ]]; then
    set -- nasm ffmpeg7 ffmpeg9 inotify sdl2 libpng freetype gmp nettle libtasn1 libunistring libidn2 gnutls gstreamer package
fi
for component in "$@"; do
    echo "Building $component (logs/$component.log)"
    case $component in
        gstreamer) (source "$here/gstreamer.sh") ;;
        package) "$here/package.sh" "$work" ;;
        *) (build "$component") > "$work/logs/$component.log" 2>&1 ;;
    esac
done
