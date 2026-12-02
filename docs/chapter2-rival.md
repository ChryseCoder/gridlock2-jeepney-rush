# Chapter 2 scripted rival encounter

Uses the current authored Chapter2Objectives layout. This is a scripted story vehicle,
not a modification of ambient traffic AI or a traffic-spawner vehicle.

## Scene wiring

```text
StoryEvents
├── RivalPlaceholder
│   ├── RivalPath (existing authored Path3D / Curve3D, unchanged)
│   └── RivalJeepney (rival_jeepney.gd)
│       ├── Sprite3D
│       ├── CollisionShape3D
│       └── BoardingPoint (new, outside the passenger-side body)
└── DummyPassengersPlaceholder
    ├── DummyPassenger (rival_passenger.gd)
    ├── DummyPassenger2
    ├── DummyPassenger3
    └── DummyPassenger4
```

The rival starts at the first baked point, accelerates along the original world-space
curve and brakes to its exact end. It then stays parked for the entire attempt.
Motion stops at physical obstructions and resumes when they clear; it does not slide
through obstacles, reroute, overtake, despawn or register with TrafficPopulation. It joins npc_vehicles only for existing
stop-zone/occupancy recognition and implements the existing junction interfaces.
The route crosses IntersectionController13: the rival obeys its reservation, signal
and stop-distance rules and releases its grant after clearing it. The coordinator
and ordinary traffic scripts are unchanged.
There is one additional authored story vehicle, separate from the normal traffic cap.
The collider is upright and shallow enough to clear the road surface, while the
sprite lies flat and rotates with the route heading.

After the boarding delay the four assigned actors walk to BoardingPoint using the
existing passenger obstacle pathfinder. They are hidden/removed once accepted by
the rival. Only that assigned group boards; ordinary player fares are never claimed
by the rival, which implies it has no room for them.

The three normal authored mission passengers, their destinations, dialogue and
legality settings remain unchanged. Rival fares never call player boarding, earn
money/time, trigger enforcement or decrement the mission quota. They have no player
pickup detection and collision layer zero, so player/traffic bodies do not interact
with them. Their own movement still checks world and vehicle obstacles.

Green cylinder meshes are hidden both in the objectives scene and at runtime.
Minimap eligibility is separate from boardability: rival actors keep the existing
nearby passenger dots while waiting/walking, and those dots disappear on boarding.
The existing passenger detection radius still applies. Normal disembarking passenger
markers retain their previous behavior.

## Inspector / authoring

Select RivalJeepney:

- **Path Node**: RivalPath, already assigned.
- **Passengers Path**: the sibling DummyPassengersPlaceholder group; update this if
  renaming/reparenting the group.
- **Driving Speed**: default 4 world units/sec.
- **Acceleration / Braking**: defaults 4 and 8 world units/sec².
- **Boarding Delay**: default 0.5 seconds after stopping.
- **Front Offset / Sensor Width**: default 1.5 / 0.85, matching this body for existing junction clearance checks.

Move BoardingPoint to a clear exterior door position if changing the body artwork.
Keep the path endpoint beside the passenger line, with room for the entire vehicle.
Duplicate one of the existing dummy actors to add rival fares, or assign
`rival_passenger.gd` to a Passenger prefab root. Keep them direct children of the
assigned group. The dedicated script enforces non-mission, non-player boarding.
Place ordinary mission fares under Passengers using the normal Passenger script.

For optional engine/arrival sound, the existing FeatureAudio component can be added
without changing the traffic system (e.g. play a loop on ready, stop on `parked`).
No new audio files are assigned by this encounter.

## Validation and limitations

`tests/test_chapter2_rival.gd` runs the authored scene: drive/park, actual boarding of
all four actors, unchanged player ledger/quota, hidden cylinders, actual minimap
markers, pause, indefinite parking, cleanup, player rejection and physical-blocker
stop/resume. It also checks enlarged NPC vehicle footprints and swept baked route
segments against the parked rival on ALL authored traffic routes. The current endpoint
near (-10.543, -224.749) clears the nearby routes; the closest centerlines are about
1.25 units away. Repeat this test if changing the path, body size or parking position.

Tests use headless physics and authored geometry. Live traffic can legitimately wait
while the rival crosses a lane during arrival. The geometric parked-clearance check
is not a prolonged congestion/throughput benchmark. Visually check sprite heading,
boarding pacing and the parked position at the festival camera/resolution, and run
Chapter 2 with normal traffic and player driving before the event. A permanently
blocked arrival deliberately waits rather than teleporting or deleting anything.

The earlier storyline restrictions against moving rivals are superseded only for
this explicitly requested scripted arrival. No general rival AI, passenger stealing,
new traffic navigation, campaign branching or normal traffic recovery changes are added.

Recorded validation: **1359 checks passed, zero failures**: rival encounter 25,
campaign 63, economy 36, minimap bounds 1,208, junction coordination 27. Editor
import passed. Curve data and the normal Passengers/Destinations sections are
byte-identical to the authored scene. Existing traffic scripts are unchanged.
Campaign quota checks now accept Inspector-authored passenger counts instead of
assuming the old one-passenger Chapter 2 template. No commit/push is automatic.
