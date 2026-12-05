"""Generate original BASAK TOAST music and kitchen sounds as 16-bit WAVs.

The source is procedural and uses no recordings or third-party samples.
Upload the WAVs through Roblox Studio and put the resulting IDs in
src/shared/Config/Audio.luau. Re-run this script to recreate the same files.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

RATE = 22_050
OUT = Path(__file__).resolve().parents[1] / "assets" / "Audio"
OUT.mkdir(parents=True, exist_ok=True)
RNG = random.Random(260605)


def write(name: str, samples: list[float]) -> None:
    peak = max(1.0, max((abs(v) for v in samples), default=0.0) / 0.84)
    pcm = b"".join(struct.pack("<h", int(max(-1, min(1, v / peak)) * 32767)) for v in samples)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(pcm)


def note(midi: int) -> float:
    return 440 * 2 ** ((midi - 69) / 12)


def add_tone(buf: list[float], start: float, duration: float, midi: int, gain: float, shape="pluck") -> None:
    f = note(midi)
    a = int(start * RATE)
    n = int(duration * RATE)
    for j in range(n):
        if a + j >= len(buf):
            break
        t = j / RATE
        if shape == "pluck":
            env = min(1, t * 70) * math.exp(-5.8 * t / max(duration, 0.01))
            v = math.sin(2 * math.pi * f * t) + 0.33 * math.sin(4 * math.pi * f * t)
        elif shape == "bell":
            env = min(1, t * 100) * math.exp(-3.8 * t / max(duration, 0.01))
            v = math.sin(2 * math.pi * f * t) + 0.46 * math.sin(2 * math.pi * f * 2.01 * t)
        else:
            env = min(1, t * 60) * min(1, (duration - t) * 14)
            v = math.sin(2 * math.pi * f * t)
        buf[a + j] += gain * env * v


def noise(buf: list[float], start: float, duration: float, gain: float, decay=5.0) -> None:
    a, n = int(start * RATE), int(duration * RATE)
    last = 0.0
    for j in range(n):
        if a + j >= len(buf):
            break
        last = last * 0.72 + RNG.uniform(-1, 1) * 0.28
        buf[a + j] += gain * last * math.exp(-decay * j / max(n, 1))


def effect(name: str, duration: float, tones=(), noises=()) -> None:
    buf = [0.0] * int(duration * RATE)
    for start, length, midi, gain, shape in tones:
        add_tone(buf, start, length, midi, gain, shape)
    for start, length, gain, decay in noises:
        noise(buf, start, length, gain, decay)
    write(name, buf)


def sizzle() -> None:
    """Soft, steady frying hiss with tiny fat bubbles and no low impact."""
    duration = 1.25
    buf = [0.0] * int(duration * RATE)
    rng = random.Random(260606)
    low = 0.0
    smooth = 0.0
    bubbles = [int((0.12 + i * 0.075 + rng.random() * 0.045) * RATE) for i in range(12)]
    for j in range(len(buf)):
        t = j / RATE
        raw = rng.uniform(-1, 1)
        low = low * 0.985 + raw * 0.015
        smooth = smooth * 0.35 + (raw - low) * 0.65
        envelope = min(1.0, t / 0.09, (duration - t) / 0.18)
        buf[j] = smooth * 0.12 * max(0.0, envelope)
        for start in bubbles:
            age = j - start
            if 0 <= age < 75:
                buf[j] += 0.035 * math.exp(-age / 17) * math.sin(2 * math.pi * 2300 * age / RATE)
    write("Sizzle", buf)


def music() -> None:
    # Original 8-bar, 4/4 theme. The final chord resolves to the first chord.
    beat = 60 / 116
    bars = [
        (60, 64, 67), (57, 60, 64), (62, 65, 69), (55, 59, 62),
        (60, 64, 67), (57, 60, 64), (53, 57, 60), (55, 59, 62),
    ]
    length = 8 * 4 * beat
    buf = [0.0] * int(length * RATE)
    melody = [72, 76, 79, 76, 72, 74, 76, 72, 69, 72, 76, 72, 74, 72, 69, 67,
              72, 76, 79, 81, 79, 76, 74, 72, 69, 72, 77, 76, 74, 71, 67, 72]
    for bar, chord in enumerate(bars):
        start = bar * 4 * beat
        add_tone(buf, start, 1.5 * beat, chord[0] - 24, 0.11, "sine")
        add_tone(buf, start + 2 * beat, 1.5 * beat, chord[0] - 24, 0.10, "sine")
        for b in range(4):
            add_tone(buf, start + b * beat, 0.55 * beat, chord[b % 3], 0.075)
            if b in (1, 3):
                noise(buf, start + b * beat, 0.09, 0.028, 12)
            add_tone(buf, start + b * beat, 0.40 * beat, melody[bar * 4 + b], 0.12, "bell")
    # Small crossfade at the loop seam prevents a click.
    fade = int(0.08 * RATE)
    for i in range(fade):
        a = i / fade
        buf[-fade + i] = buf[-fade + i] * (1 - a) + buf[i] * a
    write("BasakKitchenLoop", buf)


music()
effect("Pick", .32, [(0, .22, 67, .32, "pluck"), (.08, .22, 72, .24, "bell")])
effect("Place", .30, [(0, .22, 60, .25, "pluck")], [(0, .08, .12, 8)])
effect("Butter", .8, [(0, .5, 76, .10, "bell")], [(0, .75, .32, 2)])
# Keep the original RNG sequence for all other effects when only Sizzle changes.
noise([0.0] * RATE, 0, .95, .50, 1.2)
sizzle()
effect("Flip", .48, [(0.09, .3, 72, .26, "pluck")], [(0, .16, .28, 8)])
effect("Pour", .85, noises=[(0, .75, .20, 1.0), (.17, .5, .16, 2)])
effect("Lift", .40, [(0, .3, 74, .27, "pluck")], [(0, .12, .10, 7)])
effect("Ding", .75, [(0, .65, 79, .36, "bell"), (.08, .55, 84, .24, "bell")])
effect("Warning", .95, [(0, .30, 76, .38, "bell"), (.38, .30, 76, .38, "bell")])
effect("Burnt", .72, [(0, .55, 50, .33, "sine")], [(0, .55, .18, 2)])
effect("Stack", .33, [(0, .23, 64, .24, "pluck")], [(0, .12, .10, 8)])
effect("Sauce", .75, noises=[(0, .65, .24, 2.5)])
effect("Wrap", .9, noises=[(0, .75, .26, 1.7), (.2, .45, .19, 4)])
effect("Trash", .5, [(0, .34, 48, .27, "pluck")], [(0, .16, .18, 6)])
effect("Order", .6, [(0, .34, 72, .25, "bell"), (.16, .36, 76, .27, "bell")])
effect("Cash", .8, [(0, .4, 72, .25, "bell"), (.12, .4, 76, .24, "bell"), (.25, .45, 79, .25, "bell")])
effect("UIClick", .16, [(0, .12, 72, .17, "pluck")])
print(f"Generated {len(list(OUT.glob('*.wav')))} original WAV files in {OUT}")
