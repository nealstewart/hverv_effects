# HvervEffects

**HvervEffects** is a native multi-effect **VST3** plugin (macOS Universal `arm64` + `x86_64`, Windows x64) packaging the 60-effect [Hverv Zoom MS-70CDR+ Faust collection](https://github.com/nealstewart/faust2zd2) into a single flat-vector stompbox plugin, built with [**faust2zd22vst**](https://github.com/nealstewart/faust2zd22vst).

## Download & Install

Grab the latest prebuilt `.vst3.zip` from [**GitHub Releases**](https://github.com/nealstewart/hverv_effects/releases):

- **Windows (x64):** Unzip `HvervEffects.vst3` into `C:\Program Files\Common Files\VST3\`.
- **macOS (Universal — Apple Silicon & Intel, macOS 11+):** Unzip `HvervEffects.vst3` into `~/Library/Audio/Plug-Ins/VST3/`. If Gatekeeper flags the downloaded bundle, run:
  ```bash
  xattr -cr ~/Library/Audio/Plug-Ins/VST3/HvervEffects.vst3
  ```

## Features

- **60 Effects Across 6 Pedal Categories:** `DYNAMICS`, `FILTER`, `MODULATION`, `SFX`, `DELAY`, and `REVERB` — automatically grouped using Zoom's `zd2_id` category table.
- **Live Search & Category Browser:** Click `FIND` or the effect counter (`01 / 60`) to filter live by name, badge, filename, category, or description.
- **DAW-to-Pedal Gain Staging (`IN` / `OUT` + `LINK` + `PEDAL`):** Defaults to `-12 dB` pre-DSP / `+12 dB` post-DSP so hot DAW tracks hit the Faust nonlinear effects at Zoom's `-18 dBFS` pedal bus sweet spot, with live `DSP IN` (`SWEET` / `DRIVE` / `HOT!`) and `OUT` (`CLIP!`) meters.
- **Polyphase Oversampling (`1x / 2x / 4x`):** Built-in polyphase IIR oversampling with automatic PDC latency reporting to the DAW.
- **Flat-Vector Pedal UI:** Compact `580 × 572 px` non-skeuomorphic cobalt-blue enclosure, charcoal controls/pills, mint-green LCD, horizontal radio rows for `[values:...]`, 5-column rotary knob grid with tooltips, and `LATCH` / `UNLATCH` + `ENGAGED` LED footswitch bar for `zd2_footswitch` effects.

## Related Repositories

- **DSP Effects Source:** [nealstewart/faust2zd2](https://github.com/nealstewart/faust2zd2)
- **VST3 Builder CLI:** [nealstewart/faust2zd22vst](https://github.com/nealstewart/faust2zd22vst)
