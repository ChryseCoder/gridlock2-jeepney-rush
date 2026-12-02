# Inspector sound slots

The active 3D game uses Godot AudioServer and `default_bus_layout.tres`: Music and
SFX both feed Master. The existing main-menu sliders remain the volume controls.
This addition does not create a second mixer/autoload, reset volume/mute settings,
change bus routing, or replace the enforcer's existing positional whistle.

## Add sounds to existing features

Import WAV, Vorbis OGG or MP3 files into the project. Open the relevant scene, select
the feature root below, drag audio from FileSystem into an AudioStream field, and save.
All fields default empty and are silent until assigned; no test audio is bundled.

| Select | Inspector fields | Behavior / bus |
| --- | --- | --- |
| MainMenu root in main_menu.tscn | Audio → Menu Music; Music Volume Db | Loops on Music; stops before the tutorial video/game starts |
| ChapterN root (or GameMap for a shared default) | Audio → Background Music; Music Volume Db | Loops on Music for this chapter; native world pause applies |
| Player root (GameMap/Player or the inherited chapter Player) | Audio → Engine Sound; Engine Volume Db | Loops on SFX while fuel remains; modest pitch variation with speed |
| Player root | Gear Shift Sound | SFX when gear actually changes |
| Player root | Collision Sound | SFX on a new qualifying impact; 0.4-second sound cooldown |
| Player root | Passenger Board Sound | SFX when the onboard manifest receives a passenger |
| Player root | Passenger Dropoff Sound | SFX when a passenger leaves the manifest and earns the existing fare |
| Each RefuelingArea* under GameMap/GasStations | Audio → Refueling Sound; Refueling Volume Db | SFX loop only while fuel is actually purchased; stops within two physics frames when purchases cease |
| MissionManager | Audio → Completion Sound; Failure Sound | SFX on the corresponding result; continues through the results/failure pause |
| StoryTrigger root in an objectives scene | Trigger Sound | SFX once with its existing story-trigger event |
| Existing TrafficEnforcer root | Whistle Sound (unchanged) | Existing positional AudioStreamPlayer3D, on SFX |

To use the same player sounds in all chapters, edit GameMap/Player or the Player
prefab root. To customize one chapter, override its inherited Player fields. For
chapter music select that chapter's root. For station audio, assign each station's
refueling area; the two current areas are separate inline nodes.

Per-feature Volume Db is a local mix adjustment and does not change the global bus
sliders. Music defaults to -12 dB, engine to -18 dB, and pump to -10 dB. Tune by ear
on the festival machine. The tutorial video keeps its existing Master-bus audio and
does not play over menu music.

## Reusable FeatureAudio node

For another feature, instance `3D/Scenes/Audio/FeatureAudio.tscn` beneath the feature.
It is an AudioStreamPlayer using `3D/Scripts/Audio/feature_audio.gd`:

1. Drag a file into the native **Stream** property.
2. Select **Bus**: SFX for effects, Music for music, Master only when intentional.
3. Set **Volume Db**, **Pitch Scale**, **Loop Audio**, and **Play On Ready** as needed.
4. For automatic events, drag the emitting node into **Trigger Node**, and enter
   **Trigger Signal**. Example: a Button node with `pressed`. Signal arguments are
   discarded safely, so HUD `penalty_applied` also works for penalty cues.
5. Optionally set **Stop Signal** from the same node, or call `stop_feature()`.
   Play and stop signals should be different. For conditional/state-dependent sounds,
   call `play_feature()` explicitly at the event rather than binding every state change.
6. **Trigger Cooldown** prevents repeated triggers within that many simulation seconds.
   **Restart On Trigger** defaults false: a currently playing clip is not restarted.
   Enable it for interruption/retriggering. This component does not create a new
   sound player for every event; it reuses the same player.

Empty streams safely do nothing. Play On Ready (or the native Autoplay option)
starts once when the node is ready, not whenever a hidden UI panel becomes visible.
Use a proper feature event for UI cues. GUI buttons need no script edits with signal
binding. Exported script slots above are already wired to their gameplay events.

WAV/OGG/MP3 loop settings are applied to an instance-local duplicate, never to the
shared imported resource. Custom/composite streams without a native loop setting
use finished-based repeat, which may have a gap. Explicit stop/removal ends playback.
World audio inherits normal scene pause behavior; only completion/failure stingers
are explicitly allowed to continue over their result screens. Scene exit stops its
players. Native mixer volume and mute apply to every created player.

The reusable node and newly added feature sounds are nonpositional, appropriate to
player/UI feedback. Existing enforcer whistle remains spatial. Use native 3D players
on SFX for additional distance-attenuated ambience; no new spatial audio framework
is introduced here.

## Files

Added FeatureAudio.tscn, feature_audio.gd, their UID metadata where generated, and
`tests/test_feature_audio.gd`. Modified main_menu.gd, chapter_setup.gd,
player3D.gd, refuelingarea.gd, mission_manager.gd and story_trigger.gd only to expose
slots and invoke the shared component. AudioServer's buses/settings, existing
whistle configuration, fares, fuel pricing, penalties, routes and objectives retain
their existing behavior.

## Validation / manual listening

Run `godot --headless --path . --script tests/test_feature_audio.gd` for mixer routing,
resource isolation, loops, cooldown, signal arguments, pause guards, cleanup and real
gear/boarding/dropoff/refueling/results hooks. Existing enforcer whistle WAV is used
as a temporary test stream; new production slots stay empty.

Headless tests validate playback state, not subjective mix or audible quality.
Assign actual clips and listen to: Master/Music/SFX sliders individually, mute/zero
volume, pause/resume, tutorial transition, chapter changes/retry, fuel purchase then
movement/full tank/empty wallet, and result stingers. Stop a level and confirm no
loop continues into the next scene. Check imported clips for clean loop seams and
clipping on the intended festival audio hardware.

Recorded validation: **224 checks, zero failures** (audio 24, campaign 63, economy
36, movement 18, junctions 27, replay/dialogue 56). Editor import passed. Campaign
cap assertions now read the Inspector-configured value instead of the original
Chapter 1 template cap, respecting the recent authored storyline settings.
The complete unrelated regression set was not rerun; audible mix evaluation remains
manual. No changes have been committed or pushed.
