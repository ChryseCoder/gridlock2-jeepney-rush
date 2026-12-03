# Area name announcements

GameMap's existing `AreaNames` node now uses `area_name_display.gd`. All 14
existing Area3Ds and their collision shapes are retained. The zones use
`area_name_zone.gd` and trigger only for bodies in `Player`/`player` groups.
They are detection-only (collision layer 0, mask 1); NPCs do not announce names.

`HUD.tscn` adds a single `AreaNameLabel` in the upper-left, below the top edge,
with a warm cream font and black outline. The timer's Delta label and passenger
dialogue remain separate. Existing HUD code does not need modification.

## Timing and overlap policy

- Default lifetime is five gameplay seconds: 0.5 fade-in, 4 held, 0.5 fade-out.
  Pause freezes both fades and repeat timing.
- The player must remain in the selected area for 0.5 seconds to settle a border
  crossing. Brief oscillations do not trigger a replacement.
- In overlaps, the current area stays selected at equal priority. Higher-priority
  areas may supersede it. Simultaneous initial overlaps use priority then node
  path order, so physics callback order cannot cause flicker.
- One label and one tween are used. A new announcement cancels the previous one
  and starts a fresh fade-in; announcements are never stacked or queued. Its
  five-second lifetime can therefore be interrupted by a different area.
- Multiple collision shapes and transitions between zones with the same display
  name do not restart the label's lifetime.
- The same name is suppressed for ten seconds after its last announcement.
  Revisits during that window are discarded, not queued. When a suppressed
  different area is selected, the previous area's label is cleared to avoid
  showing the wrong name. Staying in a zone never announces repeatedly; leave
  and re-enter after the cooldown for another announcement.
- Starting inside a zone is detected. Scene restarts reset notification history.

## Inspector setup

Select `GameMap/AreaNames` to edit:

| Property | Default | Meaning |
| --- | ---: | --- |
| Display Seconds | 5 | Total lifetime including both fades |
| Fade Seconds | 0.5 | Duration of each fade, capped at half the lifetime |
| Border Settle Seconds | 0.5 | Stable selection required before announcing |
| Repeat Cooldown Seconds | 10 | Suppression interval per display name |
| Label Path | ../HUD/Hud/AreaNameLabel | Shared announcement label |

Select an Area3D to edit **Display Name** (empty uses its node name) and
**Display Priority** (higher wins overlaps). For example, give a specific
terminal priority 10 to supersede a surrounding street at priority 0.

To add a district, create an Area3D beneath AreaNames and add collision shapes at
jeepney height. Keep monitoring on and collision mask 1. Attach
`area_name_zone.gd` for custom title/priority controls; an ordinary Area3D without
that script also works with its node name and priority 0. Zones are discovered
when the level starts. Layout/style can be edited on `HUD/AreaNameLabel`.

## Chapter 3 route-list follow-up

Restored the ten source-route names explicitly in `Chapter3.tscn`:
North3, North5, North6, North7, South4, South5, South9, wf2, ew1 and ce1.
No other recent chapter settings were changed.

The shipping scripts only read this property; they do not clear it. The baseline
profiling harness clears it only on its in-memory test instance. Git confirms
that recent pushes removed the property from the scene file, but does not
establish which editor action caused that removal. A PackedScene pack/load
round-trip preserves the restored list in this environment.

On subsequent main-branch syncs, check the saved property as well as the runtime
spawners and flag removals. If Godot was open while files were pulled, reload the
updated scene before saving an older open copy over it. This is a possible source
of stale scene settings, not a confirmed diagnosis of the reported removals.

## Validation

```
godot --headless --path . --fixed-fps 60 --script tests/test_area_names.gd
```

20 checks cover initial overlap, multiple shapes, real player physics, NPC
filtering, sticky/priority overlaps, border jitter, same-name transitions, fade
phases, expiry, repeat suppression, pause and restart, all authored GameMap zones,
the serialized route list, PackedScene round-trip persistence and stopped route
timers. Existing drop-off balance checks (19) and minimap bounds checks (1,208)
also passed. Headless tests validate behavior; rendered text placement/readability
still needs a gameplay look at the target display resolution.
