"""Pause / resume blips and the two end jingles for Magnet scrapper -> assets/sfx/*.wav.

Usage: python -I tools/make_blips.py [--out-dir assets/sfx]
Pure standard library (like make_music.py): two short pulse-wave notes each, mono 16-bit 22050 Hz.
Pause falls (E5 -> A4), resume rises (A4 -> E5), so the two read as a pair.
End jingles (same voice, longer notes): end_home is a rising C-major fanfare for surviving the 90 s;
end_wreck is a falling minor phrase ending on a low buzzy note with a noise crackle, for losing the hull.
"""
import argparse
import math
import struct
import wave
from pathlib import Path

RATE = 22050
NOTE_S = 0.075        # each note
GAP_S = 0.012
TAIL_S = 0.06         # decay after the second note
PEAK = 0.55           # quieter than the music's 0.85 peak; it's a UI click


def midi_hz(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12)


def blip(notes: list[int]) -> list[float]:
    out: list[float] = []
    for k, m in enumerate(notes):
        hz = midi_hz(m)
        last = k == len(notes) - 1
        n = int((NOTE_S + (TAIL_S if last else 0.0)) * RATE)
        for i in range(n):
            t = i / RATE
            ph = (t * hz) % 1.0
            sq = 1.0 if ph < 0.25 else -1.0          # 25% duty pulse
            tri = 4.0 * abs(ph - 0.5) - 1.0          # a little triangle softens it
            attack = min(1.0, i / (0.004 * RATE))
            decay = math.exp(-t / (0.05 if last else 0.09))
            out.append((0.6 * sq + 0.4 * tri) * attack * decay)
        out.extend([0.0] * int(GAP_S * RATE))
    top = max(abs(v) for v in out) or 1.0
    return [v / top * PEAK for v in out]


def jingle(notes: list[tuple[int, float]], crackle: bool = False) -> list[float]:
    """notes = [(midi, seconds)]; the last note rings out. crackle adds a fading noise burst (the wreck)."""
    rng = 12345                                   # tiny LCG so the noise repeats exactly
    out: list[float] = []
    for k, (m, dur) in enumerate(notes):
        hz = midi_hz(m)
        last = k == len(notes) - 1
        n = int(dur * RATE)
        for i in range(n):
            t = i / RATE
            ph = (t * hz) % 1.0
            duty = 0.5 if (crackle and last) else 0.25   # the wreck's last note buzzes (square)
            sq = 1.0 if ph < duty else -1.0
            tri = 4.0 * abs(ph - 0.5) - 1.0
            attack = min(1.0, i / (0.006 * RATE))
            decay = math.exp(-t / (dur * 0.45 if last else 0.18))
            v = (0.6 * sq + 0.4 * tri) * attack * decay
            if crackle and last:
                rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF
                v += (rng / 0x7FFFFFFF * 2.0 - 1.0) * 0.5 * math.exp(-t / 0.25)
            out.append(v)
        out.extend([0.0] * int(GAP_S * RATE))
    top = max(abs(v) for v in out) or 1.0
    return [v / top * PEAK for v in out]


def write(path: Path, samples: list[float]) -> None:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in samples))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=str(Path(__file__).resolve().parent.parent / "assets" / "sfx"))
    a = ap.parse_args()
    d = Path(a.out_dir)
    write(d / "pause.wav", blip([76, 69]))    # E5 -> A4
    write(d / "resume.wav", blip([69, 76]))   # A4 -> E5
    # C5 E5 G5, then a held C6 (with a quick G5 pickup): a small "you made it" fanfare.
    write(d / "end_home.wav", jingle([(72, 0.11), (76, 0.11), (79, 0.11), (79, 0.07), (84, 0.6)]))
    # E5 C5 A4, then a low E3 buzz + crackle: the drone breaking apart.
    write(d / "end_wreck.wav", jingle([(76, 0.16), (72, 0.16), (69, 0.2), (52, 0.75)], crackle=True))
    print("wrote", d / "pause.wav", d / "resume.wav", d / "end_home.wav", d / "end_wreck.wav")


if __name__ == "__main__":
    main()
