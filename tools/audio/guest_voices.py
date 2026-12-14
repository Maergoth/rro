"""Render the guest speech dictionary offline. Run from the repository root.

py -3.12 -m pip install --target run/voice/py kokoro-onnx==0.5.0 soundfile==0.13.1 av==16.1.0
py -3.12 tools/audio/guest_voices.py --fetch
py -3.12 tools/audio/guest_voices.py --verify

Only --fetch downloads the two public model files. Text never leaves this
machine. Plain invocation reuses verified models and a local cache of takes.
The game reads only the six .bank files, with no inference dependency.
"""
from __future__ import annotations

import argparse
import hashlib
import io
import json
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import struct
import sys
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / "run/voice"
OUT = ROOT / "apps/client-godot/assets/sound/guests"
SCRIPT = ROOT / "packages/game-data/menu/speech.json"
RELEASE = "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
MODEL = "kokoro-v1.0.int8.onnx"
VOICES = "voices-v1.0.bin"
CHECKSUMS = {
    MODEL: "6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb",
    VOICES: "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d",
}
# Different underlying voices. Keep moderate tempo variation between guests.
CAST = {"m1": ("am_michael", 1.06), "m2": ("am_fenrir", 1.03),
        "m3": ("bm_george", 1.06), "f1": ("af_heart", 1.05),
        "f2": ("af_bella", 1.02), "f3": ("bf_emma", 1.06)}
sys.path.insert(0, str(WORK / "py"))


