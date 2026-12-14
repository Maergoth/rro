"""Bake quiet, unintelligible table chatter from the six bundled cast members.

Run with py -3.12 tools/audio/table_murmurs.py and the audio environment
described in ACTOR_IMPORT.md. Never open a private review or local guest bank.
"""
import io
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BANKS = ROOT / "apps/client-godot/assets/sound/guests"
sys.path.insert(0, str(ROOT / "run/voice/py"))
import numpy as np
import soundfile as sf

RATE = 24000
rng = np.random.default_rng(8479)


def stock_phrases(cast):
    raw = (BANKS / (cast + ".bank")).read_bytes()
    base = struct.unpack("<I", raw[:4])[0] + 4
    for row in json.loads(raw[4:base]).values():
        if row[3] < 1400:
            continue
        start = base + row[1]
        clip, rate = sf.read(io.BytesIO(raw[start:start + row[2]]))
        assert rate == RATE and clip.ndim == 1
        yield clip


def lowpass(hz):
    t = np.arange(-180, 181)
    kernel = np.sinc(2 * hz * t / RATE) * np.hanning(len(t))
    return kernel / kernel.sum()


def murmur(phrases, syllables):
    # Preserve natural inflection and envelope within a syllable. Cut across
    # unrelated lines so no overheard fragment resembles a real guest request.
    overlap = int(.026 * RATE)
    fade = np.sin(np.linspace(0, np.pi / 2, overlap)) ** 2
    result = np.zeros(overlap)
    for _ in range(syllables):
        voice = phrases[rng.integers(len(phrases))]
        length = int(rng.uniform(.145, .264) * RATE)
        start = rng.integers(1400, len(voice) - length - 1400)
        part = voice[start:start + length].copy()
        part[:overlap] *= fade
        part[-overlap:] *= fade[::-1]
        result[-overlap:] += part[:overlap]
        result = np.concatenate((result, part[overlap:]))
        if rng.random() < .2:
            result = np.pad(result, (0, int(rng.uniform(.06, .22) * RATE)))
    # Keep vowels and room tone, suppress consonants. Soft shoulders avoid
    # a sudden cut when another guest begins talking.
    result = np.convolve(result, lowpass(rng.uniform(480, 710)) - lowpass(80), mode="same")
    envelope = np.linspace(0., 1., RATE // 8)
    result[:len(envelope)] *= envelope
    result[-len(envelope):] *= envelope[::-1]
    result *= min(.096 / np.sqrt(np.mean(result ** 2)), .85 / abs(result).max())
    stream = io.BytesIO()
    sf.write(stream, result, RATE, format="OGG", subtype="VORBIS", compression_level=.35)
    return stream.getvalue()


def build():
    data = bytearray()
    for cast in ["m1", "f1", "m2", "f2", "m3", "f3"]:
        phrases = list(stock_phrases(cast))
        for count in [5, 8, 10, 12, 6, 9, 13, 15]:
            audio = murmur(phrases, count)
            data.extend(struct.pack("<I", len(audio)))
            data.extend(audio)
    (BANKS / "murmurs.bank").write_bytes(data)
    print(f"48 table murmurs, {len(data):,} bytes")


if __name__ == "__main__":
    build()
