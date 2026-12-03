# Drop-off timing and river barriers

## Behavior

- A destination unloading batch awards **+30 seconds once**, even if several
  passengers leave for that destination. Every passenger still earns their fare.
  Empty/reentrant releases earn nothing. A later trip to the same destination
  is a new stop and can earn another bonus.
- MissionManager counts required passenger exits separately from arrivals.
  The final required exit stops HUD's countdown immediately, after awarding the
  final stop bonus. Emptying the jeepney earlier does not stop the clock while
  other required passengers remain in the level.
- Passengers still walk to their destination, encounters resolve, and arrival
  and closing dialogue finish before results appear. The stopped clock cannot
  receive further time penalties or bonuses. Optional passengers do not change
  the existing mission completion quota. A fresh level attempt resets both counts
  and restarts the timer.

## Scene changes

`GameMap/WorldBoundaries/RiverBarriers` instances
`3D/Scenes/Environment/RiverBarriers.tscn`, shared by all inherited chapters.

- `NorthBank` and `SouthBank`: StaticBody3D chains following the existing bank
  meshes. Positions were derived from the center of each mesh's top ribbon,
  simplified within 0.12 world units. No bank meshes, roads or NPC routes changed.
- `BridgeRails`: two side barriers at each of Mabolo, Tabuco, Panganiban,
  Colgante, Magsaysay and Padre Garcia bridges. Bank openings match the existing
  6- or 10-unit road widths. Rails connect those openings across the river,
  preventing sideways entry onto the water from a bridge.
- Eight static bodies contain 144 box shapes, with no visible geometry or
  runtime generation. Shapes are 0.5 units thick and extend from y=-1 to y=7.
  Static bodies use collision layer 1 and the existing `NPCIgnoredBarriers` group,
  which NPC movement, sensing, spawning and junction queries already exclude.

Open RiverBarriers.tscn to inspect/edit individual CollisionShape3D positions,
rotations and BoxShape3D sizes. If roads or riverbanks move later, adjust their
barriers too. Do not remove the NPC exception group. Use **Debug > Visible
Collision Shapes** during a gameplay run to inspect the boundaries.

## Verification

Run each script using Godot headless with the repository as `--path`:

```
godot --headless --path . --script tests/test_dropoff_balance.gd
godot --headless --path . --script tests/test_river_barriers.gd
```

Use an isolated XDG_DATA_HOME for regression runs because campaign/economy tests
exercise the session save system.

- Drop-off balance: **19 checks passed**, covering real manifests, one/multiple
  passengers at a stop, duplicate calls, later visits, fares, immediate freezing,
  closing dialogue, results and reset behavior.
- River barriers: **31 checks passed**, including actual jeepney shape sweeps,
  both lanes/directions of all six bridges, both banks, bridge side exits,
  physical CharacterBody movement and NPC body/sensor exceptions.
- Existing movement (18), population (38), economy (36), invisible-barrier
  (4) and junction coordination (27) checks passed.
- Campaign regression: **60/63 passed**. The same three failures reproduce
  with the original pre-change scripts: the suite assumes Chapter 4 has two
  passengers and a fixed fine shortfall. Its currently authored larger cast
  changes those count, Chapter 5 fuel/cash and ending settlement expectations.
  Campaign scene content and these unrelated test expectations were preserved.

Manual gameplay validation remains: drive both directions over every bridge,
try turning off each bridge, approach both banks at speed, and finish a chapter
with a shared final drop-off while reading the closing dialogue slowly.
Headless collision checks do not replace a rendered gameplay inspection.
