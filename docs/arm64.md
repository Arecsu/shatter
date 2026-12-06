# The solvers on ARM64

The fluid and cloth solvers (`solver/`) build and run natively on ARM64 without source changes. Without `__SSE2__`
they compile their scalar paths, which give the same results as the SSE2 paths. The shim and the installer are
still 32-bit Windows only.

## Use

[RunnerRecompiled](https://github.com/prasys/RunnerRecompiled), a static recompilation of Mirror's Edge, runs the
solvers natively on Apple Silicon in its macOS build ([prasys/RunnerRecompiled#2](https://github.com/prasys/RunnerRecompiled/issues/2)). Its port supplies its own hosting layer for the
recompiled PhysX core in place of `PhysXLoader.cpp` and the wrappers; the solver sources are unchanged.

In game on an M1 Max with PhysX effects on (one interactive session each, same levels) [V], with fluids on Shatter in
both runs and cloth on the recompiled PhysX 2.8 core or on Shatter:

| | cloth on the PhysX core | cloth on Shatter |
|---|---|---|
| in-level seconds below 50 fps | 20% | 9% |
| frames over 25 ms per minute | 175 | 41 |
| PhysX core per frame, worst 600-frame average | 16.0 ms | 0.6 ms |

## Same results as x86-64

Checked on an M1 Max with macOS 15.8 and Apple clang 17, using `v1.0.7` (`bd59b4f`) [V]. Each scenario in `scenarios/fluid/`
and `scenarios/cloth/` ran through `run_scenario` built three ways: x86-64 (SSE2, under Rosetta 2), arm64 (scalar), and
arm64 with the SSE2 paths routed through [sse2neon](https://github.com/DLTcollab/sse2neon) `v1.8.0`. All three used
`-O2 -ffp-contract=off`.
The comparison skipped the wall-clock time in each step record and sorted fluid particles by id.

| | scenarios | arm64 = x86-64 | arm64 + sse2neon = x86-64 |
|---|---|---|---|
| fluid | 576 | 576 | 576 |
| cloth | 63 | 62 | 62 |

Six more fluid scenarios (`api_life*`, `api_priority*`, `hfield_*`) were skipped on every build because
`run_scenario` stops at directives it does not handle.

The one difference is `cloth/bend_ortho`. It differs from step 9 on, with a maximum position difference of 1.3 cm over
180 steps, and it is deterministic across runs. The cause is the C library. Only `bendDihedral` (orthogonal bending)
uses `std::acos`, and macOS's `acosf` returns different bits on x86-64 and arm64 for the same inputs (checked over
every float in [-1, 1]). The shipped DLL uses the Windows CRT's `acosf`, so a native Linux or macOS build can differ
there on x86-64 as well.

The cloth cases in `tests/cloth_cases/` were not replayed, because they need the Windows replay build under Wine.

## Building the native tools on ARM64

`tools/run_cloth_ours.sh`, `tools/fluid_probe_check.sh` and `tools/fluid_stat.sh` source `tools/native_flags.sh`, which
adds nothing on x86. On ARM64 it adds two flags:

- `-I solver/arm64`: `<emmintrin.h>` and `<xmmintrin.h>` resolve to the forwarding headers there, which include
  [sse2neon](https://github.com/DLTcollab/sse2neon) (MIT). Run `tools/fetch_sse2neon.sh` once to download the pinned
  `v1.8.0` into `third_party/sse2neon/` (sha256-checked, not committed). Without it, the default build still works,
  because the guarded SSE2 paths are skipped. Any SSE code that is compiled stops with a message naming the script.
- `-ffp-contract=off`: clang contracts `a * b + c` into a fused multiply-add on ARM64 by default. That changes
  rounding, so ARM64 output would no longer be bit-identical to x86-64. Any other ARM64 build should pass it too.

To compile the SSE2 paths through sse2neon instead of the scalar paths, add `OURS_FLAGS=-D__SSE2__`. The results are the
same (table above). On the larger scenarios it was 1 to 6% faster than the scalar build (best of 7 runs each):
`bench_cloth_1681` 85 to 80 ms, `bench_mesh_sph` 390 to 378 ms, `sph_dambreak` 283 to 273 ms. That is close to
run-to-run noise, so the scalar build stays the default. sse2neon is there so that SSE code without an `__SSE2__`
guard still builds on ARM64.
