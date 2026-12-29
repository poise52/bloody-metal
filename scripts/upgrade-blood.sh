#!/usr/bin/env bash
# Safe dry-run/apply helper for checking and upgrading bloody-metal to a new Blood release.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

export PATH="$HOME/.blood/bin:$PATH"
command -v blood >/dev/null 2>&1 || { echo "error: blood not found on PATH" >&2; exit 1; }

CUR_VER="$(sed -n 's/.*toolchain:[[:space:]]*"\([^"]*\)".*/\1/p' workspace.blood | head -n 1)"
if [[ -z "$CUR_VER" ]]; then
  echo "error: could not read toolchain pin from workspace.blood" >&2
  exit 1
fi

if [[ "${1:-}" == "" || "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<EOF
usage:
  ./scripts/upgrade-blood.sh --check
  ./scripts/upgrade-blood.sh <VERSION>           (dry-run preview; no edits)
  ./scripts/upgrade-blood.sh <VERSION> --apply   (requires clean git tree)

current pin in workspace.blood: ${CUR_VER}
EOF
  exit 0
fi

if [[ "${1}" == "--check" ]]; then
  echo "Pinned in workspace.blood: ${CUR_VER}"
  echo "Installed toolchains:"
  blood toolchain list
  echo
  echo "Checking for newer Blood release:"
  set +e
  blood update --check
  rc=$?
  set -e
  if [[ $rc -eq 0 ]]; then
    echo "Status: up to date."
  elif [[ $rc -eq 1 ]]; then
    echo "Status: update available. Run: blood update && ./scripts/upgrade-blood.sh <NEW_VER>"
  else
    echo "Status: update check failed (exit ${rc})." >&2
    exit "$rc"
  fi
  exit 0
fi

TARGET_VER="$1"
MODE="${2:-dry-run}"

if [[ ! "$TARGET_VER" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: VERSION must match X.Y.Z (got: ${TARGET_VER})" >&2
  exit 1
fi

if [[ "$MODE" != "dry-run" && "$MODE" != "--apply" ]]; then
  echo "error: unknown flag '${MODE}' (expected --apply or omit for dry-run)" >&2
  exit 1
fi

if ! blood toolchain list | grep -qE "(^|[[:space:]])${TARGET_VER}([[:space:]]|\$)"; then
  echo "Installing Blood ${TARGET_VER}..."
  blood toolchain install "$TARGET_VER"
fi

MIG_DIR="$HOME/.blood/toolchains/v${TARGET_VER}/share/migrations"
echo "=== Target Blood ${TARGET_VER} (from ${CUR_VER}) ==="
if [[ -f "$MIG_DIR/api-diff.txt" ]]; then
  echo "API diff summary ($MIG_DIR/api-diff.txt):"
  head -n 20 "$MIG_DIR/api-diff.txt"
fi
if [[ -f "$MIG_DIR/UPGRADE.md" ]]; then
  echo "Upgrade notes: $MIG_DIR/UPGRADE.md"
fi
echo

if [[ "$MODE" == "dry-run" ]]; then
  echo "=== [dry-run] blood pkg update --dry-run ==="
  BLOOD_TOOLCHAIN="$TARGET_VER" blood pkg update --dry-run || true
  echo
  echo "=== [dry-run] blood rewrite --to ${TARGET_VER} --from ${CUR_VER} ==="
  BLOOD_TOOLCHAIN="$TARGET_VER" blood rewrite --to "$TARGET_VER" --from "$CUR_VER" || true
  echo
  echo "=== [dry-run] blood check --all-errors ==="
  BLOOD_TOOLCHAIN="$TARGET_VER" blood check --all-errors || true
  echo
  echo "=== [dry-run] blood lint --fix --dry-run ==="
  BLOOD_TOOLCHAIN="$TARGET_VER" blood lint --fix --dry-run || true
  echo
  echo "Next steps to apply:"
  echo "  git checkout -b chore/blood-${TARGET_VER}"
  echo "  ./scripts/upgrade-blood.sh ${TARGET_VER} --apply"
  exit 0
fi

if [[ -n "$(git status --porcelain)" ]]; then
  echo "error: git working tree is dirty; commit or stash before --apply" >&2
  exit 1
fi

echo "=== Applying upgrade ${CUR_VER} -> ${TARGET_VER} ==="
BLOOD_TOOLCHAIN="$TARGET_VER" blood pkg update
BLOOD_TOOLCHAIN="$TARGET_VER" blood rewrite --to "$TARGET_VER" --from "$CUR_VER" --apply --allow-dirty
BLOOD_TOOLCHAIN="$TARGET_VER" blood pkg lock
BLOOD_TOOLCHAIN="$TARGET_VER" blood pkg fetch
BLOOD_TOOLCHAIN="$TARGET_VER" blood lint --fix || true

sed -i '' "s/BLOOD_VERSION: \"${CUR_VER}\"/BLOOD_VERSION: \"${TARGET_VER}\"/" .github/workflows/ci.yml

echo "=== Verifying Obj-C shims ==="
clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra -Imetal/native metal/native/*.m
clang -fsyntax-only -std=c23 -fobjc-arc -O3 -Wall -Wextra -Imetal_window/native metal_window/native/*.m

echo "=== Verifying Blood check, lint, tests, and examples ==="
BLOOD_TOOLCHAIN="$TARGET_VER" blood check --all-errors
BLOOD_TOOLCHAIN="$TARGET_VER" blood lint
BLOOD_TOOLCHAIN="$TARGET_VER" blood test
mkdir -p build
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_compute.main -o build/compute
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_triangle.main -o build/triangle
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_textured_cube.main -o build/textured_cube
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_sdf_cards.main -o build/sdf_cards
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_shader_playground.main -o build/shader_playground
BLOOD_TOOLCHAIN="$TARGET_VER" blood build example_mesh_or_rt.main -o build/mesh_or_rt

echo
echo "Upgrade verified. Review 'git diff', update docs/upgrading.md compatibility table, commit, and tag a new release for Blood ${TARGET_VER}."
