# bloody-metal

**Native Metal 4 (`MTL4*`) bindings for Blood (`0.0.25`) on Apple Silicon — `236K–481K` native binaries, linear GPU handles, zero-alloc frame loop, no `xcrun metal` needed.**

[![blood.so](https://blood.so/badges/poise52--bloody-metal.svg)](https://blood.so/project/poise52--bloody-metal/) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE) · [English](README.md) | [Русский](lang/README.ru.md)

| `shader_playground` · `100 FPS · CPU 0.09 ms · GPU 0.89 ms` | `sdf_cards` · `99 FPS` |
| :---: | :---: |
| ![Interactive Metal 4 shader playground running at 100 FPS](docs/media/shader_playground.gif) | ![Triple-buffered SDF cards with analytic Gaussian shadows running at 99 FPS](docs/media/sdf_cards.gif) |

**Apple M4 (macOS `27.2.1`, Blood `0.0.25`):** `236K–481K` native binaries · `100 FPS` (`CPU 0.09 ms` / `GPU 0.89 ms`) · `0 heap allocs/frame` (`@budget(max_heap_allocs: 0)`) · `24/24` tests · `0` lint findings.

## Offscreen gallery

| `mesh_or_rt` · `MTL4MeshRenderPipeline` (`1.61 ms` GPU) | `textured_cube` · depth + sampler + `abi.Metal` | `triangle` · offscreen Metal 4 |
| :---: | :---: | :---: |
| ![16-petal faceted mesh shader rosette](docs/media/mesh_or_rt.png) | ![Lit 3D checkerboard textured cube with depth buffer](docs/media/textured_cube.png) | ![Offscreen Metal 4 triangle](docs/media/triangle.png) |

## Features

- **Core Metal 4 API (`metal/`):** `MTL4CommandQueue`, `MTL4CommandAllocator`, `MTL4CommandBuffer`, `MTL4ArgumentTable`, `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `MTL4RenderCommandEncoder`, `MTL4ComputeCommandEncoder`, triple-buffered `FrameRing`, typed `MetalError` / `MetalErrorKind`, and `GpuBuffer<T>`.
- **Flagship Metal 4 APIs (`metal/v4.blood`):**
  - `MTL4CompilerTask` — async library/compute/render compilation
  - `MTL4Archive` / `MTL4PipelineDataSetSerializer` — binary pipeline archive and pipeline script export
  - `MTL4SpecializedFunctionDescriptor` — `bool`/`u32`/`i32`/`f32` function constants
  - `MTL4MeshRenderPipeline` — object + mesh shader pipelines (`draw_mesh_threadgroups`)
  - `MTL4AccelerationStructure` — GPU triangle BLAS build + `raytracing::intersector` support
  - `MTL4MachineLearningPipeline` / `MTL4MachineLearningCommandEncoder` / `MTLTensor` — tensor buffers and ML encoder wrappers
  - `MTL4Counters` — `MTL4CounterHeap` GPU timestamp ticks and nanosecond conversion
  - Zero-copy `IOSurface` → `MTLTexture` (`Texture.from_iosurface`)
- **Effect layer (`metal/gpu_service.blood`):** `Gpu` service with `GpuLive` (Apple Silicon Metal 4) and pure-Blood `GpuStub` (zero FFI, runs in CI without a GPU).
- **Textures, samplers and full render pipeline:** `TextureDesc` (`2D`, `2DArray`, `Cube`, `3D`, mipmaps, MSAA), `SamplerDesc`, depth/stencil attachments, `BlendMode`, MRT, `IndexBuffer` (`u16`/`u32`), vertex descriptors, scissor/cull/winding, copy/blit operations, and barriers.
- **Desktop windowing (`metal_window/`):** `CAMetalDisplayLink` frame pacing (ProMotion, guarded for macOS 14+), ring-buffered typed input queue (`EventKind`, `MouseButton`, `Modifiers`, `WindowEvent`, `poll_event`), HiDPI scaling, fullscreen toggle, cursor visibility, and min/max size limits.
- **Linear safety & zero-alloc hot loop:** Every GPU handle is a `linear struct` checked at compile time (`defer` / `errdefer`). `@derive(abi.Metal)` generates MSL headers directly from Blood `@repr(C)` types. `FrameRing` passes `@budget(max_heap_allocs: 0)`.
- **Tiny native binaries:** `compute` `236K`, `sdf_cards` `255K`, `shader_playground` `256K`, `mesh_or_rt` `447K`, `triangle` `448K`, `textured_cube` `481K` — see [docs/benchmarks.md](docs/benchmarks.md).

## Requirements

- macOS `26.0+` on Apple Silicon (verified on Apple M4, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit`, `IOSurface`, `CoreFoundation`) — `xcrun metal` is not required

## Quick start

```sh
blood check && blood lint && blood test
blood run example_compute.main
blood run example_triangle.main
blood run example_textured_cube.main
blood run example_mesh_or_rt.main
blood run example_sdf_cards.main
blood run example_shader_playground.main
```

Measured on Apple M4 (Blood `0.0.25`):

```text
ok listed=0 picked=24 executed=24 passed=24 failed=0 skipped=0 refused=0
device: Apple M4 (metal4=true)
vec_add 1048576 floats: 3431 us, last=1048576.5
rendered triangle.png (640x480) on Apple M4
rendered textured_cube.png (640x480) on Apple M4
rendered mesh_or_rt.png (640x480) on Apple M4 gpu=1609875ns (38637 ticks @ 24000000Hz)
```

Full measurements, binary sizes, and SDK notes are in [docs/benchmarks.md](docs/benchmarks.md).

## Using in another Blood project

Add `metal` (and `abi` when using `@derive(abi.Metal)`) with `allow_ffi: true`:

```blood
deps: [
    Dep { name: "abi", source: .Blood }
    Dep {
        name: "metal"
        source: .Git { url: "https://github.com/poise52/bloody-metal.git", branch: "main", path: "metal" }
        allow_ffi: true
    }
]
```

For windowed apps add `metal_window` the same way (`path: "metal_window"`, `allow_ffi: true`).

## Hardware & SDK notes

- **ML pipelines:** On Apple M4 (macOS `27.2.1`), `MTLTensor` creation and `MTL4CommandBuffer.machineLearningCommandEncoder` succeed, but `newMachineLearningPipelineStateWithDescriptor:error:` throws `NSInvalidArgumentException` for standard MSL `_MTLLibrary` inputs (it expects a compiled ML network library). The shim guards this safely and returns `MetalErrorKind.ValidationFailed`.
- **Pipeline archive serialization:** Use `SERIALIZER_CAPTURE_BINARIES` (`2`) for binary archives and `SERIALIZER_CAPTURE_DESCRIPTORS` (`1`) for pipeline scripts; combining both flags fails on macOS `27.2.1` with `NO`/`err=nil`.
- **Cross-target SDKs:** Objective-C shims compile cleanly with 0 warnings for `macos`, `iphoneos`, `appletvos`, and `xros` (`27.3` SDKs). `iphonesimulator` omits `MTLGPUFamilyMetal4` / `MTL4*` declarations. `metal/package.blood` currently defines the verified `ffi.macos` link block only.

## Layout

| Path | Role |
| --- | --- |
| `metal/` | Headless Metal 4 library (core + v4 Obj-C ARC shims, `linear` wrappers, `Gpu` effect layer, 24 tests) |
| `metal_window/` | Optional macOS AppKit + `CAMetalDisplayLink` presentation and input layer |
| `examples/compute/` | `vec_add` over 1M floats using `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Offscreen Metal 4 triangle writing `triangle.png` via `pkg/image` |
| `examples/textured_cube/` | Offscreen 3D cube with depth buffer, indexed draw, texture, sampler, `abi.Metal` uniforms (`textured_cube.png`) |
| `examples/mesh_or_rt/` | Object + mesh shader (`MTL4MeshRenderPipeline`) procedural rosette with `MTL4CounterHeap` timing (`mesh_or_rt.png`) |
| `examples/sdf_cards/` | Live triple-buffered SDF cards with analytic Gaussian shadows |
| `examples/shader_playground/` | Interactive Metal 4 playground with mouse/scroll/keyboard controls and live FPS / CPU / GPU HUD |
| `.github/workflows/ci.yml` | GitHub Actions CI (`macos-26`, syntax checks, lint, tests, all 6 example builds) |
| `docs/benchmarks.md` | Verified Apple M4 benchmarks, binary sizes, and SDK findings |
| `docs/media/` | Captured screenshots and GIF loops from the examples |

## License

MIT
