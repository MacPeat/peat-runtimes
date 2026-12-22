# Shared DXVK for Peat

Peat builds the macOS 1.10.3 async branch of [DXVK](https://github.com/doitsujin/dxvk) by Philip Rebohle, Joshua Ashton and contributors. The two overlays share a single download for CrossOver Wine 11 and Sikarugir Wine 10.

| Source | DLLs in both x86_64 and i386 |
| --- | --- |
| [Gcenx/DXVK-macOS](https://github.com/Gcenx/DXVK-macOS/tree/90e6b0b7bc329f1e0f532610b8ef5bdcc1711939) | D3D10Core and D3D11 |
| [Sikarugir-App/d9vk](https://github.com/Sikarugir-App/d9vk/tree/f229921c1b7f14edeadeccff04a9e65d0a016148) | D3D9 with MoltenVK compatibility patches |

These legacy source snapshots target the MoltenVK builds shipped with the two Wine engines. Wine provides DXGI. MetalVulkan is a separate, optional renderer.

Peat patches D3D10Core to let DXVK validate the requested feature level when Wine 10 reports an unsupported D3D10 interface. A second patch adapts D9VK to the MinGW resource manager typedef when required. Peat strips the DLLs and marks them as Wine builtins. Both overlays include upstream zlib notices.

[Source pins and SHA-256 checksums](sources.tsv) include the D9VK submodules from [SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) and [Vulkan-Headers](https://github.com/KhronosGroup/Vulkan-Headers). The source tarball contains all four original archives, both patches and this build script.

## Build on macOS

From the repository root, run

```sh
brew install mingw-w64 meson ninja glslang xz
builder="$PWD/shared-dxvk/build.sh"
work=$(mktemp -d)
cd "$work"
"$builder"
(cd dist && shasum -a 256 -c SHA256SUMS)
```

Set `JOBS` to change parallelism and `CACHE` to the absolute path of a directory containing the pinned archives for an offline build. Use a fresh working directory for each build. The manual GitHub Actions workflow produces the same files under `dist/`.
