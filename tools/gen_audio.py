#!/usr/bin/env python3
"""Synthesizes every sound effect and the background music loop used by the game.

All audio is generated from code so the project has no third-party audio assets.
Run from the repository root:  python3 tools/gen_audio.py   (needs numpy)
Outputs: assets/sfx/*.wav (44.1 kHz mono) and assets/music/theme.wav (22.05 kHz mono).
"""
import os
import wave

import numpy as np

SR = 44100
RNG = np.random.default_rng(7)
OUT_SFX = os.path.join("assets", "sfx")
OUT_MUSIC = os.path.join("assets", "music")


# ---------------------------------------------------------------- helpers

def t_axis(seconds, sr=SR):
    return np.arange(int(seconds * sr)) / sr


def env_ad(n, attack, decay, sr=SR):
    """Fast attack, exponential decay envelope."""
    t = np.arange(n) / sr
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay)


def sweep_sine(f0, f1, seconds, sr=SR, curve=1.0):
    t = t_axis(seconds, sr)
    k = (t / seconds) ** curve
    freq = f0 + (f1 - f0) * k
    phase = 2 * np.pi * np.cumsum(freq) / sr
    return np.sin(phase)


def tone(freq, seconds, sr=SR, harmonics=((1, 1.0),)):
    t = t_axis(seconds, sr)
    out = np.zeros_like(t)
    for mult, amp in harmonics:
        out += amp * np.sin(2 * np.pi * freq * mult * t)
    return out


def noise(seconds, sr=SR):
    return RNG.uniform(-1.0, 1.0, int(seconds * sr))


def lowpass(x, cutoff, sr=SR):
    """One-pole low-pass filter."""
    a = np.exp(-2 * np.pi * cutoff / sr)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def bandpass_sweep(x, f0, f1, q=4.0, sr=SR):
    """State-variable band-pass with a linearly sweeping center frequency."""
    n = len(x)
    y = np.zeros(n)
    low = band = 0.0
    for i in range(n):
        f = f0 + (f1 - f0) * i / n
        k = 2 * np.sin(np.pi * f / sr)
        high = x[i] - low - band / q
        band += k * high
        low += k * band
        y[i] = band
    return y


def place(buf, sig, start_s, sr=SR):
    i = int(start_s * sr)
    end = min(len(buf), i + len(sig))
    buf[i:end] += sig[: end - i]


def finish(x, peak=0.85, fade_ms=4, sr=SR):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    f = int(fade_ms * sr / 1000)
    if f > 0 and len(x) > 2 * f:
        x[:f] *= np.linspace(0, 1, f)
        x[-f:] *= np.linspace(1, 0, f)
    return x


def write_wav(path, x, sr=SR):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


# ---------------------------------------------------------------- effects

def sfx_pop():
    d = 0.09
    s = sweep_sine(520, 980, d, curve=0.6) + 0.25 * sweep_sine(1040, 1960, d, curve=0.6)
    return finish(s * env_ad(len(s), 0.002, 0.035), 0.8)


def sfx_plop():
    d = 0.11
    s = sweep_sine(460, 260, d, curve=0.7)
    click = lowpass(noise(d), 2500) * env_ad(int(d * SR), 0.001, 0.006)
    return finish(s * env_ad(len(s), 0.002, 0.04) + 0.3 * click, 0.75)


def sfx_coin():
    buf = np.zeros(int(0.42 * SR))
    for start, f in ((0.0, 1568.0), (0.065, 2093.0)):
        n = tone(f, 0.33, harmonics=((1, 1.0), (2, 0.18), (3, 0.08)))
        place(buf, n * env_ad(len(n), 0.002, 0.09), start)
    return finish(buf, 0.7)


def sfx_cash():
    buf = np.zeros(int(0.75 * SR))
    ka = bandpass_sweep(noise(0.05), 3000, 1800, q=2.0) * env_ad(int(0.05 * SR), 0.001, 0.012)
    place(buf, 0.9 * ka, 0.0)
    for f, amp, dec in ((1318.5, 1.0, 0.28), (1318.5 * 2.76, 0.35, 0.12), (1318.5 * 5.4, 0.15, 0.06), (1760.0, 0.6, 0.3)):
        b = tone(f, 0.65) * env_ad(int(0.65 * SR), 0.002, dec)
        place(buf, amp * b, 0.045)
    return finish(buf, 0.75)


