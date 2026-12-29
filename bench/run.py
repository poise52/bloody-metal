#!/usr/bin/env python3
# Compiles vec_add.metallib, builds release binaries, and runs the 4-language Metal 4 benchmark.
import argparse
import hashlib
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD = ROOT / "build"
DEV_DIR = "/Applications/Xcode.app/Contents/Developer"
DEFAULT_LANGS = ["blood", "objc", "swift", "rust"]
LABELS = {
    "blood": "Blood (`bloody-metal`)",
    "objc": "Obj-C (`-O3`)",
    "swift": "Swift (`-O`)",
    "rust": "Rust (`objc2-metal 0.3.2`)",
}
WARMUPS = 5
COLD_RUNS = 25
BENCH_RUNS = 3


def run_cmd(cmd, cwd=None, env=None, capture=False):
    res = subprocess.run(
        cmd,
        cwd=cwd,
        env=env,
        text=True,
        capture_output=capture,
    )
    if res.returncode != 0:
        if capture:
            if res.stdout:
                sys.stderr.write(res.stdout)
            if res.stderr:
                sys.stderr.write(res.stderr)
        raise RuntimeError(f"command failed ({res.returncode}): {' '.join(map(str, cmd))}")
    return res


def pct(vals, p):
    s = sorted(vals)
    idx = int((len(s) - 1) * p)
    return s[idx]


def compile_metallib():
    BUILD.mkdir(parents=True, exist_ok=True)
    air = BUILD / "vec_add.air"
    lib = BUILD / "vec_add.metallib"
    env = os.environ.copy()
    env["DEVELOPER_DIR"] = DEV_DIR
    run_cmd(["xcrun", "metal", "-c", str(ROOT / "vec_add.metal"), "-o", str(air)], env=env)
    run_cmd(["xcrun", "metallib", str(air), "-o", str(lib)], env=env)
    digest = hashlib.sha256(lib.read_bytes()).hexdigest()
    return lib, lib.stat().st_size, digest


def build_lang(lang):
    if lang == "objc":
        out = BUILD / "bench_objc.bin"
        run_cmd([
            "clang", "-O3", "-std=c23", "-fobjc-arc",
            "-Wall", "-Wextra",
            "-framework", "Metal", "-framework", "Foundation",
            str(ROOT / "objc" / "main.m"), "-o", str(out),
        ])
        return out
    if lang == "swift":
        out = BUILD / "bench_swift.bin"
        run_cmd([
            "swiftc", "-O",
            "-framework", "Metal", "-framework", "Foundation",
            str(ROOT / "swift" / "main.swift"), "-o", str(out),
        ])
        return out
    if lang == "rust":
        run_cmd(["cargo", "build", "--release"], cwd=ROOT / "rust")
        src = ROOT / "rust" / "target" / "release" / "bm_bench_rust"
        out = BUILD / "bench_rust.bin"
        shutil.copy2(src, out)
        return out
    if lang == "blood":
        repo_root = ROOT.parent
        ws = BUILD / "ws"
        if ws.exists():
            shutil.rmtree(ws)
        bm_dir = ws / "bm_bench"
        bm_dir.mkdir(parents=True, exist_ok=True)
        shutil.copytree(repo_root / "metal", ws / "metal")
        shutil.copy2(repo_root / "package.lock", ws / "package.lock")
        shutil.copy2(ROOT / "blood" / "bench.blood", bm_dir / "bench.blood")
        (ws / "workspace.blood").write_text(
            'Workspace {\n    toolchain: "0.0.25"\n    members: ["metal", "bm_bench"]\n}\n'
        )
        (bm_dir / "package.blood").write_text(
            'Package {\n    name: "bm_bench"\n    entry: "bm_bench.main"\n    caps: [.Fs, .Env, .Stdio]\n    deps: [\n        Dep { name: "metal", source: .Path { path: "../metal" }, allow_ffi: true }\n    ]\n}\n'
        )
        out = BUILD / "bench_blood.bin"
        run_cmd(["blood", "build", "bm_bench.main", "-o", str(out)], cwd=ws)
        return out
    raise ValueError(f"unknown language: {lang}")


