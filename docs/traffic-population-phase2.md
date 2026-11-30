# Traffic population and route cache (Phase 2)

TrafficPopulation is a separate autoload, registered in project.godot. TrafficManager
continues to own traffic lights/violation reporting; its traffic_enabled semantics
are unchanged. No routes, map geometry, per-spawner route/camera assignments, or
vehicle driving/following algorithms are changed.

## Configuration

Select TrafficPopulation in Godot's Remote scene tree to tune the exported values.
Persistent defaults are exported in TrafficPopulation.gd. A future level can assign
these properties at initialization without restructuring its spawners.

- max_vehicles: 40 (active plus pending admissions are capped).
- spawn_interval_multiplier: 1.0; 2.0 doubles every spawner's authored interval.
- spawning_enabled: true; disabling admissions leaves existing cars/queues alone.
- debug_enabled: false; optional console snapshots every debug_interval (10 seconds).

Lowering the cap below the live population stops admissions until natural departures
bring it below the new target. Existing legitimate queues are never deleted.
A changed multiplier applies when each timer next schedules, not by polling.
Initial timers are jittered by +/-20%, later intervals by +/-5% to avoid synchronized
bursts. Failed admissions wait for the next normal timer; no retry loop is added.

## Admission and lifecycle

TrafficSpawner requests admission before instantiation. Validation checks route,
camera visibility, population capacity, full collision-box footprint, nearby physics
bodies and existing entrance reservations. Footprints are read from PackedScene
metadata, not by constructing a vehicle just to test space. The current prefab's
root scale and collision-shape offset are included. Minimum Spawn Distance remains
an Inspector property: 10% of it is added as clearance on each horizontal side of
the hull (default 2 means 0.2 units per side). Invisible boundary exceptions apply
to entrance queries as well as NPC movement.

A token holds both a capacity slot and entrance bounds. The car registers in _ready,
consuming the token once. Its entrance stays reserved until its hull clears it.
This covers physics-server synchronization delays between simultaneous spawners.
Failed initialization cancels the token; abandoned uncommitted tokens expire after
two physics frames. Route exits/edits cancel pending admissions for obsolete data.
A tree_exiting connection unregisters cars on endpoints, free/remove_child, and level
teardown. Manually placed valid NPC vehicles register too and respect the cap.

Entrance collision tests use localized physics shape queries, not a scan over every
vehicle. Only the small list of entrance reservations is checked for overlap.

## Route data

Each Path3D instance/Curve3D/global transform is cached separately. Vehicles receive
PackedVector3Array values sharing Godot's copy-on-write buffer and must treat them
as read-only. Progress, speed and queue state remain per vehicle. Curve.changed
invalidates data; changed transforms rebuild at the next lookup. Live cars retain
their original immutable snapshot to avoid abrupt route changes. Path exits clear
entries and signal subscriptions; vehicle exits clear tracking/reservations. Reloads
therefore start without stale route samples or population slots. Config and lifetime
monitoring counters persist in the autoload; snapshot() returns active/max counts,
cache builds/hits, grants, registrations, despawns and rejection reasons.

## Validation

Run tests/test_traffic_population.gd with Godot headless for admission/capacity,
shared entrances, cancellation/expiry, full hull clearance, camera gating, route
edits/transforms, level teardown, independent progress and bounded repeated spawning.
Existing vehicle movement, NPC boundaries, economy/enforcement, appearance and replay
suites remain applicable. Replay requires its --seed-legacy setup in the same isolated
XDG_DATA_HOME before running normally.

An isolated preparation benchmark compared the previous Phase 1 per-car bake/world
transform loop with a cold shared-cache batch: 40 consumers, 1,007 baked points,
median of 11 batches, 1,759 microseconds versus 81 microseconds on this environment.
This measures route preparation only, not full-game FPS or total memory usage.

## Limits before Phase 3

No pooling, dynamic routing, lane changes, distance-based simulation or stuck-queue
removal is included. Capacity is first-come-first-served; entrance scheduling is not
a fairness guarantee. Reservations use conservative axis-aligned bounds. Prefab
footprint extraction currently supports the concrete BoxShape3D sedan layout;
unsupported/inherited collision layouts are rejected rather than guessed. Changing
prefab collision geometry while a level runs requires restarting to refresh its
footprint metadata. Manual cars should be placed with clear entrances; they register
capacity but do not pass through the spawner's admission query.

Validate density and visual spawning in-game and profile actual vehicle/physics
frame costs on target hardware before Phase 3. A simulated 120-second GameMap run
reached (and never exceeded) 40 active cars, with 69 spawns and 29 departures. That
run disabled the mission clock/player driving only in its external test harness.
Full-game before/after FPS, graphical playtesting, and an hours-long soak were not
performed. Phase 3 is not part of this change.
