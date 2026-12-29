# bloody-metal

**Нативные биндинги Metal 4 (`MTL4*`) для Blood (`0.0.25`) на Apple Silicon — бинарники `236K–481K`, `linear`-хэндлы GPU, цикл кадров без аллокаций и без `xcrun metal`.**

[![blood.so](https://blood.so/badges/poise52--bloody-metal.svg)](https://blood.so/project/poise52--bloody-metal/) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](../LICENSE) · [English](../README.md) | [Русский](README.ru.md)

| `shader_playground` · `100 FPS · CPU 0.09 ms · GPU 0.89 ms` | `sdf_cards` · `99 FPS` |
| :---: | :---: |
| ![Интерактивный shader playground на Metal 4 при 100 FPS](../docs/media/shader_playground.gif) | ![Triple-buffered SDF-карточки с мягкими тенями при 99 FPS](../docs/media/sdf_cards.gif) |

**Apple M4 (macOS `27.2.1`, Blood `0.0.25`):** бинарники `236K–481K` · `100 FPS` (`CPU 0.09 ms` / `GPU 0.89 ms`) · `0 heap allocs/frame` (`@budget(max_heap_allocs: 0)`) · `24/24` тестов · `0` lint findings.

## Офскрин-галерея

| `mesh_or_rt` · `MTL4MeshRenderPipeline` (`1.61 ms` GPU) | `textured_cube` · depth + sampler + `abi.Metal` | `triangle` · офскрин Metal 4 |
| :---: | :---: | :---: |
| ![16-лепестковая процедурная розетка на mesh shader](../docs/media/mesh_or_rt.png) | ![3D-куб с шахматной текстурой, освещением и depth buffer](../docs/media/textured_cube.png) | ![Офскрин-треугольник Metal 4](../docs/media/triangle.png) |

## Возможности

- **Ядро Metal 4 (`metal/`):** `MTL4CommandQueue`, `MTL4CommandAllocator`, `MTL4CommandBuffer`, `MTL4ArgumentTable`, `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `MTL4RenderCommandEncoder`, `MTL4ComputeCommandEncoder`, triple-buffered `FrameRing`, типизированные `MetalError` / `MetalErrorKind` и `GpuBuffer<T>`.
- **Флагманские API Metal 4 (`metal/v4.blood`):**
  - `MTL4CompilerTask` — асинхронная компиляция библиотек и compute/render-пайплайнов
  - `MTL4Archive` / `MTL4PipelineDataSetSerializer` — экспорт бинарных архивов пайплайнов и pipeline scripts
  - `MTL4SpecializedFunctionDescriptor` — function constants (`bool`/`u32`/`i32`/`f32`)
  - `MTL4MeshRenderPipeline` — object + mesh shaders (`draw_mesh_threadgroups`)
  - `MTL4AccelerationStructure` — сборка треугольных BLAS на GPU и поддержка `raytracing::intersector`
  - `MTL4MachineLearningPipeline` / `MTL4MachineLearningCommandEncoder` / `MTLTensor` — тензоры и обёртки ML-энкодера
  - `MTL4Counters` — `MTL4CounterHeap` (тики GPU и перевод в наносекунды)
  - Zero-copy `IOSurface` → `MTLTexture` (`Texture.from_iosurface`)
- **Слой эффектов (`metal/gpu_service.blood`):** `Gpu` service с реализациями `GpuLive` (Apple Silicon Metal 4) и `GpuStub` (чистый Blood, без FFI, работает в CI без GPU).
- **Текстуры, сэмплеры и полный render-пайплайн:** `TextureDesc` (`2D`, `2DArray`, `Cube`, `3D`, mip-уровни, MSAA), `SamplerDesc`, depth/stencil attachments, `BlendMode`, MRT, `IndexBuffer` (`u16`/`u32`), vertex descriptor, scissor/cull/winding, copy/blit и барьеры.
- **Оконный слой (`metal_window/`):** `CAMetalDisplayLink` (ProMotion, гарды для macOS 14+), кольцевая очередь событий ввода (`EventKind`, `MouseButton`, `Modifiers`, `WindowEvent`, `poll_event`), HiDPI scaling, fullscreen toggle, видимость курсора и min/max размеры окна.
- **`linear`-безопасность и 0 аллокаций в кадре:** каждый handle GPU — `linear struct` (`defer` / `errdefer`). `@derive(abi.Metal)` генерирует заголовки MSL прямо из Blood `@repr(C)` типов. `FrameRing` проходит `@budget(max_heap_allocs: 0)`.
- **Маленькие нативные бинарники:** `compute` `236K`, `sdf_cards` `255K`, `shader_playground` `256K`, `mesh_or_rt` `447K`, `triangle` `448K`, `textured_cube` `481K` — подробнее в [docs/benchmarks.md](../docs/benchmarks.md).

## Требования

- macOS `26.0+` и Apple Silicon (проверено на Apple M4, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit`, `IOSurface`, `CoreFoundation`) — `xcrun metal` не нужен

## Быстрый старт

```sh
blood check && blood lint && blood test
blood run example_compute.main
blood run example_triangle.main
blood run example_textured_cube.main
blood run example_mesh_or_rt.main
blood run example_sdf_cards.main
blood run example_shader_playground.main
```

Замеры на Apple M4 (Blood `0.0.25`):

```text
ok listed=0 picked=24 executed=24 passed=24 failed=0 skipped=0 refused=0
device: Apple M4 (metal4=true)
vec_add 1048576 floats: 3431 us, last=1048576.5
rendered triangle.png (640x480) on Apple M4
rendered textured_cube.png (640x480) on Apple M4
rendered mesh_or_rt.png (640x480) on Apple M4 gpu=1609875ns (38637 ticks @ 24000000Hz)
```

Полные замеры, размеры бинарников и заметки по SDK — в [docs/benchmarks.md](../docs/benchmarks.md).

## Использование в другом Blood-проекте

Добавьте `metal` (и `abi`, если используете `@derive(abi.Metal)`) с `allow_ffi: true`:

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

Для оконных приложений подключите `metal_window` так же (`path: "metal_window"`, `allow_ffi: true`).

## Особенности железа и SDK

- **ML-пайплайны:** на Apple M4 (macOS `27.2.1`) создание `MTLTensor` и `MTL4CommandBuffer.machineLearningCommandEncoder` работают, но `newMachineLearningPipelineStateWithDescriptor:error:` бросает `NSInvalidArgumentException` для обычной MSL `_MTLLibrary` (ожидается скомпилированная ML-сеть). Shim безопасно перехватывает это и возвращает `MetalErrorKind.ValidationFailed`.
- **Сериализация архивов:** используйте `SERIALIZER_CAPTURE_BINARIES` (`2`) для бинарных архивов и `SERIALIZER_CAPTURE_DESCRIPTORS` (`1`) для pipeline scripts; совместная передача обоих флагов на macOS `27.2.1` завершается с `NO`/`err=nil`.
- **Кросс-таргеты Apple:** Objective-C shim-ы компилируются с 0 предупреждений для `macos`, `iphoneos`, `appletvos` и `xros` (`27.3` SDK). `iphonesimulator` не содержит объявлений `MTLGPUFamilyMetal4` / `MTL4*`. В `metal/package.blood` сейчас указан проверенный блок `ffi.macos`.

## Структура

| Путь | Назначение |
| --- | --- |
| `metal/` | Headless-библиотека Metal 4 (core + v4 Obj-C ARC shim-ы, `linear`-обёртки, слой `Gpu`, 24 теста) |
| `metal_window/` | Опциональный слой AppKit + `CAMetalDisplayLink` и очередь событий ввода |
| `examples/compute/` | `vec_add` на 1M `float` через `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Офскрин-треугольник Metal 4 с экспортом `triangle.png` через `pkg/image` |
| `examples/textured_cube/` | Офскрин 3D-куб: depth buffer, indexed draw, текстура, сэмплер, `abi.Metal`-униформы (`textured_cube.png`) |
| `examples/mesh_or_rt/` | Object + mesh shader (`MTL4MeshRenderPipeline`) с замерами `MTL4CounterHeap` (`mesh_or_rt.png`) |
| `examples/sdf_cards/` | Живое triple-buffered демо с SDF-карточками и мягкими тенями |
| `examples/shader_playground/` | Интерактивный playground с мышью/скроллом/клавиатурой и живым FPS / CPU / GPU HUD |
| `.github/workflows/ci.yml` | GitHub Actions CI (`macos-26`, syntax checks, lint, тесты, сборка всех 6 примеров) |
| `docs/benchmarks.md` | Проверенные замеры на Apple M4, размеры бинарников и заметки по SDK |
| `docs/media/` | Скриншоты и GIF-лупы, снятые с живых и офскрин-примеров |

## Лицензия

MIT
