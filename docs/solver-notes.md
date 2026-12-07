# How Shatter runs the effects

## What runs where

Shatter's loader opens the original PhysX core. On a supported runtime it redirects the scene calls that create `NxFluid` and `NxCloth` objects. If the core version or scene layout doesn't match, it leaves the original simulation in place. Rigid bodies, joints, scene queries and cooking stay with PhysX.

The game supplies the starting positions, shapes, forces and attachments. The fluid solver treats glass shards and debris as particles that collide with the scene. For smoke and steam it also computes interactions between nearby particles. The cloth solver uses the edge order stored in the game's meshes to work out how fabric stretches and bends. It handles wind, attachments and tearing. See the [fluid notes](re-notes-fluid.md) and [cloth notes](re-notes-cloth.md) for the algorithms and comparisons with PhysX.

## Where the speed comes from

The [x87 analysis](https://hothardware.com/articles/NVIDIA-Sheds-Light-On-Lack-Of-PhysX-CPU-Optimizations/) describes the CPU path in PhysX of this era; it isn't an instruction profile of this particular glass break. Shatter doesn't translate old instructions into new ones. It replaces the fluid and cloth simulations. Three implementation choices matter:

**1. Rule out work before doing the math.** [V] For smoke and steam, Shatter uses smoothed particle hydrodynamics (SPH): only particles within a fixed radius contribute to a particle's density and forces. `Fluid::computeSph` groups particles into grid cells and gathers candidates from the particle's own cell and the 26 touching it. Glass and debris don't need that particle-to-particle calculation at all. For cloth hitting scenery, a different index does the pruning: above 16 scene shapes, the cloth solver queries a tree of bounding boxes along each vertex's path. It merges the hits with shapes that always need testing, in shape-index order. See [fluid.cpp](../solver/fluid/fluid.cpp) and [cloth.cpp](../solver/cloth/cloth.cpp).

**2. Do independent calculations together, without changing which result depends on which.** [V] In `sphSplit`, x, y and z coordinates are stored in separate arrays. The SSE2 path loads four candidate x coordinates at once, then four y's and four z's. Packed multiply and add instructions compute four squared distances; a comparison produces a four-bit mask of neighbours inside the radius. The solver still sums each particle's contributions in reference order: rounding means that rearranging floating-point additions can change the answer.

Cloth has a different dependency. Correcting the length of one edge moves its endpoints. If the next edge shares an endpoint, it needs the *new* position, not the old one. `Cloth::solveEdges` batches four edges whose stretch and bend constraints share no vertices. The ends of batches and dihedral bending stay scalar; tearable attachments keep the original traversal because they can free a vertex midway through a pass. Four lanes help where the work is independent; they aren't a blanket 4× multiplier.

**3. Keep the game thread free.** [V] At `simulate`, Shatter reads the scene data it needs from PhysX on the game thread. Background jobs can then advance the effects while the game and original core continue. At `fetchResults`, Shatter waits for unfinished work and returns the results; a game call that needs them sooner can force an earlier wait. Fluids that push back on rigid bodies step synchronously so those impulses reach the core in time. Within a step, large jobs use a worker pool; small ones run inline rather than paying to wake workers. See the [scene hooks](../shim/PhysXLoader.cpp), [hosted fluids](../shim/fluid_ours.cpp) and [hosted cloth](../shim/cloth_ours.cpp).

The single-thread glass benchmark below is a useful sanity check: 4.97 ms on the original CPU path versus 0.45 ms on Shatter. That's a comparison of the **whole implementations**, not a measurement of SIMD alone; the SPH neighbour scan, for example, doesn't even run for glass.

## Frame rate

Shatter advances both effects once per rendered frame. The original CPU simulation applied stiffness, damping and friction per step: taking more steps in the same second made hanging cloth stiffer and stopped sliding debris sooner. Shatter adjusts those values for the length of the step, and uses fewer cloth solver passes per frame at higher rates.

[V] Measurements across step rates from 50 to 300 Hz:

| Measured from 50 to 300 Hz | Original PhysX | Shatter |
|---|---|---|
| Hanging cloth stretch (rigid) | 11% → 0.3% | 7.0–7.7% |
| Soft cloth stretch (stiffness 0.2) | 328% → 12% | 280–298% |
| Debris slide distance on a floor | 0.29 → 0.05 m | 0.23–0.25 m |

### Changing the cap by hand

For a manual installation, edit `Documents/EA Games/Mirror's Edge/TdGame/Config/TdEngine.ini`: under `[Engine.GameEngine]`, set `MaxSmoothedFrameRate` to your target (for example, 144 or 240). Leave `bSmoothFrameRate=TRUE`, since disabling smoothing is reported to cause bugs. After raising the cap, you can enable VSync in the game's graphics options to limit the frame rate to your display's refresh rate; restart the game to apply the setting. If the game resets the file, make it read-only.

For slide steering without the installer, set `slide_steering_fix = on` under `[shatter]` in [shatter.ini](../package/shatter.ini). On steep slopes the player briefly loses contact between frames, and the game only applies steering while in contact. The fix changes that behavior, so it is optional. It has been checked on the GOG 1.0.1.0 executable; the installer disables the option if its binary checks don't match.

## Benchmarks

[V] Time per physics step, measured on a Ryzen 7 3700X with 32-bit builds under Wine. All columns include about 0.4 ms of fixed engine work. The last column compares the original CPU path with the faster of the two Shatter runs. These are timings for individual effects, not whole-game frame rates.

| Effect | Scene | Original PhysX | Shatter, 1 thread | Shatter, 7 threads | Faster |
|---|---|---|---|---|---|
| Glass shards | 1300 particles | 4.97 ms | 0.45 ms | 0.50 ms | **~11x** |
| Debris on level geometry | 2000 particles on a heightfield | 3.37 ms | 0.50 ms | 0.58 ms | **~6.7x** |
| Debris bounce | 576 particles | 1.07 ms | 0.45 ms | 0.43 ms | **~2.5x** |
| Smoke (SPH) | 2744 particles | 4.47 ms | 1.81 ms | 0.73 ms | **~6.1x** |
| Steam (SPH) | 1536 particles | 2.70 ms | 1.00 ms | 0.61 ms | **~4.4x** |
| Heli smoke (game config) | 384 particles | 1.06 ms | 0.44 ms | 0.45 ms | **~2.4x** |
| Cloth | 441 vertices | 0.91 ms | 0.43 ms | 0.44 ms | **~2.1x** |
| Cloth, large | 1681 vertices, 12 colliders | 2.58 ms | 0.48 ms | 0.48 ms | **~5.4x** |
| Cloth, self-collision | 441 vertices folding | 0.93 ms | 0.44 ms | 0.45 ms | **~2.1x** |
| Cloth, tearing | 441 vertices | 0.76 ms | 0.59 ms | 0.58 ms | **~1.3x** |

### The glass break in Escape

[V] The [recording notes](shim-game-run.md#hosted-vs-original-same-spot-2026-10-09-escape_p-logs-20261009-015529-ours--20261009-015649-original) compare two runs at the same spot using the 300-frame window in which the windows broke. The original core averaged **19.5 ms**, with a **94.8 ms** peak. In the early Shatter run, the remaining core work averaged **0.68 ms** and Shatter's fluid work averaged **1.14 ms**. Both ran on the game thread then, so their averages add to **1.82 ms** (about 10.7× faster). Their separate maxima were 2.5 and 10.0 ms; the log doesn't say they occurred on the same frame, so it doesn't establish an exact combined peak.

Those timers cover physics, not rendering or the whole frame. They explain why the glass could cause a hitch, but can't be converted into an uncapped game frame rate.
