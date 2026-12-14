"""Exercise the producer workflow on synthetic PCM. No microphone or models."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import wave
import zipfile

from import_actor import review, script, OUT, np
import guest_voices
import soundfile as sf


def tone(rate, hz, length=1):
    pcm = np.sin(np.arange(rate // 5 * length) * 2 * np.pi * hz / rate) * 7000
    output = io.BytesIO()
    with wave.open(output, "wb") as wav:
        wav.setparams((1, 2, rate, 0, "NONE", ""))
        wav.writeframes(np.pad(pcm, rate // 5).astype("<i2").tobytes())
    return output.getvalue()


def session(*, partial=False, silent=False, unsafe=False, mismatch=False, phrases=None):
    buffer = io.BytesIO()
    main, alt = tone(44100, 0 if silent else 220), tone(48000, 440, 2)
    rows = []
    with zipfile.ZipFile(buffer, "w") as z:
        for p in script() if phrases is None else phrases:
            key = p["id"]
            for n in ([1, 2] if key == "bridge.um" else [1]):
                name = f"audio/{key}.{n:02d}.wav"
                present = not partial or key == "bridge.um"
                rows.append(dict(id=key, take=n, text="bad" if mismatch else p["text"],
                                 file=name if present else None, durationMs=(600 if n==1 else 800) if present else 0))
                if present:
                    z.writestr(name, main if n == 1 else alt)
        if unsafe:
            z.writestr("../name", b"")
        z.writestr("manifest.json", json.dumps(dict(format="rro-actor-v1", lines=rows)))
    return buffer


class ImportTest(unittest.TestCase):
    def test_customer_recordings_survive_old_studio_zips(self):
        old = [
            dict(id="tone.warm", text="Welcome in! How’s your day?"),
            dict(id="bridge.um", text="Um…"),
            dict(id="tone.playful", text="Hungry enough to take on our chef?"),
            dict(id="tone.direct", text="What can I get you?"),
            dict(id="tone.formal", text="Welcome. May I offer you a drink?"),
        ]
        current = [dict(id="bridge.the", text="The", pauseMs=1000), dict(old[1], pauseMs=1000)]
        with patch("import_actor.script", return_value=current), tempfile.TemporaryDirectory() as tmp:
            for skipped in (False, True):
                with self.subTest(skipped=skipped), redirect_stdout(io.StringIO()) as report:
                    old_zip = session(phrases=old, partial=skipped)
                    review(old_zip, variants=True)
                    self.assertEqual(report.getvalue().splitlines(), [
                        "1/2 phrases ready (2 takes)", "Missing or unusable: bridge.the"])
                    with self.assertRaisesRegex(ValueError, "No such recording"):
                        review(old_zip, picks=["tone.direct=1"])
            with redirect_stdout(io.StringIO()):
                bank = Path(tmp, "customer.bank")
                review(session(phrases=current), bank, variants=True)
                raw = bank.read_bytes()
                entries = json.loads(raw[4:4 + struct.unpack("<I", raw[:4])[0]])
                self.assertEqual(set(entries), {"bridge.the", "bridge.um"})
            for bad in [dict(old[0], text="Different greeting"), dict(old[0], id="tone.other"), old[0]]:
                with self.assertRaisesRegex(ValueError, "script row"):
                    review(session(phrases=[*old, bad], partial=True))

    def test_full_review(self):
        with tempfile.TemporaryDirectory() as tmp, redirect_stdout(io.StringIO()):
            bank = Path(tmp, "review.bank")
            review(session(), bank, ["bridge.um=2"])
            with self.assertRaises(ValueError):
                review(session(partial=True), bank)
            raw = bank.read_bytes()
            start = 4 + struct.unpack("<I", raw[:4])[0]
            entries = json.loads(raw[4:start])
            self.assertEqual(len(entries), len(script()))
            for p in script():
                text, pos, size, ms, pause = entries[p["id"]]
                pcm, rate = sf.read(io.BytesIO(raw[start+pos:start+pos+size]))
                self.assertEqual((rate, pcm.ndim, text, pause), (24000, 1, p["text"], p["pauseMs"]))
                self.assertTrue(200 < ms < 700)
                self.assertAlmostEqual(ms, len(pcm) / 24, delta=2)
                hz = np.argmax(abs(np.fft.rfft(pcm))) * rate / len(pcm)
                self.assertAlmostEqual(hz, 440 if p["id"] == "bridge.um" else 220, delta=3)

    def test_variant_timing(self):
        with tempfile.TemporaryDirectory() as tmp, redirect_stdout(io.StringIO()):
            bank = Path(tmp, "review.bank")
            review(session(), bank, variants=True)
            with patch.object(guest_voices, "OUT", Path(tmp)):
                guest_voices.verify("review")
            raw = bank.read_bytes()
            start = 4 + struct.unpack("<I", raw[:4])[0]
            entries = json.loads(raw[4:start])
            _, pos, size, ms, _, alternates = entries["bridge.um"]
            self.assertEqual(len(alternates), 1)
            self.assertEqual(len(entries["lead.have"]), 5)
            for (offset, length), expected in zip([(pos, size), *alternates], [220, 440]):
                pcm, rate = sf.read(io.BytesIO(raw[start+offset:start+offset+length]))
                self.assertAlmostEqual(ms, len(pcm) / 24, delta=2)
                hz = np.argmax(abs(np.fft.rfft(pcm))) * rate / len(pcm)
                self.assertAlmostEqual(hz, expected, delta=3)

    def test_checks_and_incomplete_export(self):
        with tempfile.TemporaryDirectory() as tmp, redirect_stdout(io.StringIO()) as report:
            bank = Path(tmp, "review.bank")
            review(session(partial=True))
            self.assertIn(f"1/{len(script())} phrases ready", report.getvalue())
            review(session(partial=True, silent=True))
            self.assertIn("Retake audio/bridge.um.01.wav", report.getvalue())
            with self.assertRaisesRegex(ValueError, "complete voice"):
                review(session(partial=True), bank)
            with self.assertRaisesRegex(ValueError, "unsafe"):
                review(session(partial=True, unsafe=True))
            with self.assertRaisesRegex(ValueError, "script row"):
                review(session(partial=True, mismatch=True))
            self.assertFalse(bank.exists())
            with self.assertRaisesRegex(ValueError, "outside"):
                review(session(partial=True), OUT / "test.bank")


if __name__ == "__main__":
    unittest.main()
