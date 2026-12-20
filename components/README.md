# Runtime components

These are the standalone component builders from [Highball at ed0b0a0](https://github.com/gauthierpiarrette/highball/tree/ed0b0a0d21efb53666861749161e22e09cd916dc). Paths such as `Scripts/build-audiobuf.sh` and `spike/patches/` in older [catalog entries](https://github.com/MacPeat/Peat/tree/ae40724ce54d8079ff29142c5b5a88f31e0e5da2/Packages/PeatCatalog/packages) are relative to this directory. The [original license](LICENSE) and [component notices](../NOTICE.md) apply.

Run the relevant script from `components/` on macOS with Xcode. These commands produce local files. Review each artifact and its source before publishing, then add its URL and digest to the catalog. A Peat build picks up a change when it pins a catalog revision with the new profile.

| Component | Command | Requirements |
| --- | --- | --- |
| Audio buffer library | `Scripts/build-audiobuf.sh` | Xcode for both x86_64 and arm64 |
| D3DMetal timestamp shim | `Scripts/build-tsshim.sh` | MinGW-w64 with `ID3D12DeviceFactory` in `d3d12.h` |
| NVAPI stub | `spike/nvapi-stub/build.sh` | i686 MinGW-w64 |
| Wine 10 fixes | `Scripts/build-winemac-focus.sh`, `Scripts/build-wine10-msync.sh`, `Scripts/build-wine10-dep.sh` | The scripts verify the pinned Sikarugir archive and the original files |
| x86_64 MoltenVK | [Build workflow](../.github/workflows/build-moltenvk.yml) | The workflow defines the tag, SDK and patch order |
| lsfg-metal | `Scripts/build-lsfg.sh macos-local /path/to/lsfg-metal` | Rust and an lsfg-metal checkout |

### Windows application helpers

[windows/build.sh](windows/build.sh) builds the Epic launcher stand-in and the Discord pipe bridge with x86_64 MinGW-w64. These two programs run under Wine. Their sources come from the same upstream app revision as the other components. The probe in `windows/discord-bridge` is for testing.

Run `windows/build.sh` from this directory. The script omits link timestamps and prints SHA-256 digests for the programs in `dist/windows`. Build twice with the same compiler and compare the files before updating Peat's `Vendor/Windows` directory and checksums. Peat developers can then build the macOS app with Xcode alone.

### Older MinGW headers

MinGW-w64 12 lacks the device factory interface. If the compiler reports this error, use a newer toolchain or supply the [v14 header](https://github.com/mingw-w64/mingw-w64/blob/v14.0.0/mingw-w64-headers/include/d3d12.h) for this build only. Run these commands from this directory.

```sh
(
  set -e
  mkdir -p dist/headers
  curl -fsSL https://raw.githubusercontent.com/mingw-w64/mingw-w64/v14.0.0/mingw-w64-headers/include/d3d12.h -o dist/headers/d3d12.h
  echo 'b61aa7cad7c32ac5daec56d0e82286dcd6f8d7ecdac85665a98b1c8684b22253  dist/headers/d3d12.h' | shasum -a 256 -c -
  C_INCLUDE_PATH="$PWD/dist/headers" Scripts/build-tsshim.sh
)
```

### lsfg-metal output

The builder writes an archive and `dist/lsfg-package.json`. Its default file URL is for local testing only. Supply `LSFGM_RELEASE_URL` with the final HTTPS archive URL to prepare a publishable record. Set `PEAT_ENGINE_MANIFEST` to an absolute path to a Peat v0 engine manifest to also generate a test manifest. Only the optional test output needs an app checkout.
