# Review a guest voice

Send [Voice Studio](../../docs/voice/RRO-Voice-Studio.html) as a downloaded file. [The companion script](../../docs/voice/RRO-Voice-Script.csv) separates the silent lead-in and follow-up from the actual words. Plan for 567 reads per voice, including 14 alternate takes. The actor can record different lengths up to 7.75 seconds apiece. Keep short quiet edges, especially before and after soft consonants. **Test order** plays real takes together with a one-second pause between phrases and a 60 ms join around short words such as “the”.

Before updating, export a safety copy. The studio matches existing guest takes by clip ID, take number and text. Reopen the same local file in the same browser profile, or use **Resume ZIP** to import a prior backup as a separate session. Choose **Unrecorded** to skip completed takes. A complete 450-read script brings across all 446 customer takes. The four former server greetings stay in the original backup. Record the 121 additions and export the combined ZIP. Never match by row number.

The studio captures mono 48 kHz PCM16 WAV. With **Light** enabled, `audio/` holds processed recordings and `originals/` keeps the untouched microphone takes. The filter reduces low rumble and stationary background noise locally. Interruptions and overlapping speech usually need a retake. **Off** puts only raw recordings in `audio/`. Resume a Light ZIP in the studio to retrieve the originals, change the setting to Off and re-export. The importer always uses `audio/`. The studio uses no external audio service.

Keep the actor’s original ZIP outside source control, for example in `run/voice/`. Run these commands from the project root. The local audio environment already includes the dependencies. A clean machine needs `numpy`, `av==16.1.0` and `soundfile==0.13.1`. No speech model or network connection is used for import.

1. Check the ZIP. A partial session lists missing lines. Listen to the WAVs and request pickups by phrase ID. This check compares the manifest with the script and flags silent, unusually long or possibly clipped audio. A human still needs to verify the words and delivery.

   ```powershell
   py -3.12 tools/audio/import_actor.py run/voice/session.zip
   ```

2. Build a review copy once every phrase has a usable recording. Use `--variants` to include alternate readings. Both the game and menu demo vary these between orders and avoid immediate repeats. Each reading keeps its original pace. Shorter takes get silence at the end so the next phrase always starts on time.

   ```powershell
   py -3.12 tools/audio/import_actor.py run/voice/session.zip --out run/voice/review/m1.bank --variants
   ```

   Add `--take bridge.um=2` to pin one phrase to a specific take. Repeat for other phrases as needed. Omitting `--variants` uses take 1 for every unpinned line.

   The importer trims edge silence, levels the voice and encodes mono 24 kHz Ogg Vorbis. It refuses existing files and the live guest directory. Keep the original WAVs for future edits. Use **Load voices** in the menu demo to audition a review bank named `m1.bank` through `m3.bank` or `f1.bank` through `f3.bank`. Try a drink and a main with M1 to hear the “Uh, and…” variations.

3. After approval, a developer can assign the reviewed bank to a cast slot in `apps/client-godot/assets/sound/guests/`. Run `node tools/menu/generate.mjs --portable` after changing a voice to refresh server timing, captions and the demo. Verify with `py -3.12 tools/audio/guest_voices.py --verify`. Running the synthetic voice generator without `--verify` rewrites all six banks.

Run `py -3.12 tools/audio/test_import_actor.py` for a synthetic round trip with no actor files.
