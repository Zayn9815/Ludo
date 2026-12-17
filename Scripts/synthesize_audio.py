#!/usr/bin/env python3
"""
Pure-CPU 48 kHz sound effect and warm royal ambient music synthesizer for Ludo Royale.
Uses only Python stdlib (math, struct, wave, random) — zero external dependencies or GPU required.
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


def write_wav_mono(path: Path, samples: list[float], sample_rate: int = SAMPLE_RATE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    scale = 0.92 / max(peak, 1e-6) if peak > 0.92 else 1.0
    pcm = bytearray()
    for s in samples:
        v = max(-1.0, min(1.0, s * scale))
        pcm += struct.pack("<h", int(v * 32767.0))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm)


def write_wav_stereo(path: Path, left: list[float], right: list[float], sample_rate: int = SAMPLE_RATE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max(max((abs(s) for s in left), default=1.0), max((abs(s) for s in right), default=1.0))
    scale = 0.88 / max(peak, 1e-6) if peak > 0.88 else 1.0
    pcm = bytearray()
    for l, r in zip(left, right):
        lv = max(-1.0, min(1.0, l * scale))
        rv = max(-1.0, min(1.0, r * scale))
        pcm += struct.pack("<hh", int(lv * 32767.0), int(rv * 32767.0))
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sample_rate)
        wf.writeframes(pcm)


def synth_dice_bounce(surface: str, variant: int) -> list[float]:
    rng = random.Random(hash((surface, variant)) & 0xFFFFFFFF)
    duration = 0.14
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n

    pitch_shift = [0.94, 1.0, 1.08][variant % 3]
    if surface == "wood":
        freqs = [320 * pitch_shift, 690 * pitch_shift, 1480 * pitch_shift, 2750 * pitch_shift]
        decays = [42.0, 58.0, 82.0, 130.0]
        amps = [0.55, 0.35, 0.22, 0.12]
        noise_amp = 0.28
        noise_decay = 160.0
    elif surface == "marble":
        freqs = [880 * pitch_shift, 2120 * pitch_shift, 3850 * pitch_shift, 6100 * pitch_shift]
        decays = [55.0, 68.0, 90.0, 140.0]
        amps = [0.35, 0.42, 0.30, 0.18]
        noise_amp = 0.32
        noise_decay = 240.0
    else:  # felt
        freqs = [190 * pitch_shift, 410 * pitch_shift, 860 * pitch_shift]
        decays = [38.0, 54.0, 95.0]
        amps = [0.65, 0.30, 0.14]
        noise_amp = 0.18
        noise_decay = 120.0

    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0018)
        sig = 0.0
        for f, d, a in zip(freqs, decays, amps):
            sig += a * math.sin(2.0 * math.pi * f * t) * math.exp(-d * t)
        raw_n = rng.uniform(-1.0, 1.0)
        lp = 0.65 * lp + 0.35 * raw_n
        sig += noise_amp * (raw_n if surface == "marble" else lp) * math.exp(-noise_decay * t)
        out[i] = sig * attack
    return out


def synth_dice_shake() -> list[float]:
    rng = random.Random(4207)
    duration = 0.26
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    hits = [0.015, 0.068, 0.125, 0.175, 0.215]
    for h_idx, h_t in enumerate(hits):
        start = int(h_t * SAMPLE_RATE)
        hit = synth_dice_bounce("wood", h_idx)
        gain = 0.42 + 0.10 * (h_idx % 2)
        for j, s in enumerate(hit):
            if start + j < n:
                out[start + j] += s * gain
    # Subtle soft rattle bed
    lp = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.sin(math.pi * min(1.0, t / duration))
        lp = 0.72 * lp + 0.28 * rng.uniform(-1.0, 1.0)
        out[i] += lp * 0.06 * env
    return out


def synth_pawn_hop(pitch_mult: float = 1.0) -> list[float]:
    """Crisp ceramic/wood pawn hop note pre-pitched cleanly per consecutive tile hop."""
    duration = 0.11
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.0025)
        # Gentle upward woody pop chirp scaled by exact musical step pitch
        f = (460.0 + 180.0 * math.exp(-36.0 * t)) * pitch_mult
        s = (
            0.62 * math.sin(2.0 * math.pi * f * t) * math.exp(-34.0 * t)
            + 0.25 * math.sin(2.0 * math.pi * (f * 2.02) * t) * math.exp(-52.0 * t)
            + 0.10 * math.sin(2.0 * math.pi * (f * 3.15) * t) * math.exp(-85.0 * t)
        )
        out[i] = s * attack
    return out


def synth_blockade_clink() -> list[float]:
    """Metallic heraldic shield clink when forming a Master Mode Twin Blockade."""
    duration = 0.34
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    partials = [(987.77, 14.0, 0.40), (1479.98, 17.0, 0.32), (2489.02, 24.0, 0.22), (3729.31, 32.0, 0.12)]
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.002)
        s = sum(a * math.sin(2.0 * math.pi * f * t) * math.exp(-d * t) for f, d, a in partials)
        out[i] = s * attack
    return out


def synth_capture_impact() -> list[float]:
    """Punchy royal capture impact with resonant sub-thump + metallic crest ring."""
    rng = random.Random(9001)
    duration = 0.36
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        attack = min(1.0, t / 0.002)
        sub_f = 155.0 * math.exp(-10.0 * t) + 58.0
        sub = 0.65 * math.sin(2.0 * math.pi * sub_f * t) * math.exp(-12.0 * t)
        crack = 0.35 * rng.uniform(-1.0, 1.0) * math.exp(-75.0 * t)
        ring = 0.25 * math.sin(2.0 * math.pi * 660.0 * t) * math.exp(-16.0 * t)
        out[i] = (sub + crack + ring) * attack
    return out


def synth_capture_zip_tick() -> list[float]:
    """Quick crisp tick played rapidly as a captured pawn zips backward to base."""
    duration = 0.045
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 740.0 - 220.0 * (t / duration)
        out[i] = 0.55 * math.sin(2.0 * math.pi * f * t) * math.exp(-68.0 * t) * min(1.0, t / 0.001)
    return out


def synth_safe_star_chime() -> list[float]:
    """Warm crystalline two-note chime when landing on a Safe Star Square."""
    duration = 0.45
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    notes = [(0.0, 880.0), (0.065, 1318.51)]
    for start_t, freq in notes:
        s0 = int(start_t * SAMPLE_RATE)
        for i in range(s0, n):
            t = (i - s0) / SAMPLE_RATE
            attack = min(1.0, t / 0.004)
            out[i] += (
                0.35 * math.sin(2.0 * math.pi * freq * t) * math.exp(-8.5 * t)
                + 0.14 * math.sin(2.0 * math.pi * freq * 2.0 * t) * math.exp(-14.0 * t)
            ) * attack
    return out


def synth_triple_six_fizzle() -> list[float]:
    """Descending muted fizzle when rolling three consecutive 6s."""
    rng = random.Random(666)
    duration = 0.42
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        f = 420.0 * math.exp(-3.4 * t) + 110.0
        phase += 2.0 * math.pi * f / SAMPLE_RATE
        env = min(1.0, t / 0.008) * math.exp(-5.5 * t)
        out[i] = (0.45 * math.sin(phase) + 0.15 * rng.uniform(-1.0, 1.0) * math.exp(-9.0 * t)) * env
    return out


def synth_blocked_shake() -> list[float]:
    """Quick double muted knock when all soldiers are blocked or overshoot Home."""
    duration = 0.22
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    for offset in (0.0, 0.085):
        s0 = int(offset * SAMPLE_RATE)
        for i in range(s0, min(n, s0 + int(0.08 * SAMPLE_RATE))):
            t = (i - s0) / SAMPLE_RATE
            out[i] += 0.55 * math.sin(2.0 * math.pi * 175.0 * t) * math.exp(-42.0 * t) * min(1.0, t / 0.002)
    return out


def synth_home_fanfare() -> list[float]:
    """Triumphant golden chord arpeggio when a soldier reaches Home Crown (56)."""
    duration = 0.95
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    chord = [(0.0, 523.25), (0.08, 659.25), (0.16, 783.99), (0.24, 1046.50)]
    for start_t, freq in chord:
        s0 = int(start_t * SAMPLE_RATE)
        for i in range(s0, n):
            t = (i - s0) / SAMPLE_RATE
            attack = min(1.0, t / 0.008)
            env = attack * math.exp(-4.0 * t)
            out[i] += (
                0.32 * math.sin(2.0 * math.pi * freq * t)
                + 0.12 * math.sin(2.0 * math.pi * freq * 2.0 * t)
                + 0.06 * math.sin(2.0 * math.pi * freq * 3.0 * t)
            ) * env
    return out


def synth_victory_fanfare() -> list[float]:
    """Full royal brass/harp celebration chord sequence on match victory."""
    duration = 1.85
    n = int(SAMPLE_RATE * duration)
    out = [0.0] * n
    notes = [
        (0.00, 392.00, 0.35),
        (0.11, 523.25, 0.38),
        (0.22, 659.25, 0.42),
        (0.34, 783.99, 0.45),
        (0.50, 1046.50, 0.55),
        (0.50, 523.25, 0.30),
        (0.50, 659.25, 0.28),
        (0.50, 783.99, 0.28),
    ]
    for start_t, freq, amp in notes:
        s0 = int(start_t * SAMPLE_RATE)
        for i in range(s0, n):
            t = (i - s0) / SAMPLE_RATE
            attack = min(1.0, t / 0.014)
            env = attack * math.exp(-2.1 * t)
            out[i] += amp * (
                0.68 * math.sin(2.0 * math.pi * freq * t)
                + 0.22 * math.sin(2.0 * math.pi * freq * 2.0 * t)
                + 0.10 * math.sin(2.0 * math.pi * freq * 3.0 * t)
            ) * env
    return out


def synth_ui_tap() -> list[float]:
    duration = 0.04
    n = int(SAMPLE_RATE * duration)
    return [
        0.35 * math.sin(2.0 * math.pi * 1120.0 * (i / SAMPLE_RATE)) * math.exp(-95.0 * (i / SAMPLE_RATE))
        for i in range(n)
    ]


def synth_royal_ambient_loop() -> tuple[list[float], list[float]]:
    """
    Seamless 16-second warm royal lounge ambient loop (D minor / F major gentle acoustic harp plucks
    over a lush velvet pad, sample-accurate seamless crossfade at boundaries).
    """
    sr = 24_000  # Clean, warm ambient bandwidth keeping bundle lean
    duration = 16.0
    n = int(sr * duration)
    left = [0.0] * n
    right = [0.0] * n

    # 4-bar serene chord progression: Dm9 -> BbMaj7 -> Fmaj7 -> Asus4 (4s per chord)
    chords = [
        (0.0, [146.83, 220.00, 261.63, 329.63]),   # Dm9
        (4.0, [116.54, 174.61, 220.00, 293.66]),   # BbMaj7
        (8.0, [174.61, 220.00, 261.63, 329.63]),   # Fmaj7
        (12.0, [110.00, 164.81, 220.00, 293.66]),  # Asus4
    ]

    # Gentle warm pad bed
    for bar_start, notes in chords:
        start_i = int(bar_start * sr)
        bar_len = int(4.0 * sr)
        for j in range(bar_len):
            idx = (start_i + j) % n
            t = j / sr
            # Smooth raised-cosine envelope per 4s chord with overlap tail
            env = math.sin(math.pi * (t / 4.0)) ** 1.4
            pad_l = 0.0
            pad_r = 0.0
            for k, f in enumerate(notes):
                detune = 1.0 + (0.0018 if k % 2 == 0 else -0.0018)
                v1 = math.sin(2.0 * math.pi * f * (bar_start + t))
                v2 = math.sin(2.0 * math.pi * f * detune * (bar_start + t))
                pad_l += 0.055 * v1
                pad_r += 0.055 * v2
            left[idx] += pad_l * env
            right[idx] += pad_r * env

    # Delicate royal harp arpeggio plucks (16th-bar sparse accents)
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
            attack = min(1.0, t / 0.007)
            env = attack * math.exp(-2.3 * t)
            tone = (
                0.14 * math.sin(2.0 * math.pi * freq * t)
                + 0.05 * math.sin(2.0 * math.pi * freq * 2.0 * t) * math.exp(-3.5 * t)
                + 0.015 * math.sin(2.0 * math.pi * freq * 3.0 * t) * math.exp(-6.0 * t)
            ) * env
            left[idx] += tone * gain_l
            right[idx] += tone * gain_r

    return left, right


def write_wav_dual_mono(path: Path, samples: list[float], sample_rate: int = SAMPLE_RATE) -> None:
    write_wav_stereo(path, samples, samples, sample_rate=sample_rate)


def main() -> None:
    AUDIO_DIR.mkdir(parents=True, exist_ok=True)

    # Surface-matched dice bounces (3 variations each for wood, marble, felt)
    for surface in ("wood", "marble", "felt"):
        for v in range(3):
            write_wav_dual_mono(AUDIO_DIR / f"dice_bounce_{surface}_{v}.wav", synth_dice_bounce(surface, v))

    write_wav_dual_mono(AUDIO_DIR / "dice_shake.wav", synth_dice_shake())
    write_wav_dual_mono(AUDIO_DIR / "pawn_hop.wav", synth_pawn_hop(1.0))
    for step_idx in range(7):
        pitch_mult = 2.0 ** ((step_idx * 95.0) / 1200.0)
        write_wav_dual_mono(AUDIO_DIR / f"pawn_hop_{step_idx}.wav", synth_pawn_hop(pitch_mult))
    write_wav_dual_mono(AUDIO_DIR / "blockade_clink.wav", synth_blockade_clink())
    write_wav_dual_mono(AUDIO_DIR / "capture_impact.wav", synth_capture_impact())
    write_wav_dual_mono(AUDIO_DIR / "capture_zip_tick.wav", synth_capture_zip_tick())
    write_wav_dual_mono(AUDIO_DIR / "safe_star_chime.wav", synth_safe_star_chime())
    write_wav_dual_mono(AUDIO_DIR / "triple_six_fizzle.wav", synth_triple_six_fizzle())
    write_wav_dual_mono(AUDIO_DIR / "blocked_shake.wav", synth_blocked_shake())
    write_wav_dual_mono(AUDIO_DIR / "home_fanfare.wav", synth_home_fanfare())
    write_wav_dual_mono(AUDIO_DIR / "victory_fanfare.wav", synth_victory_fanfare())
    write_wav_dual_mono(AUDIO_DIR / "ui_tap.wav", synth_ui_tap())

    # Warm royal ambient music loop (compress to .m4a if ffmpeg is available, else lean 24kHz stereo .wav)
    left, right = synth_royal_ambient_loop()
    temp_music_wav = AUDIO_DIR / "music_royal_ambient.wav"
    write_wav_stereo(temp_music_wav, left, right, sample_rate=24_000)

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
        print(f"✓ Synthesized 48 kHz SFX + AAC royal ambient loop ({m4a_out.stat().st_size // 1024} KB)")
    else:
        print(f"✓ Synthesized 48 kHz SFX + 24 kHz royal ambient loop ({temp_music_wav.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
