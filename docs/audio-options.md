# Mixer, vehicle and menu audio options

The existing AudioServer **Master**, **Music** and **SFX** buses are retained.
`feature_audio.gd` remains the reusable feature player; no existing clip settings
are overwritten. A shared preparation function now supports positional players
with the same per-instance MP3/Ogg/WAV loop behavior.

## Global settings and menu clicks

New autoload `AudioSettings` reads/writes `user://audio_settings.cfg`. Master
controls everything; Music controls menu/chapter BGM and tutorial-video audio;
SFX controls engines, horns, shifts, boarding, crashes, refueling, enforcers and
menu clicks. Bus levels remain authoritative. Every new main-menu instance reads
its sliders from the actual mixer without emitting value-change signals, so
returning from gameplay cannot display max sliders over a quieter mixer.
Preferences also load on a fresh game launch. Zero volume silences its category.

Select `main_menu.tscn`'s root and assign **Audio > Button Click Sound**. One
persistent SFX player handles button-down across main-menu, tutorial, pause,
failure and results buttons, including keyboard/controller activation. It survives
scene transitions and processes while paused. No stream is assigned by this change;
empty optional audio slots remain silent. Main-menu music keeps its existing slot.

## Player Inspector

Select `GameMap/Player` (or the shared Player scene) and expand **Audio**:

- **Gear Shift Up Sound** and **Gear Shift Down Sound** are independent clips.
- **Gear Shift Sound** remains the legacy fallback for either empty directional
  slot. A sound plays only if the gear actually changes; keyboard echo is ignored.
- **Horn Sound** is triggered by **H**, via the new `horn` Input Map action.
  Rebind this under Project Settings > Input Map. `honk()` is also available for
  a custom on-screen button. **Horn Cooldown** defaults to 0.5 seconds. The player
  horn cannot trigger during pause.
- Existing engine/collision/passenger clips and per-player engine gain stay as-is.

## Chapter music

This feature already existed and is preserved: open each `Chapter1.tscn` through
`Chapter5.tscn`, select its root, and assign **Audio > Background Music** and
**Music Volume Db** independently. Set the override on the chapter scene to give
it its own track rather than assigning one shared GameMap default. Clips loop on
Music and end when their chapter unloads. This change does not choose or replace
any soundtrack assets.

The tutorial VideoStreamPlayer explicitly uses **Music**, so its existing OGV
soundtrack follows the Music and Master sliders.

## NPC vehicle Inspector

Select the root of `3D/Scenes/NPC/npc_vehicle_1.tscn` to configure all spawners
using that scene; select a scene instance to override it locally. The same slots
are exposed on Chapter 2's rival jeepney; staged traffic inherits them from the
normal NPC scene.

| Slot/property | Behavior/default |
| --- | --- |
| Engine Sound | Optional looping 3D SFX clip |
| Horn Sound | Optional one-shot 3D SFX clip |
| Engine Volume Db | -26 dB |
| Horn Volume Db | -18 dB |
| Audio Range | 60 world units; native positional attenuation |
| Honk Interval Min / Max | Random interval of 12–30 gameplay seconds |
| Honk Only When Blocked | Enabled: waiting at a signal, junction or vehicle queue |

Turn **Honk Only When Blocked** off for occasional horns during normal driving.
Horn checks reschedule even when skipped, avoiding accumulated bursts on approach.
Engines start only near the player and stop beyond Audio Range. Horns only trigger
nearby. The helper samples at 0.25-second intervals, uses its own RNG so traffic
spawn randomness is unchanged, and inherits world pause behavior. Empty slots
allocate no NPC audio helper. Supply the intended NPC clips through these slots;
no placeholder sounds are assigned.

## Scripts and scenes

- New `Audio/audio_settings.gd`: saved mixer values and persistent UI playback.
- New `Audio/vehicle_audio.gd`: shared spatial engine/horn helper.
- Updated `feature_audio.gd`: reusable instance-local stream preparation.
- Updated player, NPC and rival scripts: Inspector slots and event hooks.
- Updated main menu: click slot and mixer-to-slider synchronization.
- Updated tutorial script/scene: Music bus.
- Updated project.godot: AudioSettings autoload and H horn action.

## Validation

Run tests with an isolated XDG_DATA_HOME to avoid touching real volume preferences:

```
godot --headless --path . --fixed-fps 60 --script tests/test_audio_options.gd
```

The options suite covers mixer persistence and disk restoration, recreated-menu
sliders, button playback across scene changes/pause, directional shifts and gear
limits, H input/horn cooldown, positional NPC engines and queue horns, distance
culling, instance-local looping, RNG isolation, tutorial Music routing, independent
chapter BGM slots and scripted-rival audio. Existing feature-audio, vehicle-movement
and population suites also pass.

Headless checks validate routing/playback state; listen in rendered gameplay to
balance actual clip loudness, 3D attenuation, engine pitch and horn frequency.

Verified checks: audio options 24/24, existing feature audio 24/24, vehicle
movement 18/18 and population management 38/38. One accelerated audio run
reported an ObjectDB shutdown warning; normal-rate playback teardown was
checked separately. No audio clips or chapter music choices were overwritten.
