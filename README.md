# HvervEffects

Canonical repository for the 60-effect **Hverv** Faust DSP collection — targeting both **Zoom MS-70CDR+ / MS Plus hardware pedals** (`.ZD2` + browser WebAssembly Studio) and **native desktop DAWs** (`HvervEffects.vst3` for macOS Universal & Windows x64).

See [`effects.md`](effects.md) for the full effect catalog.

## Download & Install `HvervEffects.vst3`

Grab the latest prebuilt `.vst3.zip` from [**GitHub Releases**](https://github.com/nealstewart/hverv_effects/releases):

- **Windows (x64):** Unzip `HvervEffects.vst3` into `C:\Program Files\Common Files\VST3\`.
- **macOS (Universal — Apple Silicon & Intel, macOS 11+):** Unzip `HvervEffects.vst3` into `~/Library/Audio/Plug-Ins/VST3/`. If Gatekeeper flags the downloaded bundle, run:
  ```bash
  xattr -cr ~/Library/Audio/Plug-Ins/VST3/HvervEffects.vst3
  ```

## Plugin Features

- **60 Effects Across 6 Pedal Categories:** `DYNAMICS`, `FILTER`, `MODULATION`, `SFX`, `DELAY`, and `REVERB` — automatically grouped using Zoom's `zd2_id` category table.
- **Live Search & Category Browser:** Click `FIND` or the effect counter (`01 / 60`) to filter live by name, badge, filename, category, or description.
- **DAW-to-Pedal Gain Staging (`IN` / `OUT` + `LINK` + `PEDAL`):** Defaults to `-12 dB` pre-DSP / `+12 dB` post-DSP so hot DAW tracks hit nonlinear effects at Zoom's `-18 dBFS` pedal bus sweet spot, with live `DSP IN` (`SWEET` / `DRIVE` / `HOT!`) and `OUT` (`CLIP!`) meters.
- **Polyphase Oversampling (`1x / 2x / 4x`):** Built-in polyphase IIR oversampling with automatic PDC latency reporting to the DAW.
- **Flat-Vector Pedal UI:** Compact `580 × 572 px` non-skeuomorphic cobalt-blue enclosure, charcoal controls/pills, mint-green LCD, horizontal radio rows for `[values:...]`, 5-column rotary knob grid with tooltips, and `LATCH` / `UNLATCH` + `ENGAGED` LED footswitch bar for `zd2_footswitch` effects.

## Tooling Consumed by This Repository

`hverv_effects` owns the canonical `.dsp`, `helpers.*`, `icon.py`, and `burrow.lib` sources and consumes two independent toolchains:

- **[`nealstewart/faust2zd2`](https://github.com/nealstewart/faust2zd2):** Shared `pedal.lib` SDK, Zoom MS Plus C674x `.ZD2` compiler, and WebAssembly Auditioner / Studio engine.
- **[`nealstewart/faust2zd22vst`](https://github.com/nealstewart/faust2zd22vst):** Standalone `faust2zd22vst3` CLI that compiles all 60 effects into `HvervEffects.vst3`.

### Local Builds

```bash
# Build HvervEffects.vst3 locally (from sibling faust2zd22vst + faust2zd2 checkouts):
python -m faust2zd22vst3 ./effects ./out \
  -I ../zoom-faust-fx/faust2zd2/lib \
  --name "HvervEffects" --manufacturer "Hverv"

# Run faust2zd2 Studio / Web Auditioner against this repo's effects:
FAUST2ZD2_EFFECTS_DIR=./effects python -m faust2zd2.cli web studio
```
