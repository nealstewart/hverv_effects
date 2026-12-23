// effects/dreamvb/dreamvb.dsp
//
// Alesis MidiVerb II (1987) 15 kHz / 16-Bit Keith Barr Multi-FX & Reverb ("DREAM VERB")
// implemented in FAUST
//
// Hardware-Referenced Alesis MidiVerb II Specifications:
//   - 16-bit linear PCM Keith Barr ASIC, 15 kHz audio bandwidth
//   - Four Iconic MidiVerb II Preset Banks:
//       - HALL  : Banks 1..2 (Presets 01..29) â€” dense, slightly metallic Keith Barr hall/plate
//       - BLOOM : Bank 4 (Presets #45 Bloom 1 [8s] & #49 Bloom 2 [7s]) â€” rising multi-tap
//                 reverse-envelope swell blooming into a long, highly diffuse wash
//       - GATE  : Bank 3 (Presets 30..39) â€” snappy, metallic 80s gated reverb for 808s & stabs
//       - CHOR  : Bank 6 (Presets 60..69) â€” Light/Medium/Deep/Fast 16-bit metallic stereo
//                 chorus feeding a short ambient tail (`Mod` sweeps Light -> Deep -> Fast)
//
// DSP Architecture (Stereo-In -> Wide Stereo-Out, Compact External SDRAM Buffers):
//   - 95 Hz wet HPF + 15 kHz-to-dark 2-stage LPF + 16-bit fixed-point accumulator (`pd_sat16`)
//   - Shared 4096-sample SDRAM pre-delay & 4-tap early/bloom/gate cluster per channel
//   - 4 Schroeder allpass diffusers + modulated cross-coupled stereo Keith Barr feedback tank
//
// Credits & Thanks: Keith Barr (Alesis MidiVerb II DSP architecture & reverb algorithms).

declare name "DreamVerb";
declare zd2_filename "HVDRMVRB";
declare zd2_id "0900a0c0";
declare author "hverv";
declare version "1.00";
declare zd2_display "DREAM VERB";
declare zd2_badge "DV";
declare description "Alesis MidiVerb II 15 kHz 16-bit reverb & multi-FX (HALL, BLOOM #45/#49, GATE, CHOR).";
declare credits "Keith Barr (Alesis MidiVerb II DSP architecture & reverb algorithms)";
declare zd2_dspload "41";
declare zd2_footswitch "true";

import("stdfaust.lib");
import("pedal.lib");
import("hverv.lib");

// ---- 7 Knobs + Trailing Footswitch Toggle (2 Pages of 4 on Zoom MS-70CDR+) ----
mode_sel = hslider("Mode[1][values:HALL|BLOOM|GATE|CHOR][tooltip:MidiVerb II bank (HALL = #01-29, BLOOM = #45/#49 swell, GATE = #30-39 gated, CHOR = #60-69 chorus).]", 0, 0, 3, 1);
decay_knob = hslider("Decay[2][tooltip:Tail length (50..85 = 2..8s Hall/Bloom sweet spot; 20..80 = snappy 80s Gate; tail in CHOR).]", 68, 0, 100, 1)*0.01:si.smoo;
pred_ms = hslider("PreDly[3][unit:ms][tooltip:Pre-delay before the MidiVerb II engine (0..90 ms; 10..40 ms preserves synth/808 attack).]", 18, 0, 90, 1):si.smoo;
mod_raw = hslider("Mod[4][tooltip:Tank shimmer depth in HALL/BLOOM/GATE; sweeps Bank 6 Light (20) -> Deep (70) -> Fast (100) in CHOR.]", 35, 0, 100, 1)*0.01;
mod_knob = mod_raw:si.smoo;
tone_raw = hslider("Tone[5][tooltip:Keith Barr bandwidth & damping (0 = crisp 15 kHz metallic, 45 = classic MV2, 100 = dark 4.2 kHz underwater).]", 45, 0, 100, 1)*0.01;
mix_knob = hslider("Mix[6][tooltip:Dry/Wet blend (0 = dry, 45 = balanced wash, 65 = shoegaze Bloom, 100 = 100% wet).]", 45, 0, 100, 1);
level_knob = hslider("Level[7][curve:stock_vol][tooltip:Master output level (80 is unity).]", 80, 0, 100, 1):si.smoo;

// ---- 1. Mode Parameter Tables (Hoisted to Block-Rate) ----
sel4(m, v0, v1, v2, v3) = ba.if(m<0.5,
    v0,
    ba.if(m<1.5,
        v1,
        ba.if(m<2.5, v2, v3)));

