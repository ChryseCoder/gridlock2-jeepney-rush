# Vehicle movement stabilization

Driving parameters now use world units. The sedan's old speed 2 multiplied by
root scale 3.2 produced 6.4 units/second. Its scene now explicitly configures
speed/acceleration/braking as 6.4 / 6.4 / 16, preserving the old free-driving pace.
Changing visual/root scale no longer multiplies driving velocity.

Cars consume successive baked route segments using a distance budget each
physics tick. Progress requires actual movement: collisions cannot advance the
waypoint index through an obstacle. Despawning requires reaching the last point.
Path3D resources and authored geometry are unchanged.

The forward ShapeCast uses an explicit world transform and a per-instance box.
Following Distance is the desired clearance beyond the front probe. Time Headway
adds a speed-dependent gap; Detection Distance and braking distance determine the
probe's reach. Gap Response controls approach speed. Sensor Width and Front Offset
should be tuned for each vehicle's footprint. Ordinary obstacles, moving vehicles,
and stopped players constrain speed. There is no automatic overtaking.

Traffic signals retain the existing stop command and queue-state API. Queue flags
are refreshed from sensing, rather than latched from another car's waiting flag.
Current speed is reconciled with actual movement after collision response.
The controller enforces its route elevation; the redundant native Y lock is removed
because it can retain the scene's original height when placed on a different route.

## Validation

Run `godot --headless --path . --script tests/test_vehicle_movement.gd`.
The isolated fixture covers scale-independent speed, high-speed corner traversal,
endpoint despawning, three cars sharing one route, moving/stationary following,
configurable gaps, real stop-zone red/green queue behavior, player obstruction,
physical blockage and resuming after clearance.

Existing suites: `test_traffic_economy.gd`, `test_npc_appearance.gd`, and
`test_replay_lifecycle.gd` in `tests/`. The replay suite needs its legacy-save fixture:
run it first with `-- --seed-legacy`, then normally, using the same isolated
`XDG_DATA_HOME` for both processes.

## Limits and next phase

This remains planar, kinematic lane following with smoothed visual yaw, not a
wheel/turning-radius simulation. Detection follows the immediate segment and does
not predict a leader around a bend or resolve crossing traffic. Existing red-stop
zone behavior, route copies per car and decentralized spawning remain. There are
no lane changes, alternative routes, population caps, pooling or deadlock recovery.
Before Phase 2, visually tune gaps/probe dimensions on the live map, validate tight
junctions and braking-zone placement, and profile vehicle density at the target
frame rate. Preserve the shared public interfaces when introducing lane/junction
coordination.
