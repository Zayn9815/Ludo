#!/usr/bin/env python3
"""
Pure-CPU 48 kHz physical percussion & tabletop acoustic synthesizer for Ludo Royale.
Uses only Python stdlib (math, struct, wave, random) — zero external dependencies or GPU required.
Every SFX file is written as 48,000 Hz, 2-channel stereo, 16-bit PCM matching AudioHapticsEngine.canonicalFormat.
"""

import math
import random
import shutil
import struct
import subprocess
import wave
from pathlib import Path

SAMPLE_RATE = 48_000
ROOT = Path(__file__).resolve().parent.parent
AUDIO_DIR = ROOT / "LudoRoyaleApp" / "Resources" / "Audio"


def biquad_bandpass(samples: list[float], center_hz: float, q: float, sr: int = SAMPLE_RATE) -> list[float]:
    """2nd-order RBJ bandpass filter (constant 0 dB peak gain) for realistic physical impulse shaping."""
    w0 = 2.0 * math.pi * max(20.0, min(sr * 0.45, center_hz)) / sr
    alpha = math.sin(w0) / (2.0 * max(0.15, q))
    b0 = alpha
    b1 = 0.0
    b2 = -alpha
    a0 = 1.0 + alpha
    a1 = -2.0 * math.cos(w0)
    a2 = 1.0 - alpha

    b0 /= a0
    b1 /= a0
    b2 /= a0
    a1 /= a0
    a2 /= a0

    out = [0.0] * len(samples)
    x1 = x2 = y1 = y2 = 0.0
    for i, x0 in enumerate(samples):
        y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out[i] = y0
        x2, x1 = x1, x0
        y2, y1 = y1, y0
    return out


def write_wav_stereo(
    path: Path,
    left: list[float],
    right: list[float],
    sample_rate: int = SAMPLE_RATE,
    target_peak: float | None = 0.88,
) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max(max((abs(s) for s in left), default=1e-6), max((abs(s) for s in right), default=1e-6))
    if target_peak is not None:
        scale = (target_peak / max(peak, 1e-6)) if peak > 1e-6 else 1.0
    else:
        scale = 1.0
    pcm = bytearray()
    for l_val, r_val in zip(left, right):
        lv = max(-1.0, min(1.0, l_val * scale))
        rv = max(-1.0, min(1.0, r_val * scale))
        pcm += struct.pack("<hh", int(lv * 32767.0), int(rv * 32767.0))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm)


def write_wav_dual_mono(path: Path, samples: list[float], target_peak: float = 0.86) -> None:
    write_wav_stereo(path, samples, samples, sample_rate=SAMPLE_RATE, target_peak=target_peak)


def _single_dice_impact(surface: str, pitch_shift: float, rng: random.Random, duration: float = 0.115) -> list[float]:
    n = int(SAMPLE_RATE * duration)
    raw_noise = [rng.uniform(-1.0, 1.0) * math.exp(-380.0 * (i / SAMPLE_RATE)) for i in range(n)]

    if surface == "wood":
        click = biquad_bandpass(raw_noise, 2650.0 * pitch_shift, q=1.8)
        body_noise = biquad_bandpass(raw_noise, 540.0 * pitch_shift, q=2.4)
        modes = [
            (182.0 * pitch_shift, 44.0, 0.44),
            (395.0 * pitch_shift, 62.0, 0.36),
            (840.0 * pitch_shift, 88.0, 0.24),
            (1690.0 * pitch_shift, 135.0, 0.14),
        ]
        click_gain, body_gain = 0.65, 0.42
    elif surface == "marble":
        click = biquad_bandpass(raw_noise, 4600.0 * pitch_shift, q=2.2)
        body_noise = biquad_bandpass(raw_noise, 1850.0 * pitch_shift, q=3.0)
        modes = [
            (1120.0 * pitch_shift, 68.0, 0.30),
            (2460.0 * pitch_shift, 85.0, 0.36),
            (4180.0 * pitch_shift, 115.0, 0.25),
            (6350.0 * pitch_shift, 165.0, 0.15),
        ]
        click_gain, body_gain = 0.78, 0.35
    else:  # felt
        click = biquad_bandpass(raw_noise, 1150.0 * pitch_shift, q=1.2)
        body_noise = biquad_bandpass(raw_noise, 260.0 * pitch_shift, q=1.7)
        modes = [
            (138.0 * pitch_shift, 40.0, 0.58),
            (288.0 * pitch_shift, 58.0, 0.30),
            (545.0 * pitch_shift, 96.0, 0.12),
        ]
        click_gain, body_gain = 0.28, 0.48

    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0007)
        modal = 0.0
        for freq, decay, amp in modes:
            # Tiny natural downward pitch relaxation on board impact
            inst_f = freq * (1.0 + 0.04 * math.exp(-120.0 * t))
            modal += amp * math.sin(2.0 * math.pi * inst_f * t) * math.exp(-decay * t)
        out[i] = (modal + click_gain * click[i] + body_gain * body_noise[i]) * attack
    return out


