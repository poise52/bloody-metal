# bloody-metal

Native **Metal 4 (`MTL4*`)** bindings for **Blood (`0.0.25`)** on Apple Silicon.

[English](README.md) | [Русский](lang/README.ru.md)

## Why

- **Real Metal 4 API:** `MTL4CommandQueue`, `MTL4CommandAllocator`, `MTL4CommandBuffer`, `MTL4ArgumentTable`, `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `MTL4RenderCommandEncoder`, `MTL4ComputeCommandEncoder`.
- **Linear GPU resources:** Every handle is a `linear struct` checked at compile time — pair with `defer` / `errdefer` for deterministic release with zero GC and zero leaks even on error paths.
- **Textures, samplers and full render pipeline:** `TextureDesc` (`2D`, `2DArray`, `Cube`, `3D`, mips, MSAA), `SamplerDesc`, depth/stencil attachments, `BlendMode`, MRT, `IndexBuffer` (`u16`/`u32`), vertex descriptors, scissor/cull/winding, copy/blit operations and barriers.
- **GPU diagnostics:** `CommandQueue.commit_with_feedback` + `Feedback` reports real GPU frame time (`MTL4CommitFeedback`) and execution errors; debug labels and groups are wired for Xcode GPU Frame Capture.
- **Shared shader ABI:** `@derive(abi.Metal)` generates Metal struct headers directly from Blood `@repr(C)` types. MSL is compiled at runtime through `MTL4Compiler`.
- **Zero heap allocations per frame:** Verified with `@budget(max_heap_allocs: 0)` in `metal/metal_tests.blood`.
- **Tiny native binaries:** `examples/sdf_cards` (live Metal 4 + AppKit + `CAMetalLayer` + analytic Gaussian SDF shadows) compiles to **237 KB**.

## Requirements

- macOS `26.0+` on Apple Silicon (verified on Apple M4, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit` frameworks) — `xcrun metal` is not required

## Quick start

```sh
blood test
blood run example_compute.main
blood run example_triangle.main
blood run example_textured_cube.main
blood run example_sdf_cards.main
```

Measured on Apple M4:

```text
device: Apple M4 (metal4=true)
vec_add 1048576 floats: 3232 us, last=1048576.5
```

```text
rendered triangle.ppm (640x480) on Apple M4
rendered textured_cube.ppm (640x480) on Apple M4
```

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

## Layout

| Path | Role |
| --- | --- |
| `metal/` | Headless Metal 4 library (`MTL4*` Obj-C ARC shim + `linear` Blood wrappers + tests) |
| `metal_window/` | Optional AppKit + `CAMetalLayer` presentation layer |
| `examples/compute/` | `vec_add` over 1M floats using `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Offscreen Metal 4 triangle writing `triangle.ppm` |
| `examples/textured_cube/` | Offscreen 3D cube with depth buffer, indexed draw, texture, sampler and `abi.Metal` uniforms |
| `examples/sdf_cards/` | Live triple-buffered SDF cards with analytic Gaussian shadows |

## License

MIT
