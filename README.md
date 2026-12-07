# Shatter

A modern GPU-agnostic, CPU optimized replacement for the PhysX effects in **Mirror's Edge** (2009): glass shards, debris, smoke, steam and
cloth.

Mirror's Edge was built for GPU PhysX, which only ran on NVIDIA cards. Everyone else got the CPU fallback, a single-threaded path using x87 math ([RealWorldTech analysis via HotHardware][kanter]), so the enhanced effects stutter badly, especially when glass breaks. NVIDIA dropped 32-bit GPU PhysX support on RTX 50-series cards, but driver 591.44 restored it through per-game profiles for nine titles, including Mirror's Edge ([PCWorld][restore]). It remains NVIDIA-only, and future driver support is not guaranteed.

Shatter replaces those effects with an optimized, multithreaded CPU implementation that works with GPUs from any vendor. Its optimizations target x86 CPUs. The fluid and cloth solvers also build natively on [ARM64](docs/arm64.md) for projects like [macMirror](https://github.com/captain-courageous/macMirror), a native Apple Silicon port of Mirror's Edge.

<p align="center">
  <img src="assets/shatter-demo.avif" alt="Shatter gameplay demonstration" width="100%">
</p>

## Install

### The easy way (recommended)

1. Download [`ShatterSetup-1.0.7.exe`](https://github.com/Arecsu/shatter/releases/download/v1.0.7/ShatterSetup-1.0.7.exe) from the [latest release](https://github.com/Arecsu/shatter/releases/latest).
2. Run it and follow the instructions.
3. Optionally, after installation, use **Game settings** to raise the 62 fps cap, skip the intro movie or enable the slide-steering fix.
4. Make sure PhysX is turned on in the game's graphics options.

That's it. There is no special switch for AMD, Intel, Nvidia, etc. They all will use this new improved and optimized CPU paths automatically.

On Linux with Wine/Proton, run the installer in the same prefix as the game so it finds the correct `Documents` directory when changing game settings.

---

### The hard way

1. Download [`Shatter-1.0.7.zip`](https://github.com/Arecsu/shatter/releases/download/v1.0.7/Shatter-1.0.7.zip) from the [latest release](https://github.com/Arecsu/shatter/releases/latest) and extract it.
2. Open the game's `Binaries/` folder (where `MirrorsEdge.exe` is).
3. Rename the original `PhysXLoader.dll` to `PhysXLoader.dll.original`. EA app version: there is none here, skip this step.
4. Copy Shatter's `PhysXLoader.dll` into `Binaries/`.
5. Turn PhysX on in the game's graphics options.

That's all. Shatter finds the PhysX runtime the same way the original loader does, keeps rigid-body physics on it,
and runs the fluids and cloth on the CPU, with or without an NVIDIA card and PhysX driver. The installer
(`ShatterSetup.exe`) does the same steps for you, with a backup.

Settings are optional: a `shatter.ini` next to the DLL can disable Shatter's fluids or cloth (to compare with the original PhysX), set the number of threads or enable a debug log. See `package/shatter.ini` for the keys. Environment variables
(`PXSHIM_*`) override the ini, for developers.

To uninstall, rename `PhysXLoader.dll.original` back to `PhysXLoader.dll`, or repair the game in Steam, GOG or the EA
app. EA app version: just delete Shatter's `PhysXLoader.dll`.

### Features

- Works with GPUs from any vendor, without GPU PhysX support.
- Faster than the original CPU fallback, using SIMD and multithreaded simulation.
- Cloth updates every rendered frame, instead of the stock GPU path's [50 Hz rate][cloth-rate].
- Per-frame fluid updates, including during reaction-time slow motion.
- Consistent cloth stiffness, damping and surface friction across frame rates.
- Improved cloth self-contact, untangling and mesh collisions; debris no longer hovers above meshes.
- Optional fix for slide steering at high frame rates.

### High frame rates

Mirror's Edge defaults to 62 fps. To raise the cap, open **Game settings** in ShatterSetup and pick your frame rate. Cloth and debris follow it automatically. There's no separate PhysX setting to tune.

If you can barely steer on the rooftop slide in chapter 1, try **Fix slide steering above 62 fps** in the same menu. It's off by default because it changes how Faith moves. The fix has been tested on GOG 1.0.1.0; if your game build doesn't match, Shatter leaves it alone.

[Changing the cap without the installer](docs/solver-notes.md#changing-the-cap-by-hand)

<p align="center">
  <img src="assets/the-way.webp" alt="The Way It's Meant To Be Played" width="49%">
  <img src="assets/the-way-arm.webp" alt="ARM emblem badge" width="49%">
</p>

## How it works

The old PhysX CPU code relied on [x87][kanter], a set of instructions that does arithmetic on one pair of numbers at a time. Think about smoke: for each particle, the game needs to know which other particles are close enough to affect it. That's the same distance calculation over and over.

Shatter groups the smoke particles by where they are, so it can skip distant ones entirely. For the ones nearby, it uses **SIMD** (one instruction, multiple pieces of data): on x86, a single CPU core can check four distances side by side. It uses the same idea for cloth, working on four edges of a banner at once as long as moving one won't pull on another.

That's why Shatter is faster even on **one thread**. When there's enough work, it also splits the job across cores and lets the game build the rest of the frame while the effects catch up. [How that works in the code →](docs/solver-notes.md#where-the-speed-comes-from)

Shatter also fixes high frame rates. A banner shouldn't get stiffer just because your frame rate went up. The original GPU cloth updated [50 times a second][cloth-rate]; on the CPU, cloth got stiffer and debris stopped sliding sooner as the frame rate rose. Shatter updates both every frame, but works out how much the cloth should stretch and how much friction should slow a shard [based on the time that actually passed](docs/solver-notes.md#frame-rate). That keeps them behaving consistently as the frame rate rises or falls. We also fixed the little gap that made debris look like it was hovering above the floor.

### What it does not replace

Props and ragdolls still use the game's own physics. They already ran well on the CPU, and changing how a crate blocks your path or how a body falls wouldn't help with the stutter from a broken window.

## Performance

When the windows break in *Escape*, the original CPU physics took **19.5 ms per frame on average** and **94.8 ms at worst**. For perspective, at 60 fps the *entire frame* has to fit into 16.7 ms. In [two runs at the same spot](docs/solver-notes.md#the-glass-break-in-escape), even an early version of Shatter brought the average physics time down to **1.82 ms**. That's about a tenth of the time for the same scene.

In my own playthrough, I've seen scenes go from **around 15 fps to over 190 fps**. That's what I saw in game, not a benchmark or a frame rate to expect everywhere.

Here's how long three effects took to simulate on a Ryzen 7 3700X. Lower is better. These numbers are recovered out of some of the test benches to keep track on the accuracy compared to PhysX. Performance is actually greater in the game (but I forgot to record it properly lol)

| Effect       | Original PhysX (CPU) | Shatter (7 threads) |
| ------------ | -------------------: | ------------------: |
| Glass shards |              4.97 ms |             0.50 ms |
| Smoke        |              4.47 ms |             0.73 ms |
| Large cloth  |              2.58 ms |             0.48 ms |

[Full benchmarks and test setup](docs/solver-notes.md#benchmarks)

## Development

The DLL and installer are 32-bit (i686), MSVC ABI, built with clang-cl, lld-link and xwin. You don't need NVIDIA's SDK headers or DLLs to build Shatter. You only need them for tests that compare Shatter with the original PhysX.

Cloth regression cases in `tests/cloth_cases/` are stored with Git LFS (`git lfs install` before cloning, or `git lfs pull`). See [CONTRIBUTING.md](CONTRIBUTING.md) for prerequisites, builds and tests, [docs/README.md](docs/README.md) for research notes, and [docs/release.md](docs/release.md) for publication checks.

## License

MIT (see [LICENSE](LICENSE)). Release packages contain Shatter's implementation, not NVIDIA/EA binaries, SDK headers or game assets. Shatter loads the PhysX runtime already installed with the game. Shatter is not affiliated with NVIDIA or EA; PhysX and Mirror's Edge are trademarks of their owners.

[kanter]: https://hothardware.com/articles/NVIDIA-Sheds-Light-On-Lack-Of-PhysX-CPU-Optimizations/
[restore]: https://www.pcworld.com/article/3002325/surprise-nvidia-brings-physx-back-to-geforce-rtx-50-gpus-kind-of.html
[cloth-rate]: https://www.youtube.com/watch?v=aTLTju_t_sM
