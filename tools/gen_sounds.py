"""Generate S7ABA's original sound effects as small WAV files.

    python tools/gen_sounds.py

Writes app/assets/sounds/*.wav (mono, 16-bit, 44.1 kHz). Only the standard
library is used. Every sound is built from the same soft "mallet" voice in one
key (C major pentatonic), so they belong together. Edit a note and re-run.
Licence: same as the repository (original work).
"""
from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "app" / "assets" / "sounds"
RATE = 44100

# name: (seconds, [(start s, frequency Hz, decay s, level)])
C5, D5, E5, G5, A5, C6, E6 = 523.25, 587.33, 659.26, 783.99, 880.0, 1046.5, 1318.51
SOUNDS = {
    "tick": (0.16, [(0.0, G5, 0.05, 0.8)]),
    "untick": (0.16, [(0.0, D5, 0.05, 0.6)]),
    "complete": (0.95, [(0.0, C5, 0.22, 0.6), (0.09, E5, 0.22, 0.6), (0.18, G5, 0.25, 0.65), (0.27, C6, 0.35, 0.7)]),
    "answer": (0.40, [(0.0, E5, 0.10, 0.6), (0.08, A5, 0.15, 0.6)]),
}
PEAK = 0.5  # quiet on purpose: these play over the user's day, not over silence


def voice(t: float, freq: float, decay: float) -> float:
    """One struck note: fundamental plus two quickly fading overtones."""
    if t < 0:
        return 0.0
    attack = min(1.0, t / 0.004)
    body = math.sin(2 * math.pi * freq * t) * math.exp(-t / decay)
    bell = 0.25 * math.sin(2 * math.pi * 2 * freq * t) * math.exp(-t / (decay * 0.5))
    knock = 0.12 * math.sin(2 * math.pi * 4 * freq * t) * math.exp(-t / (decay * 0.2))
    return attack * (body + bell + knock)


def render(seconds: float, notes: list[tuple[float, float, float, float]]) -> bytes:
    n = int(seconds * RATE)
    raw = [sum(lv * voice(i / RATE - at, f, d) for at, f, d, lv in notes) for i in range(n)]
    top = max(abs(x) for x in raw)
    fade = int(0.02 * RATE)  # avoids a click at the end
    return b"".join(
        struct.pack("<h", round(32767 * PEAK * x / top * min(1.0, (n - i) / fade)))
        for i, x in enumerate(raw)
    )


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (seconds, notes) in SOUNDS.items():
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(render(seconds, notes))


if __name__ == "__main__":
    main()
