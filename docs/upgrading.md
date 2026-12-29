# Upgrading Blood & Metal SDKs

This runbook protects `bloody-metal` against breaking changes in pre-1.0 Blood releases and tracks additive updates in Apple Metal SDKs.

## Compatibility Table

| `bloody-metal` tag | Blood toolchain | macOS / Metal |
| --- | --- | --- |
| `v1.0.0` | `0.0.25` | macOS `26.0+` Apple Silicon (`MTL4*`) |
| `main` (`622ec69`) | `0.0.25` | macOS `26.0+` Apple Silicon (`MTL4*`, Waves 1–3) |
| `main` (current) | `0.0.26` | macOS `26.0+` Apple Silicon (`MTL4*`, Waves 1–3) |

> **Why tags matter:** `toolchain: "X.Y.Z"` in `workspace.blood` only controls local builds inside this repo. When a downstream project adds `bloody-metal` via `.Git`, Blood compiles `metal/` with **the consumer's** compiler version. Tag each Blood migration separately so older projects stay pinned to a working tag.

## Why Blood Breaks (and Metal Usually Doesn't)

- **Blood (`< 1.0`):** early pre-alpha with no backward-compatibility guarantee — similar to Zig `0.15 -> 0.16 -> 0.17`. Patches can be clean (`0.0.24 -> 0.0.25` had `0 removed, 0 changed, 0 added` in `api-diff.txt`), while minor bumps may rename syntax or stdlib items.
- **C/Obj-C shim isolation:** ~42% of `metal/` (`metal/native/*.{h,m}`) is pure C/Objective-C ARC and is immune to Blood syntax changes.
- **Apple Metal (`MTL4*`):** strictly additive across macOS minor/major releases. Between macOS `26.0` and `27.0`, `0` `MTL4*` APIs were removed, `1` enum constant (`MTL4CommandQueueErrorDeviceRemoved`) was marked deprecated, and `4` optional properties were added behind `API_AVAILABLE(macos(27.0), ios(27.0))`.

## Built-In Blood Tools That Do the Heavy Lifting

| Tool | What it does |
| --- | --- |
| `blood update --check` | Checks for newer releases (exits `0` current, `1` update available, `2` error) |
| `~/.blood/toolchains/v<ver>/share/migrations/UPGRADE.md` | Exact release breaking changes & migration instructions |
| `~/.blood/toolchains/v<ver>/share/migrations/api-diff.txt` | Machine-generated diff of removed/changed/added stdlib APIs |
| `blood rewrite --to <ver> --from <old>` | Previews official syntax/API migrations (`--apply` writes, updates `toolchain` pin) |
| `blood lint --fix --dry-run` | Previews auto-fixable lint findings |
| `blood check --all-errors` | Reports every compiler error in one pass instead of stopping early |

## Upgrading Blood (Step-by-Step)

1. **Check for a new release:**
   ```sh
   ./scripts/upgrade-blood.sh --check
   ```
2. **Preview impact without editing any files:**
   ```sh
   ./scripts/upgrade-blood.sh 0.0.26
   ```
   This installs the target toolchain if missing, prints `api-diff.txt`, and runs `blood pkg update --dry-run`, `blood rewrite --to ...`, `blood check --all-errors`, and `blood lint --fix --dry-run` under `BLOOD_TOOLCHAIN=0.0.26`.
3. **Create a branch and apply:**
   ```sh
   git checkout -b chore/blood-0.0.26
   ./scripts/upgrade-blood.sh 0.0.26 --apply
   ```
   The script refuses a dirty working tree, runs `pkg update`, `rewrite --apply`, `pkg lock`, `pkg fetch`, `lint --fix`, updates `BLOOD_VERSION` in `.github/workflows/ci.yml`, syntax-checks both Objective-C shims at `-O3`, runs `blood check --all-errors && blood lint && blood test`, and rebuilds all 6 examples.
4. **Finish and protect older users:**
   - Review `git diff` and fix any manual compiler findings (note: `metal/ffi.blood` and `metal/v4_ffi.blood` are thin C-ABI declarations, and `metal/metal.blood` / `metal/v4.blood` hold linear handles).
   - Also check `bench/blood/` if running `python3 bench/run.py`.
   - Update the Compatibility Table above and tag a new release for the new Blood version.

## Checking a New macOS / Xcode / Metal SDK

Metal updates rarely break existing code — check these when upgrading Xcode/macOS:

1. Diff `MTL4*.h` and `MTLTensor.h` under `/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/System/Library/Frameworks/Metal.framework/Headers/`.
2. Re-check `MTL4MachineLearningPipelineState` (MSL support) and `iPhoneSimulator.sdk` (`MTL4*` headers).
3. Verify Objective-C shims across device SDKs (`macosx`, `iphoneos`, `appletvos`, `xros`) with `clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra`.
4. Verify AOT `.metallib` loading via `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun metal` + `Compiler.new_library_data`.
5. Run `blood test` and rebuild all examples on Apple Silicon hardware.
