"""Check a Voice Studio ZIP, or make a new, uninstalled guest bank for review."""
import argparse
from contextlib import ExitStack
import io
import json
from pathlib import Path
import struct
import subprocess
import wave
import zipfile

from guest_voices import OUT, script  # Also makes the local run/voice/py packages available.
import numpy as np


# The first studio exported these rows even if the actor skipped them. Accept
# only those exact legacy prompts, and never put them in a customer's voice.
RETIRED_GREETINGS = {
    "tone.warm": "Welcome in! How’s your day?",
    "tone.playful": "Hungry enough to take on our chef?",
    "tone.direct": "What can I get you?",
    "tone.formal": "Welcome. May I offer you a drink?",
}


def manifest(archive, phrases):
    # Never extract the archive. Only open exact names derived from the game script.
    members = archive.infolist()
    names = {m.filename for m in members}
    if (len(names) != len(members) or len(members) > 3 * len(phrases) + 10 or
            sum(m.file_size for m in members) > 768 * 1024**2):
        raise ValueError("Duplicate ZIP members or oversized recording session")
    for m in members:
        if (m.filename != m.orig_filename or "\\" in m.filename or ":" in m.filename or
                any(p in ("", ".", "..") for p in m.filename.rstrip("/").split("/")) or
                m.file_size > 8 * 1024**2 or m.flag_bits & 1 or
                m.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)):
            raise ValueError("Unsupported or unsafe ZIP member")
    if "manifest.json" not in names or archive.getinfo("manifest.json").file_size > 1024**2:
        raise ValueError("Expected manifest.json at the root of a Voice Studio ZIP")
    data = json.loads(archive.read("manifest.json").decode("utf-8-sig"))
    if (not isinstance(data, dict) or data.get("format") not in ("rro-actor-v1", "rro-actor-v2") or
            not isinstance(data.get("lines"), list)):
        raise ValueError("Unknown recording format")
    compact = data["format"] == "rro-actor-v2"
    if compact and data.get("noiseReduction") not in ("off", "light"):
        raise ValueError("Invalid noise reduction setting")
    extension = "flac" if compact else "wav"
    takes = {}
    files = set()
    texts = {**RETIRED_GREETINGS, **{key: phrase["text"] for key, phrase in phrases.items()}}
    for row in data["lines"]:
        if not isinstance(row, dict):
            raise ValueError("Invalid script row")
        key, n = row.get("id"), row.get("take")
        if (not isinstance(key, str) or key not in texts or row.get("text") != texts[key]
                or type(n) is not int or n not in (1, 2, 3) or (key, n) in takes
                or (key in RETIRED_GREETINGS and n != 1)):
            raise ValueError(f"Unknown, changed or duplicate script row {key!r}")
        filename = f"audio/{key}.{n:02d}.{extension}"
        if row.get("file") is not None:
            if row["file"] != filename or filename not in names:
                raise ValueError(f"Expected {filename}")
            files.add(filename)
        takes[key, n] = row
    if files != {name for name in names if name.startswith("audio/") and name != "audio/"}:
        raise ValueError("Unlisted audio in ZIP")
    if compact and names - files - {"manifest.json", "script.csv", "audio/"}:
        raise ValueError("Unexpected files in compact ZIP")
    # Legacy Light sessions already have the processed WAVs in audio/.
    return ({pair: row for pair, row in takes.items() if pair[0] in phrases},
            compact and data["noiseReduction"] == "light")


def decode_flac(raw, filename):
    """Bound the decoded size before reading samples, even for highly compressed silence."""
    import soundfile as sf

    if not raw.startswith(b"fLaC"):
        raise ValueError(f"Invalid FLAC in {filename}")
    try:
        with sf.SoundFile(io.BytesIO(raw)) as source:
            rate, frames = source.samplerate, source.frames
            if (source.format != "FLAC" or source.subtype != "PCM_16" or source.channels != 1
                    or not 8000 <= rate <= 96000 or not 0 < frames <= 13 * rate):
                raise ValueError(f"{filename} must be mono PCM16 FLAC at 8–96 kHz, up to 13 seconds")
            samples = source.read(frames, dtype="int16")
            if samples.size != frames:
                raise ValueError(f"Truncated FLAC in {filename}")
    except sf.SoundFileError as exc:
        raise ValueError(f"Invalid FLAC in {filename}") from exc
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as wav:
        wav.setparams((1, 2, rate, 0, "NONE", ""))
        wav.writeframes(samples.astype("<i2", copy=False).tobytes())
    return buffer.getvalue()


