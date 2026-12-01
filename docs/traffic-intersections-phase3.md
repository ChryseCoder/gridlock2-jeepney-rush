# Phase 3: intersection coordination

## Files and boundaries

IntersectionController.gd keeps its signal visuals, timers, player crossing checks,
TrafficManager registration and violation signal interfaces. It creates a child
junction_coordinator.gd for NPC admission. NPC vehicles retain their Phase 1 motor
and Phase 2 population/cache registration, adding a collection of weak intersection
constraints and a hard stop-distance budget. TrafficPopulation, authored paths,
GameMap geometry and gameplay/economy/enforcer scripts are unchanged.

## Admission, clearance and release

Approach Area3Ds register incoming NPCs; cars travelling outward through another
approach zone are ignored. Remaining cached route points identify the crossing and
its intended exit. A missing route exit fails closed with a warning, requiring the
junction geometry/route to be reviewed rather than permitting an unchecked crossing.

Access is deliberately exclusive: only one NPC reservation per junction, even for
opposing movements that might safely overlap. Before granting, the coordinator
checks vehicle/player occupancy in the conflict rectangle and space beyond the exit.
The downstream query covers one vehicle length plus Exit Clearance along the actual
route's exit heading. Moving physical obstructions can still cause a committed car
to wait; its reservation remains until it can finish, and it is never despawned.

Denied cars brake toward the stop plane, accounting for Front Offset. The motor's
movement budget cannot advance past that plane while denied. A reserved car becomes
committed when its front reaches the plane and may then clear through yellow/red.
Its reservation releases after progress reaches the planned exit and the rear has
cleared the conflict bounds. Node removal and junction teardown also release state.
Unused, uncommitted reservations expire; a stalled approach yields its turn while
keeping the vehicle. Already committed or physically obstructing vehicles are never
silently timed out. Physical occupancy is checked anew for the next requester.

Yellow decisions latch for each yellow phase: stop if distance exceeds v²/(2b)+0.1,
otherwise continue, subject to occupancy/exit safety. Committed cars ignore subsequent
signal transitions. Player red-light checks and five-second HUD penalties retain the
existing code path.

## Inspector configuration

Existing defaults remain Green Time 8, Yellow Time 2, All Red Time 1 (seconds).
Initial Phase Offset advances into the 22-second cycle: 9 starts in north/south
yellow with one second remaining; 11 starts in east/west green. Offsets apply at
initialization/restart, not as continuously adaptive timing.

New Junction Access settings:

- Signalized: true by default; false enables priority/yield/stop arbitration.
- Conflict Area: optional Area3D with a direct BoxShape3D CollisionShape3D child.
- Exit Clearance: 2 world units beyond one vehicle length.
- Stop Hold Time: 1 second stationary near the stop line for Stop approaches.
- Fairness Wait: 8 seconds; waiting minor approaches age into equal priority.
- Reservation Timeout: 5 seconds, for unused uncommitted grants only.
- North/South/East/West Rule: Disabled, Priority, Yield, Stop. Defaults Priority.
- Debug Intersections: false. When true, prints a snapshot at most every 10 seconds.

snapshot() exposes physical occupants, phase, waiting count, holder, grants,
departures and per-vehicle denial reasons. No console logging is added to normal
per-frame admission.

## Existing signalized GameMap junctions

Existing approach/light assignments remain valid. A null light/zone is allowed.
For two remaining axes, both phases remain; when only one axis exists, no phantom
opposite green is scheduled. Disabled approaches hold NPCs and do not count as an
active signal axis. Configure these settings before starting the level; restart
when changing approach topology.

Without Conflict Area, cardinally aligned junctions infer bounds from the inbound
stop planes. Each plane constrains only its approach axis, so a lateral lane offset
does not count waiting bumpers as occupants. Missing planes use conservative bounds
from the remaining lanes. Explicit authoring is recommended for irregular junctions.

To author one, add Area3D/CollisionShape3D(BoxShape3D) under the controller, covering
only the crossing asphalt between stop lines. Disable its collision layer, monitoring
and monitorable properties; assign it to Conflict Area. Do not include waiting lanes
in the box. Stop-zone volumes must start far enough upstream to detect a car before
its braking distance is exhausted. Verify the front offset for non-sedan prefabs.

## Add an unsignalized junction

1. Instance 3D/Scenes/Environment/UnsignalizedJunction.tscn at the junction height.
2. Fit its ConflictArea to the crossing and North/South/East/West approach boxes
   to the inbound lanes, upstream of their stop lines. Keep the collision child name
   CollisionShape3D. The prefab uses cardinal approaches and a 10x10 core.
3. Set major-road approaches Priority, minor roads Yield or Stop. Set nonexistent
   approaches Disabled and clear their exported stop-zone/light references.
4. Leave Signalized false; no light nodes are required. Use existing Path3Ds crossing
   and exiting the box. Never author a route that terminates in the reserved area.
5. Run with debug snapshots to check direction, intended exit and clearance.

No unsignalized instances are automatically scattered across GameMap: choosing
priority roads requires manual design. The reusable prefab and demo implement the
mechanic without changing existing road geometry.

Run 3D/Scenes/Levels/TrafficJunctionTest.tscn directly for a visible north-priority /
west-yield two-car example. Its junction_demo.gd builds two isolated test routes;
it does not edit GameMap. Change West Rule to Stop to inspect the dwell behavior.

## Verification and limitations

Automated fixture: tests/test_intersection_coordination.gd. It covers red/green,
blocked exits, commitment across phases, conflicts/player occupancy, yellow braking,
offsets/reloads, T-junctions/closed approaches, yield/stop/fairness, stale reservation
release, and the real player violation-to-HUD pipeline. Existing movement, population,
boundary, economy, appearance, replay and minimap suites also remain applicable.

A matched seeded fixed-step 120-second comparison on the same map/cap produced 26
natural route completions with the previous controller, versus 24 with coordination;
both peaked at 40 cars. The baseline harness substituted only the previous controller
script and restored its scene assignments at runtime. This is one throughput sample,
not a statistically significant performance/FPS benchmark. Conservatively serializing
crossings reduces throughput; it is a safety tradeoff, not a speed optimization.

A 600-simulated-second map run stayed capped at 40, with 237 spawns and 197
natural route completions. No test deleted waiting queues.
Runtime harnesses disable mission timeout and player driving only for the experiment.
Interactive visual testing, target-hardware frame profiling and hours-long soaks are
not covered by these headless checks. Recheck inferred cores, braking distances,
close junctions and actual traffic demand in-game before Phase 4.

Limitations: box-shaped conflicts, cardinal auto-inference, exclusive reservations,
local downstream clearance, and priority aging rather than full road-sign rules.
A reservation does not guarantee a later player obstruction cannot block its exit.
Genuine network gridlock can still occur; no dynamic routing, queue deletion, pooling,
lane changing or adaptive signals is introduced. For subsequent recovery safeguards,
diagnostics and profiling, see [Phase 4](traffic-recovery-phase4.md).
