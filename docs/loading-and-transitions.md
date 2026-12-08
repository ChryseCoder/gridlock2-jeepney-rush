# Loading screens and smooth UI transitions

## Player-visible behavior

- Play (after the optional tutorial), Next level, and chapter Restart/Retry show a Kenney-styled loading card with resource progress and a driving tip.
- Returning to the main menu uses a plain fade rather than a loading card. Menu-to-tutorial presentation also fades, and Exit fades before quitting.
- Settings, pause, controls help, mission failure, and results panels/backdrops fade in. Settings, help, and Resume fade out before releasing their modal/pause state. Results/failure navigation uses the global scene fade.
- Existing area-name announcements, timer delta notices, and passenger dialogue retain their own presentation behavior.

## Implementation

`SceneTransitions` is a persistent, always-processing CanvasLayer autoload at layer 1000 (`3D/Scripts/UI/scene_transitions.gd`). `3D/Scenes/Menu/LoadingScreen.tscn` provides the full-screen input-blocking cover and the shared Kenney theme. It stays above help (300), pause (200), dialogue, and HUD windows.

Every scene-navigation call in the 3D scripts now uses this service. It rejects duplicate requests, validates paths, freezes the outgoing scene immediately, paints the cover, and uses `ResourceLoader.load_threaded_request` with a single loader thread. Progress occupies 0–90% during resource loading; attaching/preparing the new scene completes it to 100%. The new scene's `_ready` runs briefly unpaused so its existing audio initialization can succeed; simulation stays paused during reveal. Failed loading fades back to the original scene and restores its previous pause/focus state. Main-menu start failures restore the menu and music.

`chapter_setup.gd.prepare_for_reveal()` initializes the camera at driving height and updates minimap, timer text, and economy HUD with zero elapsed time. This prevents revealing an underground initial camera or stale HUD markers without spending countdown time. Authored roads, traffic behavior, player movement, and economy rules are unchanged.

Resource loading is asynchronous, but scene instantiation/physics body creation and GPU uploads still run on the main thread and can briefly stall animation behind the opaque cover. This is not a guarantee of hitch-free loading on every computer. No thread-based scene instantiation, object pooling, or artificial streaming system was introduced.

`3D/Scripts/UI/popup_motion.gd` supplies shared pause-safe opacity tweens, cancels interrupted reveals, and releases finished tween metadata. Popup owners retain input, focus, visibility, and pause responsibility. Help consumes Escape while closing; pause cannot resume until its fade finishes, and terminal windows retain priority. Tests now await animation/transition completion before checking state.

## Timing and customization

- Scene fade: `SceneTransitions.fade_seconds`, default **0.22 s** each way.
- Loading-card minimum hold: `SceneTransitions.minimum_loading_seconds`, default **0.35 s**. Cached routes still get a readable loading state. This is not a fixed loading delay for slow resources.
- Popup fade: `PopupMotion.DURATION`, default **0.18 s**.
- Loading layout/text: edit `LoadingScreen.tscn`.
- Fonts/panel appearance: shared `kenney_menu_theme.tres`.

The autoload script defaults are editable in the script; its exported timing properties can also be adjusted on the Remote SceneTransitions node while running. No extra keybind is needed.

## Validation

Passing focused checks:

| Suite | Checks |
| --- | ---: |
| `test_scene_transitions.gd` | 21 |
| `test_menu_help.gd` | 26 |
| `test_kenney_menu_layout.gd` | 48 |
| `test_menu_audio_startup.tscn` | 14 |
| `test_pause_layout_poles.gd` | 25 |
| `test_video_tutorial.gd` with generated 2-second Theora clip | 13 |
| `test_replay_lifecycle.gd`, seeded legacy state in disposable storage | 56 |
| **Total** | **203** |

Coverage includes missing/non-scene paths, error recovery while paused, duplicate request prevention, cached reloads, real MainMenu → Chapter1 → Chapter2 loading, BGM startup, initial camera height, protected timer, intermediate popup opacity, fades during pause, Escape isolation, video natural completion/skip/simultaneous finish, scene retries, campaign replay state, and returned-menu audio.

The campaign suite still reports **58 passing / 5 failing**, matching the previously documented content/expectation failures in Chapter 4/5. No additional campaign assertions failed. Some test shutdowns report ObjectDB leak warnings; their cause is not resolved by this task.

A rendered loading-card capture was checked using Godot's Compatibility renderer on a Mesa virtual display. Target Windows/GPU loading performance and exported-build transitions still need manual verification. Check all chapter links, rapid repeated menu clicks, Retry from failure, Resume with a held Escape key, Settings/Help open-close, and real tutorial playback in the exported game.
