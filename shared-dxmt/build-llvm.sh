#!/bin/bash
# Build the Intel libraries linked into winemetal.so, including on Apple silicon.
set -euo pipefail
archive=$1
prefix=$2
mkdir llvm-src
tar -xf "$archive" -C llvm-src --strip-components=1 \
    llvm-project-15.0.7.src/llvm llvm-project-15.0.7.src/cmake llvm-project-15.0.7.src/third-party
cmake -S llvm-src/llvm -B llvm-build -G Ninja -DCMAKE_INSTALL_PREFIX="$prefix" \
    -DCMAKE_OSX_ARCHITECTURES=x86_64 -DLLVM_HOST_TRIPLE=x86_64-apple-darwin \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DCMAKE_CXX_FLAGS=-D_LIBCPP_KEEP_TRANSITIVE_INCLUDES_LLVM23 \
    -DLLVM_ENABLE_ASSERTIONS=ON -DLLVM_ENABLE_ZSTD=OFF \
    -DLLVM_TARGETS_TO_BUILD= -DLLVM_BUILD_TOOLS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF \
    -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF \
    -DLLVM_VERSION_PRINTER_SHOW_HOST_TARGET_INFO=OFF -DPACKAGE_VENDOR=DXMT
cmake --build llvm-build -j "${JOBS:-6}" --target install