def synth_dice_bounce(surface: str, variant: int) -> tuple[list[float], list[float]]:
    """Multi-layered physical die impact + subtle secondary corner micro-tick."""
    rng = random.Random((hash(surface) ^ (variant * 7919)) & 0xFFFFFFFF)
    duration = 0.145
    n = int(SAMPLE_RATE * duration)
    left = [0.0] * n
    right = [0.0] * n

    pitch_shift = [0.95, 1.01, 1.07][variant % 3]
    primary = _single_dice_impact(surface, pitch_shift, rng, duration=0.115)
    secondary = _single_dice_impact(surface, pitch_shift * 1.16, rng, duration=0.075)
    sec_offset = int((0.011 + 0.004 * (variant % 3)) * SAMPLE_RATE)

    pan = [-0.08, 0.0, 0.08][variant % 3]
    gl = 1.0 - max(0.0, pan)
    gr = 1.0 + min(0.0, pan)

    for i, s in enumerate(primary):
        if i < n:
            left[i] += s * gl
            right[i] += s * gr
    for i, s in enumerate(secondary):
        idx = sec_offset + i
        if idx < n:
            left[idx] += s * 0.26 * gr
            right[idx] += s * 0.26 * gl
    return left, right


def synth_dice_shake() -> tuple[list[float], list[float]]:
    """Organic multi-impulse acrylic die cup/tray tumble rattle with subtle stereo movement."""
    rng = random.Random(4207)
    duration = 0.25
    n = int(SAMPLE_RATE * duration)
    left = [0.0] * n
    right = [0.0] * n

    hits = [
        (0.008, 0.94, -0.18, 0.50),
        (0.048, 1.06, 0.16, 0.62),
        (0.092, 0.99, -0.12, 0.56),
        (0.138, 1.11, 0.14, 0.68),
        (0.182, 1.03, -0.08, 0.52),
        (0.214, 1.15, 0.06, 0.40),
    ]
    for h_t, pitch, pan, gain in hits:
        start = int(h_t * SAMPLE_RATE)
        hit = _single_dice_impact("wood", pitch, rng, duration=0.065)
        gl = gain * (1.0 - max(0.0, pan))
        gr = gain * (1.0 + min(0.0, pan))
        for j, s in enumerate(hit):
            if start + j < n:
                left[start + j] += s * gl
                right[start + j] += s * gr

    # Soft filtered hand/felt friction bed
    friction = biquad_bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 920.0, q=1.1)
    for i in range(n):
        env = math.sin(math.pi * min(1.0, (i / SAMPLE_RATE) / duration)) * 0.055
        left[i] += friction[i] * env
        right[i] += friction[i] * env
    return left, right


def synth_pawn_hop(pitch_mult: float = 1.0) -> list[float]:
    """Crisp hollow turned-wood tabletop 'thock' transient (zero raw sine chirp)."""
    rng = random.Random(int(pitch_mult * 10000) & 0xFFFFFFFF)
    duration = 0.098
    n = int(SAMPLE_RATE * duration)

    impulse = [rng.uniform(-1.0, 1.0) * math.exp(-460.0 * (i / SAMPLE_RATE)) for i in range(n)]
    wood_click = biquad_bandpass(impulse, 2150.0 * pitch_mult, q=1.9)
    cavity_knock = biquad_bandpass(impulse, 640.0 * pitch_mult, q=2.8)

    out = [0.0] * n
    f_board = 168.0
    f_hollow1 = 520.0 * pitch_mult
    f_hollow2 = 845.0 * pitch_mult
    f_rim = 1410.0 * pitch_mult

    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0006)
        # Subtle tabletop thump (unpitched board mass) + pitched hollow wooden token resonance
        board_thump = 0.34 * math.sin(2.0 * math.pi * (f_board + 35.0 * math.exp(-90.0 * t)) * t) * math.exp(-52.0 * t)
        wood_body = (
            0.44 * math.sin(2.0 * math.pi * f_hollow1 * t) * math.exp(-46.0 * t)
            + 0.26 * math.sin(2.0 * math.pi * f_hollow2 * t) * math.exp(-68.0 * t)
            + 0.11 * math.sin(2.0 * math.pi * f_rim * t) * math.exp(-105.0 * t)
        )
        transient = 0.55 * wood_click[i] + 0.38 * cavity_knock[i]
        out[i] = (board_thump + wood_body + transient) * attack
    return out


