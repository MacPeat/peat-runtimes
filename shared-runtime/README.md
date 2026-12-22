# Shared x86_64 Wine runtime

CrossOver Wine 11 and Sikarugir Wine 10 use one checksummed support archive. Peat caches the download once and installs its `frameworks/` tree into each engine. Wine, graphics overlays, audio patches and the engine-specific MoltenVK build are separate packages.

## Sources

[Source URLs and SHA-256 checksums](sources.tsv) pin the archives compiled for macOS. Their license texts ship in `frameworks/licenses/`. The matching `-sources.tar` contains the upstream source archives, including the NASM build tool.

- [FreeType](https://freetype.org/) and [libpng](https://www.libpng.org/pub/png/libpng.html) provide fonts and bitmap support. Portions of this software are copyright © The FreeType Project. All rights reserved.
- [SDL 2](https://github.com/libsdl-org/SDL) handles input. [libinotify-kqueue](https://github.com/libinotify-kqueue/libinotify-kqueue) supports Wine 10’s file notifications.
- [GnuTLS](https://www.gnutls.org/) uses Nettle, GMP, libtasn1, libidn2 and libunistring.
- [FFmpeg](https://ffmpeg.org/) supplies the distinct library versions required by the two `winedmo.so` builds. Wine 10 and the GStreamer libav plugin use libavcodec 61. Wine 11 uses 63. Both FFmpeg builds use the LGPL configuration.
- The [GStreamer](https://gstreamer.freedesktop.org/) 1.28.7 plugin set comes from the official universal SDK, [mirrored by Highball](https://github.com/gauthierpiarrette/highball-engine/releases/tag/inputs-gstreamer-1.28.7) and pinned in [inputs-arm64.json](../inputs-arm64.json). [Cerbero](https://gitlab.freedesktop.org/gstreamer/cerbero/-/tree/1.28.7) provides the upstream build recipes. Peat extracts the x86_64 slices, keeps the playback plugins and their dependencies, and replaces the matching FFmpeg libraries with the builds above. The framework includes the upstream notices in `Versions/1.0/share/licenses/`. Its internal MoltenVK library supports Apple media playback.

## Build

Use a fresh scratch directory on an Intel Mac or Apple silicon with Rosetta, Xcode, CMake, pkg-config, jq, xz and Python 3 for the existing GStreamer extraction scripts. From the repository root run

```sh
builder="$PWD/shared-runtime/build.sh"
scratch=$(mktemp -d)
cd "$scratch"
"$builder"
```

`JOBS` sets the make parallelism. `CACHE` can point to an existing absolute download directory. All inputs are verified before use. The installer packages are unpacked locally. The build writes component logs to `logs/` and the runtime, sources and checksums to `dist/`. Run `verify.sh /path/to/frameworks` to check an extracted archive. Use a new release tag, asset names and Peat profiles for each revision so previous installs can still be reproduced.
