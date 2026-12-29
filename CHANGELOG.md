# Changelog

All notable changes to `bloody-metal` are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.2] - 2026-12-29

### Fixed

- Ignored `.blood/` in `.gitignore` (`BLOOD_STORE_NOT_IGNORED`).
- Added `SECURITY.md` with private vulnerability reporting guidance (`SECURITY_MD_MISSING`).
- Added explicit `version: "1.1.2"` to all `package.blood` manifests (`VERSION_MISSING`).

## [1.0.0] - Unreleased

### Added

- Effect layer (`metal/gpu_service.blood`, `metal/gpu_service_tests.blood`): `Gpu` service (`supports_metal4`, `device_name`, `timestamp_frequency`, `vec_add`) with `GpuLive` (Apple Silicon Metal 4 with `defer` cleanup including `queue.remove_residency_set`) and pure-Blood `GpuStub` mock layer (zero FFI, works on Linux/CI).
- GitHub Actions CI workflow (`.github/workflows/ci.yml`) on `macos-26` with SHA-pinned `actions/checkout`, Blood `0.0.25` installation, `clang -fsyntax-only` checks for `metal/native/*.m` and `metal_window/native/*.m`, `blood check && blood lint && blood test`, and builds for all 6 workspace examples.
- Apple cross-target SDK audit (documented in `docs/benchmarks.md`): Obj-C shims compile cleanly with 0 warnings for `macos`, `iphoneos`, `appletvos`, and `xros` (`kIOReturnSuccess` replaced with `0` in `blood_metal_v4_shim.m`); `iphonesimulator` omits `MTLGPUFamilyMetal4` / `MTL4*` declarations. `blood build metal --emit staticlib` is not applicable because `metal` has no `@export` C ABI entrypoints; `metal/package.blood` keeps its verified `ffi.macos` block.
- API audit: `metal/v4.blood` and `metal/gpu_service.blood` have 0 `*_raw`, 0 `from_handle`, 0 `let mut`, 0 `catch { _ => ... }`, and 0 trailing `;`. Pre-existing `Device.raw`, `TextureView.from_handle`, and `DrawableHandle.from_handle` remain in `metal/metal.blood` for `metal_window/window.blood`.
- Benchmarks and verification summary (`docs/benchmarks.md`): 24/24 tests passing, 0 lint findings, 0 clang warnings, and native binary sizes (`compute` `236K`, `sdf_cards` `255K`, `shader_playground` `256K`, `mesh_or_rt` `447K`, `triangle` `448K`, `textured_cube` `481K`).

## [0.4.0] - Unreleased

### Added

- `metal/native/blood_metal_v4_shim.{h,m}`, `metal/v4_ffi.blood` (`MetalV4Sys`), `metal/v4.blood`, and `metal/v4_tests.blood` (`IOSurface` and `CoreFoundation` frameworks, `bmv4_*` symbols in `metal/package.blood`).
- `MTL4CompilerTask`: `Compiler.compile_{library,compute,render}_async`, `CompilerTask.{status,wait,take_library,take_compute_pipeline,take_render_pipeline,release}`.
- `MTL4Archive` / `MTL4PipelineDataSetSerializer`: `Device.{new_pipeline_serializer,new_compiler_with_serializer,open_archive}`, `PipelineSerializer.{save_archive,save_script,release}`, `Archive.{new_compute_pipeline,new_render_pipeline,release}`.
- `MTL4SpecializedFunctionDescriptor`: `Device.new_function_constants`, `FunctionConstants.{set_bool,set_u32,set_i32,set_f32,reset,release}`, `Compiler.new_specialized_{compute,render}_pipeline`.
- `MTL4MeshRenderPipeline`: `MeshPipelineDesc`, `Compiler.new_mesh_pipeline`, `RenderEncoder.{set_object_arg_table,set_mesh_arg_table,draw_mesh_threadgroups}`.
- `MTL4AccelerationStructure`: `Device.{supports_raytracing,triangle_blas_sizes,new_acceleration_structure}`, `AccelerationStructure.{size,residency_id,release}`, `ResidencySet.add_accel_struct`, `ArgumentTable.set_accel_struct`, `ComputeEncoder.build_triangle_blas`.
- `MTL4MachineLearningPipeline` / `MTL4MachineLearningCommandEncoder` / `MTLTensor`: `TensorDataType`, `Device.new_tensor`, `Tensor.{rank,extent,write,read,release}`, `ArgumentTable.set_tensor`, `Compiler.new_ml_pipeline`, `MlPipeline.{intermediates_size,release}`, `CommandBuffer.begin_ml`, `MlEncoder.{set_pipeline,set_arg_table,end}`.
- `MTL4Counters`: `Device.{new_timestamp_heap,timestamp_frequency,counter_entry_size}`, `CounterHeap.{count,invalidate,resolve_ticks,ticks_to_ns,release}`, `CommandBuffer.{write_timestamp,resolve_counter_heap}`, `ComputeEncoder.write_timestamp`, `RenderEncoder.write_timestamp`.
- Zero-copy `IOSurface` to `MTLTexture`: `IoSurface.{create,width,height,bytes_per_row,write,read,release}`, `Texture.from_iosurface` (with `CFRelease` in `dealloc`).
- `examples/mesh_or_rt`: object + mesh shader (`MTL4MeshRenderPipeline`) procedural 16-petal faceted rosette writing `mesh_or_rt.png` (`39K`, 640x480 8-bit RGB PNG) with `MTL4CounterHeap` GPU timing (`1609875 ns` / `38637 ticks @ 24000000Hz`).

