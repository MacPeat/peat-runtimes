#!/bin/bash
# Cross-compile the two small Wine-side tools. Peat's app build consumes their verified outputs.
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-../dist/windows}"
mkdir -p "$out"
cc="${CC:-x86_64-w64-mingw32-gcc}"
export SOURCE_DATE_EPOCH=0
flags=(-O2 -s -static -Wl,--no-insert-timestamp)
"$cc" "${flags[@]}" -municode -mwindows -o "$out/EpicGamesLauncher.exe" epic-stub/EpicGamesLauncher.c
"$cc" "${flags[@]}" -Wall -Wextra -Werror -o "$out/highball-discord-bridge.exe" discord-bridge/main.c -lws2_32
(cd "$out" && shasum -a 256 EpicGamesLauncher.exe highball-discord-bridge.exe)