def synth_arrow_slide() -> tuple[list[float], list[float]]:
    """Smooth aerodynamic cross-arm tabletop glide + crisp wood landing snap for Arrow Mode."""
    rng = random.Random(1610)
    duration = 0.24
    n = int(SAMPLE_RATE * duration)
    left = [0.0] * n
    right = [0.0] * n

    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    low_band = biquad_bandpass(noise, 680.0, q=1.5)
    high_band = biquad_bandpass(noise, 1480.0, q=1.8)

    for i in range(n):
        t = i / SAMPLE_RATE
        u = min(1.0, t / 0.18)
        env = math.sin(math.pi * u) ** 1.2 if t < 0.18 else 0.0
        glide = ((1.0 - u) * low_band[i] + u * high_band[i]) * 0.36 * env
        pan = -0.25 + 0.50 * u
        left[i] += glide * (1.0 - max(0.0, pan))
        right[i] += glide * (1.0 + min(0.0, pan))

    land_hop = synth_pawn_hop(1.18)
    land_start = int(0.155 * SAMPLE_RATE)
    for j, s in enumerate(land_hop):
        if land_start + j < n:
            left[land_start + j] += s * 0.78
            right[land_start + j] += s * 0.78
    return left, right


def synth_emote_pop() -> list[float]:
    """Warm tactile wooden speech-bubble pop for tabletop quick reactions."""
    duration = 0.068
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 480.0 + 310.0 * (1.0 - math.exp(-55.0 * t))
        phase += 2.0 * math.pi * f / SAMPLE_RATE
        env = min(1.0, t / 0.0012) * math.exp(-42.0 * t)
        out[i] = (0.58 * math.sin(phase) + 0.18 * math.sin(phase * 2.0)) * env
    return out


def synth_blockade_clink() -> list[float]:
    """Warm brass/gold shield lock chime when forming a Master Mode Twin Blockade."""
    rng = random.Random(3301)
    duration = 0.34
    n = int(SAMPLE_RATE * duration)
    impulse = [rng.uniform(-1.0, 1.0) * math.exp(-500.0 * (i / SAMPLE_RATE)) for i in range(n)]
    metal_tick = biquad_bandpass(impulse, 3200.0, q=2.5)

    out = [0.0] * n
    partials = [(880.0, 14.0, 0.38), (1318.51, 17.0, 0.32), (2217.46, 23.0, 0.22), (3520.0, 32.0, 0.12)]
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0012)
        s = sum(a * math.sin(2.0 * math.pi * f * t) * math.exp(-d * t) for f, d, a in partials)
        out[i] = (s + 0.35 * metal_tick[i]) * attack
    return out


