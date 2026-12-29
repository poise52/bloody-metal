# <img src="../docs/media/icon.png" width="36" height="36" alt=""> bloody-metal

**Нативные биндинги Metal 4 (`MTL4*`) для Blood (`0.0.25`) на Apple Silicon (macOS 26+) — бинарники `220K–482K`, `linear`-хэндлы GPU, цикл кадров без аллокаций, адаптивная частота 60–120 Гц / ProMotion.**

[![blood.so](https://blood.so/badges/poise52--bloody-metal.svg)](https://blood.so/project/poise52--bloody-metal/) [![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](../LICENSE) · [English](../README.md) | [Русский](README.ru.md)

| `shader_playground` · Пример замера: `100 FPS · CPU 0.09 ms · GPU 0.89 ms` | `sdf_cards` · Пример замера: `99 FPS` |
| :---: | :---: |
| ![Интерактивный shader playground на Metal 4 (пример замера 100 FPS)](../docs/media/shader_playground.gif) | ![Triple-buffered SDF-карточки с мягкими тенями (пример замера 99 FPS)](../docs/media/sdf_cards.gif) |

**Пример замера (Apple M4, дисплей 100 Гц, `1280×720`, macOS `27.2.1`, Blood `0.0.25`):** бинарники `220K–482K` · `100 FPS` (`CPU 0.09 ms` / `GPU 0.89 ms`) · `2.625 µs` CPU submit (`+83 ns` к Obj-C) · `0 heap allocs/frame` · `32/32` тестов · `0` lint findings.

## Офскрин-галерея

| `mesh_or_rt` · `MTL4MeshRenderPipeline` (`1.61 ms` GPU) | `textured_cube` · depth + sampler + `abi.Metal` | `triangle` · офскрин Metal 4 |
| :---: | :---: | :---: |
| ![16-лепестковая процедурная розетка на mesh shader](../docs/media/mesh_or_rt.png) | ![3D-куб с шахматной текстурой, освещением и depth buffer](../docs/media/textured_cube.png) | ![Офскрин-треугольник Metal 4](../docs/media/triangle.png) |

## Возможности

- **Ядро Metal 4 (`metal/`):** `MTL4CommandQueue` (`wait_event`, `commit_many`, `commit_with_feedback`), `MTL4CommandAllocator`, `MTL4CommandBuffer` (`use_residency_set`), `MTL4ArgumentTable` (`set_{address,buffer}_stride`), `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `Fence`, `MTL4RenderCommandEncoder` / `MTL4ComputeCommandEncoder` (барьеры, `fill_buffer`, `generate_mipmaps`, `copy_texture_to_buffer`, indirect compute/draw/mesh, multi-stream vertex layouts), triple-buffered `FrameRing`, типизированные `MetalError` / `MetalErrorKind` и zero-copy `Buffer` / `GpuBuffer<T>`.
- **Флагманские API Metal 4 (`metal/v4.blood`):**
  - `MTL4CompilerTask` — асинхронная компиляция библиотек и compute/render-пайплайнов
  - `MTL4Archive` / `MTL4PipelineDataSetSerializer` — экспорт бинарных архивов пайплайнов и pipeline scripts
  - `MTL4SpecializedFunctionDescriptor` — function constants (`bool`/`u32`/`i32`/`f32`)
  - `MTL4MeshRenderPipeline` — object + mesh shaders (`draw_mesh_threadgroups`, `draw_mesh_indirect`)
  - `MTL4AccelerationStructure` — индексированные/трансформированные BLAS, `TLAS`, compaction/refit/copy и `raytracing::intersector`
  - `MTL4TileRenderPipeline` — tile shaders (`dispatch_threads_per_tile`, `imageblock_sample_length`)
  - `MTL4BinaryFunction` / `MTL4StaticLinkingDescriptor` / `VisibleFunctionTable` — статическая и динамическая линковка шейдеров
  - `MTLHeap` и `MTL4MachineLearningPipeline` / `MTL4MachineLearningCommandEncoder` / `MTLTensor` — heap-аллокации, тензоры и защищённый `dispatch_network`
  - `MTL4Counters` — `MTL4CounterHeap` (тики GPU и перевод в наносекунды)
  - Zero-copy `IOSurface` → `MTLTexture` (`Texture.from_iosurface`)
- **Слой эффектов (`metal/gpu_service.blood`):** `Gpu` service с реализациями `GpuLive` (Apple Silicon Metal 4) и `GpuStub` (чистый Blood, без FFI, работает в CI без GPU).
- **Текстуры, сэмплеры и полный render-пайплайн:** `TextureDesc` (`2D`, `2DArray`, `Cube`, `3D`, mip-уровни, MSAA), `SamplerDesc`, depth/stencil attachments, `BlendMode`, MRT, `IndexBuffer` (`u16`/`u32`), vertex descriptor, scissor/cull/winding, copy/blit и барьеры.
- **Оконный слой (`metal_window/`):** `CAMetalDisplayLink` с адаптивной частотой (60–120 Гц / ProMotion, гарды для macOS 14+), кольцевая очередь событий ввода (`EventKind`, `MouseButton`, `Modifiers`, `WindowEvent`, `poll_event`), HiDPI scaling, fullscreen toggle, видимость курсора и min/max размеры окна.
- **`linear`-безопасность и 0 аллокаций в кадре:** каждый handle GPU — `linear struct` (`defer` / `errdefer`). `@derive(abi.Metal)` генерирует заголовки MSL прямо из Blood `@repr(C)` типов. `FrameRing` проходит `@budget(max_heap_allocs: 0)`.
- **Маленькие нативные бинарники:** `compute` `220K`, `sdf_cards` `256K`, `shader_playground` `257K`, `mesh_or_rt` `448K`, `triangle` `448K`, `textured_cube` `482K` — подробнее в [docs/benchmarks.md](../docs/benchmarks.md).

## Требования

- Mac на Apple Silicon с macOS `26.0+` (примеры замеров сняты на Apple M4, дисплей 100 Гц, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit`, `IOSurface`, `CoreFoundation`)
- **Шейдеры:** поддерживаются **как** предкомпилированные AOT `.metallib`-архивы (`Compiler.new_library_data`, проверено на `MTL4Compiler` с `.metallib` размером `10,293` байт из Xcode `MetalToolchain Build 27C47` для compute + render), **так и** рантайм-компиляция MSL (`Compiler.new_library_source`, без необходимости в `MetalToolchain`)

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
ok listed=0 picked=32 executed=31 passed=32 failed=0 skipped=0 refused=0 cached=1
device: Apple M4 (metal4=true)
vec_add 1048576 floats: 3431 us, last=1048576.5
rendered triangle.png (640x480) on Apple M4
rendered textured_cube.png (640x480) on Apple M4
rendered mesh_or_rt.png (640x480) on Apple M4 gpu=1609875ns (38637 ticks @ 24000000Hz)
```

Полные замеры, размеры бинарников и заметки по SDK — в [docs/benchmarks.md](../docs/benchmarks.md).

## Сравнение Metal 4 между языками (Apple M4)

Воспроизведение одной командой: `python3 bench/run.py` ([`bench/README.md`](../bench/README.md)). Один и тот же `vec_add.metallib` (`3,757 B`), `MTL4CounterHeap` на `2,000` слотов, `tg=64`/`256`, одинаковое окно замера (`blood 0.0.25`, `Apple clang 21.0.0 -O3`, `Apple Swift 6.4.4 -O`, `rustc 1.98.1 + objc2-metal 0.3.2 --release lto=true`):

| Метрика | Blood (`bloody-metal`) | Obj-C (`-O3`) | Swift (`-O`) | Rust (`objc2-metal 0.3.2`) |
| --- | --- | --- | --- | --- |
| Бинарник (`strip`) | `283.2 KiB` | `50.7 KiB` | `72.9 KiB` | `361.5 KiB` |
| Бинарник (unstripped) | `285.9 KiB` | `53.4 KiB` | `78.6 KiB` | `442.8 KiB` |
| Холодный старт med (p95, `n=25`) | `40.09 ms` (`43.90 ms`) | `39.87 ms` (`43.95 ms`) | `39.26 ms` (`42.40 ms`) | `39.89 ms` (`41.39 ms`) |
| CPU submit `1K` med (p95) | `2.625 µs` (`6.416 µs`) | `2.542 µs` (`6.166 µs`) | `2.583 µs` (`5.917 µs`) | `2.459 µs` (`6.291 µs`) |
| CPU submit `1M` med (p95) | `4.500 µs` (`9.000 µs`) | `4.333 µs` (`8.125 µs`) | `4.500 µs` (`8.750 µs`) | `4.334 µs` (`8.042 µs`) |
| GPU `1K` / `1M` med | `1.666 / 178.583 µs` | `1.667 / 168.667 µs` | `1.667 / 173.833 µs` | `1.667 / 190.625 µs` |
| Peak RSS (`cold` / `bench`) | `20.83 / 21.39 MiB` | `20.64 / 21.20 MiB` | `20.64 / 21.36 MiB` | `20.59 / 21.23 MiB` |

После устранения 72 лишних runtime-вызовов на итерацию (`0` лишних retain/release/autoreleasepool/`@available`/stack canary) и перехода на zero-copy `Buffer` / `GpuBuffer` (`-12.00 MiB` / `-36%` RSS) Blood отстаёт от голого Objective-C всего на **`+83 ns`** на `1K` (run 3 совпал: `2.542 µs`), **сравнялся со Swift** на `1M` (`4.500 µs`), компилируется в **`1.28×` меньше (strip) / `1.55×` (unstripped)** чем Rust LTO `objc2-metal` и оставляет **`0` блоков `unsafe`** в прикладном коде (против `19` в Rust). Подробная методика — в [docs/benchmarks.md](../docs/benchmarks.md).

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
| `metal/` | Headless-библиотека Metal 4 (core + v4 Obj-C ARC shim-ы, `linear`-обёртки, слой `Gpu`, 32 теста) |
| `metal_window/` | Опциональный слой AppKit + `CAMetalDisplayLink` и очередь событий ввода |
| `examples/compute/` | `vec_add` на 1M `float` через `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Офскрин-треугольник Metal 4 с экспортом `triangle.png` через `pkg/image` |
| `examples/textured_cube/` | Офскрин 3D-куб: depth buffer, indexed draw, текстура, сэмплер, `abi.Metal`-униформы (`textured_cube.png`) |
| `examples/mesh_or_rt/` | Object + mesh shader (`MTL4MeshRenderPipeline`) с замерами `MTL4CounterHeap` (`mesh_or_rt.png`) |
| `examples/sdf_cards/` | Живое triple-buffered демо с SDF-карточками и мягкими тенями |
| `examples/shader_playground/` | Интерактивный playground с мышью/скроллом/клавиатурой и живым FPS / CPU / GPU HUD |
| `.github/workflows/ci.yml` | GitHub Actions CI (`macos-26`, syntax checks, lint, тесты, сборка всех 6 примеров) |
| `bench/` | Воспроизводимый бенчмарк Metal 4 на 4 языках (`Blood`, `Obj-C`, `Swift`, `Rust objc2-metal`) |
| `docs/benchmarks.md` | Проверенные замеры на Apple M4, размеры бинарников и заметки по SDK |
| `docs/media/` | Скриншоты и GIF-лупы, снятые с живых и офскрин-примеров |

## Лицензия

MIT
