# Shared DXMT for Peat

Peat builds the Direct3D 10 and 11 renderer from [3Shain/dxmt](https://github.com/3Shain/dxmt).
CrossOver 26.3 and Sikarugir 10 share one archive. It contains 64-bit and 32-bit Wine
builtins, the Intel Wine Metal bridge, and the 64-bit NVAPI and NVNGX libraries.
The experimental Direct3D 12 component is disabled.

## Tracking upstream

[Check DXMT upstream](../.github/workflows/track-dxmt.yml) runs daily at 06:37 UTC
and on demand. The production version is recorded in `version`. The renderer,
two header submodules and build dependencies are pinned in `sources.tsv`.

- A new stable tag produces a proposal under `updates/dxmt-<version>`. The proposal
  updates both header pins from the tagged Git tree and resets the Peat revision
  to r1. The workflow opens a PR when GitHub permits it. If organization policy
  blocks PR creation, the run summary links directly to the prepared comparison.
  Existing proposals and maintainer edits are left alone.
- A new commit on 3Shain’s `main` gets a separate `-dev-<commit>` artifact. The
  check skips an existing preview while its artifact is available. Preview
  builds leave the stable pins alone.
- [Build shared DXMT](../.github/workflows/build-dxmt.yml) also runs on recipe
  changes and PRs. Select `pinned` or `main` for a manual build. A patch
  conflict fails the build before compilation. Inspect the failed patch,
  update or retire it and rerun the checks. Increment the Peat revision
  when changing patches for an already released upstream version.

To refresh a recipe locally, run `python3 shared-dxmt/update.py release` from
the repository root with GitHub CLI installed. Use `main` or a full commit
instead of `release` only in a scratch copy. Inspect the diff before committing.
Run `python3 -B -m unittest discover -s shared-dxmt` for offline update tests.

## Testing and promotion

Download a successful build artifact and run `shasum -a 256 -c SHA256SUMS`
before extracting it. Build the [offscreen probe](../tests/dxmt-metalview/texture.c)
with each of `x86_64-w64-mingw32-gcc` and `i686-w64-mingw32-gcc`, linking
`-ld3dcompiler -ld3d11 -ldxgi -ldxguid`. Use a disposable prefix on each Peat Wine engine.
Set `WINEDLLPATH_PREPEND` to the extracted `renderers/dxmt/wine` directory.
Run the probe as `texture.exe` and then as `steep.exe`. The probe draws a
magenta triangle over a black background using compiled vertex and pixel
shaders. Expect a resolved pixel of `ffff00ff` in both cases. On devices
without 8× MSAA, only the renamed probe should receive the sample-count fallback.

After review, merge the stable recipe and test its build on the repository’s
`main` branch. In [Publish tested DXMT](../.github/workflows/publish-dxmt.yml),
enter the successful build run ID and the exact tag, for example `dxmt-0.81-r1`.
Publication verifies the source tag, current runtime commit, artifact name and
checksums, and uploads the tested files without rebuilding. If `main` has moved,
build and review the current commit first. Updating the Peat catalog is separate.

## Local build

Use a Mac with Xcode and its Metal toolchain, Rosetta on Apple silicon, Ninja,
MinGW-w64 and Meson 1.10.0. Run the recipe from a new work directory.

```sh
builder="$PWD/shared-dxmt/build.sh"
work=$(mktemp -d)
cd "$work"
"$builder"
(cd dist && shasum -a 256 -c SHA256SUMS)
```

For a quick patch check run `"$builder" --check` in another empty directory. This only
needs Git, curl, tar and shasum. Set `CACHE` to an absolute directory to reuse
verified downloads. `JOBS` limits build parallelism. The logs for each
architecture are under `logs/`.

DXMT links the Intel Metal bridge against the [LLVM project's prebuilt
15.0.7 libraries for Intel Macs](https://github.com/llvm/llvm-project/releases/tag/llvmorg-15.0.7).
The recipe checks the archive's SHA-256 on every build, including cache hits,
and extracts only the headers and static libraries. It checks the version and
architecture before compiling DXMT. The matching LLVM source archive supplies
the licence and redistributable source. No build step compiles LLVM.

## Changes from upstream

The patches come from [Highball’s DXMT work](https://github.com/gauthierpiarrette/dxmt).
They retain their original authors and commit IDs.

| Change | Why Peat carries it |
| --- | --- |
| [Cross-process swapchains](https://github.com/gauthierpiarrette/dxmt/commit/0f08237bc94eb715b7ebf4aa2b461e3487601876) by Gauthier Piarrette | Peat enables `DXMT_ALLOW_CROSS_PROCESS_SWAPCHAIN=1` for launcher windows on the CrossOver engine. |
| [Shared texture fallback](https://github.com/gauthierpiarrette/dxmt/commit/5c50790b488334dc4ba300c2500ba4680315fa1c) by Gauthier Piarrette | On Wine 10, retry adapter lookup by display name. Allow a private texture for local rendering if a shared handle is unavailable. |
| [MSAA fallback for Steep](https://github.com/gauthierpiarrette/dxmt/commit/331c5528130ac11ea72897c234235d603a9c2f44) by Sean Shmulevich | Use the highest supported lower sample count when Steep requests 8× MSAA. The option is off for other games. |

Upstream v0.81 includes DXGI surfaces, context state swapping and the Metal device
initialization fix. Check for upstream replacements before refreshing any patch, even
when it still applies. Test both engines with 32-bit and 64-bit D3D11 programs and
check launcher windows, shared textures and Steep before promoting a new version.

## Distribution

The renderer archive extracts from `renderers/dxmt` into `renderers/dxmt` in Peat.
Each release includes a separate sources archive containing the original DXMT,
DirectX headers, NVAPI and LLVM archives, the patches, build scripts and checksums
for the inputs. The build downloads the prebuilt LLVM package and 3Shain’s
Wine tools separately. Their URLs and SHA-256 digests are in [sources.tsv](sources.tsv).

DXMT is copyright Feifan He for CodeWeavers and distributed under LGPL-2.1-or-later.
See `licenses/` in the renderer archive for DXMT, DXVK, LLVM, MinGW and NVAPI notices.
The Peat changes are recorded in `patches/` in the sources archive.