def synth_capture_impact() -> list[float]:
    """Aerodynamic downward whoosh (0..38 ms) into a tactile wood/ceramic knock crunch."""
    rng = random.Random(9001)
    duration = 0.34
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n

    whoosh_src = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    whoosh_bp = biquad_bandpass(whoosh_src, 1150.0, q=1.4)

    hit_offset = int(0.036 * SAMPLE_RATE)
    crunch_src = [
        (rng.uniform(-1.0, 1.0) * math.exp(-260.0 * ((i - hit_offset) / SAMPLE_RATE))) if i >= hit_offset else 0.0
        for i in range(n)
    ]
    crunch_bp = biquad_bandpass(crunch_src, 2450.0, q=1.7)
    wood_bp = biquad_bandpass(crunch_src, 620.0, q=2.2)

    for i in range(n):
        t = i / SAMPLE_RATE
        # Pre-impact aerodynamic swoop
        if t < 0.045:
            u = t / 0.045
            out[i] += whoosh_bp[i] * 0.42 * (u ** 1.4)

        if i >= hit_offset:
            th = (i - hit_offset) / SAMPLE_RATE
            attack = min(1.0, th / 0.0008)
            sub_f = 165.0 * math.exp(-16.0 * th) + 64.0
            sub = 0.56 * math.sin(2.0 * math.pi * sub_f * th) * math.exp(-16.0 * th)
            wood_tone = (
                0.34 * math.sin(2.0 * math.pi * 490.0 * th) * math.exp(-34.0 * th)
                + 0.22 * math.sin(2.0 * math.pi * 985.0 * th) * math.exp(-48.0 * th)
            )
            out[i] += (sub + wood_tone + 0.62 * crunch_bp[i] + 0.44 * wood_bp[i]) * attack
    return out


def synth_capture_zip_tick() -> list[float]:
    """Soft crisp wooden micro-tick as a captured token zips backward across tiles."""
    rng = random.Random(7712)
    duration = 0.038
    n = int(SAMPLE_RATE * duration)
    imp = [rng.uniform(-1.0, 1.0) * math.exp(-520.0 * (i / SAMPLE_RATE)) for i in range(n)]
    bp = biquad_bandpass(imp, 1680.0, q=2.0)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.0006)
        tone = 0.42 * math.sin(2.0 * math.pi * 690.0 * t) * math.exp(-78.0 * t)
        out[i] = (tone + 0.48 * bp[i]) * env
    return out


def _marimba_celesta_note(freq: float, duration: float, amp: float = 1.0) -> list[float]:
    """Warm rosewood marimba bar (1.0x + 3.98x arch-cut harmonic) blended with celesta bell shimmer."""
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0022)
        mallet_thump = 0.14 * math.sin(2.0 * math.pi * (freq * 0.5) * t) * math.exp(-55.0 * t)
        fundamental = 0.62 * math.sin(2.0 * math.pi * freq * t) * math.exp(-5.4 * t)
        octave = 0.16 * math.sin(2.0 * math.pi * (freq * 2.0) * t) * math.exp(-10.5 * t)
        marimba_arch = 0.18 * math.sin(2.0 * math.pi * (freq * 3.98) * t) * math.exp(-22.0 * t)
        celesta_air = 0.07 * math.sin(2.0 * math.pi * (freq * 6.18) * t) * math.exp(-34.0 * t)
        out[i] = amp * (mallet_thump + fundamental + octave + marimba_arch + celesta_air) * attack
    return out


def synth_safe_star_chime() -> list[float]:
    """Warm crystalline two-note marimba/celesta fifth when landing on a Safe Star."""
    duration = 0.48
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for start_t, freq, gain in [(0.0, 783.99, 0.52), (0.062, 1174.66, 0.58)]:
        s0 = int(start_t * SAMPLE_RATE)
        note = _marimba_celesta_note(freq, duration - start_t, amp=gain)
        for j, s in enumerate(note):
            if s0 + j < n:
                out[s0 + j] += s
    return out


def synth_triple_six_fizzle() -> list[float]:
    """Tactile descending muted marimba/brush sigh when [6, 6, 6] burns."""
    rng = random.Random(666)
    duration = 0.40
    n = int(SAMPLE_RATE * duration)
    brush = biquad_bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 740.0, q=1.3)
    out = [0.0] * n
    notes = [(0.0, 392.00), (0.085, 349.23), (0.170, 293.66)]
    for start_t, freq in notes:
        s0 = int(start_t * SAMPLE_RATE)
        for i in range(s0, n):
            t = (i - s0) / SAMPLE_RATE
            attack = min(1.0, t / 0.002)
            out[i] += 0.34 * math.sin(2.0 * math.pi * freq * t) * math.exp(-15.0 * t) * attack
    for i in range(n):
        t = i / SAMPLE_RATE
        out[i] += brush[i] * 0.14 * math.exp(-7.0 * t)
    return out


def synth_blocked_shake() -> list[float]:
    """Crisp double muted wooden knock when no legal moves exist."""
    duration = 0.22
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    knock = synth_pawn_hop(0.68)
    for offset, gain in [(0.0, 0.68), (0.082, 0.50)]:
        s0 = int(offset * SAMPLE_RATE)
        for j, s in enumerate(knock):
            if s0 + j < n:
                out[s0 + j] += s * gain
    return out