def stripped_size(binary):
    s = BUILD / (binary.name + ".stripped")
    shutil.copy2(binary, s)
    run_cmd(["strip", str(s)])
    return s.stat().st_size


def measure_rss(cmd):
    res = subprocess.run(["/usr/bin/time", "-l", *cmd], text=True, capture_output=True)
    if res.returncode != 0:
        sys.stderr.write(res.stdout + res.stderr)
        raise RuntimeError(f"time -l failed for {' '.join(cmd)}")
    m = re.search(r"^\s*(\d+)\s+maximum resident set size\b", res.stderr, re.MULTILINE)
    if not m:
        raise RuntimeError(f"could not parse RSS from:\n{res.stderr}")
    return int(m.group(1)), res.stdout.strip()


def measure_cold(binary, metallib):
    cmd = [str(binary), "--cold", str(metallib)]
    for _ in range(WARMUPS):
        run_cmd(cmd)
    samples = []
    for _ in range(COLD_RUNS):
        t0 = time.perf_counter_ns()
        run_cmd(cmd)
        t1 = time.perf_counter_ns()
        samples.append((t1 - t0) / 1e6)
    rss_bytes, _ = measure_rss(cmd)
    return {
        "med_ms": round(statistics.median(samples), 3),
        "p95_ms": round(pct(samples, 0.95), 3),
        "min_ms": round(min(samples), 3),
        "max_ms": round(max(samples), 3),
        "rss_bytes": rss_bytes,
    }


def parse_line(lang, line):
    parts = line.split()
    if len(parts) != 9 or parts[0] != lang:
        raise RuntimeError(f"unexpected {lang} output: {line!r}")
    out1k = float(parts[7])
    out1m = float(parts[8])
    if out1k != 1024.5 or out1m != 1048576.5:
        raise RuntimeError(f"{lang} correctness mismatch: out1k={out1k}, out1m={out1m}")
    return {
        "raw": line,
        "cpu1k_med_us": float(parts[1]),
        "cpu1k_p95_us": float(parts[2]),
        "gpu1k_med_us": float(parts[3]),
        "cpu1m_med_us": float(parts[4]),
        "cpu1m_p95_us": float(parts[5]),
        "gpu1m_med_us": float(parts[6]),
        "out1k": out1k,
        "out1m": out1m,
    }


def env_info():
    def out(cmd):
        return subprocess.check_output(cmd, text=True).strip()

    return {
        "cpu": out(["sysctl", "-n", "machdep.cpu.brand_string"]),
        "macos": out(["sw_vers", "-productVersion"]),
        "build": out(["sw_vers", "-buildVersion"]),
        "blood": out(["blood", "--version"]),
        "clang": out(["clang", "--version"]).splitlines()[0],
        "swift": out(["swiftc", "--version"]).splitlines()[0],
        "rust": out(["rustc", "--version"]),
    }


