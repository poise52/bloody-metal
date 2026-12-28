# bloody-metal

Нативные биндинги **Metal 4 (`MTL4*`)** для **Blood (`0.0.25`)** на Apple Silicon.

[English](../README.md) | [Русский](README.ru.md)

## Особенности

- **Честный Metal 4:** `MTL4CommandQueue`, `MTL4CommandAllocator`, `MTL4CommandBuffer`, `MTL4ArgumentTable`, `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `MTL4RenderCommandEncoder`, `MTL4ComputeCommandEncoder`.
- **`linear`-ресурсы GPU:** каждый handle — `linear struct`, компилятор Blood требует освободить его на каждом пути выхода (включая ошибки через `defer` / `errdefer`). Без GC и утечек.
- **Текстуры, сэмплеры и полный render-пайплайн:** `TextureDesc` (`2D`, `2DArray`, `Cube`, `3D`, mip-уровни, MSAA), `SamplerDesc`, depth/stencil attachments, `BlendMode`, MRT, `IndexBuffer` (`u16`/`u32`), vertex descriptor, scissor/cull/winding, copy/blit и барьеры.
- **Диагностика GPU:** `CommandQueue.commit_with_feedback` + `Feedback` отдают реальное GPU-время кадра (`MTL4CommitFeedback`) и ошибки исполнения; debug labels и группы подключены для Xcode GPU Frame Capture.
- **Единый ABI для CPU и GPU:** `@derive(abi.Metal)` генерирует заголовки структур MSL прямо из Blood `@repr(C)` типов. MSL компилируется в рантайме через `MTL4Compiler`.
- **0 heap allocations на кадр:** проверено тестом с `@budget(max_heap_allocs: 0)` в `metal/metal_tests.blood`.
- **Крошечный бинарник:** `examples/sdf_cards` (живое окно AppKit + `CAMetalLayer` + аналитические SDF-тени) весит **237 КБ**.

## Требования

- macOS `26.0+` и Apple Silicon (проверено на Apple M4, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit`) — `xcrun metal` не нужен

## Быстрый старт

```sh
blood test
blood run example_compute.main
blood run example_triangle.main
blood run example_textured_cube.main
blood run example_sdf_cards.main
```

Замеры на Apple M4:

```text
device: Apple M4 (metal4=true)
vec_add 1048576 floats: 3232 us, last=1048576.5
```

```text
rendered triangle.ppm (640x480) on Apple M4
rendered textured_cube.ppm (640x480) on Apple M4
```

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

## Структура

| Путь | Назначение |
| --- | --- |
| `metal/` | Headless-библиотека Metal 4 (Obj-C ARC shim + `linear`-обёртки + тесты) |
| `metal_window/` | Опциональный слой AppKit + `CAMetalLayer` для живого окна |
| `examples/compute/` | `vec_add` на 1M `float` через `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Офскрин-треугольник Metal 4 с экспортом `triangle.ppm` |
| `examples/textured_cube/` | Офскрин 3D-куб: depth buffer, indexed draw, текстура, сэмплер и `abi.Metal`-униформы |
| `examples/sdf_cards/` | Живое triple-buffered демо с SDF-карточками и мягкими тенями |

## Лицензия

MIT
