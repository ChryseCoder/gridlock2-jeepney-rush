# Pre-game video tutorial

## Assign your video

1. Import the tutorial video into the Godot project. The standard Godot build uses
   **Ogg Theora video (`.ogv`)**, with optional Vorbis audio. MP4/H.264 is not supported
   by the built-in player; convert it before assigning it.
2. Open `3D/Scenes/Menu/main_menu.tscn`.
3. Select the root **MainMenu** node. In the Inspector, drag the imported video into
   **Tutorial Video** (near the existing Game Scene field).
4. Save the scene and launch the project normally. Press **Play**.

If conversion is needed and FFmpeg is installed:

```sh
ffmpeg -i tutorial.mp4 -c:v libtheora -q:v 7 -c:a libvorbis -q:a 5 tutorial.ogv
```

The video is not bundled because the prepared asset has not been supplied in this
checkout. With an empty slot, Play starts the game normally, without a blank screen
or consuming the session's seen flag.

## Behavior

- Flow: main menu Play → video → configured Game Scene.
- The level is not loaded during playback, so its timer, fuel and NPCs do not run.
- Playback ends automatically or via **Skip tutorial**. The focused button also works
  with the normal keyboard/controller UI acceptance input.
- The source aspect ratio is preserved inside the available screen area, with black
  space around it as needed. Audio uses the Master bus/master volume setting.
- A nonplaying stream leaves a **Continue** button rather than trapping the player.
- `GameSession.tutorial_video_seen` is set when playback is entered. Skipping counts
  as seen. It survives level restart, failure retry, Drive again, and returning to
  the main menu and starting another run within the same process.
- Closing and reopening the application clears the in-memory flag. No disk save is
  written. The existing interactive Level 1 tutorial remains rolled back.
- Running GameMap directly in the editor bypasses the main-menu video deliberately.

## Files and nodes

Added `3D/Scenes/Menu/VideoTutorial.tscn` and `3D/Scripts/Menu/video_tutorial.gd`:

```text
MainMenu (during playback)
└── VideoTutorial
    ├── Background
    ├── Margin
    │   └── Aspect
    │       └── Video (VideoStreamPlayer)
    ├── Status
    └── Skip
```

`main_menu.gd` owns the Inspector slot and entry transition; `GameSession.gd` owns
process-lifetime seen state. Pause/results/level scenes retain their existing restart
paths. Duplicate Play clicks and simultaneous skip/finish events are guarded.
The replay test's enforcer fixture now moves its home with its test position to
match the current Story Prologue map, independently of authored post placement.

## Validation

`tests/test_video_tutorial.gd` covers no-asset fallback, actual Theora decoding and
natural completion, UI focus, aspect ratio, duplicate transitions, skip, restart and
menu/new-run persistence. Pass `-- --video=/absolute/path/to/a/short.ogv` for real
playback checks. Without that argument, playback checks are explicitly skipped.
Run tests with a disposable user-data directory; the test creates and removes a
small destination-scene fixture in `user://`.

Validation passed: 13 video checks with actual playback, 56 existing replay/dialogue
checks, and editor import. A generated 1.5-second Theora/Vorbis clip was used for headless validation. The user's
actual video and target-machine audio/visual presentation still need a manual check:
Play once, verify picture/volume, test Skip and natural completion, restart the level,
return to the menu and Play again, then close/reopen the application to see it again.
