# Chapter traffic and localized spawning

## Enabled campaign changes

Chapter 3 disables the full routes that physically cross its barricades:
`North3`, `North5`, `North6`, `North7`, `South4`, `South5`, `South9`, `wf2`,
`ew1`, and `ce1`. Their Timer nodes stop; hiding their spawner nodes would not
have stopped spawning.

Four local entrances follow approved open portions of the existing geometry:

| Source | Start distance | End distance | Purpose |
| --- | ---: | ---: | --- |
| North3 | 80 | 335 | Earlier traffic along the opening passenger's street; ends before closure |
| North5 | 45 | Original end | Starts beyond the northern barricade |
| South9 | 400 | Original end | Starts east of the central-west closure |
| ce1 | 105 | Original end | Starts north of the central barricade, near the first destination |

Distances are cumulative world units along cached baked route points. Runtime
`ChapterTraffic` contains four Path3D/TrafficSpawner pairs. The source Path3Ds,
road meshes, lane placement, lights and junction configuration are untouched.
Windows reuse the baked trajectories as short linear segments; there is no new
road graph or rerouting. Each local Timer uses the chapter's 10-second interval
and existing density multiplier (Chapter 3: 0.6), with existing jitter. Admission
still requires an off-screen clear entrance and an available population slot.
The 20-vehicle chapter cap remains in force.

## Chapter 4 temporary congestion

`Chapter4Objectives/StoryEvents/TemporaryTrafficJam` instances
`TemporaryTrafficJam.tscn`. Three cars stage on the existing North12 lane at IntersectionController17,
just above Mabolo Bridge. The lead car is at the point nearest the core center,
approximately (x=-348, z=-329); the other two queue behind at z=-334 and -339.

- `source_route_path` resolves relative to the level root.
- `queue_distances` selects initial positions along that route (110, 105, 100).
- `trigger_radius` defaults to 35 world units around the encounter node.
- `hold_seconds` defaults to 10 seconds after the player approaches.
- Staged cars count against TrafficPopulation's cap: initially 3 story cars and
  at most 17 additional cars. Setup uses ordinary admission/reservations; a
  blocked/visible/over-cap slot is skipped with a warning, never forced.
  The preset opts into `allow_junction_staging` for its one-time authored setup.
  This permits an empty core but rejects existing holders, occupants and pending
  core reservations. Ordinary mid-route spawning still rejects junctions.
- Held cars report `story_wait`; they are exempt from stuck recovery. At release
  they use the normal following, collision, signal and reservation controller.
  The car already inside the core can clear when released; trailing cars still
  obey their approach signals. A red light or player obstruction can extend
  the trailing queue's wait beyond the story hold. Physical core occupancy
  blocks conflicting green approaches throughout the hold.
- Cars drive the original route; there is no timer-driven deletion. At the route
  endpoint they wait if visible, nearby, blocked or still attached to a junction.
  They exit only when the existing conservative recovery visibility/range checks
  allow it. Successful exits are counted as `level.story`, separately from
  ambient `level.natural` and recovery removals.
- Pausing stops the hold; retries construct a fresh queue and free old tracking.
  The encounter does not add a passenger objective or block level completion.

Move the trigger independently if desired. To relocate the actual queue, select
an appropriate source route and distances, then validate its lane, approach zones,
clearance and departure path. Moving only the encounter node does not move cars.

## Inspector controls and prototype

On any Chapter scene root, expand **Chapter Traffic**:

- `disabled_traffic_routes`: source route names to suppress in this chapter.
- `local_traffic_windows`: Dictionary of route names to Vector2(start, end).
  Negative end means the original endpoint. New windows must be checked against
  closures, junctions and endpoint clearance before use.
- `local_traffic_interval`: base interval for the replacement entrances.
- `localized_traffic_enabled`: opt-in prototype, **false in all saved chapters**.

With the prototype enabled, existing spawner timers sample nearby locations on
those same allowed routes instead of only their first point. The chosen index
is stored in the entrance reservation and initializes the vehicle at precisely
that point, with the correct next waypoint. Invalidated/mismatched reservations
are rejected. No shared route geometry changes.

In the running game's Remote tree, select `/root/TrafficPopulation` to tune:

| Property | Default |
| --- | ---: |
| local_min_distance | 25 |
| local_max_distance | 110 |
| local_sample_spacing | 8 |
| local_attempt_limit | 6 |
| local_clearance | 6 |
| local_min_remaining | 40 |

Each attempt checks the visual envelope against the camera frustum, reserves a
clear longitudinal buffer, and excludes junction cores plus stop-zone bounds.
The existing population cap includes pending requests. Local vehicles and fixed
chapter-window vehicles wait for a safe hidden route-end exit. Existing ordinary
full-route vehicles retain their original endpoint behavior.