def sfx_unlock():
    buf = np.zeros(int(1.0 * SR))
    notes = [72, 76, 79, 84]
    for i, n in enumerate(notes):
        length = 0.55 if i == len(notes) - 1 else 0.16
        s = tone(midi(n), length, harmonics=((1, 1.0), (2, 0.3), (3, 0.15), (4, 0.06)))
        place(buf, s * env_ad(len(s), 0.004, 0.22 if i == len(notes) - 1 else 0.08), i * 0.085)
    wh = bandpass_sweep(noise(0.5), 300, 3200, q=3.0) * np.hanning(int(0.5 * SR))
    place(buf, 0.25 * wh, 0.0)
    return finish(buf, 0.8)


def sfx_levelup():
    buf = np.zeros(int(1.6 * SR))
    notes = [67, 72, 76, 79, 84, 88]
    for i, n in enumerate(notes):
        s = tone(midi(n), 0.6, harmonics=((1, 1.0), (2, 0.25), (3, 0.1)))
        place(buf, s * env_ad(len(s), 0.004, 0.18 if i < len(notes) - 1 else 0.45), i * 0.07)
    for _ in range(14):
        f = RNG.uniform(2600, 4800)
        s = tone(f, 0.12) * env_ad(int(0.12 * SR), 0.001, 0.03)
        place(buf, 0.18 * s, RNG.uniform(0.35, 1.3))
    return finish(buf, 0.8)


def sfx_click():
    d = 0.045
    s = tone(1700, d, harmonics=((1, 1.0), (2, 0.2))) * env_ad(int(d * SR), 0.001, 0.01)
    c = lowpass(noise(d), 4000) * env_ad(int(d * SR), 0.0005, 0.003)
    return finish(s + 0.25 * c, 0.6)


def sfx_whoosh():
    d = 0.28
    s = bandpass_sweep(noise(d), 350, 2600, q=2.5) * np.hanning(int(d * SR))
    return finish(s, 0.5)


def sfx_error():
    buf = np.zeros(int(0.3 * SR))
    for i, f in enumerate((233.0, 185.0)):
        s = tone(f, 0.11, harmonics=((1, 1.0), (3, 0.3), (5, 0.12)))
        place(buf, s * env_ad(len(s), 0.003, 0.05), i * 0.13)
    return finish(buf, 0.6)


def sfx_happy():
    buf = np.zeros(int(0.22 * SR))
    a = sweep_sine(900, 1400, 0.07)
    b = sweep_sine(1250, 1900, 0.08)
    place(buf, a * env_ad(len(a), 0.002, 0.03), 0.0)
    place(buf, b * env_ad(len(b), 0.002, 0.04), 0.08)
    return finish(buf, 0.55)


def sfx_angry():
    d = 0.32
    t = t_axis(d)
    f = 320 - 140 * (t / d) + 12 * np.sin(2 * np.pi * 18 * t)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.2 * np.sin(3 * ph)
    return finish(s * env_ad(len(s), 0.01, 0.12), 0.55)


def sfx_sparkle():
    buf = np.zeros(int(0.6 * SR))
    for i in range(7):
        f = 2200 + i * 260 + RNG.uniform(-60, 60)
        s = tone(f, 0.15, harmonics=((1, 1.0), (2, 0.15))) * env_ad(int(0.15 * SR), 0.001, 0.04)
        place(buf, s * (1.0 - i * 0.08), i * 0.055)
    return finish(buf, 0.6)


def sfx_ding():
    s = tone(1046.5, 0.5, harmonics=((1, 1.0), (2.76, 0.25), (5.4, 0.08)))
    return finish(s * env_ad(len(s), 0.002, 0.16), 0.6)


def sfx_trash():
    d = 0.22
    thud = sweep_sine(140, 60, d) * env_ad(int(d * SR), 0.002, 0.05)
    rustle = lowpass(noise(d), 1800) * env_ad(int(d * SR), 0.004, 0.06)
    return finish(thud + 0.6 * rustle, 0.6)


def sfx_build():
    d = 0.35
    thud = sweep_sine(180, 55, d, curve=0.5) * env_ad(int(d * SR), 0.002, 0.08)
    dust = lowpass(noise(d), 900) * env_ad(int(d * SR), 0.01, 0.1)
    return finish(thud + 0.5 * dust, 0.7)


# ---------------------------------------------------------------- music

