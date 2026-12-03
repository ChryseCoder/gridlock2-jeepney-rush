# NPC variety and chapter lighting

## Ambient vehicle mix

The shared `3D/Scenes/NPC/TrafficSpawner.tscn` now contains a weighted pool:

| Scene | Type | Root scale | Approx. world body width / length | Weight |
| --- | --- | ---: | --- | ---: |
| npc_vehicle_1.tscn | Red sedan | 3.2 | 0.79 / 1.69 | 2 |
| Variants/CompactBlue.tscn | Smaller blue sedan | 3.0 | 0.74 / 1.59 | 2 |
| Variants/SedanBlack.tscn | Black sedan | 3.2 | 0.79 / 1.69 | 1 |
| Variants/VanWhite.tscn | White van | 3.2 | 0.79 / 1.83 | 1 |
| Variants/VanRed.tscn | Red van | 3.2 | 0.79 / 1.83 | 1 |
| Variants/PickupOlive.tscn | Olive pickup | 3.2 | 0.79 / 2.02 | 1 |
| Variants/PickupGray.tscn | Gray pickup | 3.2 | 0.79 / 2.02 | 1 |

All sprites already existed in the repository. Variants inherit the shared NPC's
movement, engine/horn audio and traffic interfaces. The small sedan uses the
existing sedan artwork at a smaller scale, not a newly drawn compact model.
Vans and pickups have longer collision boxes matching their longer sprites.
Driving speed remains 6.4 world units/s, independent of scale.

Open **TrafficSpawner.tscn**, select its root and expand **Vehicle Variety** to
change the common defaults. Existing GameMap entrances inherit this pool. To
configure one road instead, select its TrafficSpawner under GameMap/Traffic&Paths:

- **Vehicle Scenes**: compatible PackedScenes to choose from.
- **Vehicle Weights**: relative likelihood in matching array order. Missing entries
  mean 1; zero/negative weights disable that entry; null scenes are ignored.
- **Variety Seed**: 0 derives a stable seed from the spawner's node path. A nonzero
  value fixes its private RNG seed when the level starts.
- Empty/all-disabled pools use the original **Npc Car Scene** fallback. Clear the
  pool if you want that single model exclusively.

Selection happens BEFORE requesting admission, and the exact selected scene is
then instantiated. Spawn checks, entrance reservations and physical collision
therefore agree on dimensions. The footprint cache resolves inherited scenes in
full, including inherited transforms and body offsets. Chapter 3's replacement
entrances copy their source's pool, weights and seed. Type selection does not
consume the global traffic RNG.

To customize a size/type, inherit `npc_vehicle_1.tscn` or one of the new variants,
swap Sprite3D's texture, and edit its root **Transform > Scale** and/or
**CollisionShape3D > Shape > Size**. Also tune **Following > Front Offset** to
just beyond the front bumper and **Sensor Width** to the body width. Keep the
body within its lane and restart play after changing sizes; never randomize
physical size after spawn admission. Editing only Sprite3D's scale changes the
picture, not its collider. All included variants keep conservative lane widths.

Scripted rival/staged mission vehicles retain their authored appearances; the
random pool applies to ambient spawners, not story actors. Population caps, authored
routes and junction reservation policy are unchanged.

## Chapter lighting presets

Each inherited chapter scene now overrides its existing DirectionalLight3D and
WorldEnvironment. No runtime time-of-day controller is needed. Open a chapter
scene to preview and edit its saved preset:

| Chapter | Preset | Sun rotation degrees (X, Y, Z) | Light color RGB | Energy |
| --- | --- | --- | --- | ---: |
| 1 | Sunrise | -18, 65, 0 | 1.00, 0.87, 0.75 | 0.90 |
| 2 | Morning | -42, 40, 0 | 1.00, 0.96, 0.89 | 1.00 |
| 3 | Noon | -82, 5, 0 | 0.98, 0.99, 1.00 | 1.10 |
| 4 | Mid-afternoon | -48, -35, 0 | 1.00, 0.94, 0.84 | 1.00 |
| 5 | Sunset | -18, -65, 0 | 1.00, 0.79, 0.66 | 0.85 |

Sunrise and sunset cast from opposite directions; noon is almost overhead.
Inherited directional shadows remain enabled. Colors stay subtle, with enough
ambient fill to keep roads readable. Each chapter references its own resource
under `3D/Resources/ChapterLighting/`, with a matching sky/horizon palette and
ambient color/energy. Environment resources are local to scene instances.

Select the chapter's **DirectionalLight3D** to adjust Rotation Degrees, Light
Color or Energy. Its editor transform lock has been removed on these overrides.
Select **WorldEnvironment > Environment** to adjust its chapter-specific sky and
ambient fill. Editing one chapter's preset does not modify another chapter's
resource. Direct GameMap testing retains the original lighting.

## Validation

```
godot --headless --path . --script tests/test_vehicle_variety_lighting.gd
```

45 new checks passed: weighted selection/fallback, private RNG, inherited body
sizes and offsets, actual spawner type consistency, admission of different-sized
cars, lane-safe defaults, equal world-space speeds, mixed-size following/resume,
per-chapter sun directions/colors/environments and local-entrance pool inheritance.
Existing movement (18), population (38) and intersection coordination (27) checks
also passed: 128 targeted checks total.

Rendered aesthetic validation was not available in this environment. Inspect all
five chapter scenes in Godot at the intended festival quality settings; verify
sunrise/sunset shadow length, noon glare and legibility before final export.
These are presentation presets, not a new traffic-density or throughput change.