This is a spawning prototype, not distance-based recycling or simulation LOD.
Once admitted, cars continue their routes even if the player leaves the area.
It does not fix the known junction eligibility defect documented in
`traffic-critical-followups.md`. Do not assume denser nearby traffic proves
sustainable throughput. Keep it off for the festival until rendered validation
and longer moving-player tests support enabling it.

## Reproducible verification

```
godot --headless --path . --script tests/test_localized_traffic.gd
godot --headless --path . --script tests/test_chapter_traffic.gd
godot --headless --path . --fixed-fps 60 --script tests/profile_local_traffic.gd -- --mode=baseline --seconds=600
godot --headless --path . --fixed-fps 60 --script tests/profile_local_traffic.gd -- --mode=chapter --seconds=600
godot --headless --path . --fixed-fps 60 --script tests/profile_local_traffic.gd -- --mode=prototype --seconds=600
```

Run simulations sequentially with isolated XDG_DATA_HOME directories; tests may
exercise session saves. The harness fixes seed 314159, Chapter 3's starting
player/camera position, a 1/60-second physics step and cap 20. `baseline` disables
the new chapter controls; `chapter` enables the fixed windows; `prototype` also
enables local selection. Gameplay countdown/failure are disabled for profiling.

The shared jam scene sets the center queue; Chapter 4's existing encounter-node
position still controls only the player proximity trigger. Changing it does not
move the queue.

Manual validation: drive both Chapter 3 mission trips and observe entrances for
pop-in; approach the Chapter 4 jam from both directions; block and unblock its
lead car; pause during the hold; restart both chapters; follow cars to local
endpoints; and test a moving player with the prototype. Headless measurements
do not establish rendered FPS or final gameplay quality.

## Recorded validation

Godot 4.7.2, headless. New suites: localized admission/initialization/cleanup
**21/21**, chapter windows and staged encounter **36/36**. Existing movement
**18/18**, population **38/38**, junction coordination **27/27**, recovery
**26/26**, economy **36/36**, and invisible-boundary **4/4** passed.
Campaign **60/63** retains the three previously reproduced Chapter 4
passenger-count/settlement assumptions. Rival **24/25** retains its expected
red-wait/grant assertion failure; the same failure was reproduced with the
original pre-change traffic scripts loaded in memory. Its route traversal,
parking, boarding, blockage/resumption and cleanup checks pass. These unrelated
assertions and campaign content were not rewritten to make the results pass.

Ten simulated minutes per configuration, run sequentially under the harness
conditions above (30 simulated minutes total):

| Configuration | Peak vehicles | Mean within 50 units | Mean within 110 units | Natural completions | Recovery attempts | Forced removals | Headless physics monitor p95 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Original entrance configuration | 20 | 0.12 | 0.33 | 30 | 15 | 0 | 12.67 ms |
| Chapter 3 filters/windows | 20 | 0.29 | 0.84 | 140 | 0 | 0 | 16.74 ms |
| Filters/windows + prototype | 20 | 2.12 | 5.74 | 290 | 0 | 0 | 9.53 ms |

The mean nearby count in the first 30 seconds was 0.27, 0.63 and 2.50 respectively.
The longest sampled gap without a natural completion, including startup, was
270, 37 and 23 seconds. Final sampled moving counts were 0, 19 and 16 respectively. The
prototype's final snapshot includes 17 driving vehicles and 3 junction waits;
these stationary-camera results do not establish long-term stability.

The fixed chapter configuration is the festival recommendation. The prototype
improves nearby presence and throughput at this stationary camera location,
but does not recycle distant cars as the player moves. Keep it off by
default. No forced removals contributed to these throughput totals. No definitive
root cause or fix for the separate junction eligibility issue is claimed here.

`local-traffic-measurements.json` stores conditions, summary counters and sampled
timelines. Monitor values describe this headless Cloud environment, include
startup, and are not rendered gameplay FPS or target-hardware performance.
Rendered pop-in checks, moving-player density tests and a full interactive
campaign playthrough remain manual validation tasks.

The final code refreshes following/sensor state while waiting for a hidden
endpoint exit. Otherwise a vehicle could retain an old leader observation after
that leader departed and occupy a population slot indefinitely. The localized
suite covers this case, and the recorded runs use the fix. Engine monitor
percentiles are rough single-trial observations from an accelerated headless run;
they are not independent per-tick samples or a reliable rendered-performance
comparison. No optimization or target-hardware speedup is claimed.

## Center-placement follow-up

Restored Chapter 3's ten disabled source routes after the latest scene update
removed the list. Other recent timer, localized-mode, trigger-position and
refueling edits are retained. Added setup-only junction admission for the center
queue, guarded against occupied/reserved cores and repeat staging. Targeted
checks cover front-car placement on North12, trailing positions, conflicting
green traffic held outside the occupied core, departure and retry cleanup.
The earlier benchmark table used Chapter 3's previous 0.6 spawn multiplier;
the current 0.5 scene setting has not been rebenchmarked here.
Follow-up checks passed: chapter traffic 41/41, localized/staging admission
25/25, junction coordination 27/27 and population management 38/38.
