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

## Follow-up: in-game HUD consistency and modal draw order

- `3D/Scenes/HUD/minimap.tscn` now uses the shared theme. Its area-name LabelSettings uses Kenney Future at 16 px, keeping the title centered eight pixels above the map. North inherits the Kenney body font.
- `3D/Scenes/HUD/EconomyHUD.tscn` uses the same grey Kenney panel texture and menu typography, with blue cash text and dark small text. The panel remains 360 logical pixels wide, centered eight pixels from the top; normal height is about 72 px. Its padding is deliberately smaller than menu panels. Temporary notices/refuel text wrap to at most two displayed lines. Existing balance, objective, refuel, and notice node paths and logic remain unchanged.
- Results and failure roots now use absolute `z_index = 100` within the HUD canvas. Their backdrops therefore draw above the minimap's raised marker items (z 0–3). Pause retains its CanvasLayer 200, above HUD and passenger dialogue. Minimap content remains visible beneath dim overlays; markers no longer draw brightly over them. No minimap markers are disabled or deleted during a pause.
- `tests/test_hud_theme_layers.gd`: 27 checks pass, covering the real player, destination, passenger, and station marker classes plus North/area title, modal draw ordering, the Kenney font/panel, and compact top-center HUD sizing at three logical resolutions with and without a notice.
- Existing `test_pause_layout_poles.gd` passes 25 checks; `test_area_names.gd` passes 23 checks, including centered titles and Chapter 3's persisted ten disabled routes. Total for this follow-up: **75 passing checks**.

Rendered captures were inspected with a UI-only fixture containing actual minimap/HUD/menu scenes over the existing menu photograph, using Mesa OpenGL on an isolated display. These verify font appearance, economy footprint, and marker dimming/occlusion; they are not screenshots of a live driving session. No campaign/economy calculations were changed.

## Shared controls and minimap help

`main_menu.tscn` and `pause_menu.tscn` have a small **?** button at the upper-right corner. Both instance `3D/Scenes/Menu/HelpWindow.tscn`, driven by `3D/Scripts/Menu/help_window.gd`.

The shared guide uses the Kenney theme. It lists all ten keyboard input actions from the current Input Map (including S for brake/reverse, Q/E shifts, H horn, N camera and M minimap orientation). Its legend shows the actual white player-arrow texture, green passenger dot, red onboard-destination diamond, orange refueling diamond, and North indicator. In a level it reads the minimap's configured marker colors. Distant destination/station edge arrows and fully stopped refueling are explained.

Close help using **Done** or **Escape**. Help uses CanvasLayer 300, above the pause layer. It blocks underlying menu buttons and restores their previous enabled states and focus to the launcher afterward. It never changes `SceneTree.paused`: main-menu help remains unpaused; pause-menu help keeps gameplay paused. Escape is consumed in `_input` before the pause menu handles it, and key repeats are ignored. A later separate Escape press resumes normally. Closing/hiding pause clears its help layer; a newly displayed results/failure window takes priority without unpausing gameplay. Settings, tutorial transitions, and end screens cannot open overlapping help. Existing AudioSettings button sounds are reused.

`tests/test_menu_help.gd`: **26 passing checks**, including independent main/pause behavior, modal layout at three resolutions, current legend colors, Escape/repeat handling, focus, button availability, click sounds while paused, repeated opening, and results priority. Existing menu layout, startup audio, HUD draw-order, and pause-layout checks also pass. Rendered main-menu and pause help windows were inspected using the isolated Mesa display.
