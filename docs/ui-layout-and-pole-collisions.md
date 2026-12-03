# HUD layout, pause ordering, and electrical pole collisions

## UI changes

- `project.godot` defines a 1152 × 648 reference canvas with `canvas_items` stretching and aspect ratio preservation. Fullscreen and window resizing scale the same logical layout. Other aspect ratios have letterboxing or pillarboxing.
- `EconomyHUD.tscn` uses a 360-pixel-wide top-center layout with smaller type and margins. `GameMap.tscn` no longer overrides its anchors. Existing balance/fines/passenger node paths remain intact; `economy_hud.gd` shortens the passenger caption.
- `pause_menu.tscn` retains the public `HUD/PauseMenu` Control and introduces an internal `PauseLayer` CanvasLayer at layer 200. It covers both the economy HUD and DialogueManager's layer 100. The centered panel uses a container for its buttons. `pause_menu.gd` synchronizes the internal layer with root visibility and focuses Resume when opening.
- `dialogue.tscn` anchors the passenger dialogue at bottom center, with a 560 × 100 minimum size and wrapping. `DialogueManager.gd` no longer overwrites that position. `dialoguebox.gd` leaves layout to the scene rather than asynchronously resizing each line; typing and dialogue sequencing remain in place.

## Electrical poles

`3D/Assets/Models/meshlibrary/epoles.meshlib` is a compressed binary MeshLibrary. Its two items, `HALF_SPAN_RIGHT` and `NO_WIRES`, each now have one CylinderShape3D around the pole's base. Wires and crossarms have no collision.

| Item | Local cylinder center | Local radius | Local height |
| --- | --- | --- | --- |
| 0 | (0.119384, 1.75, 0.99452) | 0.22 | 3.5 |
| 1 | (1.937515, 1.75, 0.819733) | 0.22 | 3.5 |

At GameMap's existing 0.4 GridMap scale these measure 0.088 world units in radius and 1.4 in height, starting at the GridMap's ground height. Edit these shapes in the MeshLibrary to change them. All instances referencing this library receive the collisions.

The poles now block player vehicles, NPC vehicles, and passenger obstacle queries when their collision masks include the map's existing layer. Two authored positions overlapped the new cylinders and were adjusted:

- `Chapter2Objectives.tscn`: DummyPassenger4 moved 0.6 world units along the existing waiting line. Rival boarding still succeeds.
- `Chapter5Objectives.tscn`: Destination1/EntryPoint moved 0.6 world units along the sidewalk. The destination trigger, ID, and legality remain unchanged.

No authored traffic route geometry was changed. All 43 route body and forward-sensor clearance checks found no pole conflicts. All five chapters' initial player/passenger positions and destination entry points are pole-clear, and the two adjusted positions are also clear of other static obstacles. This does not guarantee every possible player parking position leaves a passenger walking route clear.

## Jolt capacity

The maximum body setting remains **32,768**. Poles use native GridMap octant collision aggregation, rather than adding a separate scene body per pole. The map contains 1,308 pole cells in 1,289 pole octants. Across its GridMaps there are 14,739 occupied octants, plus 113 authored PhysicsBody3D nodes. These counts are a capacity estimate, not a live Jolt body measurement; dynamic traffic and crowds also consume bodies. No body-limit errors occurred in the tests. There is no measured reason to raise the limit for this change.

## Validation

Headless checks passing:

| Suite | Checks |
| --- | ---: |
| `test_pause_layout_poles.gd` | 25 |
| `test_pole_route_clearance.gd` | 86 |
| `test_pole_objective_clearance.gd` | 5 |
| `test_traffic_economy.gd` | 36 |
| `test_minimap_player_bounds.gd` | 1,208 |
| `test_pedestrians.gd` | 19 |
| Replay lifecycle, after legacy-save seed | 56 |
| **Total** | **1,435** |

The Chapter 2 rival suite separately passes 24/25 checks. Its previously observed red-stop-line/junction-access timing assertion still fails; actual boarding of all four rival passengers, obstruction stopping/resuming, parked-route clearance, and teardown pass. This task does not change the rival or junction logic.

The layout suite exercises 1152 × 648, 1280 × 720, 1920 × 1080, and 1280 × 960 window sizes, dialogue freezing/resuming while paused, actual player collision against a pole, and pole query visibility. Headless execution cannot verify final rendered appearance or fullscreen transitions on a desktop.

Before release, manually check:

1. Toggle fullscreen at the target display resolution; inspect menus, economy HUD, minimap, speedometer, and results screen.
2. Pause during passenger dialogue. Both dialogue and economy HUD should appear underneath the dim overlay; Resume, Retry, and Main Menu should work.
3. Drive into several poles at different orientations; verify that only the base blocks movement.
4. Play Chapter 2's rival boarding and Chapter 5's first drop-off, and try parking beside poles when boarding ordinary passengers.
5. Watch the debugger for Jolt body-limit warnings with the festival population settings.
