# Benchmarks & Verification

Verified measurements for `bloody-metal` on Apple Silicon, including a reproducible 4-language Metal 4 (`MTL4*`) comparison across **Blood**, **Objective-C**, **Swift**, and **Rust (`objc2-metal`)**. No published cross-language `MTL4*` benchmarks were found elsewhere on the web.

## Environment

- **Hardware:** Apple M4 (Metal 4 supported, timestamp frequency `24_000_000` Hz)
- **OS:** macOS `27.2.1` (`26B131`)
- **Toolchain:** Blood `0.0.25` (`macos-arm64`)
- **SDKs:** Command Line Tools `MacOSX26.5.sdk` / `MacOSX27.3.sdk`; full Xcode `27.3` platforms inspected with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`

## Test & lint summary

```text
clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra -Imetal/native metal/native/*.m -> exit 0 (0 warnings across macosx/iphoneos/appletvos/xros)
clang -fsyntax-only -std=c23 -fobjc-arc -Wall -Wextra -Imetal_window/native metal_window/native/*.m -> exit 0 (0 warnings)
blood check -> ok: check
blood lint -> ok: 0 lint findings
blood test -> ok listed=0 picked=32 executed=31 passed=32 failed=0 skipped=0 refused=0 cached=1
```

The 32-test suite includes:
- `@budget(max_heap_allocs: 0)` verification on `FrameRing` and zero-heap 4 KiB stack-tile `GpuBuffer.fill_f32`
- Wave 1–3 Metal 4 tests across `metal/metal_tests.blood` and `metal/v4_tests.blood` (zero-copy `Buffer`, `Fence`, `wait_event`, `fill_buffer`, `generate_mipmaps`, `copy_texture_to_buffer`, indirect compute/draw/mesh, multi-stream vertex layouts, `MTL4CompilerTask`, `MTL4Archive` / `MTL4PipelineDataSetSerializer`, `MTL4SpecializedFunctionDescriptor`, `MTL4MeshRenderPipeline`, indexed/transformed BLAS + `TLAS` + compaction/refit ray tracing, `MTL4TileRenderPipeline`, `MTL4BinaryFunction` + static/dynamic linking, `MTLHeap`, `MTLTensor` / ML guard, `MTL4CounterHeap`, zero-copy `IOSurface`)
- `GpuStub` (pure Blood, zero FFI) and `GpuLive` (Apple M4) tests in `metal/gpu_service_tests.blood`

## Runtime measurements

| Workload | Result | Notes |
| --- | --- | --- |
| `example_compute.main` (`vec_add`, 1,048,576 floats) | `3431 us`, `last=1048576.5` | End-to-end verified run on Apple M4 |
| `example_mesh_or_rt.main` (16-petal procedural rosette, 640×480) | `1609875 ns` (`38637 ticks @ 24000000Hz`) | `MTL4MeshRenderPipeline` + `MTL4CounterHeap` (verifier run; earlier run: `1923916 ns` / `46174 ticks`) |
| `example_shader_playground.main` (live window, `1280×720`) | `100 FPS`, `CPU 0.09 ms`, `GPU 0.89 ms` | Observed in captured window title HUD (`docs/media/shader_playground.png`) |
| `example_sdf_cards.main` (live window, `1280×720`) | `99 FPS` | Observed in captured window title HUD (`docs/media/sdf_cards.png`) |

## Native binary sizes

Measured from `build/` after building all 6 workspace examples with Blood `0.0.25`:

| Binary | Size | Notes |
| --- | --- | --- |
| `build/compute` | `220K` | Headless Metal 4 compute (down from `236K` after `-O3` & shim audit) |
| `build/sdf_cards` | `256K` | Live `CAMetalDisplayLink` window + SDF shadows |
| `build/shader_playground` | `257K` | Live interactive window + triple-buffered `Feedback` HUD |
| `build/mesh_or_rt` | `448K` | Object + mesh shader + `MTL4CounterHeap` + `pkg/image` PNG export |
| `build/triangle` | `448K` | Offscreen triangle + `pkg/image` PNG export |
| `build/textured_cube` | `482K` | Offscreen 3D cube + depth + sampler + `pkg/image` PNG export |

## Generated PNG outputs

| File | Size | Format |
| --- | --- | --- |
| `triangle.png` | `29K` | 640×480 8-bit RGB PNG |
| `textured_cube.png` | `56K` | 640×480 8-bit RGB PNG |
| `mesh_or_rt.png` | `39K` | 640×480 8-bit RGB PNG |

## Cross-language Metal 4 (`MTL4*`) comparison

Reproducible in-repo suite: `python3 bench/run.py` (see [`bench/README.md`](../bench/README.md)). Same compiled `vec_add.metallib` (`3,757 B`, `sha256 b066b33190a93962568fcf569957974a41f4b47b8173ec5b327a6420df171f81`), triple-buffered `MTL4CommandQueue` + `MTL4CommandAllocator` + `MTL4CommandBuffer` + `MTL4ArgumentTable` + `MTLResidencySet` + `MTL4Compiler` + `MTLSharedEvent` + `2,000`-slot `MTL4CounterHeap`, `tg=64` (`1K` floats, `1,000` iters) and `tg=256` (`1M` floats, `500` iters), identical timed window (starts after `allocator.reset()` + `beginCommandBuffer`, ends after `signalEvent`; timestamps resolved once per phase after `wait_idle`). All 4 implementations verified `out1k=1024.5` and `out1m=1048576.5`.

- **Hardware / OS:** Apple M4, macOS `27.2.1` (`26B131`), timestamp frequency `24_000_000 Hz`
- **Toolchains:**
  - `blood 0.0.25` (default release, public `metal.FrameRing` + zero-copy `GpuBuffer.fill_f32_linear` / `read_at`)
  - `Apple clang 21.0.0` (`-O3 -std=c23 -fobjc-arc -Wall -Wextra -framework Metal -framework Foundation`)
  - `Apple Swift 6.4.4` (`-O -framework Metal -framework Foundation`)
  - `rustc 1.98.1` + `objc2-metal 0.3.2` (`--release`, `lto = true`, `codegen-units = 1`)

| Metric | Blood (`bloody-metal`) | Obj-C (`-O3`) | Swift (`-O`) | Rust (`objc2-metal 0.3.2`) |
| --- | --- | --- | --- | --- |
| Binary (`strip`) | `283.2 KiB` | `50.7 KiB` | `72.9 KiB` | `361.5 KiB` |
| Binary (unstripped) | `285.9 KiB` | `53.4 KiB` | `78.6 KiB` | `442.8 KiB` |
| Cold start med (p95, `n=25`) | `40.09 ms` (`43.90 ms`) | `39.87 ms` (`43.95 ms`) | `39.26 ms` (`42.40 ms`) | `39.89 ms` (`41.39 ms`) |
| CPU encode+commit `1K` med (p95) | `2.625 µs` (`6.416 µs`) | `2.542 µs` (`6.166 µs`) | `2.583 µs` (`5.917 µs`) | `2.459 µs` (`6.291 µs`) |
| CPU encode+commit `1M` med (p95) | `4.500 µs` (`9.000 µs`) | `4.333 µs` (`8.125 µs`) | `4.500 µs` (`8.750 µs`) | `4.334 µs` (`8.042 µs`) |
| GPU elapsed `1K` med (`CounterHeap`) | `1.666 µs` | `1.667 µs` | `1.667 µs` | `1.667 µs` |
| GPU elapsed `1M` med (`CounterHeap`) | `178.583 µs` | `168.667 µs` | `173.833 µs` | `190.625 µs` |
| Peak RSS (`cold` / `bench`) | `20.83 / 21.39 MiB` | `20.64 / 21.20 MiB` | `20.64 / 21.36 MiB` | `20.59 / 21.23 MiB` |
| User-code safety | `linear struct` + `@budget(max_heap_allocs: 0)` (`0` `unsafe`) | Runtime ARC (no static linearity) | Runtime ARC (no static linearity) | `19` `unsafe {` blocks (no static linearity) |

Key takeaways after the shim disassembly audit & Waves 1–3 zero-copy overhaul:
- **72 wasted runtime calls eliminated per iteration** (disassembly-verified in `build/compute`): `0` stray `objc_retain`/`objc_release`, `0` `@autoreleasepool` pushes/pops on hot paths, `0` per-call `@available(macOS 26.0, *)` checks on already-gated handle methods, `0` stack canaries, fused `frame_begin`/`frame_commit_and_signal`/`end_release`, cached `Buffer` & `CounterHeap` metadata, and `-O3` in `c_flags`.
- **Near-bare-metal CPU latency:** Blood `1K` dropped `3.083 → 2.625 µs` (`-458 ns` / `-14.9%`, p95 `-19.0%`) — now only **`+83 ns`** vs raw Objective-C (`2.542 µs`), **`+42 ns`** vs Swift (`2.583 µs`), and run 3 tied Obj-C at `2.542 µs`. Blood `1M` dropped `4.708 → 4.500 µs` (p95 `-31.4%`), **tying Swift (`4.500 µs`)**.
- **Zero-copy RSS & cold start parity:** Direct `Buffer` / `GpuBuffer` zero-copy I/O cut peak RSS **`-12.00 MiB` (`-36%`)** from `32.75 / 33.39 MiB` down to **`20.83 / 21.39 MiB`** (within `0.19 MiB` of Obj-C and `0.03 MiB` of Swift) and cold start from `42.06 ms` to **`40.09 ms`** (`+0.22 ms` vs Obj-C).
- **Compact native output:** Even after adding Waves 1–3 APIs, Blood's stripped binary (`283.2 KiB`, unstripped `285.9 KiB`) is **`1.28×` smaller stripped / `1.55×` smaller unstripped** than Rust `objc2-metal` with `lto = true` (`361.5 / 442.8 KiB`).

## Apple SDK & cross-target findings

### Objective-C shims (`blood_metal_shim.m` + `blood_metal_v4_shim.m`)

Checked with `clang -fsyntax-only -std=c23 -fobjc-arc -Wall -Wextra` using `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (`27.3` SDKs):

| Target | Result | Notes |
| --- | --- | --- |
| `macos` | OK (`0` warnings) | `31` `MTL4*.h` headers |
| `iphoneos` (`arm64-apple-ios26.0`) | OK (`0` warnings) | `31` `MTL4*.h` headers; `IOSurfaceLock` uses `0` instead of macOS-only `kIOReturnSuccess` |
| `appletvos` (`arm64-apple-tvos26.0`) | OK (`0` warnings) | `31` `MTL4*.h` headers |
| `xros` (`arm64-apple-xros26.0`) | OK (`0` warnings) | `31` `MTL4*.h` headers |
| `iphonesimulator` (`arm64-apple-ios26.0-simulator`) | Unsupported | `iPhoneSimulator27.3.sdk` omits `MTLGPUFamilyMetal4` / `MTL4*` declarations |
| `watchos` / `watchsimulator` | Unsupported | No Metal / `MTL4*.h` / `IOSurface` |

### Blood package notes

- `metal/package.blood` currently declares the verified `ffi.macos` `Link` block only; `metal_window` requires AppKit (macOS-only).
- Running `blood build metal --emit staticlib --target {ios-arm64,ios-sim-arm64,visionos-arm64}` fails with `error: no @export functions found in package 'metal' for --cdylib/--staticlib` (expected, because `metal` is a Blood library package with no C ABI `@export` entrypoints).

## Hardware / SDK behavior notes on Apple M4

- **Older macOS / Metal 3:** There is no Metal 3 fallback — `bloody-metal` targets Metal 4 on Apple Silicon Macs with macOS `26.0+`. On older macOS (`< 26.0`), `bm_device_supports_metal4` returns `0` and all `MTL4*` creation calls return `Metal4Unsupported` (`code 4`) via `@available(macOS 26.0, *)` guards without crashing.
- **AOT `.metallib` & runtime MSL:** Both precompiled `.metallib` archives (`Compiler.new_library_data`, verified on `MTL4Compiler` with a `10,293`-byte `.metallib` built via Xcode `MetalToolchain Build 27C47` for compute + render) and runtime MSL compilation (`Compiler.new_library_source`, no `MetalToolchain` required) work seamlessly.
- **ML pipelines:** `MTLTensor` creation and `MTL4CommandBuffer.machineLearningCommandEncoder` succeed, but `-[_MTL4Compiler newMachineLearningPipelineStateWithDescriptor:error:]` throws `NSInvalidArgumentException: -[_MTLLibrary executableWithDeviceSelection:]: unrecognized selector` when given a standard MSL `_MTLLibrary`. The shim guards with `respondsToSelector:` + `@try/@catch` and returns `MetalErrorKind.ValidationFailed`.
- **Pipeline archive serialization:** `SERIALIZER_CAPTURE_BINARIES` (`2`) writes a valid binary archive (`open_archive` + `new_compute_pipeline` round-trip verified on GPU), and `SERIALIZER_CAPTURE_DESCRIPTORS` (`1`) writes a valid pipeline script. Combining both flags causes `serializeAsArchiveAndFlushToURL:error:` to return `NO` with `err=nil`.
