# Components and licences

Peat Runtimes is a fork of [Highball Engine](https://github.com/gauthierpiarrette/highball-engine) by Gauthier Piarrette and contributors. See the [Wine and x87sidecar release](https://github.com/MacPeat/peat-runtimes/releases/tag/engine-wine-11.0-20261216T055418Z) for the original builds, checksums and tagged patches.

## Shared x86_64 libraries

[Peat’s runtime build](shared-runtime/) compiles [pinned sources](shared-runtime/sources.tsv) for FreeType, libpng, SDL 2, libinotify-kqueue, GnuTLS, GMP, Nettle, libtasn1, libidn2, libunistring and two versions of FFmpeg. The [official GStreamer SDK](https://gstreamer.freedesktop.org/) supplies the playback plugins and their supporting libraries. See the [runtime release](https://github.com/MacPeat/peat-runtimes/releases/tag/shared-runtime-x86_64-v1) for the source archives. License texts are under `frameworks/licenses` and `frameworks/GStreamer.framework/Versions/1.0/share/licenses`.

## Shared DXMT

The [Peat recipe](shared-dxmt/) builds [DXMT](https://github.com/3Shain/dxmt) by Feifan He for CodeWeavers, distributed under LGPL-2.1-or-later. The [patches](shared-dxmt/patches/) preserve Gauthier Piarrette’s cross-process swapchain and shared-texture fixes and Sean Shmulevich’s Steep profile from [Highball’s branch](https://github.com/gauthierpiarrette/dxmt/tree/highball-20261018). The renderer archive carries the upstream notices. The separate source archive includes the pinned source inputs and patches. Earlier Highball builds retain their original provenance.

## Shared DXVK and D9VK

The [Peat build](shared-dxvk/) combines [Gcenx’s macOS DXVK](https://github.com/Gcenx/DXVK-macOS/tree/90e6b0b7bc329f1e0f532610b8ef5bdcc1711939) and [Sikarugir’s D9VK](https://github.com/Sikarugir-App/d9vk/tree/f229921c1b7f14edeadeccff04a9e65d0a016148), derived from [DXVK](https://github.com/doitsujin/dxvk) by Philip Rebohle, Joshua Ashton and contributors. The [release](https://github.com/MacPeat/peat-runtimes/releases/tag/dxvk-1.10.3-async-r1) includes the zlib notices, Peat’s Wine DXGI and MinGW changes, the Khronos and OpenVR header licences, checksums and a separate source archive.

## Other downloads in Peat

The [Peat catalog](https://github.com/MacPeat/Peat/tree/main/Packages/PeatCatalog#engine-sources) also uses these external builds.

- [Gcenx](https://github.com/Gcenx) maintains [Sikarugir’s Wine engines](https://github.com/Sikarugir-App/Engines). [Highball’s mirror](https://github.com/gauthierpiarrette/highball-engine/releases/tag/inputs-sikarugir-v1.0) preserves Wine 10.0_6. Older installations may contain [Template](https://github.com/Sikarugir-App/Template) 1.0.11. Peat builds its shared runtime and DXVK independently in keeping with the [maintainer’s request](https://github.com/Sikarugir-App/Template/releases/tag/v1.0).
- [MetalSharp Wine 17.0](https://github.com/metalsharp/MetalSharp-Wine/tree/v17.0) supplies its own [signed apps](https://github.com/metalsharp/MetalSharp-Wine/releases/tag/v17.0), including graphics components. See [contributors and source history](https://github.com/metalsharp/MetalSharp-Wine/blob/v17.0/docs/PROVENANCE.md) and [component licences](https://github.com/metalsharp/MetalSharp-Wine/blob/v17.0/docs/LICENSES.md).
- The [FEX preview](https://github.com/gauthierpiarrette/highball-engine/releases/tag/engine-arm64-wine-11.18-20261020T101157Z-sdl3-link-r6) comes from Highball. Its [build inputs](https://github.com/gauthierpiarrette/highball-engine/blob/fc628ae108aead7270812088a38b9ef942ba6970/inputs-arm64.json) pin WineHQ Wine 11.18 and [FEX 2610](https://github.com/FEX-Emu/FEX/tree/14c92681f4d62cf84d901460e0358de09c8847a7).
- Optional shared renderers come from [Mullion](https://github.com/dttdrv/mullion), [MetalVulkan](https://github.com/metalsharp/MetalVulkan) and [WineMetalGL](https://github.com/metalsharp/WineMetalGL). [SELCORE](https://github.com/SELCORE/silver-palace-launcher/releases/tag/d3dmetal-4.0b4) mirrors the separate [Apple Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/) D3DMetal 4.0 beta 4 download.

## Components used by this repository

The [component builders](components/) and the x86_64 MoltenVK workflow were imported from [Highball at ed0b0a0](https://github.com/gauthierpiarrette/highball/tree/ed0b0a0d21efb53666861749161e22e09cd916dc). The [original GPL-3.0 text](components/LICENSE) accompanies that code. Keep the individual component licences and notices with any resulting distributions.

| Component | Source | Licence | Bundled |
|---|---|---|---|
| Wine (CrossOver sources) | [CodeWeavers](https://www.codeweavers.com/crossover/source) · [pinned 26.3.0 archive](https://media.codeweavers.com/pub/crossover/source/crossover-sources-26.3.0.tar.gz) | LGPL-2.1-or-later | yes, as the engine |
| Highball patch series | [Wine patches](patches/) | LGPL-2.1-or-later | yes |
| Proton AMD Display Library implementation (`atiadlxx`) | [ValveSoftware/wine at 0be231d](https://github.com/ValveSoftware/wine/tree/0be231deb686bc9c9dd15dae836baa5b3b02150e/dlls/atiadlxx), imported by Wine patch 0043 | LGPL-2.1-or-later | yes, private to verified AoE IV launches |
| Highball patch series of the arm64 line | [Wine](patches-arm64/), [FEX](fex/patches/), [MoltenVK and SPIRV-Cross](moltenvk-arm64/), [vkd3d-proton and DXVK](renderers-arm64/) | the licence of the component each patch changes | yes |
| MoltenVK (the Intel line's build, and 1.4.2 with moltenvk-arm64/moltenvk/ for the arm64 line) | [KhronosGroup/MoltenVK](https://github.com/KhronosGroup/MoltenVK) | Apache-2.0 | yes |
| SPIRV-Cross (built into the arm64 line's MoltenVK, with moltenvk-arm64/spirv-cross/) | [KhronosGroup/SPIRV-Cross](https://github.com/KhronosGroup/SPIRV-Cross) | Apache-2.0 | yes, inside MoltenVK |
| Mesa (the Apple GPU miptree layout of src/asahi/layout/layout.c, which moltenvk-arm64 patch 0010 follows) | [Mesa](https://gitlab.freedesktop.org/mesa/mesa) | MIT | yes, inside MoltenVK |
| DXVK (the macOS build on the Intel line, and master 1cad6cd with renderers-arm64/dxvk/ on the arm64 line) | [doitsujin/dxvk](https://github.com/doitsujin/dxvk), [Gcenx/DXVK-macOS](https://github.com/Gcenx/DXVK-macOS) | zlib | as a renderer overlay |
| DXVK-MacOS v3.1-macos1.0, the legacy Direct3D 9 component for recipes (`d9vk-modern`) | Avery Felts, after DXVK and Gcenx’s MoltenVK work · [archived source](https://github.com/metalsharp/DXVK-MacOS/tree/v3.1-macos1.0) | zlib | as a renderer overlay |
| DXVK 3.2.1 inside the optional [MetalVulkan 14.0 renderer](https://github.com/metalsharp/MetalVulkan/releases/tag/v14.0) | [MetalSharp’s maintained DXVK source](https://github.com/metalsharp/MetalVulkan/tree/v14.0/dxvk) | zlib | separate download from MetalSharp |
| vkd3d-proton (v3.0.1 with renderers-arm64/vkd3d-proton/, arm64 line) | [HansKristian-Work/vkd3d-proton](https://github.com/HansKristian-Work/vkd3d-proton) | LGPL-2.1-or-later | yes, as the arm64 engine's vkd3d renderer overlay |
| dxil-spirv (built into vkd3d-proton) | [HansKristian-Work/dxil-spirv](https://github.com/HansKristian-Work/dxil-spirv) | MIT | yes, inside vkd3d-proton |
| DXMT | [3Shain/dxmt](https://github.com/3Shain/dxmt) and [gauthierpiarrette/dxmt](https://github.com/gauthierpiarrette/dxmt) | see upstream LICENSE | as a renderer overlay |
| winetricks | [Winetricks/winetricks](https://github.com/Winetricks/winetricks) | LGPL-2.1 | as a tool |
| wine-mono, wine-gecko | [Wine Mono](https://dl.winehq.org/wine/wine-mono/) and [Wine Gecko](https://dl.winehq.org/wine/wine-gecko/) | MIT / MPL | as Wine expects |
| D3DMetal (Apple Game Porting Toolkit) | [Apple Game Porting Toolkit](https://developer.apple.com/games/game-porting-toolkit/) | Apple licence | never; gated by the app |
| Wine (WineHQ upstream, arm64 line) | [WineHQ](https://gitlab.winehq.org/wine/wine) · [pinned 11.18 archive](https://dl.winehq.org/wine/source/11.x/wine-11.18.tar.xz) | LGPL-2.1-or-later | yes, as the arm64 engine |
| FEX (libarm64ecfex.dll and libwow64fex.dll, built from FEX 2610 with fex/patches/, or Hangover's build) | [FEX-Emu/FEX](https://github.com/FEX-Emu/FEX), [AndreRH/hangover](https://github.com/AndreRH/hangover) | MIT | yes, in the arm64 engine, as xtajit64.dll and xtajit.dll |
| FEX Unix helper, Darwin build | [Darwin helper](fex/fexunixlib_darwin.cpp) (after FEX's Source/Windows/UnixLib) | MIT | yes, in the arm64 engine |
| Host libraries of the arm64 engine (Homebrew builds): MoltenVK, FreeType, libpng, GnuTLS with nettle, GMP, libtasn1, libidn2, libunistring, p11-kit and gettext's libintl, sdl2-compat and SDL3 | [Homebrew](https://formulae.brew.sh/) (each formula's upstream) | Apache-2.0 (MoltenVK), FTL (FreeType), libpng, LGPL-2.1-or-later (GnuTLS, libtasn1, libintl), LGPL-3.0-or-later or GPL-2.0-or-later (nettle, GMP, libidn2, libunistring), BSD-3-Clause (p11-kit), zlib (SDL) | yes, in the arm64 engine's lib/ |
| GStreamer 1.28.7, the official macOS framework pruned by gstreamer/prune.py: GStreamer with its base, good and bad plugins and gst-libav, FFmpeg (libavcodec, libavformat, libavfilter, libavutil, libswresample, libswscale), GLib, ORC, libffi, PCRE2, proxy-libintl, zlib, bzip2, dav1d, FLAC, mpg123, Ogg, Opus, Theora, Vorbis | [GStreamer](https://gstreamer.freedesktop.org/) | LGPL-2.1-or-later (GStreamer, GLib, FFmpeg as GStreamer builds it, proxy-libintl, mpg123), BSD-2-Clause or BSD-3-Clause (dav1d, ORC, FLAC, Ogg, Opus, Theora, Vorbis, PCRE2), MIT (libffi), zlib, bzip2; the texts are in the framework's share/licenses | yes, in the arm64 engine's frameworks/ |
| Mesa (KosmicKrisp, its Vulkan driver on Metal 4, with kosmickrisp-arm64/) | [Mesa](https://gitlab.freedesktop.org/mesa/mesa) | MIT | yes, in the arm64 KosmicKrisp engines |
| steamac's KosmicKrisp patches (kosmickrisp-arm64/steamac, its LICENSE and NOTICE beside them, each patch keeps its author) | [fxgl/steamac](https://github.com/fxgl/steamac) | Apache-2.0, MIT for its own changes in a patch to Mesa | yes, inside the driver |
| Khronos Vulkan loader | [KhronosGroup/Vulkan-Loader](https://github.com/KhronosGroup/Vulkan-Loader) | Apache-2.0 | yes, in the arm64 KosmicKrisp engines |
| llvm-mingw | [mstorsjo/llvm-mingw](https://github.com/mstorsjo/llvm-mingw) | Apache-2.0 with LLVM exception | build tool only |

Copyright and licence texts of each component are kept unchanged inside the built engine.

The AoE IV patch includes the HDE64 decoder; see [its license in patch 0032](patches/0032-aoe4-rosetta-profile-cache.patch).
The shared x87sidecar is MIT-licensed. Its archive includes the upstream license. See the [helper patch series and source credits](x87sidecar/patches/README.md).
