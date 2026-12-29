# Benchmarks & Verification

Verified measurements for `bloody-metal` on Apple Silicon. No cross-language (Swift/Rust) comparison numbers are included until measured under matching conditions.

## Environment

- **Hardware:** Apple M4 (Metal 4 supported, timestamp frequency `24_000_000` Hz)
- **OS:** macOS `27.2.1` (`26B131`)
- **Toolchain:** Blood `0.0.25` (`macos-arm64`)
- **SDKs:** Command Line Tools `MacOSX26.5.sdk` / `MacOSX27.3.sdk`; full Xcode `27.3` platforms inspected with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`

## Test & lint summary

```text
clang -fsyntax-only -std=c23 -fobjc-arc -Wall -Wextra -Imetal/native metal/native/*.m -> exit 0 (0 warnings)
clang -fsyntax-only -std=c23 -fobjc-arc -Wall -Wextra -Imetal_window/native metal_window/native/*.m -> exit 0 (0 warnings)
blood check -> ok: check
blood lint -> ok: 0 lint findings
blood test -> ok listed=0 picked=24 executed=24 passed=24 failed=0 skipped=0 refused=0
```

The 24-test suite includes:
- `@budget(max_heap_allocs: 0)` verification on `FrameRing`
- 8 Metal 4 flagship tests in `metal/v4_tests.blood` (`MTL4CompilerTask`, `MTL4Archive` / `MTL4PipelineDataSetSerializer`, `MTL4SpecializedFunctionDescriptor`, `MTL4MeshRenderPipeline`, `MTL4AccelerationStructure` + ray intersection, `MTLTensor` / ML guard, `MTL4CounterHeap`, zero-copy `IOSurface`)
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
| `build/compute` | `236K` | Headless Metal 4 compute |
| `build/sdf_cards` | `255K` | Live `CAMetalDisplayLink` window + SDF shadows |
| `build/shader_playground` | `256K` | Live interactive window + triple-buffered `Feedback` HUD |
| `build/mesh_or_rt` | `447K` | Object + mesh shader + `MTL4CounterHeap` + `pkg/image` PNG export |
| `build/triangle` | `448K` | Offscreen triangle + `pkg/image` PNG export |
| `build/textured_cube` | `481K` | Offscreen 3D cube + depth + sampler + `pkg/image` PNG export |

## Generated PNG outputs

| File | Size | Format |
| --- | --- | --- |
| `triangle.png` | `29K` | 640×480 8-bit RGB PNG |
| `textured_cube.png` | `56K` | 640×480 8-bit RGB PNG |
| `mesh_or_rt.png` | `39K` | 640×480 8-bit RGB PNG |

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

- **ML pipelines:** `MTLTensor` creation and `MTL4CommandBuffer.machineLearningCommandEncoder` succeed, but `-[_MTL4Compiler newMachineLearningPipelineStateWithDescriptor:error:]` throws `NSInvalidArgumentException: -[_MTLLibrary executableWithDeviceSelection:]: unrecognized selector` when given a standard MSL `_MTLLibrary`. The shim guards with `respondsToSelector:` + `@try/@catch` and returns `MetalErrorKind.ValidationFailed`.
- **Pipeline archive serialization:** `SERIALIZER_CAPTURE_BINARIES` (`2`) writes a valid binary archive (`open_archive` + `new_compute_pipeline` round-trip verified on GPU), and `SERIALIZER_CAPTURE_DESCRIPTORS` (`1`) writes a valid pipeline script. Combining both flags causes `serializeAsArchiveAndFlushToURL:error:` to return `NO` with `err=nil`.
