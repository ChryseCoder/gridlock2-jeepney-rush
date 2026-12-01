# Phase 4: recovery, reliability and profiling

Baseline: main at d579a50 (Phase 3). Godot 4.7.2/Jolt, Linux Cloud execution,
December 1, 2026. Authored routes, scenes, intersection placements and gameplay
systems remain unchanged. TrafficPopulation still owns population/cache services;
TrafficManager still owns signal registration and player violation policy.

## Changed and new files

| File | Responsibility |
| --- | --- |
| `3D/Scripts/NPC/npc_vehicle_1.gd` | Inspector recovery settings, measured obstruction classification, recovery sampling, natural departure tags |
| `3D/Scripts/NPC/traffic_recovery.gd` and `.uid` | New per-car observer, bounded local target repair, conservative removal guards |
| `3D/Scripts/Environment/junction_coordinator.gd` | Periodic stale-state maintenance, bounded missing-plan retries, clearer denial reasons |
| `3D/Scripts/Environment/TrafficPopulation.gd` | Extended optional snapshot, distinct natural/recovery/external departures, level recovery counters |
| `tests/test_traffic_recovery.gd` | New isolated recovery and maintenance regression fixture |
| `tests/profile_traffic.gd` | Reproducible GameMap headless workload and metric output |
| `docs/traffic-phase4-measurements.json` | Recorded raw benchmark and soak snapshots |
| This document and the Phase 3 document | Configuration, evidence, limitations and validation instructions |

Godot UID metadata accompanies the new scripts.

No scenes or nodes are added to GameMap. No passenger, economy, enforcer, HUD,
player motor, route geometry or traffic-light configuration edits are needed.

## Classification

Each car samples at 2 Hz by default. It records world displacement, waypoint index,
distance to the target, desired speed after following/junction constraints, measured
speed, contact/sensor obstruction type, signal hold and junction access hold.

Classification is ordered conservatively:

1. `signal_wait`: signal hold; protected indefinitely.
2. `junction_wait`: denied access, including downstream congestion; protected indefinitely.
3. `following` / `vehicle_queue`: sensor or physical contact with a CharacterBody3D,
   including the player; protected indefinitely. Other moving characters are also
   protected conservatively rather than being assumed to be static scenery.
4. `static_obstruction`: static obstacle and measured speed below 0.1 world units/s.
5. `invalid_target`: absent runtime samples or out-of-range cursor.
6. `no_route_progress` / `route_divergence`: positive requested speed without progress
   toward the target; distinguished by whether the body actually moved.
7. `driving`: no evidence of one of these failures.

Protected waits clear the inactivity clock. They do not become failures through age.
Only failure evidence accumulates toward `stuck_after`. Meaningful displacement AND
route progress reset the attempt budget. This is a local watchdog, not a proof that
every possible navigation or software deadlock can be recognized.

## Recovery policy and Inspector settings

These exports appear in the NPC vehicle's Recovery group; units are seconds and world
units unless specified. Existing driving/following exports and interfaces remain.

| Property | Default | Meaning |
| --- | ---: | --- |
| `recovery_enabled` | true | Enable attempts; observation continues when false |
| `recovery_sample_interval` | 0.5 | Watchdog sampling interval |
| `recovery_progress_threshold` | 0.05 | Significant displacement/target-distance improvement per sample |
| `stuck_after` | 8 | Accumulated failure inactivity before the first attempt |
| `recovery_cooldown` | 10 | Minimum interval between attempts |
| `max_recovery_attempts` | 3 | Bounded attempts until actual progress resets the budget |
| `recovery_radius` | 1 | Maximum distance from a candidate local route segment |
| `recovery_search_points` | 32 | Forward search window in baked route samples, not meters |
| `unrecoverable_after` | 120 | Failure inactivity required after attempts are exhausted |
| `allow_recovery_despawn` | false | Explicitly opt into guarded failure removal |
| `recovery_player_distance` | 40 | Minimum player distance for guarded removal |

An attempt rechecks the current route and physical space. Lost runtime samples may
be restored from TrafficPopulation's existing authored-route cache. Invalid targets
may be replaced with the endpoint of a nearby segment in a bounded contiguous
window around the last good cursor. A forward-direction check prevents reversing
along the segment. The proposed body sweep must have no initial overlap and a clear
motion cast. Only the waypoint cursor changes: no teleport, body repositioning, new
routes, overtaking or authored geometry edits. Active junction membership prevents
target changes; the coordinator manages that state separately.

Repeated failures stop retrying after the configured budget. Forced removal defaults
off. Even when enabled, it requires exhausted attempts and the inactivity threshold,
no signal/junction hold or membership, no vehicle/player obstruction, no nearby
player, and the entire collider/visual bounding box outside the current camera's
frustum. Missing camera information denies removal. Occlusion is not permission.