def models(fetch):
    WORK.mkdir(parents=True, exist_ok=True)
    for name, digest in CHECKSUMS.items():
        model = WORK / name
        if not model.exists() and fetch:
            with urlopen(RELEASE + name, timeout=120) as response:
                raw = response.read()
            if hashlib.sha256(raw).hexdigest() != digest:
                raise ValueError(f"Download failed verification for {name}")
            model.write_bytes(raw)
        if not model.exists() or hashlib.sha256(model.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Missing or invalid model {name}. Check run/voice and use --fetch.")


def engine():
    import onnxruntime as ort
    from kokoro_onnx import Kokoro
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    options.add_session_config_entry("session.intra_op.allow_spinning", "0")
    session = ort.InferenceSession(str(WORK / MODEL), options, providers=["CPUExecutionProvider"])
    return Kokoro.from_session(session, str(WORK / VOICES))


def render(model, voice, speed, text):
    import numpy as np
    import soundfile as sf
    samples, rate = model.create(text, voice=voice, speed=speed,
                                 lang="en-us" if voice.startswith("a") else "en-gb",
                                 trim=False)
    # Discard model padding, preserve quiet onset consonants and avoid
    # clicks at both ends. The player adds deliberate gaps between phrases.
    samples = np.asarray(samples).reshape(-1)
    audible = np.flatnonzero(np.abs(samples) > .007)
    if len(audible) < 80:
        raise ValueError(f"Silent take {voice} / {text}")
    samples = samples[max(0, audible[0] - 720):audible[-1] + 1100].copy()
    rms = np.sqrt((samples ** 2).mean())
    samples *= min(.117 / rms, .91 / abs(samples).max())
    ramp = np.linspace(0., 1., 144)
    samples[:144] *= ramp
    samples[-144:] *= ramp[::-1]
    out = io.BytesIO()
    sf.write(out, samples, rate, format="OGG", subtype="VORBIS", compression_level=.55)
    return out.getvalue()


def script():
    data = json.loads(SCRIPT.read_text(encoding="utf-8"))
    if set(CAST) != {row["id"] for row in data["voices"]}:
        raise ValueError("Every voice in speech.json needs a model in CAST")
    rows = data["fragments"]
    if len(rows) != len({row["id"] for row in rows}):
        raise ValueError("Duplicate speech ids")
    return rows


def take_text(row):
    phrase = row.get("spoken", row["text"]).replace("…", ",").replace("’", "'").strip()
    # eSpeak's default vowel for "basted" sounds like the a in "cat".
    phrase = phrase.replace("Butter-basted", "Butter baysted")
    punctuation = "," if row["kind"] in ("lead", "bridge") else "."
    return phrase if phrase[-1] in ".,!?" else phrase + punctuation


def fit_beat(data, row):
    """Shorten drawn-out takes without changing the speaker's pitch."""
    import av
    import numpy as np
    import soundfile as sf
    raw, rate = sf.read(io.BytesIO(data), dtype="float32")
    # Keep natural syllable lengths. Only rein in a genuinely drawn-out take.
    ceiling = .45 * len(row["text"].split()) + .18
    ratio = min(1.12, len(raw) / rate / ceiling)
    if ratio < 1.045:
        return data
    graph = av.filter.Graph()
    src = graph.add_abuffer(sample_rate=rate, format="flt", layout="mono")
    graph.link_nodes(src, graph.add("atempo", f"{ratio:.5f}"), graph.add("abuffersink"))
    graph.configure()
    frame = av.AudioFrame.from_ndarray(raw[None, :], format="flt", layout="mono")
    frame.sample_rate = rate
    frame.pts = 0
    graph.push(frame)
    graph.push(None)
    samples = []
    while True:
        try:
            samples.append(graph.pull().to_ndarray()[0])
        except av.error.EOFError:
            break
    pcm = np.concatenate(samples)
    pcm[-120:] *= np.linspace(1., 0., 120)
    pcm *= min(1., .92 / abs(pcm).max())
    out = io.BytesIO()
    sf.write(out, pcm, rate, format="OGG", subtype="VORBIS", compression_level=.55)
    return out.getvalue()


def verify(key):
    import numpy as np
    import soundfile as sf
    raw = (OUT / (key + ".bank")).read_bytes()
    header = struct.unpack("<I", raw[:4])[0] + 4
    entries = json.loads(raw[4:header])
    assert set(entries) == {r["id"] for r in script()}
    total = 0
    for row in script():
        item = row["id"]
        entry = entries[item]
        text, pos, size, ms, pause = entry[:5]
        assert text == row["text"]
        assert pause == row["pauseMs"]
        alternatives = entry[5] if len(entry) > 5 else []
        for start, length in [(pos, size), *alternatives]:
            assert start >= 0 and length > 0 and header + start + length <= len(raw), item
            pcm, sr = sf.read(io.BytesIO(raw[header + start:header + start + length]))
            assert sr == 24000 and pcm.ndim == 1 and np.isfinite(pcm).all()
            assert .02 < np.sqrt((pcm ** 2).mean()) < .25 and abs(pcm).max() < 1.1, item
            assert 90 < ms < 8000 and abs(ms - len(pcm) * 1000 / sr) <= 2, item
        total += ms
    print(f"{key} verified {len(entries)} clips, {total/1000:.1f}s, {len(raw):,} bytes", flush=True)


def produce(key):
    import soundfile as sf
    voice, speed = CAST[key]
    folder = WORK / "takes" / key
    folder.mkdir(exist_ok=True, parents=True)
    records, body, synthesizer = {}, bytearray(), None
    for i, row in enumerate(script()):
        text = take_text(row)
        stamp = hashlib.sha256(f"v1/{voice}/{speed}/{text}".encode()).hexdigest()
        take = folder / (stamp + ".ogg")
        if not take.exists():
            synthesizer = synthesizer or engine()
            take.write_bytes(render(synthesizer, voice, speed, text))
        data = fit_beat(take.read_bytes(), row)
        length = round(sf.info(io.BytesIO(data)).duration * 1000)
        records[row["id"]] = [row["text"], len(body), len(data), length, row["pauseMs"]]
        body.extend(data)
        if i % 30 == 0:
            print(key, i + 1, row["id"], length, flush=True)
    # Length-prefixed UTF-8 JSON followed by seekable, individually
    # decodable Ogg streams. Never load the full corpus to play a sentence.
    header = json.dumps(records, ensure_ascii=False, separators=(",", ":")).encode()
    temp = folder / (key + ".bank")
    temp.write_bytes(struct.pack("<I", len(header)) + header + body)
    temp.replace(OUT / temp.name)
    verify(key)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fetch", action="store_true")
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("--jobs", type=int, default=3)
    args = parser.parse_args()
    if args.verify:
        for name in CAST:
            verify(name)
    else:
        models(args.fetch)
        OUT.mkdir(exist_ok=True, parents=True)
        with ProcessPoolExecutor(max_workers=args.jobs) as pool:
            list(pool.map(produce, CAST))