// Early-reflection / Bloom (#45/#49 rising) / Gate (#30-39 dense flat) tap weights
er_w1 = sel4(mode_sel, 0.42, 0.14, 0.65, 0.00);
er_w2 = sel4(mode_sel, 0.30, 0.34, 0.72, 0.00);
er_w3 = sel4(mode_sel, 0.20, 0.60, 0.76, 0.00);
er_w4 = sel4(mode_sel, 0.12, 0.92, 0.64, 0.00);
er_out_g = sel4(mode_sel, 0.24, 0.60, 0.86, 0.00);
tank_in_g = sel4(mode_sel, 0.80, 0.70, 0.46, 0.48);
chor_mix = sel4(mode_sel, 0.00, 0.00, 0.00, 1.00);

// Per-mode perceptual decay curves (50..85 spans 2..8s Bloom/Hall sweet spot cleanly)
d_inv = 1.0-decay_knob;
d_curve = 1.0-d_inv*d_inv;
fb_hall = 0.44+0.51*d_curve;
fb_bloom = 0.50+0.46*d_curve;
fb_gate = 0.16+0.28*decay_knob;
fb_chor = 0.24+0.44*d_curve;
tank_fb = min(0.96, sel4(mode_sel, fb_hall, fb_bloom, fb_gate, fb_chor));

// Tank comb prime delay lengths (44.1 kHz samples, within 4096 SDRAM ring)
dC1L = sel4(mode_sel, 1597.0, 1877.0, 733.0, 1187.0);
dC1R = sel4(mode_sel, 1663.0, 1949.0, 787.0, 1237.0);
dC2L = sel4(mode_sel, 2141.0, 2539.0, 1031.0, 1613.0);
dC2R = sel4(mode_sel, 2221.0, 2633.0, 1093.0, 1693.0);

// ---- 2. Sweet-Spot Block-Rate Damping, Modulation & Mix Coefficients ----
// 15 kHz MidiVerb II bandwidth LPF: 0 -> 0.86 (~15 kHz), 45 -> 0.62 (classic MV2), 100 -> 0.24 (~4.2 kHz dark)
sr_scale = ma.SR/44100.0;
bw_a44 = max(0.24, 0.86-tone_raw*(0.48+0.14*tone_raw));
tank_iir44 = max(0.22, 0.88-tone_raw*0.62);
bw_alpha = (1.0-exp(log(1.0-bw_a44)*(44100.0/ma.SR))):si.smoo;
tank_iir = (1.0-exp(log(1.0-tank_iir44)*(44100.0/ma.SR))):si.smoo;
in_lp_a = 1.0-exp(-2.0*ma.PI*12860.0/ma.SR);
dc_blk_a = 1.0-exp(-2.0*ma.PI*42.0/ma.SR);
pre_samp = aa.clip(1.0, pd_ms2samp(90.0), pd_ms2samp(pred_ms));

// Early-cluster tap spread (stretches Bloom swell / Gate burst smoothly with Decay)
er_scale = sel4(mode_sel, 0.72+0.35*decay_knob, 0.50+0.90*decay_knob, 0.42+0.78*decay_knob, 0.50);

// Shared LFO (block-rate frequency): gentle tank shimmer in HALL/BLOOM/GATE; Bank 6 Light (0.45 Hz) -> Fast (2.8 Hz) in CHOR
chor_rate = 0.45+2.35*mod_raw*mod_raw;
lfo_rate = sel4(mode_sel, 0.56, 0.44, 0.68, chor_rate);
lfo_s = pd_osc(lfo_rate);
lfo_c = pd_osccos(lfo_rate);

// Quadratic shimmer taper keeps 15..60 pitch-stable in HALL/BLOOM; sweeps Bank 6 Light -> Deep in CHOR
mod_sq = mod_knob*(0.45+0.55*mod_knob);
tank_mod = mod_sq*16.0*sr_scale;
chor_exc = (16.0+mod_sq*170.0)*sr_scale;
chor_dL = aa.clip(24.0*sr_scale, pd_ms2samp(22.0), 285.0*sr_scale+chor_exc*lfo_s);
chor_dR = aa.clip(24.0*sr_scale, pd_ms2samp(22.0), 340.0*sr_scale-chor_exc*lfo_c);

// Quarter-sine equal-power dry/wet blend (hoisted ahead of si.smoo)
mix_rad = mix_knob*0.01*(ma.PI*0.5);
dry_gain = cos(mix_rad):si.smoo;
wet_gain = sin(mix_rad):si.smoo;