def synth_home_fanfare() -> list[float]:
    """Sparkling 4-note marimba/celesta royal triad arpeggio on reaching Crown (56)."""
    duration = 0.96
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    chord = [(0.0, 523.25, 0.42), (0.072, 659.25, 0.44), (0.144, 783.99, 0.48), (0.220, 1046.50, 0.58)]
    for start_t, freq, amp in chord:
        s0 = int(start_t * SAMPLE_RATE)
        note = _marimba_celesta_note(freq, duration - start_t, amp=amp)
        for j, s in enumerate(note):
            if s0 + j < n:
                out[s0 + j] += s
    return out


def synth_victory_fanfare() -> list[float]:
    """Rich marimba & warm celesta podium celebration chord sequence on match victory."""
    duration = 1.80
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    events = [
        (0.00, 523.25, 0.40),
        (0.10, 659.25, 0.42),
        (0.20, 783.99, 0.46),
        (0.32, 1046.50, 0.52),
        (0.48, 1318.51, 0.56),
        (0.48, 659.25, 0.30),
        (0.48, 783.99, 0.30),
        (0.48, 1046.50, 0.32),
    ]
    for start_t, freq, amp in events:
        s0 = int(start_t * SAMPLE_RATE)
        note = _marimba_celesta_note(freq, duration - start_t, amp=amp)
        for j, s in enumerate(note):
            if s0 + j < n:
                out[s0 + j] += s
    return out


def synth_ui_tap() -> list[float]:
    """Soft, refined wooden UI button micro-click."""
    rng = random.Random(101)
    duration = 0.032
    n = int(SAMPLE_RATE * duration)
    imp = [rng.uniform(-1.0, 1.0) * math.exp(-620.0 * (i / SAMPLE_RATE)) for i in range(n)]
    bp = biquad_bandpass(imp, 1450.0, q=1.8)
    return [
        (0.32 * math.sin(2.0 * math.pi * 820.0 * (i / SAMPLE_RATE)) * math.exp(-115.0 * (i / SAMPLE_RATE)) + 0.38 * bp[i])
        * min(1.0, (i / SAMPLE_RATE) / 0.0005)
        for i in range(n)
    ]


def synth_royal_ambient_loop() -> tuple[list[float], list[float]]:
    """
    Seamless 16-second warm royal lounge ambient loop calibrated strictly to -22 dBFS RMS
    so tabletop percussion always stays front-and-center.
    """
    sr = 24_000
    duration = 16.0
    n = int(sr * duration)
    left = [0.0] * n
    right = [0.0] * n

    chords = [
        (0.0, [146.83, 220.00, 261.63, 329.63]),
        (4.0, [116.54, 174.61, 220.00, 293.66]),
        (8.0, [174.61, 220.00, 261.63, 329.63]),
        (12.0, [110.00, 164.81, 220.00, 293.66]),
    ]

    for bar_start, notes in chords:
        start_i = int(bar_start * sr)
        bar_len = int(4.0 * sr)
        for j in range(bar_len):
            idx = (start_i + j) % n
            t = j / sr
            env = math.sin(math.pi * (t / 4.0)) ** 1.4
            pad_l = 0.0
            pad_r = 0.0
            for k, f in enumerate(notes):
                detune = 1.0 + (0.0018 if k % 2 == 0 else -0.0018)
                pad_l += 0.050 * math.sin(2.0 * math.pi * f * (bar_start + t))
                pad_r += 0.050 * math.sin(2.0 * math.pi * f * detune * (bar_start + t))
            left[idx] += pad_l * env
            right[idx] += pad_r * env

    harp_events = [
        (0.0, 293.66, -0.3), (0.65, 440.00, 0.25), (1.35, 523.25, -0.15), (2.25, 659.25, 0.3),
        (4.0, 233.08, 0.2), (4.70, 349.23, -0.25), (5.45, 440.00, 0.15), (6.30, 587.33, -0.2),
        (8.0, 349.23, -0.25), (8.70, 440.00, 0.25), (9.45, 523.25, -0.15), (10.35, 659.25, 0.2),
        (12.0, 220.00, 0.15), (12.75, 329.63, -0.2), (13.50, 440.00, 0.25), (14.40, 587.33, -0.1),
    ]
    pluck_len = int(2.2 * sr)
    for start_t, freq, pan in harp_events:
        s0 = int(start_t * sr)
        gain_l = 0.5 * (1.0 - pan)
        gain_r = 0.5 * (1.0 + pan)
        for j in range(pluck_len):
            idx = (s0 + j) % n
            t = j / sr
            env = min(1.0, t / 0.007) * math.exp(-2.4 * t)
            tone = (
                0.12 * math.sin(2.0 * math.pi * freq * t)
                + 0.04 * math.sin(2.0 * math.pi * freq * 2.0 * t) * math.exp(-3.8 * t)
            ) * env
            left[idx] += tone * gain_l
            right[idx] += tone * gain_r

    # Calibrate RMS strictly to -22.0 dBFS (0.07943)
    sum_sq = sum(l * l + r * r for l, r in zip(left, right))
    current_rms = math.sqrt(sum_sq / max(1, 2 * n))
    target_rms = 10.0 ** (-22.0 / 20.0)
    rms_gain = target_rms / max(current_rms, 1e-6)
    left = [max(-0.65, min(0.65, s * rms_gain)) for s in left]
    right = [max(-0.65, min(0.65, s * rms_gain)) for s in right]
    return left, right


