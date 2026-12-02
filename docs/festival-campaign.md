# Festival campaign: setup and authoring

Baseline: main `62575f4`. This implements the approved five editable templates, not a
new traffic or quest architecture. No road/route geometry is changed. Encounter props
are intentionally left for the level designer. Nothing is automatically committed,
merged or pushed.

## Architecture and files

- `GameMap.tscn` remains the only world/map definition. Its root uses the new
  `3D/Scripts/Campaign/chapter_setup.gd`. Existing Passengers and Destinations
  containers remain at their original root paths; StoryEvents is another empty slot.
- `3D/Scenes/Campaign/Chapter1.tscn` through `Chapter5.tscn` inherit GameMap. Each
  contains only configuration, an objective-scene reference and a player-spawn override.
- `Chapter1Objectives.tscn` through `Chapter5Objectives.tscn` contain only passengers,
  destinations and optional story triggers. The old two sample passenger objectives
  are in Chapter1Objectives, with legal stops. Direct GameMap testing mounts this
  same content, uses chapter number 0, suppresses campaign dialogue/history and keeps
  its ordinary results/retry behavior.
- `StoryTrigger.tscn` and `story_trigger.gd` provide a nonblocking, player-filtered,
  once-per-attempt conversation area. Template encounter triggers start disabled.
- MissionManager retains objective counting, failure and settlement responsibilities.
  It now receives chapter metadata and queues opening/closing dialogue.
- GameSession retains the economy and retry rules. It records immutable copies of
  successful numbered-chapter settlements, deduplicated by chapter number, and
  aggregates them for the ending. It does not save a campaign to disk.
- LevelResults retains its grid and buttons; Chapter 5 switches it to campaign totals
  and a Main menu action. Chapter 1–4 use the existing next-scene transition.
- Passenger adds configurable boarding and arrival lines. Player's manifest now
  preserves arrival lines through disembarkation; existing fare/time rewards remain.
- MainMenu's Game Scene now points to Chapter1. The existing assigned video and
  once-per-application guard remain unchanged.
- TrafficPopulation's only source change is its default cap from 40 to 20. No traffic
  AI, coordination, movement, recovery or spawning algorithm was modified.

The chapter root applies configuration in `_enter_tree`, before actor ready/group
registration, HUD countdown initialization, spawn timers and deferred mission counts.
It mounts objective content before those systems initialize. MissionManager queues
opening dialogue after clearing previous dialogue and setting up fuel/objectives.
Final passenger arrival waits for its arrival dialogue, closing dialogue and active
enforcement before normal completion. No mandatory fuel/checkpoint requirements exist.

## Root Inspector properties

Open an inherited Chapter scene and select its root:

| Property | Purpose |
| --- | --- |
| Chapter Number | 1–5 enables campaign metadata/history; 0 is standalone map testing |
| Chapter Title | Name shown in results and kept in history |
| Opening Dialogue | Array of intro lines queued after mission initialization |
| Closing Dialogue | Array of outro lines queued after required arrivals and enforcement |
| Countdown Duration | Seconds assigned before HUD starts; templates 240, Chapter 3 300 |
| Maximum Npc Vehicles | Chapter vehicle cap, clamped to 1–20 |
| Spawn Interval Multiplier | Existing spawn-rate multiplier; all templates use 1.0 |
| Spawning Enabled | Toggle NPC traffic for that chapter/test |
| Next Chapter Scene | Chapters 1–4 point to the next inherited scene; Chapter 5 empty |
| Objectives Scene | Small content scene mounted into the three named containers |

Default caps: **15 / 20 / 15 / 20 / 10**. GameMap directly uses 20. The ambient
pedestrian budget is separate and retains the current map's setting of 30.
Edit the inherited Player node's Position/Rotation for a chapter-specific spawn;
keep it clear of traffic, scenery and pickup volumes during the intro.

## Chapter contents

1. **Just Another Day:** original two fares, now both legal; existing tutorial video.
2. **Competition on the Road:** one legal fare; optional disabled rival-area trigger.
3. **The Never-Ending Construction:** longer legal fare; optional disabled construction
   trigger. Existing fuel drain and paid stations, with no forced purchase requirement.
4. **One Violation Away:** one required legal fare to Plaza Avenue; a separate optional
   fare requests an illegal Novela St. stop near the existing DropoffEnforcer. Only the
   legal fare is needed to finish. No destination-selection/branching framework is added.
   Accepting a ticket or evading uses existing enforcement outcomes. Dropping off an
   optional fare never changes the mandatory quota.
5. **The Last Trip Home:** one short west-side pickup/drop-off, arrival dialogue,
   chapter closing lines, campaign totals and menu return. It uses the normal 75%
   fuel penalty when applicable and needs no fuel purchase to complete its short trip.

## Author passengers and destinations

1. Open the chapter's `ChapterNObjectives.tscn` (not the large GameMap).
2. Under Passengers, instance `3D/Scenes/NPC/Passenger.tscn`. Set Position on clear,
   walkable ground. Keep the existing prefab scale/visual configuration.
3. Set Destination Id. Enable Is Mission Passenger for required fares; disable it for
   optional fares. Set Legal Pickup. Do not simply hide actors to remove objectives.
