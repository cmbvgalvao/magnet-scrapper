"""Seeded chiptune loop for Magnet scrapper -> assets/music/loop.wav (mono, 16-bit, 22050 Hz).

Usage: python -I tools/make_music.py [--seed N] [--out path]
Pure standard library. 16 bars at 132 BPM (~29 s); every note's tail that runs past the end
wraps to the start, so the loop is seamless (Sfx/Music sets loop points in code).
Voices: pulse bass (8ths), triangle arpeggio (16ths), pulse lead (seeded motif), noise drums.
"""
import argparse
import math
import random
import struct
import wave
from pathlib import Path

RATE = 22050
BPM = 132
BARS = 16
STEP = 60.0 / BPM / 4                 # one 16th note, s
STEPS = BARS * 16
LEN = int(round(STEPS * STEP * RATE))

# A minor arcade progression, one chord per bar: Am F C G | Am F G E
PROG = [("A", "m"), ("F", ""), ("C", ""), ("G", ""), ("A", "m"), ("F", ""), ("G", ""), ("E", "")]
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
SCALE = [0, 2, 3, 5, 7, 8, 10]          # A natural minor, relative to A


def midi_hz(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12)


def chord(bar: int) -> list[int]:
    root, kind = PROG[bar % len(PROG)]
    r = 45 + NOTE[root] - 9               # MIDI, root near A2
    if r < 41:
        r += 12
    return [r, r + (3 if kind == "m" else 4), r + 7]


def pulse(ph: float, duty: float) -> float:
    return 1.0 if (ph % 1.0) < duty else -1.0


def tri(ph: float) -> float:
    x = ph % 1.0
    return 4 * x - 1 if x < 0.5 else 3 - 4 * x


def add_note(buf, start_s, dur_s, hz, vol, wave_fn, attack=0.004, release=0.04):
    n0 = int(start_s * RATE)
    n = int((dur_s + release) * RATE)
    for i in range(n):
        t = i / RATE
        if t < attack:
            env = t / attack
        elif t < dur_s:
            env = 1.0 - 0.25 * (t - attack) / max(dur_s, 1e-6)   # slight decay while held
        else:
            env = 0.75 * max(0.0, 1.0 - (t - dur_s) / release)
        buf[(n0 + i) % LEN] += vol * env * wave_fn(hz * t)


def add_kick(buf, start_s, vol):
    n0 = int(start_s * RATE)
    ph = 0.0
    for i in range(int(0.16 * RATE)):
        t = i / RATE
        hz = 50 + 110 * math.exp(-t * 30)
        ph += hz / RATE
        buf[(n0 + i) % LEN] += vol * math.exp(-t * 18) * math.sin(2 * math.pi * ph)


def add_noise(buf, start_s, dur_s, vol, rng, decay):
    n0 = int(start_s * RATE)
    for i in range(int(dur_s * RATE)):
        t = i / RATE
        buf[(n0 + i) % LEN] += vol * math.exp(-t * decay) * (rng.random() * 2 - 1)


def build(seed: int) -> list[float]:
    rng = random.Random(seed)
    nrng = random.Random(seed + 1)        # drum noise on its own stream
    buf = [0.0] * LEN
    for bar in range(BARS):
        ch = chord(bar)
        t0 = bar * 16 * STEP
        # Bass: root/octave 8ths (pulse 25%)
        for k in range(8):
            m = ch[0] - 12 + (12 if k % 4 == 3 else 0)
            add_note(buf, t0 + k * 2 * STEP, STEP * 1.6, midi_hz(m), 0.16, lambda p: pulse(p, 0.25))
        # Arpeggio: 16ths up the chord, an octave up (triangle), from bar 2
        if bar >= 2:
            for k in range(16):
                m = ch[k % 3] + 12 + (12 if k % 6 >= 3 else 0)
                add_note(buf, t0 + k * STEP, STEP * 0.7, midi_hz(m), 0.07, tri, release=0.02)
        # Drums: kick on 1 and 3, snare on 2 and 4, hats on 8ths (from bar 1)
        for k in range(16):
            if k % 8 == 0 or (bar % 4 == 3 and k == 14):
                add_kick(buf, t0 + k * STEP, 0.45)
            if k % 8 == 4 and bar >= 1:
                add_noise(buf, t0 + k * STEP, 0.12, 0.16, nrng, 28)
            if k % 2 == 0 and bar >= 1:
                add_noise(buf, t0 + k * STEP, 0.03, 0.05 if k % 4 else 0.035, nrng, 120)
    # Lead: a seeded 2-bar motif from the scale, repeated with small changes, bars 4-15
    motif = []                            # (step in 2 bars, length in steps, scale degree)
    s = 0
    while s < 32:
        ln = rng.choice([2, 2, 2, 4, 4, 6])
        if rng.random() < 0.15:
            s += 2                        # a rest
            continue
        motif.append((s, min(ln, 32 - s), rng.randint(0, 9)))
        s += ln
    for bar in range(4, BARS, 2):
        vary = bar >= 12
        for st, ln, deg in motif:
            d = deg + (2 if vary and st >= 16 else 0)
            m = 69 + SCALE[d % 7] + 12 * (d // 7)
            add_note(buf, (bar * 16 + st) * STEP, ln * STEP * 0.85, midi_hz(m), 0.075,
                     lambda p: pulse(p, 0.5), release=0.06)
    return buf


def finish(buf: list[float]) -> list[float]:
    # One-pole low-pass takes the edge off the square waves; run twice so the wrap is seamless.
    a = 0.55
    y = 0.0
    out = [0.0] * LEN
    for _ in range(2):
        for i, x in enumerate(buf):
            y += a * (x - y)
            out[i] = y
    peak = max(abs(v) for v in out) or 1.0
    return [v * 0.85 / peak for v in out]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=13)
    root = Path(__file__).resolve().parent.parent
    ap.add_argument("--out", default=str(root / "assets" / "music" / "loop.wav"))
    a = ap.parse_args()
    data = finish(build(a.seed))
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in data))
    print(f"{out}: {LEN} frames, {LEN / RATE:.2f} s, seed {a.seed}")


if __name__ == "__main__":
    main()