All removal uses normal node lifecycle cleanup. Population slots/entrance reservations
and junction registrations use the existing tree-exit hooks. Natural endpoint exits
are tagged separately from recovery exits and other removals, so deletion cannot
inflate measured route throughput.

## Junction failure handling

Once per second, each coordinator checks stale references and abandoned grants.
Missing/out-of-tree owners are removed. A holder without a waiting record is cleared;
fresh physical occupancy still gates subsequent entry. Missing route-exit plans may
be rebuilt at most three times, spaced by the existing `reservation_timeout`.
Unrepairable plans fail closed with `route_has_no_exit` rather than masquerading as
ordinary `exit_blocked` congestion.

A committed grant may be cleaned up only after the owner is outside the expanded
conflict bounds AND is absent from the physical occupancy query, after no observed
movement/route-index progress for `reservation_timeout`. Normal moving departures
are left to the existing departure path. It is never released
because an occupied car timed out. Normal departure release also checks physical
occupancy, and a committed car with a lost exit plan fails closed rather than
dereferencing a missing plan index. Existing expiry of unused, uncommitted grants,
arrival/fairness policy and exclusive reservation rules remain in place.

Persistent downstream obstruction, occupied committed cars, and network gridlock
remain real congestion. Recovery does not admit conflicting traffic or delete those
queues. Stale-plan repair cannot make an invalid authored route safe.

## Diagnostics

Normal console diagnostics remain disabled. Use an on-demand development snapshot:

```gdscript
var traffic = get_node("/root/TrafficPopulation")
print(JSON.stringify(traffic.diagnostic_snapshot(), "  "))
```

Alternatively enable `TrafficPopulation.debug_enabled` in the Remote Inspector for
a development session, leaving `debug_interval` at 10 seconds. Existing controller
`debug_intersections` remains available. Do not request snapshots every frame:
junction occupancy diagnostics perform physical queries.

Snapshot fields include existing active/cap/reservation/cache/spawn/rejection counts,
`states`, `potentially_stuck` (vehicle/route/reason/inactivity/attempts/requested and
actual speed/target), `waiting_seconds_live`, `level` counters, and `junctions` with
occupants, holder, denial reasons, grants, departures and stale repairs.

`waiting_seconds_live` sums stopped protected waits for currently registered cars;
it is NOT cumulative waiting time for cars that already departed. `level` counters
reset when the final vehicle and watched route leave. Junction counters reset with
their level nodes. Unsuccessful attempts are `attempts - target_repairs`; recovery
removals have their own counter. Existing `stats` counters intentionally retain their historical
autoload/session lifetime; take before/after deltas for a level or experiment.

## Automated validation

26 new recovery checks plus the existing 1,405 checks passed: **1,431 checks, zero
failures**. Existing suites: movement 18, population 38, junction coordination 27,
NPC barriers 4, economy 36, appearance 18, replay lifecycle 56, minimap bounds 1,208.

The recovery fixture tests prolonged red/vehicle/junction waits, invalid cursor and
lost-cache restoration, route divergence, avoiding reverse repairs, bounded static
obstruction attempts, intentional player obstruction, default removal disabled,
camera/player-distance removal guards, cleanup and distinct departure counters,
level diagnostics reset, abandoned holders, occupied-holder protection, successful
plan rebuilding, bounded invalid-plan retries and grace-period cleanup of abandoned
physically clear holders. Existing junction/population
fixtures additionally cover reservation cleanup on vehicle removal, fairness,
clearance, red queues and restart lifecycle. Test-only thresholds are shorter than
festival defaults.

Run a suite with:

```sh
godot --headless --path . --script tests/test_traffic_recovery.gd
```

Run the other `tests/test_*.gd` scripts similarly. Replay lifecycle requires a fresh
test-only user-data directory: run once with `-- --seed-legacy`, then run normally
with the same isolated XDG_DATA_HOME. Never seed legacy saves into real player data.

## Reproducible headless performance workload

```sh
godot --headless --fixed-fps 60 --path . --script tests/profile_traffic.gd -- \
  --cap=40 --seconds=120 --warmup=60 --scale=1 --seed=314159
```

Repeat sequentially with caps 0, 20, 40, 60. Zero disables spawning. Same GameMap,
routes, frozen authored camera, stationary player, random seed, physics tick rate,
warmup and duration are used. Only the harness disables player physics and mission
timeout. Caps describe maximum population: natural exits and replacement delays
mean active counts vary slightly. The harness asserts cap compliance each tick and
empty population/cache/level counters after teardown. It prints `TRAFFIC_PROFILE`
followed by JSON.