def start_cleanup():
    helper = Path(__file__).resolve().parent / "studio" / "process-takes.cjs"
    try:
        return subprocess.Popen(["node", str(helper)], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    except FileNotFoundError as exc:
        raise RuntimeError("Install Node.js to import compact ZIPs with Light noise reduction") from exc


def read_take(raw, row, cleanup=None):
    if row["file"].endswith(".flac"):
        raw = decode_flac(raw, row["file"])
        if cleanup is not None:
            # One request per take. The studio filter always preserves the sample count.
            cleanup.stdin.write(raw)
            cleanup.stdin.flush()
            filtered = cleanup.stdout.read(len(raw))
            if len(filtered) != len(raw) or filtered[:44] != raw[:44]:
                raise RuntimeError(f"Light noise reduction failed for {row['file']}")
            raw = filtered
    with wave.open(io.BytesIO(raw), "rb") as wav:
        rate = wav.getframerate()
        if wav.getnchannels() != 1 or wav.getsampwidth() != 2 or not 8000 <= rate <= 96000:
            raise ValueError(f"{row['file']} must be mono PCM16 at 8–96 kHz")
        frames = wav.getnframes()
        ms = row.get("durationMs")
        if type(ms) not in (int, float) or not abs(ms - 1000 * frames / rate) <= 2:
            raise ValueError(f"Incorrect duration for {row['file']}")
        samples = np.frombuffer(wav.readframes(frames), dtype="<i2").astype("float32") / 32768
        if samples.size != frames:
            raise ValueError(f"Truncated WAV in {row['file']}")
    # Find the active region in 10 ms blocks, leaving room for soft consonants.
    if samples.size < rate * .09:
        raise ValueError(f"Too short to play {row['file']}")
    samples -= samples.mean()
    block = rate // 100
    levels = np.sqrt(np.mean(samples[:samples.size // block * block].reshape(-1, block)**2, axis=1))
    active = np.flatnonzero(levels > max(.001, levels.max() * .03))
    if not len(active):
        return None, rate
    return samples[max(0, active[0] - 6) * block:(active[-1] + 10) * block], rate


def prepare(samples, rate):
    import av

    frame = av.AudioFrame.from_ndarray(samples.reshape(1, -1), format="flt", layout="mono")
    frame.sample_rate = rate
    resampler = av.AudioResampler(format="flt", layout="mono", rate=24000)
    frames = resampler.resample(frame) + resampler.resample(None)
    pcm = np.concatenate([f.to_ndarray()[0] for f in frames])
    pcm *= min(.117 / np.sqrt(np.mean(pcm**2)), .91 / np.max(np.abs(pcm)))
    fade = np.linspace(0, 1, 144)
    pcm[:144] *= fade
    pcm[-144:] *= fade[::-1]
    return pcm


def pack(phrase, readings, body):
    import soundfile as sf

    # All readings of one phrase must occupy the same slot in the server's
    # timeline. Keep the performance intact and pad only the tail.
    frames = max(map(len, readings))
    spans = []
    for pcm in readings:
        out = io.BytesIO()
        sf.write(out, np.pad(pcm, (0, frames - len(pcm))), 24000,
                 format="OGG", subtype="VORBIS", compression_level=.55)
        spans.append([len(body), out.tell()])
        body.extend(out.getvalue())
    entry = [phrase["text"], *spans[0], round(frames / 24), phrase["pauseMs"]]
    if len(spans) > 1:
        entry.append(spans[1:])
    return entry


def review(source, out=None, picks=(), variants=False):
    if out and (out.suffix.lower() != ".bank" or out.resolve().is_relative_to(OUT.resolve()) or out.exists()):
        raise ValueError("Choose a new .bank file outside the game's guest directory")
    phrases = {p["id"]: p for p in script()}
    choices = {}
    index, body, missing = {}, bytearray(), []
    total = 0
    with zipfile.ZipFile(source) as archive, ExitStack() as stack:
        takes, light = manifest(archive, phrases)
        for pick in picks:
            key, _, n = pick.partition("=")
            if n not in ("1", "2", "3") or not takes.get((key, int(n)), {}).get("file"):
                raise ValueError(f"No such recording {pick!r}")
            choices[key] = int(n)
        cleanup = stack.enter_context(start_cleanup()) if light else None
        for key, phrase in phrases.items():
            readings = []
            for n in (1, 2, 3):
                row = takes.get((key, n))
                if not row or not row.get("file"):
                    continue
                samples, rate = read_take(archive.read(row["file"]), row, cleanup)
                if samples is None or not 90 < round(len(samples) * 1000 / rate) < 8000:
                    print(f"Retake {row['file']} (silent or outside the game's duration range)")
                    continue
                if np.count_nonzero(np.abs(samples) >= .999) >= 6:
                    print(f"Review {row['file']} for possible clipping")
                if n == choices.get(key, 1) or (variants and key not in choices):
                    readings.append((samples, rate))
            total += len(readings)
            if not readings:
                missing.append(key)
            elif out:
                index[key] = pack(phrase, [prepare(*take) for take in readings], body)
    print(f"{len(phrases)-len(missing)}/{len(phrases)} phrases ready ({total} takes)")
    if missing:
        print("Missing or unusable:", ", ".join(missing))
        if out:
            raise ValueError("A complete voice is required to build a bank")
    if out:
        header = json.dumps(index, ensure_ascii=False, separators=(",", ":")).encode()
        out.parent.mkdir(parents=True, exist_ok=True)
        with out.open("xb") as bank:
            bank.write(struct.pack("<I", len(header)) + header + body)
        print(f"Review bank saved to {out}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("session", type=Path)
    parser.add_argument("--out", type=Path, help="Write a complete bank to a new path")
    parser.add_argument("--variants", action="store_true", help="Rotate usable alternate readings during playback")
    parser.add_argument("--take", action="append", default=[], metavar="ID=N",
                        help="Pin a phrase to one take, e.g. bridge.um=2 (repeatable)")
    args = parser.parse_args()
    try:
        review(args.session, args.out, args.take, args.variants)
    except (ValueError, OSError, RuntimeError, EOFError, wave.Error, zipfile.BadZipFile) as exc:
        parser.error(str(exc))
