# Shift sound

The desktop client plays a 100-track instrumental radio library alongside the original three themes, sound effects, table conversations and guest orders. Use **Options → Sound** to balance music and effects. **F8** mutes the game. A spoken order lowers the music, nearby chatter and effects through the pauses between phrases.

| What happens | What you hear |
| --- | --- |
| A worker slows against a coworker | Ordinary contact stays quiet. A stumble adds cloth and a short scrape. |
| A worker falls | A scuff leads into several body impacts and clothing settling. A wet slip adds sliding water. |
| A tray or drink is actually lost | The fall also includes tumbling plates or a glass hitting the floor with liquid and ice. A fall with empty hands plays neither. |
| Guests arrive or take a table | An entrance latch and chair movement come from the room. Seated guests speak in short, indistinct turns. |
| An order moves | The pass printer feeds and cuts paper when a new cook ticket arrives. A new pan sizzles. A finished plate lands at the pass. A server collects glasses at the drinks station or plates at the pass. Dinnerware sounds when it reaches the table. |
| Cleanup | Dirty dishes rattle at drop-off, the mop bucket sloshes and dry tools knock against their rack. Handwashing starts the tap. |
| The kitchen timer is adjusted | Moving through settings clicks. The alarm sounds once per timer. |
| Management locks or unlocks the door | The person at the controls hears the deadbolt. The restroom panels make a shorter rolling sound when a person approaches. |

### Playback

The dashboard and restaurant speakers share ten genres with ten songs each. Mix interleaves all 100. Station 7 remains Mix for saved radios. `soundtrack.gd` uses the local clock and a cumulative track schedule to find the current song and playback offset. Only the selected song needs loading. No per-track events or audio data cross the network.

`driving_audio.gd` mixes local engine, motor, road, wind, braking, bicycle and impact sounds from the active commute. Speed, throttle and open windows change the sound as you drive.

`sound.gd` plays confirmed local actions from receipts. The host sends a `dropped` value only when a physical item was lost. Repeated receipts with the same impact deadline stay silent. An incorrectly served order keeps the existing single error sound and guest reaction.

`room_foley.gd` compares each shift snapshot with the last one. Joining a room or returning after a long gap starts with a quiet baseline. Nearby events use up to six positional voices with distance falloff and separate cooldowns. `footfalls.gd` alternates local footsteps every 0.83 m over interior floors, paving or grass. A position correction resets the stride. Fast repeated scrubbing does not create a sound for each pixel.

`table_chatter.gd` uses 48 short murmurs built from fragments of the six bundled voices. The private local actor is reserved for actual guest dialogue. See [Actor import](ACTOR_IMPORT.md).

### Rebuilding and testing

With Python 3, NumPy and SoundFile, run these from the repository root as needed.

- `python tools/audio/restaurant_foley.py` renders the 18 physical effects added for live shifts. Each file is checked after encoding.
- `py -3.12 tools/audio/city_foley.py` renders 11 effects for steps, linen, plumbing and cutlery. Keep the Ogg files and their Godot import settings together.
- `python tools/audio/table_murmurs.py` renders the separate table chatter bank from the six bundled banks.
- `python tools/audio/compose.py` regenerates the score and original effects, including an unused legacy step file.
- `python tools/audio/records.py` synthesizes the station library from the original charts and updates `radio_catalog.gd`. Keep the catalog and its Ogg files together so the durations match.
- `python tools/audio/road.py` regenerates the 12 car and bicycle sounds.

Godot only needs the rendered assets. Run the focused checks with an isolated profile.

```text
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-restaurant-sound.gd
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-table-chatter.gd
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-guest-reaction.gd
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-soundtrack.gd
godot --headless --audio-driver Dummy --path apps/client-godot --script ../../tools/three/check-traffic.gd
node --test tests/floor-traffic.test.mjs tests/spilled-food.test.mjs tests/npc-delivery.test.mjs
```