| Cap | Mean / peak cars | Physics monitor p50 / p95 ms | Process monitor p95 ms | Physics-loop interval p95 ms | Static memory peak MiB | Natural completions in 120 s |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | 0.00 / 0 | 3.438 / 6.356 | 0.690 | 0.402 | 233.11 | 0 |
| 20 | 19.93 / 20 | 2.890 / 6.247 | 2.585 | 0.858 | 237.81 | 21 |
| 40 | 39.84 / 40 | 4.704 / 33.535 | 2.193 | 1.353 | 240.15 | 38 |
| 60 | 59.71 / 60 | 5.177 / 33.741 | 2.811 | 1.806 | 241.10 | 60 |

Recovery attempts and forced removals were zero in every benchmark. The full JSON
records spawn/rejection/cache counters, live waiting times, junction snapshots and
one NPC CharacterBody3D/one ShapeCast3D per active sedan. Spawn/cache/rejection
snapshot totals include warmup; departure/recovery event deltas cover measurement only. Jolt's aggregate active-body
Performance monitor returned zero despite known bodies, so the artifact records it
as null/unavailable; this is not evidence of zero physics bodies.

These are accelerated headless, fixed-step workload observations, NOT rendered FPS,
GPU times, export-build timings or target-machine performance. `TIME_PROCESS` and
`TIME_PHYSICS_PROCESS` are sampled Godot monitors; their update cadence can repeat
values across ticks. Their percentiles are monitor-sample percentiles, not instrumented
per-frame CPU percentiles. Physics-loop wall intervals provide separate consistency
data but include harness and scheduling costs. Static memory is Godot-tracked
allocation, not total RSS/VRAM. Shared-host noise and single runs (including tail-time
spikes) prevent a reliable scaling or frame-budget conclusion. No architectural
optimization, pooling or distance simulation is justified by these samples.

## Thirty-minute soak

```sh
godot --headless --fixed-fps 60 --path . --script tests/profile_traffic.gd -- \
  --cap=40 --seconds=1800 --warmup=30 --scale=8 --seed=314159
```

This advances 1,800 measured simulated seconds plus 30 warmup seconds at 8x time
scale. It is a coarse accelerated soak (7.5 physics steps per simulated second),
not 30 minutes of real-time gameplay or a replacement for normal-rate driving tests.
Measured population stayed 37–40 (mean 39.95), with **232 natural completions,
zero recovery attempts, zero target repairs, zero forced removals and zero external
removals**. Static memory peaked near 241.78 MiB. The final state was 36 vehicle
queues and four junction waits, with no car classified as driving. Long-lived congestion was retained,
not erased to improve throughput. No stale-state repairs were required in this final
soak; targeted fixtures exercise that cleanup. Occupied intersections were not timed
out. Teardown assertions passed.

## Festival settings and manual validation still required

Keep cap 40, default watchdog settings, guarded recovery removal OFF, population and
junction console logging OFF, existing signal timings/offsets, and exclusive junction
reservations. Do not increase the cap based on headless timings alone.

On the actual festival computer, run an exported build with the intended resolution,
renderer, graphics quality and VSync setting. Use the same map, stationary player,
camera position, seed 314159 and 60-second warmup/120-second measurement for each cap;
repeat at least three times, then repeat with ordinary driving and player blocking.
Use the Godot profiler/Performance monitors and an external frame-time recorder to
record rendered FPS, frame-time p50/p95/p99 and spikes, physics CPU, RSS/VRAM, actual
body/query counts where supported, spawn/departure deltas and waiting/recovery state.
Run a separate normal-rate 30-minute interactive soak and restart the level repeatedly.

Manual acceptance checklist (not performed in this Cloud session):

- Queue at red lights through several cycles; all cars remain and resume normally.
- Block a lane/exit with the player for several minutes; move away and verify restart.
- Inspect yellow commitment, conflicting approaches and occupied intersections.
- Watch tight corners and route ends; no reversing, visible snapping or lost targets.
- Reproduce a static obstacle; attempts stop at the configured bound and no visible
  vehicle disappears. If testing opt-in removal, verify offscreen/distance guards.
- Remove a committed test car and verify physical clearance before the next grant.
- Restart/replay several times; no retained cars, reservations or level counters.
- Check real camera edges, collisions, penalties, passengers, enforcers and refueling.
- Capture normal-rate sustained throughput and queue lengths at 20/40/60 on target hardware.

No rendered visual validation, graphical FPS/GPU profiling, target hardware run or
hours-long real-time soak was performed. Current-camera culling assumes the existing
single gameplay viewport; additional cameras require validating all views before
enabling removal. The local repair window cannot fix arbitrary displacement,
crossing/invalid routes or every oscillating failure. Actor-held and committed junction
deadlocks deliberately fail closed, requiring level/route review. Network gridlock,
local-only downstream checks and exclusive-junction throughput remain architectural
limits; dynamic routing, concurrency, overtaking and adaptive signals remain out of scope.
