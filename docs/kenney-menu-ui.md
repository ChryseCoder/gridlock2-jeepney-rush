# Kenney menu UI revision

Synced baseline: `bb0c47a` (Initial UI revamp). The supplied pack's actual case-sensitive location is `3D/Assets/Images/Icons/kenney_ui-pack`.

## Appearance and editing

All five requested screens use `3D/Resources/UI/kenney_menu_theme.tres`: blue depth buttons, yellow hover/focus accents, grey panel textures, Kenney Future headings, and Kenney Future Narrow body text. Play/resume and retry actions use the pack's play/repeat icons. Default system font fallback supplies characters absent from the Kenney fonts, including the peso sign; verify this on your exported target OS.

- `3D/Scenes/Menu/main_menu.tscn`: retains the existing jeepney photograph, tutorial/audio assignments, and game-scene link. Adds typographic branding, a menu card, text buttons, and a control reminder.
- Settings remains inside that scene as `SettingsPanel`, with a centered modal panel, three labelled sliders, and Done. A backdrop blocks background interaction; background menu buttons are disabled while it is open. Slider changes still use the existing persistent AudioSettings service. Slider increments are now 0.01.
- `3D/Scenes/Menu/pause_menu.tscn`: keeps `PauseLayer` at layer 200 and retains the Resume/Restart/Main menu signal paths. Buttons now inherit the shared theme. The panel stays centered even if its minimum size expands.
- `3D/Scenes/Menu/mission_failed.tscn`: fullscreen Control with a dim backdrop, centered card, Try again and Main menu. Its root is now Control instead of PanelContainer; existing code already references it as Control.
- `3D/Scenes/Menu/LevelResults.tscn`: shared panel/fonts/buttons; existing statistic node paths and calculation code remain intact. Chapters 1–4 retain both actions; Chapter 5 retains one centered Main menu button.
- `3D/Scripts/Menu/main_menu.gd`: synchronizes settings backdrop/button availability and keyboard focus. No passenger, economy, campaign, traffic, or audio-manager logic was changed.

Change common typography, colors, padding, button states, and slider textures in the shared Theme resource. Scene-level text/layout overrides remain editable in the Inspector. The existing Kenney CC0 license is included with the supplied assets. Import metadata for used assets is included; Godot may generate additional metadata when indexing unused pack assets.

## Validation

- `tests/test_kenney_menu_layout.gd`: 48 checks pass. Covers logical viewports/window sizes 1152×648, 1280×720, 1920×1080, and 1280×960; centered panels, settings modality, visible slider tracks, preserved results actions, and Chapter 5's single centered action.
- `tests/test_menu_audio_startup.tscn`: 14 checks pass, including clicks before Play, Settings/Done, tutorial Skip, returned menus, duplicate connection prevention, and paused UI sound playback.
- `tests/test_audio_options.gd`: 24 checks pass; preferences, mixer buses, tutorial music, chapter BGM, and feature audio remain functional.
- `tests/test_pause_layout_poles.gd`: 25 checks pass, including pause covering dialogue/economy, frozen dialogue, resume, and existing minimap/pole checks.
- Total focused checks: **111 passing**.
- `tests/test_campaign.gd`: **58 passing / 5 failing**. Re-running against the unmodified `bb0c47a` scenes and script produces the same five failures: Chapter 4 optional/legal passenger expectations, Chapter 5 initial cash/fuel expectations, final-trip proximity, campaign totals, and final passenger arrival. These existing content/expectation discrepancies are outside this UI revision; the suite is not fully green.

Actual Godot renders of all six screen states (including chapter and campaign results separately) were captured using the OpenGL Compatibility renderer with Mesa software rendering on an isolated virtual display. Capture statistics are sample data, not saved player data. This checks appearance, not target GPU performance. Some headless shutdowns report ObjectDB leak warnings; these checks do not establish their cause.

Manual release checks: test mouse and keyboard navigation, fullscreen on the target display, extreme statistic totals/long chapter titles, the peso glyph, and the exported build's audio. The tested layouts target 1152×648 or larger; small/mobile layouts are not part of this revision.