def music_theme():
    sr = 22050
    bpm = 104.0
    beat = 60.0 / bpm
    bars = 16
    total = bars * 4 * beat
    tail = 2.0
    buf = np.zeros(int((total + tail) * sr))

    chords = {
        "C": [48, 52, 55], "G": [43, 47, 50], "Am": [45, 48, 52], "F": [41, 45, 48], "Em": [40, 43, 47],
    }
    prog = ["C", "G", "Am", "F", "C", "G", "Am", "F", "F", "G", "Em", "Am", "F", "G", "C", "C"]

    def note(freq, length, kind):
        t = np.arange(int(length * sr)) / sr
        if kind == "marimba":
            s = np.sin(2 * np.pi * freq * t) + 0.25 * np.sin(2 * np.pi * freq * 3.93 * t) * np.exp(-t / 0.03)
            return s * env_ad(len(t), 0.003, 0.16, sr)
        if kind == "bass":
            s = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 2 * t)
            s = np.tanh(1.4 * s)
            return s * env_ad(len(t), 0.006, 0.28, sr)
        if kind == "lead":
            vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t)
            ph = 2 * np.pi * freq * np.cumsum(vib) / sr
            s = np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)
            e = np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.55)
            return s * e
        if kind == "kick":
            f = 110 * np.exp(-t / 0.04) + 45
            ph = 2 * np.pi * np.cumsum(f) / sr
            return np.sin(ph) * env_ad(len(t), 0.002, 0.09, sr)
        if kind == "hat":
            n = RNG.uniform(-1, 1, len(t))
            n = n - lowpass(n, 6000, sr)
            return n * env_ad(len(t), 0.001, 0.018, sr)
        raise ValueError(kind)

    arp = [0, 1, 2, 1, 2, 0, 1, 2]
    melody = {
        0: [(0, 76, 1.0), (1, 79, 0.5), (1.5, 76, 0.5), (2, 74, 1.0), (3, 72, 1.0)],
        2: [(0, 72, 0.5), (0.5, 74, 0.5), (1, 76, 1.0), (2, 79, 1.5), (3.5, 81, 0.5)],
        4: [(0, 79, 1.0), (1, 76, 0.5), (1.5, 74, 0.5), (2, 72, 1.0), (3, 74, 1.0)],
        6: [(0, 76, 1.0), (1, 74, 1.0), (2, 72, 2.0)],
        8: [(0, 77, 1.0), (1, 76, 0.5), (1.5, 74, 0.5), (2, 74, 1.0), (3, 79, 1.0)],
        10: [(0, 76, 1.0), (1, 79, 1.0), (2, 81, 1.0), (3, 79, 1.0)],
        12: [(0, 77, 0.5), (0.5, 76, 0.5), (1, 74, 1.0), (2, 76, 0.5), (2.5, 74, 0.5), (3, 72, 1.0)],
        14: [(0, 72, 3.0)],
    }

    for bar, name in enumerate(prog):
        t0 = bar * 4 * beat
        ch = chords[name]
        # Bass: root on 1 and 3, fifth pickup on 4&.
        place(buf, 0.55 * note(midi(ch[0] - 12), beat * 1.6, "bass"), t0, sr)
        place(buf, 0.45 * note(midi(ch[0] - 12), beat * 1.2, "bass"), t0 + 2 * beat, sr)
        place(buf, 0.3 * note(midi(ch[2] - 12), beat * 0.5, "bass"), t0 + 3.5 * beat, sr)
        # Marimba arpeggio on eighths.
        for i, idx in enumerate(arp):
            n = ch[idx] + 24 + (12 if i in (4, 6) else 0)
            place(buf, 0.16 * note(midi(n), beat * 0.9, "marimba"), t0 + i * beat / 2, sr)
        # Drums.
        for b in (0, 2):
            place(buf, 0.35 * note(0, 0.25, "kick"), t0 + b * beat, sr)
        for i in range(8):
            place(buf, (0.07 if i % 2 else 0.04) * note(0, 0.06, "hat"), t0 + i * beat / 2, sr)
        # Lead melody every other bar pair.
        if bar in melody:
            for off, n, length in melody[bar]:
                place(buf, 0.22 * note(midi(n), length * beat * 1.4, "lead"), t0 + off * beat, sr)

    # Fold the tail into the start so the loop is seamless.
    n_loop = int(total * sr)
    out = buf[:n_loop].copy()
    out[: len(buf) - n_loop] += buf[n_loop:]
    out = lowpass(out, 7000, sr)
    return finish(out, 0.7, fade_ms=0, sr=sr), sr


def main():
    effects = {
        "pop": sfx_pop, "plop": sfx_plop, "coin": sfx_coin, "cash": sfx_cash, "unlock": sfx_unlock,
        "levelup": sfx_levelup, "click": sfx_click, "whoosh": sfx_whoosh, "error": sfx_error,
        "happy": sfx_happy, "angry": sfx_angry, "sparkle": sfx_sparkle, "ding": sfx_ding,
        "trash": sfx_trash, "build": sfx_build,
    }
    for name, fn in effects.items():
        write_wav(os.path.join(OUT_SFX, name + ".wav"), fn())
    music, sr = music_theme()
    write_wav(os.path.join(OUT_MUSIC, "theme.wav"), music, sr)
    print("wrote", len(effects), "effects and the music loop")


if __name__ == "__main__":
    main()
