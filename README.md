# HvervEffects

`HvervEffects` is the canonical source repository for the 60 Hverv Faust DSP effects. It builds two targets:
- Native VST3 plugins for macOS (Universal `arm64` + `x86_64`) and Windows (`x64`).
- Zoom MS Plus pedal modules (`.ZD2`) and a browser WebAssembly Studio.

Read [`effects.md`](effects.md) for the complete effect list.

---

## Install the VST3 Plugin

1. Download the latest `.vst3.zip` archive from [**GitHub Releases**](https://github.com/nealstewart/hverv_effects/releases).
2. Extract `HvervEffects.vst3` to your VST3 folder:
   - **Windows (x64):** `C:\Program Files\Common Files\VST3\`
   - **macOS (Universal, macOS 11+):** `~/Library/Audio/Plug-Ins/VST3/`
3. On macOS, if Gatekeeper blocks the downloaded bundle, run:
   ```bash
   xattr -cr ~/Library/Audio/Plug-Ins/VST3/HvervEffects.vst3
   ```
4. Rescan VST3 plugins in your DAW. Select **VST3 → Hverv → HvervEffects**.

---

## Plugin Features

- **60 effects in 6 categories:** `DYNAMICS`, `FILTER`, `MODULATION`, `SFX`, `DELAY`, and `REVERB`. The plugin reads each category from `zd2_id`.
- **Search and category browser:** Click `FIND` or the `01 / 60` counter to filter by name, badge, filename, category, or description.
- **Gain strip:** Set `IN` and `OUT` sliders (`-24 dB` to `+24 dB`) to match DAW track levels to the `-18 dBFS` Zoom pedal bus.
  - `PEDAL` (default: ON) sets `IN` to `-12 dB` and `OUT` to `+12 dB`.
  - `LINK` (default: ON) moves `IN` and `OUT` in opposite directions to keep loudness constant.
  - The `DSP IN` meter shows `SWEET` (`-24` to `-12 dBFS`), `DRIVE` (`-12` to `-3 dBFS`), and `HOT!` (`> -3 dBFS`).
  - The `OUT` meter shows `CLIP!` above `0 dBFS`.
- **Oversampling:** Select `1x`, `2x`, or `4x` polyphase oversampling. The plugin reports latency to the DAW for PDC.
- **Footswitch bar:** Effects with `zd2_footswitch` include a `LATCH` / `UNLATCH` switch and an `ENGAGED` status LED.

---

## External Toolchains

This repository stores only effect sources (`effects/<slug>/*.dsp`, `helpers.*`, `icon.py`, `hverv.lib`, `burrow.lib`). It uses two external tools:

- **[`nealstewart/faust2zd2`](https://github.com/nealstewart/faust2zd2):** Provides `pedal.lib`, the Zoom `.ZD2` compiler, and the WebAssembly Studio engine.
- **[`nealstewart/faust2zd22vst`](https://github.com/nealstewart/faust2zd22vst):** Provides the `faust2zd22vst3` CLI that compiles all 60 effects into `HvervEffects.vst3`.

---

## Build Locally

[`pyproject.toml`](pyproject.toml) defines the Pixi environment and all build tasks. GitHub Actions runs these same tasks.

1. Install [Pixi](https://pixi.sh) and [Faust](https://faust.grame.fr).
2. Install the project environment (this installs `faust2zd2` and all its dependencies automatically):
   ```bash
   pixi install
   ```
3. Run the task you need:
   ```bash
   # Build one Zoom .ZD2 effect and upload it to a connected pedal
   # (Hardware .ZD2 builds require ZOOM_TI_CGT and STOMPHACKS_DIR)
   pixi run build-zd2 90ssamp
   pixi run install-pedal 90ssamp

   # Back up the connected pedal or run the offline installer self-test
   pixi run backup-pedal
   pixi run selftest-pedal

   # Verify native audio, aliasing, calibration, benchmarks, or built .ZD2 files
   pixi run check-audio 90ssamp amnesiadly
   pixi run check-aliasing 90ssamp
   pixi run check-calibrate --guitar 90ssamp
   pixi run check-benchmark 90ssamp
   pixi run check-zd2 90ssamp

   # Start the faust2zd2 WebAssembly Studio for ./effects
   pixi run studio

   # Build HvervEffects.vst3 locally (requires a local faust2zd22vst checkout)
   pixi run build-vst3
   pixi run install-vst3

   # Build the GitHub Pages WebAssembly site into ./_site
   pixi run build-pages
   ```