4. Set Boarding Dialogue and Arrival Dialogue in Story Dialogue. Boarding lines may
   contain `{destination}`. Empty boarding lines retain the standard greeting; empty
   arrival lines add no conversation.
5. Under Destinations, instance `PassengerDestination.tscn`. Assign the matching,
   unique Destination Id, Position and Legal Dropoff. Check its EntryPoint is reachable
   from the vehicle exit without a wall, road barrier or long unsearchable detour.
6. Keep at least one required mission fare in each chapter: a zero-passenger level
   intentionally does not auto-complete. Do not add duplicate destination IDs or two
   competing areas for the same fare. Root validation reports missing/duplicate IDs.
7. Save, then run the inherited Chapter scene to verify its actual quota, arrow and
   minimap activation, boarding, arrival, rewards and completion.

Use ordinary legal mission stops in Chapter 4. Keep the restricted optional fare
optional if relocating it, and position the enforcer so its existing detection range,
line of sight, walking path and home-centered pursuit radius work. No extra charge
or forced violation is required by the chapter controller.

## Author triggers and encounter props

1. Under StoryEvents in an objectives scene, instance StoryTrigger.tscn (or use the
   supplied EncounterTrigger). Place its box at road height beside the intended stop.
2. Set Dialogue Lines, resize CollisionShape3D, then enable Enabled. Leave collision
   layer zero. Only bodies in Player trigger it; traffic and ambient walkers do not.
3. Trigger state is local to the scene instance, so it resets on retry. It does not
   block movement, complete missions, change routes or grant rewards.
4. Add a Sprite3D/mesh for a stationary rival or accident aftermath. Reuse the vehicle
   artwork, not an active Player/NPC prefab with gameplay scripts/groups. Construction
   materials are already available in the Environment scenes/assets.
5. Use visual-only props outside active lanes. Keep the full NPC body sweep, spawn
   entrances, stop zones, conflict areas and downstream clearance unobstructed. Also
   leave passenger/enforcer walking corridors clear. Do not implement a detour by
   closing an active route. Suggest an open street through dialogue instead.
6. Before enabling physical collisions on any prop, verify both directions of nearby
   NPC traffic at the chapter cap and a complete player delivery. Current templates
   add no physical encounter obstacles.

## Testing

- Individual chapter: open ChapterN.tscn and Run Current Scene. A fresh application
  starts with normal opening cash. It will not play the menu tutorial when run this way.
  Running Chapter 5 directly produces a one-chapter summary, accurately reflecting
  that test run rather than inventing previous chapter results.
- Direct world: run GameMap. Its chapter number is 0, its cap is 20, and its two
  sample objectives still work without campaign history or chapter dialogue.
- Full campaign: Run Project, press Play, watch/skip the tutorial, complete both
  Chapter 1 fares, then use Next level through Chapters 2–5. Verify carried cash,
  points and results. The final Main menu action unpauses correctly. Play again
  resets the ledger/history while preserving the video-seen flag until app exit.
- Retry: use Pause/Failure Retry midway through a chapter, after buying fuel or
  receiving a ticket. Check opening cash/points/fuel penalty are restored, intro and
  one-shot events reset, completed prior history remains and failed fares are absent.
- Script suites: run `godot --headless --path . --script tests/test_campaign.gd` and
  existing `test_*.gd` scripts. Replay lifecycle needs its disposable user-data/legacy
  seed setup; video playback tests need a short real .ogv fixture.

## Outstanding manual work and limits

Place the rival/construction/accident props and enable their optional triggers only
once their positions are reviewed. Finish the team's dialogue, trip timing, audio,
spawn orientation and route presentation. Rendered chapter-by-chapter driving and a
full festival-machine campaign run remain necessary: automated transition tests use
simulated mission arrivals, plus a real final-fare manifest/disembarkation/entry test.
They do not prove a player can drive every authored trip without making a wrong turn.

No moving rivals, live accidents, road closures, mandatory refueling, arbitrary starting
fuel, branching objectives, persistent campaign saves or new traffic mechanics were
added. Cash/fare/fine constants remain unchanged. All chapters retain full fuel/75%
penalty initialization from existing MissionManager/GameSession rules. The known
junction admission inconsistency is tracked separately in
`docs/traffic-critical-followups.md`; cap 20
is provisional, not a claim that the defect is fixed. The earlier full-map gridlock
and target-hardware performance limits still need normal gameplay review.

Campaign history covers delivered passengers, fares, fuel expenses, gross/paid fines,
shortfalls converted to fuel penalties, net income, points and remaining cash. Converted
shortfalls are not presented as money still owed. Closing dialogue is additive; the
shared auto-advance dialogue presentation and queue are retained.

## Recorded validation

Final editor import passed. **1545 automated checks passed, zero failures**:
campaign 63, economy 36, pedestrian suites 19+19, movement 18, population 38,
junctions 27, recovery 26, barriers 4, appearance 18, minimap 1,208, replay 56,
video 13 (with an actual generated Theora/Vorbis playback fixture).
Existing economy/replay fixtures were updated to current objective paths and
arrange clear test space independently of authored spawns. No target-hardware,
rendered full-campaign driving or new prolonged soak was run.