// ---- 3. 15 kHz Keith Barr Input Conditioning & Schroeder Allpass Diffusers ----
mv2_in(x) = pd_sat16(pd_ema(bw_alpha, pd_ema(in_lp_a, fi.highpass(1, 95.0, x))));
mv2_apf(d, g, x) = pd_apf_n(1024, d*sr_scale, 0.0-g, pd_sat16(x));

// 4-tap early reflection / Bloom / Gate cluster (shares one 4096-float buffer per channel)
er_cluster_l(x) = (er_w1*pd_delay_n(4096, max(16.0*sr_scale, 317.0*er_scale*sr_scale), x)+er_w2*pd_delay_n(4096, max(16.0*sr_scale, 733.0*er_scale*sr_scale), x)+er_w3*pd_delay_n(4096, max(16.0*sr_scale, 1289.0*er_scale*sr_scale), x)+er_w4*pd_delay_n(4096, max(16.0*sr_scale, 1997.0*er_scale*sr_scale), x))*0.52;

er_cluster_r(x) = (er_w1*pd_delay_n(4096, max(16.0*sr_scale, 353.0*er_scale*sr_scale), x)+er_w2*pd_delay_n(4096, max(16.0*sr_scale, 787.0*er_scale*sr_scale), x)+er_w3*pd_delay_n(4096, max(16.0*sr_scale, 1361.0*er_scale*sr_scale), x)+er_w4*pd_delay_n(4096, max(16.0*sr_scale, 2083.0*er_scale*sr_scale), x))*0.52;

// ---- 4. Stereo Keith Barr Tank (2 Modulated Cross-Coupled Branches per Channel) ----
mv2_tank_l_step(lin, rin, w0, w1) = nw0, nw1, sumL
    with {
        c1L = pd_fdelay1_n(4096, max(32.0*sr_scale, dC1L*sr_scale+tank_mod*lfo_s), w0);
        c2L = pd_delay(dC2L*sr_scale, w1);
        iir1 = pd_ema(tank_iir, lin+tank_fb*c1L);
        iir2 = pd_ema(tank_iir, rin-tank_fb*0.92*c2L);
        nw0 = pd_sat16(iir1);
        nw1 = pd_sat16(iir2);
        rawL = 0.62*c1L+0.50*c2L;
        sumL = rawL-pd_ema(dc_blk_a, rawL);
    };

mv2_tank_r_step(rin, lin, w2, w3) = nw2, nw3, sumR
    with {
        c1R = pd_fdelay1_n(4096, max(32.0*sr_scale, dC1R*sr_scale-tank_mod*lfo_c), w2);
        c2R = pd_delay(dC2R*sr_scale, w3);
        iir1 = pd_ema(tank_iir, rin+tank_fb*c1R);
        iir2 = pd_ema(tank_iir, lin-tank_fb*0.92*c2R);
        nw2 = pd_sat16(iir1);
        nw3 = pd_sat16(iir2);
        rawR = 0.62*c1R+0.50*c2R;
        sumR = rawR-pd_ema(dc_blk_a, rawR);
    };

mv2_tank_l(lin, rin) = (mv2_tank_l_step(lin, rin)~(_, _)):!, !, _;
mv2_tank_r(rin, lin) = (mv2_tank_r_step(rin, lin)~(_, _)):!, !, _;

// ---- 5. Complete Stereo Alesis MidiVerb II Engine ----
process(xL, xR) = (xL*dry_gain+pd_soft_clip(wetL)*wet_gain)*level_knob, (xR*dry_gain+pd_soft_clip(wetR)*wet_gain)*level_knob
    with {
        preL = pd_delay(pre_samp, mv2_in(xL));
        preR = pd_delay(pre_samp, mv2_in(xR));

        chL = pd_fdelay1_n(1024, chor_dL, preL);
        chR = pd_fdelay1_n(1024, chor_dR, preR);

        erL = er_cluster_l(preL);
        erR = er_cluster_r(preR);

        feedL = mv2_apf(241.0, 0.56, preL*0.60+erL*tank_in_g+chL*chor_mix*0.52);
        feedR = mv2_apf(263.0, 0.56, preR*0.60+erR*tank_in_g+chR*chor_mix*0.52);

        tL = mv2_apf(487.0, 0.48, mv2_tank_l(feedL, feedR));
        tR = mv2_apf(521.0, 0.48, mv2_tank_r(feedR, feedL));

        wetL = pd_ema(bw_alpha, tL*0.82+erL*er_out_g+chL*chor_mix*0.92);
        wetR = pd_ema(bw_alpha, tR*0.82+erR*er_out_g+chR*chor_mix*0.92);
    };