### Notes

- On Apple M4 (macOS `27.2.1`), `newMachineLearningPipelineStateWithDescriptor:error:` throws `NSInvalidArgumentException` for standard MSL `_MTLLibrary` inputs; the shim guards with `respondsToSelector:` / `@try`/`@catch` and returns `MetalErrorKind.ValidationFailed`.
- `SERIALIZER_CAPTURE_BINARIES` (`2`) writes valid binary archives and `SERIALIZER_CAPTURE_DESCRIPTORS` (`1`) writes pipeline scripts; combining both flags fails with `NO`/`err=nil`.
- Timestamp frequency is `24_000_000` Hz on Apple M4.
- Verified full suite (`metal/v4_tests.blood` + `metal/gpu_service_tests.blood` + `metal/metal_tests.blood`): 24/24 tests passing, 0 lint findings, 0 clang warnings.

## [0.3.0] - 2026-12-29

Commit: `d67eae6`

### Added

- `CAMetalDisplayLink` frame pacing in `metal_window/native/window_shim.m` guarded with `API_AVAILABLE` / `@available(macOS 14.0, *)`.
- Ring-buffered `bmw_event` input queue and typed Blood API in `metal_window/window.blood`: `EventKind`, `MouseButton`, `Modifiers`, `WindowEvent`, `poll_event`, `scale`, `toggle_fullscreen`, `is_fullscreen`, `set_cursor_visible`, `set_min_size`, and `set_max_size`.
- `_Static_assert` verification ensuring `bmw_event` (`sizeof == 72`, align `8`) matches `RawWindowEvent`.
- `FrameRing.commit_with_feedback` (sharing `priv fn FrameRing.submit`) in `metal/metal.blood`.
- Interactive `examples/shader_playground` (registered in `workspace.blood`) using `FrameRing`, triple-buffered `Feedback`, `@derive(abi.Metal)`, mouse/scroll/keyboard controls, HiDPI resize, and live FPS / CPU submit ms / GPU frame ms in the window title.
- Pure-Blood `image 0.1.0` (`pkg/image`, locked in `package.lock`) dependency for PNG export.
- Root-only `/*.png` entry in `.gitignore`.

### Changed

- `examples/triangle` and `examples/textured_cube` now save `triangle.png` and `textured_cube.png` via `image.png_encode` instead of `.ppm`.
- `examples/sdf_cards` now drains `poll_event()` for `.Resize` and `.Close`.

### Fixed

- Restored `BmwMetalView.makeBackingLayer` returning `self.metalLayer`.
- Set `releasedWhenClosed = NO` for ARC safety, invalidated `CAMetalDisplayLink` before clearing `pendingDrawable`, cleared `view.state = nil`, and guarded `metalDisplayLink:needsUpdate:` on `self.closed`.
- Filtered `translateEvent:` to `event.window == self.window`, fixed `dy` sign for top-left origin, and assigned distinct mouse button codes (`0=None`, `1=Left`, `2=Right`, `3=Other`).
- Guarded `surfaceChanged` on `self.window`, handled invalid UTF-8 in `bmw_ns_string` with `""`, and clamped initial window size to `>= 1`.

## [0.2.0] - 2026-12-28

Commits: `3dbfcce`..`a769f30`

### Added

- Typed `MetalError` / `MetalErrorKind`, `GpuBuffer`, and triple-buffered `FrameRing` (`3dbfcce`).
- Storage modes, texture upload (`TextureDesc` for `2D`, `2DArray`, `Cube`, `3D`, mipmaps, MSAA), and `SamplerDesc` (`481514f`).
- Indexed rendering (`IndexBuffer` for `u16`/`u32`), depth/stencil attachments, `BlendMode`, MRT, vertex descriptors, scissor/cull/winding, copy/blit operations, and barriers (`82f5b47`).
- GPU commit feedback (`CommandQueue.commit_with_feedback` + `Feedback` via `MTL4CommitFeedback`), debug labels/groups, and `examples/textured_cube` with `@derive(abi.Metal)` uniforms (`5fab9b0`).

### Changed

- Updated `metal_window/window.blood` to expose typed drawable views (`df781c0`).
- Refreshed bilingual `README.md` and `lang/README.ru.md` with v0.2 features (`a769f30`).

## [0.1.0] - 2026-12-28

Commit: `4d0f8c5`

### Added

- Headless Metal 4 (`MTL4*`) Objective-C ARC shim (`metal/native/blood_metal_shim.{h,m}`) and `linear struct` Blood wrappers (`metal/`).
- Optional macOS AppKit + `CAMetalLayer` presentation package (`metal_window/`).
- Initial examples: `examples/compute` (`vec_add` over 1M floats), `examples/triangle` (offscreen triangle to `triangle.ppm`), and `examples/sdf_cards` (live triple-buffered SDF cards with analytic Gaussian shadows).
- Test suite (`metal/metal_tests.blood`), bilingual docs (`README.md`, `lang/README.ru.md`), `workspace.blood`, `package.lock`, and MIT `LICENSE`.
