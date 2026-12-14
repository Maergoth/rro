# Review a guest voice

Send [Voice Studio](../../docs/voice/RRO-Voice-Studio.html) as a downloaded file. [The companion script](../../docs/voice/RRO-Voice-Script.csv) separates the silent lead-in and follow-up from the actual words. Plan for 567 reads per voice, including 14 alternate takes. The actor can record different lengths up to 7.75 seconds apiece. Keep short quiet edges, especially before and after soft consonants. **Test order** plays real takes together with a one-second pause between phrases and a 60 ms join around short words such as “the”.

Before updating, export a safety copy. The studio matches existing guest takes by clip ID, take number and text. Reopen the same local file in the same browser profile, or use **Resume ZIP** to import a prior backup as a separate session. Choose **Unrecorded** to skip completed takes. A complete 450-read script brings across all 446 customer takes. The four former server greetings stay in the original backup. Record the 121 additions and export the combined ZIP. Never match by row number.

Voice Studio records mono 48 kHz PCM16. **Light** reduces low rumble and steady background noise. **Off** uses the original signal. Interruptions and overlapping speech usually need a retake.

| Session → ZIP format | Files in the ZIP | How Light is applied |
| --- | --- | --- |
| Compact (default, v2) | One lossless original per take in `audio/*.flac` | The studio and producer importer read the setting in `manifest.json` and run the same local filter. Listening directly to the FLAC plays the original. |
| WAV (v1) | `audio/*.wav`, plus `originals/*.wav` when Light is on | The studio processes `audio/` during export. The importer reads it as delivered. |

Both ZIPs include the script and can be resumed without losing the originals. **Resume ZIP** opens the old backup as a separate session. Select **Export ZIP** to compress it. Send a WAV ZIP if the producer uses an older importer.

Keep the actor’s original ZIP outside source control, for example in `run/voice/`. Run these commands from the project root. The local audio environment already includes the dependencies. A clean machine needs `numpy`, `av==16.1.0` and `soundfile==0.13.1`. For Compact with Light, the producer also needs Node.js on PATH to run `studio/process-takes.cjs`. Actors only need the HTML file. No speech model or network connection is used for import.

1. Check the ZIP. A partial session lists missing lines. Listen to the takes in the studio and request pickups by phrase ID. This check compares the manifest with the script and flags silent, unusually long or possibly clipped audio. A human still needs to verify the words and delivery.

   ```powershell
   py -3.12 tools/audio/import_actor.py run/voice/session.zip
   ```

2. Build a review copy once every phrase has a usable recording. Use `--variants` to include alternate readings. Both the game and menu demo vary these between orders and avoid immediate repeats. Each reading keeps its original pace. Shorter takes get silence at the end so the next phrase always starts on time.

   ```powershell
   py -3.12 tools/audio/import_actor.py run/voice/session.zip --out run/voice/review/m1.bank --variants
   ```

   Add `--take bridge.um=2` to pin one phrase to a specific take. Repeat for other phrases as needed. Omitting `--variants` uses take 1 for every unpinned line.

   The importer trims edge silence, levels the voice and encodes mono 24 kHz Ogg Vorbis. It refuses existing files and the live guest directory. Keep the original ZIP for future edits.

   To compare a recording with all six cast members, build a private, offline Menu Book. Pass the same bank you created above.

   ```powershell
   node tools/menu/generate.mjs --preview run/voice/review/m1.bank
   ```

   Open the printed HTML path under `run/voice/review/`. The book starts on **Yours**. Choose **Order** to test the selected menu items, or **Drink**, **Aside**, **Correction** or **Joke** for a short sample. Switching voices keeps the wording and pause length fixed. This HTML file contains the actor's audio. Keep it private until cleared for distribution.

   Alternatively, use **Load voices** in an existing Menu Book. A bank named `m1.bank` through `m3.bank` or `f1.bank` through `f3.bank` temporarily replaces that slot. A different filename such as `guest.bank` adds **Yours**. Reload to undo these changes.

3. To listen privately during local Career, close all local game windows and copy the reviewed bank to the ignored path below. Launch the game normally. A running host loads its cast only at startup.

   ```powershell
   Copy-Item -LiteralPath run/voice/review/m1.bank -Destination run/voice/local-guest.bank
   ```

   Clock in as Server. The guest ordering the first drink at each NPC table uses this voice and keeps it through the meal. Other diners use the installed cast. Server order practice also uses the recording. The desktop host measures speech from the bank and keeps timed words, pauses and laugh cues aligned. Remote worlds, automated Career fixtures and public builds keep their original cast. Rename the local bank and relaunch to turn it off. Missing or incompatible banks automatically fall back to the installed voices.

   Optional verification after building the server, with `GODOT` set to your Godot executable, checks all the recordings and a timed order with audio muted.

   ```powershell
   $env:RRO_LOCAL_GUEST_BANK = (Resolve-Path run/voice/local-guest.bank).Path
   node --test tests/local-guest.test.mjs
   Remove-Item Env:RRO_LOCAL_GUEST_BANK
   ```

4. Only after approval for distribution, a developer can assign the reviewed bank to a cast slot in `apps/client-godot/assets/sound/guests/`. Run `node tools/menu/generate.mjs --portable` after changing a voice to refresh server timing, captions and the demo. Verify with `py -3.12 tools/audio/guest_voices.py --verify`. Running the synthetic voice generator without `--verify` rewrites all six banks.

Run `py -3.12 tools/audio/test_import_actor.py` for a synthetic round trip with no actor files.