def _bell_tone(freqs: list[tuple[float, float, float]], duration: float, decay: float = 7.5) -> list[float]:
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        s = 0.0
        for start_t, freq, amp in freqs:
            dt = t - start_t
            if dt < 0.0:
                continue
            env = min(1.0, dt / 0.004) * math.exp(-decay * dt)
            s += amp * (
                math.sin(2.0 * math.pi * freq * dt)
                + 0.32 * math.sin(2.0 * math.pi * freq * 2.0 * dt) * math.exp(-5.0 * dt)
                + 0.14 * math.sin(2.0 * math.pi * freq * 3.0 * dt) * math.exp(-9.0 * dt)
            ) * env
        out[i] = s
    return out


def synth_my_turn() -> list[float]:
    return _bell_tone([(0.0, 587.33, 0.55), (0.065, 880.00, 0.72)], 0.34, decay=9.5)


def synth_opp_turn() -> list[float]:
    return _bell_tone([(0.0, 392.00, 0.45), (0.055, 329.63, 0.38)], 0.24, decay=13.0)


def synth_dice_pop() -> list[float]:
    n = int(SAMPLE_RATE * 0.14)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        freq = 320.0 + 480.0 * (1.0 - math.exp(-38.0 * t))
        env = min(1.0, t / 0.003) * math.exp(-26.0 * t)
        out[i] = math.sin(2.0 * math.pi * freq * t) * env
    return out


def synth_six_burst() -> list[float]:
    return _bell_tone(
        [(0.0, 523.25, 0.50), (0.055, 659.25, 0.55), (0.11, 783.99, 0.65), (0.165, 1046.50, 0.80)],
        0.65,
        decay=5.2,
    )


def synth_extra_roll() -> list[float]:
    return _bell_tone([(0.0, 659.25, 0.48), (0.06, 880.00, 0.56), (0.12, 1318.51, 0.70)], 0.44, decay=7.5)


def synth_last_sec() -> list[float]:
    n = int(SAMPLE_RATE * 0.11)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = min(1.0, t / 0.0015) * math.exp(-42.0 * t)
        out[i] = (0.75 * math.sin(2.0 * math.pi * 1380.0 * t) + 0.35 * math.sin(2.0 * math.pi * 2760.0 * t)) * env
    return out


def synth_undo_whoosh() -> list[float]:
    n = int(SAMPLE_RATE * 0.32)
    rng = random.Random(404)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    filtered = biquad_bandpass(noise, 1100.0, q=1.4)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        u = t / 0.32
        env = math.sin(math.pi * u) ** 1.3
        sweep_freq = 760.0 - 440.0 * u
        out[i] = (0.45 * filtered[i] + 0.40 * math.sin(2.0 * math.pi * sweep_freq * t)) * env
    return out


def synth_defeat_cue() -> list[float]:
    return _bell_tone(
        [(0.0, 440.00, 0.55), (0.20, 392.00, 0.55), (0.40, 349.23, 0.58), (0.62, 293.66, 0.70)],
        1.25,
        decay=3.6,
    )


