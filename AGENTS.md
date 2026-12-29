# Agent Instructions for `bloody-metal`

## Architecture & Scope
- `metal/`: strictly headless Metal 4 bindings (no `AppKit`, no `main()`). Flat C ABI ARC Objective-C shims under `metal/native/*.{h,m}`, Blood wrappers under `metal/*.blood`.
- `metal_window/`: optional macOS `AppKit` + `CAMetalLayer` + `CAMetalDisplayLink` host.
- `examples/`: separate workspace members under `examples/*`.
- `bench/`: standalone 4-language benchmark (`Blood` vs `Obj-C` vs `Swift` vs `Rust objc2-metal`); kept **outside** `workspace.blood`.
- Launch site lives on the orphan **`gh-pages`** branch (`https://amaecp.xyz/bloody-metal/`); never commit `site/` or large MP4s to `main`.

## Code Style & Blood `0.0.25` Rules
- Comments: **1–3 line `//` header comment at top of each file only**. No inline comments, no bloated doc blocks.
- Library files declare `namespace metal` or `namespace metal_window`. Explicit `pub` / `priv`, no trailing `;`, no `let mut`, mutability before param name (`@ptr mut out: [u8]`), no `catch { _ => ... }`.
- All GPU handles are `linear struct` consumed via destructuring (`let Type { raw } = move x`) with `defer` / `errdefer` on every exit path.
- Keep hot-path shims free of redundant `objc_retain`/`objc_release`, `@autoreleasepool`, and per-call `@available(macOS 26.0, *)`. Guard Metal 4 constructors with `@available(macOS 26.0, *)`. Never pass `-mmacosx-version-min=26.0` in `c_flags`.
- Use `@derive(abi.Metal)` for shared CPU/GPU structs and `@budget(max_heap_allocs: 0)` for zero-alloc loop tests.
- Commits: Conventional Commits on `main`, imperative lowercase, ≤72 chars, no trailing period, no AI attribution / `Co-authored-by`.

## Verification Gate
```sh
export PATH="$HOME/.blood/bin:$PATH"
clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra -Imetal/native metal/native/*.m
clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra -Imetal_window/native metal_window/native/*.m
blood check && blood lint && blood test
```

## Upgrading Blood or Metal
Follow `docs/upgrading.md` and use `./scripts/upgrade-blood.sh` (`--check`, `<VER>` dry-run, `<VER> --apply` on a clean branch). Always read `~/.blood/toolchains/v<VER>/share/migrations/{UPGRADE.md,api-diff.txt}` before migrating.
