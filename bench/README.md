# Metal 4 Cross-Language Benchmark Suite

Reproducible `MTL4*` `vec_add` microbenchmark comparing Blood (`bloody-metal`), Objective-C, Swift, and Rust (`objc2-metal 0.3.2`) on identical AOT `vec_add.metallib`. Kept outside `workspace.blood` so normal `blood test` stays independent.

## Run

```sh
python3 bench/run.py
```

Writes `bench/results.json` and prints the Markdown summary plus raw per-run lines. Subset runs support `--langs objc,swift,rust`.

## Environment & Flags

- Hardware / OS: Apple M4, macOS `27.2.1` (`26B131`)
- Kernel compiler: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun metal` + `xcrun metallib`
- Blood: `blood build bm_bench.main` (`0.0.25`, `metal` via `.Path { path: "../../metal" }`)
- Obj-C: `clang -O3 -std=c23 -fobjc-arc -Wall -Wextra -framework Metal -framework Foundation`
- Swift: `swiftc -O -framework Metal -framework Foundation`
- Rust: `cargo build --release` (`objc2-metal 0.3.2`, `opt-level = 3`, `lto = true`, `codegen-units = 1`)

## Methodology

- Correctness: `a[i] = float(i) + 1.0`, `b[i] = 0.5`; verifies `out[1023] == 1024.5` and `out[1048575] == 1048576.5`.
- Cold start: `n=25` measured runs after `5` warmups (`--cold`), Peak RSS via `/usr/bin/time -l`.
- Steady-state: triple-buffered `MTL4CommandAllocator`/`MTL4CommandBuffer`, pre-bound `MTL4ArgumentTable`, `2,000`-slot `MTL4CounterHeap`, `tg=64` (`1K`, `1,000` iters) and `tg=256` (`1M`, `500` iters).
- Timed window: starts after `allocator.reset()` + `beginCommandBuffer`, ends after `signalEvent`. Timestamps resolve once per phase after `waitUntilSignaledValue`.