def synth_coin_collect() -> list[float]:
    return _bell_tone([(0.0, 1318.51, 0.55), (0.045, 1975.53, 0.72)], 0.28, decay=11.0)


def synth_coin_flow() -> list[float]:
    return _bell_tone([(0.0, 1567.98, 0.50), (0.035, 2093.00, 0.62)], 0.16, decay=18.0)


def synth_coin_end_ting() -> list[float]:
    return _bell_tone([(0.0, 1760.00, 0.52), (0.04, 2637.02, 0.75)], 0.42, decay=7.5)


def synth_level_up() -> list[float]:
    return _bell_tone(
        [
            (0.0, 523.25, 0.50),
            (0.08, 659.25, 0.55),
            (0.16, 783.99, 0.62),
            (0.24, 1046.50, 0.72),
            (0.36, 1318.51, 0.82),
        ],
        0.95,
        decay=4.2,
    )


def synth_chest_drop() -> list[float]:
    n = int(SAMPLE_RATE * 0.36)
    rng = random.Random(707)
    raw = [rng.uniform(-1.0, 1.0) * math.exp(-32.0 * (i / SAMPLE_RATE)) for i in range(n)]
    thud = biquad_bandpass(raw, 180.0, q=1.5)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 140.0 * math.exp(-4.5 * t) + 55.0
        out[i] = (0.65 * math.sin(2.0 * math.pi * f * t) * math.exp(-9.0 * t) + 0.55 * thud[i])
    return out


def synth_chest_open() -> list[float]:
    return _bell_tone(
        [
            (0.0, 440.00, 0.45),
            (0.07, 554.37, 0.52),
            (0.14, 659.25, 0.60),
            (0.22, 880.00, 0.74),
            (0.31, 1108.73, 0.80),
            (0.40, 1318.51, 0.85),
        ],
        1.05,
        decay=3.8,
    )


def synth_firework() -> tuple[list[float], list[float]]:
    n = int(SAMPLE_RATE * 0.95)
    rng = random.Random(909)
    left = [0.0] * n
    right = [0.0] * n
    burst_raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    crackle = biquad_bandpass(burst_raw, 2800.0, q=1.2)
    boom = biquad_bandpass(burst_raw, 160.0, q=1.4)
    for i in range(n):
        t = i / SAMPLE_RATE
        if t < 0.24:
            u = t / 0.24
            whistle = 0.28 * math.sin(2.0 * math.pi * (520.0 + 1600.0 * u) * t) * (1.0 - 0.3 * u)
            left[i] += whistle
            right[i] += whistle
        else:
            bt = t - 0.24
            env_boom = math.exp(-8.0 * bt)
            env_crackle = math.exp(-4.2 * bt) * (0.55 + 0.45 * math.sin(2.0 * math.pi * 24.0 * bt))
            left[i] += 0.85 * boom[i] * env_boom + 0.55 * crackle[i] * env_crackle
            right[i] += 0.85 * boom[i] * env_boom + 0.55 * crackle[(i + 73) % n] * env_crackle
    return left, right