def format_markdown(results):
    order = [k for k in DEFAULT_LANGS if k in results]
    hdr = "| Metric | " + " | ".join(LABELS[k] for k in order) + " |"
    sep = "| --- | " + " | ".join("---" for _ in order) + " |"
    rows = [
        ("Binary (`strip`)", lambda r: f"`{r['size_stripped_bytes'] / 1024:.1f} KiB`"),
        ("Binary (unstripped)", lambda r: f"`{r['size_unstripped_bytes'] / 1024:.1f} KiB`"),
        (
            "Cold start med (p95, n=25)",
            lambda r: f"`{r['cold']['med_ms']:.2f} ms` (`{r['cold']['p95_ms']:.2f} ms`)",
        ),
        (
            "CPU encode+commit `1K` med (p95)",
            lambda r: f"`{r['bench']['cpu1k_med_us']:.3f} µs` (`{r['bench']['cpu1k_p95_us']:.3f} µs`)",
        ),
        (
            "CPU encode+commit `1M` med (p95)",
            lambda r: f"`{r['bench']['cpu1m_med_us']:.3f} µs` (`{r['bench']['cpu1m_p95_us']:.3f} µs`)",
        ),
        ("GPU elapsed `1K` med (`CounterHeap`)", lambda r: f"`{r['bench']['gpu1k_med_us']:.3f} µs`"),
        ("GPU elapsed `1M` med (`CounterHeap`)", lambda r: f"`{r['bench']['gpu1m_med_us']:.3f} µs`"),
        (
            "Peak RSS (`cold` / `bench`)",
            lambda r: f"`{r['cold']['rss_bytes'] / (1024 ** 2):.2f} / {r['bench_rss_bytes'] / (1024 ** 2):.2f} MiB`",
        ),
    ]
    lines = [hdr, sep]
    for name, fn in rows:
        lines.append(f"| {name} | " + " | ".join(fn(results[k]) for k in order) + " |")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--langs", default=",".join(DEFAULT_LANGS))
    parser.add_argument("--out", default=str(ROOT / "results.json"))
    args = parser.parse_args()

    langs = [x.strip() for x in args.langs.split(",") if x.strip()]
    metallib, lib_size, lib_sha = compile_metallib()
    info = env_info()
    results = {}

    for lang in langs:
        binary = build_lang(lang)
        size_unstripped = binary.stat().st_size
        size_stripped = stripped_size(binary)
        cold = measure_cold(binary, metallib)
        runs = []
        rss_bench = 0
        for r in range(BENCH_RUNS):
            if r == 0:
                rss_bench, line = measure_rss([str(binary), str(metallib)])
            else:
                line = run_cmd([str(binary), str(metallib)], capture=True).stdout.strip()
            runs.append(parse_line(lang, line))
        bench_med = {
            "cpu1k_med_us": round(statistics.median(x["cpu1k_med_us"] for x in runs), 3),
            "cpu1k_p95_us": round(statistics.median(x["cpu1k_p95_us"] for x in runs), 3),
            "gpu1k_med_us": round(statistics.median(x["gpu1k_med_us"] for x in runs), 3),
            "cpu1m_med_us": round(statistics.median(x["cpu1m_med_us"] for x in runs), 3),
            "cpu1m_p95_us": round(statistics.median(x["cpu1m_p95_us"] for x in runs), 3),
            "gpu1m_med_us": round(statistics.median(x["gpu1m_med_us"] for x in runs), 3),
        }
        results[lang] = {
            "size_unstripped_bytes": size_unstripped,
            "size_stripped_bytes": size_stripped,
            "cold": cold,
            "bench_rss_bytes": rss_bench,
            "bench": bench_med,
            "runs": runs,
        }

    payload = {
        "env": info,
        "metallib": {"path": str(metallib), "bytes": lib_size, "sha256": lib_sha},
        "config": {
            "cold_warmups": WARMUPS,
            "cold_runs": COLD_RUNS,
            "bench_runs": BENCH_RUNS,
            "iters_1k": 1000,
            "tg_1k": 64,
            "iters_1m": 500,
            "tg_1m": 256,
            "heap_slots": 2000,
        },
        "results": results,
    }
    Path(args.out).write_text(json.dumps(payload, indent=2) + "\n")

    print(f"metallib: {lib_size} B sha256={lib_sha}")
    print(f"env: {info['cpu']} macOS {info['macos']} ({info['build']})")
    print()
    print(format_markdown(results))
    print()
    for lang in langs:
        for idx, run in enumerate(results[lang]["runs"], 1):
            print(f"run {idx}: {run['raw']}")
    print(f"\njson: {args.out}")


if __name__ == "__main__":
    main()
