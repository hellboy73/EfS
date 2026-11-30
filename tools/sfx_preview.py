"""Listen to a sound effect before it goes into src/sfx.s.

    python tools/sfx_preview.py            -> sfx_preview/*.wav

Each candidate is written exactly as an sfx.s step program - (frames, MIDI note,
volume 0-15) - one list per tone voice of the effects PSG, and rendered the way
the SN76489 plays it: a square wave per voice, the pitch and the volume changed
once a frame (60.317 Hz), the volume 2 dB a step below 15. Not the chip's exact
divider rounding or its output filter - close enough to choose by ear.

Today: the DISCOVERY sound (open_questions.md F11) - a low, modulated alarm,
like an air-raid siren, for the scenario's firsts. Not in the game yet.
"""
import math
import struct
import wave
from pathlib import Path

FPS = 60.317
RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "sfx_preview"


def glide(a, b, per, vols=None):
    """Steps from note a to note b, one semitone every `per` frames."""
    d = 1 if b >= a else -1
    notes = list(range(a, b + d, d))
    out = []
    for i, n in enumerate(notes):
        v = vols[i] if vols else 12
        out.append((per, n, v))
    return out


def ramp(a, b, n):
    return [round(a + (b - a) * i / max(1, n - 1)) for i in range(n)]


def render(voices, name):
    """voices: list of step programs, mixed. Writes OUT/name.wav, returns seconds."""
    tracks = []
    for prog in voices:
        s = []
        phase = 0.0
        for frames, note, vol in prog:
            n = int(round(frames * RATE / FPS))
            f = 440.0 * 2 ** ((note - 69) / 12)
            amp = 0.0 if vol <= 0 else 10 ** (-(15 - vol) * 2 / 20)
            for _ in range(n):
                phase = (phase + f / RATE) % 1.0
                s.append(amp if phase < 0.5 else -amp)
        tracks.append(s)
    n = max(len(t) for t in tracks)
    mix = [sum(t[i] if i < len(t) else 0.0 for t in tracks) / max(2, len(tracks)) for i in range(n)]
    OUT.mkdir(exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x)) * 26000)) for x in mix))
    return n / RATE


# --- the candidates -------------------------------------------------------------
LO, HI = 45, 57                         # A2 (the effects PSG's lowest) .. A3

# 1. SIREN: the air-raid one, slowed and low - twice up an octave and back.
up = glide(LO, HI, 3, ramp(9, 13, 13))
down = glide(HI, LO, 3, ramp(13, 9, 13))
last = glide(HI, LO, 3, ramp(13, 3, 13))
siren = up + [(8, HI, 13)] + down + up + [(8, HI, 13)] + last

# 2. KLAXON: two low tones a fourth apart, each with a fast semitone warble.
def warble(n, frames, vol):
    return [(2, n + (i & 1), vol) for i in range(frames // 2)]
klaxon = (warble(45, 14, 12) + warble(50, 14, 12)) * 3 + [(6, 45, 6), (6, 45, 3)]

# 3. THROB: the siren's glide on two voices a semitone apart - they beat at ~6 Hz,
#    an uneasy pulse under the sweep (needs two of the three tone voices).
g = glide(LO, 52, 3, ramp(10, 13, 8)) + [(6, 52, 13)] + glide(52, LO, 3, ramp(13, 10, 8))
throb_a = g + g + [(10, LO, 6), (10, LO, 2)]
throb_b = [(f, n + 1, v) for f, n, v in throb_a]

# 4. SIREN + FIX: one quicker sweep, then a sonar ping and its echo - "found it".
sweep = glide(LO, HI, 2, ramp(9, 13, 13)) + [(6, HI, 13)] + glide(HI, LO, 2, ramp(13, 6, 13))
ping = [(2, 81, 13)] + [(4, 81, v) for v in (11, 9, 7, 5, 3, 1)]
echo = [(2, 81, 7)] + [(4, 81, v) for v in (5, 4, 3, 2, 1)]
siren_fix = sweep + [(4, 45, 0)] + ping + [(10, 45, 0)] + echo

CANDIDATES = {
    "1_syrena": [siren],
    "2_klakson": [klaxon],
    "3_pulsowanie": [throb_a, throb_b],
    "4_syrena_namiar": [siren_fix],
}

if __name__ == "__main__":
    for name, voices in CANDIDATES.items():
        secs = render(voices, name)
        steps = sum(len(v) for v in voices)
        frames = max(sum(f for f, _, _ in v) for v in voices)
        print(f"{name:18} {secs:4.2f} s  {frames:3} frames  {steps:3} steps "
              f"(~{3 * steps + 2} B as an sfx.s program)")
    print(f"-> {OUT}")