def main() -> None:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)

    for surface in ("wood", "marble", "felt"):
        for v in range(3):
            l_ch, r_ch = synth_dice_bounce(surface, v)
            write_wav_stereo(AUDIO_DIR / f"dice_bounce_{surface}_{v}.wav", l_ch, r_ch, target_peak=0.86)

    shake_l, shake_r = synth_dice_shake()
    write_wav_stereo(AUDIO_DIR / "dice_shake.wav", shake_l, shake_r, target_peak=0.82)

    write_wav_dual_mono(AUDIO_DIR / "pawn_hop.wav", synth_pawn_hop(1.0), target_peak=0.84)
    for step_idx in range(7):
        pitch_mult = 2.0 ** ((step_idx * 85.0) / 1200.0)
        write_wav_dual_mono(AUDIO_DIR / f"pawn_hop_{step_idx}.wav", synth_pawn_hop(pitch_mult), target_peak=0.84)

    arrow_l, arrow_r = synth_arrow_slide()
    write_wav_stereo(AUDIO_DIR / "arrow_slide.wav", arrow_l, arrow_r, target_peak=0.84)
    write_wav_dual_mono(AUDIO_DIR / "emote_pop.wav", synth_emote_pop(), target_peak=0.68)

    write_wav_dual_mono(AUDIO_DIR / "blockade_clink.wav", synth_blockade_clink(), target_peak=0.84)
    write_wav_dual_mono(AUDIO_DIR / "capture_impact.wav", synth_capture_impact(), target_peak=0.90)
    write_wav_dual_mono(AUDIO_DIR / "capture_zip_tick.wav", synth_capture_zip_tick(), target_peak=0.65)
    write_wav_dual_mono(AUDIO_DIR / "safe_star_chime.wav", synth_safe_star_chime(), target_peak=0.82)
    write_wav_dual_mono(AUDIO_DIR / "triple_six_fizzle.wav", synth_triple_six_fizzle(), target_peak=0.80)
    write_wav_dual_mono(AUDIO_DIR / "blocked_shake.wav", synth_blocked_shake(), target_peak=0.78)
    write_wav_dual_mono(AUDIO_DIR / "home_fanfare.wav", synth_home_fanfare(), target_peak=0.88)
    write_wav_dual_mono(AUDIO_DIR / "victory_fanfare.wav", synth_victory_fanfare(), target_peak=0.90)
    write_wav_dual_mono(AUDIO_DIR / "ui_tap.wav", synth_ui_tap(), target_peak=0.62)

    # Phase 3 Expanded Arcade SoundBank (15 new 48 kHz stereo cues)
    write_wav_dual_mono(AUDIO_DIR / "my_turn.wav", synth_my_turn(), target_peak=0.72)
    write_wav_dual_mono(AUDIO_DIR / "opp_turn.wav", synth_opp_turn(), target_peak=0.52)
    write_wav_dual_mono(AUDIO_DIR / "dice_pop.wav", synth_dice_pop(), target_peak=0.74)
    write_wav_dual_mono(AUDIO_DIR / "six_burst.wav", synth_six_burst(), target_peak=0.86)
    write_wav_dual_mono(AUDIO_DIR / "extra_roll.wav", synth_extra_roll(), target_peak=0.82)
    write_wav_dual_mono(AUDIO_DIR / "last_sec.wav", synth_last_sec(), target_peak=0.76)
    write_wav_dual_mono(AUDIO_DIR / "undo_whoosh.wav", synth_undo_whoosh(), target_peak=0.78)
    write_wav_dual_mono(AUDIO_DIR / "defeat_cue.wav", synth_defeat_cue(), target_peak=0.84)
    write_wav_dual_mono(AUDIO_DIR / "coin_collect.wav", synth_coin_collect(), target_peak=0.78)
    write_wav_dual_mono(AUDIO_DIR / "coin_flow.wav", synth_coin_flow(), target_peak=0.68)
    write_wav_dual_mono(AUDIO_DIR / "coin_end_ting.wav", synth_coin_end_ting(), target_peak=0.82)
    write_wav_dual_mono(AUDIO_DIR / "level_up.wav", synth_level_up(), target_peak=0.88)
    write_wav_dual_mono(AUDIO_DIR / "chest_drop.wav", synth_chest_drop(), target_peak=0.86)
    write_wav_dual_mono(AUDIO_DIR / "chest_open.wav", synth_chest_open(), target_peak=0.90)
    fw_l, fw_r = synth_firework()
    write_wav_stereo(AUDIO_DIR / "firework.wav", fw_l, fw_r, target_peak=0.88)

    left, right = synth_royal_ambient_loop()
    temp_music_wav = AUDIO_DIR / "music_royal_ambient.wav"
    write_wav_stereo(temp_music_wav, left, right, sample_rate=24_000, target_peak=None)

    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg:
        m4a_out = AUDIO_DIR / "music_royal_ambient.m4a"
        subprocess.run(
            [ffmpeg, "-y", "-i", str(temp_music_wav), "-c:a", "aac", "-b:a", "96k", str(m4a_out)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        temp_music_wav.unlink()
        print(f"✓ Synthesized 44 physical 48 kHz 2-ch SFX + -22 dBFS AAC ambient loop ({m4a_out.stat().st_size // 1024} KB)")
    else:
        print(f"✓ Synthesized 44 physical 48 kHz 2-ch SFX + -22 dBFS 24 kHz ambient loop ({temp_music_wav.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
