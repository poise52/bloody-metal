# bloody-metal

Нативные биндинги **Metal 4 (`MTL4*`)** для **Blood (`0.0.25`)** на Apple Silicon.

[English](../README.md) | [Русский](README.ru.md)

## Особенности

- **Честный Metal 4:** `MTL4CommandQueue`, `MTL4CommandAllocator`, `MTL4CommandBuffer`, `MTL4ArgumentTable`, `MTLResidencySet`, `MTL4Compiler`, `MTLSharedEvent`, `MTL4RenderCommandEncoder`, `MTL4ComputeCommandEncoder`.
- **`linear`-ресурсы GPU:** каждый handle — `linear struct`, компилятор Blood требует освободить его на каждом пути выхода (включая ошибки через `defer` / `errdefer`). Без GC и утечек.
- **Единый ABI для CPU и GPU:** `@derive(abi.Metal)` генерирует заголовки структур MSL прямо из Blood `@repr(C)`.
- **0 heap allocations на кадр:** проверено тестом с `@budget(max_heap_allocs: 0)` в `metal/metal_tests.blood`.
- **Крошечный бинарник:** `examples/sdf_cards` (живое окно AppKit + `CAMetalLayer` + аналитические SDF-тени) весит **237 КБ**.

## Требования

- macOS `26.0+` и Apple Silicon (проверено на Apple M4, macOS `27.2.1`)
- Blood `0.0.25`
- Xcode Command Line Tools (`Metal`, `Foundation`, `QuartzCore`, `AppKit`)

## Быстрый старт

```sh
blood test
blood run example_compute.main
blood run example_triangle.main
blood run example_sdf_cards.main
```

## Структура

| Путь | Назначение |
| --- | --- |
| `metal/` | Headless-библиотека Metal 4 (Obj-C ARC shim + `linear`-обёртки + тесты) |
| `metal_window/` | Опциональный слой AppKit + `CAMetalLayer` для живого окна |
| `examples/compute/` | `vec_add` на 1M `float` через `MTL4ComputeCommandEncoder` |
| `examples/triangle/` | Офскрин-треугольник Metal 4 с экспортом `triangle.ppm` |
| `examples/sdf_cards/` | Живое triple-buffered демо с SDF-карточками и мягкими тенями |

## Лицензия

MIT
