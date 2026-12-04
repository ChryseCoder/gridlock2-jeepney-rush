# Camera rotation, minimap rotation, and refueling markers

- Press **M** to switch both the player camera and minimap together between fixed and player-heading rotation. **N** has no rotation binding. Position following is active in both modes. This rotates the view, not the jeepney or its steering controls.
- The minimap switches between north-up and player-heading-up. The player arrow rotates in fixed mode and points upward in rotating mode. Map rotation bounds take the viewport corners into account; the existing padded player-marker bounds remain active.
- Both modes start fixed. Choose a different initial mode with **Follow Player Heading** on GameMap's `HUD/Minimap` node; it initializes both views. Toggles reset with a scene reload; they are not saved settings. Rebind `toggle_view_rotation` in Project Settings → Input Map. Holding a key does not toggle repeatedly; pausing suspends these inputs.
- All active `RefuelingAreas` show orange diamonds. Off-map stations use edge arrows just like destinations. No passenger needs to be aboard. Removed or nonmonitoring stations lose their markers. Change **Map Markers → Refuel Marker Color** on `HUD/Minimap` in the Inspector.
- Only map content rotates: the frame, area title, and marker sizes stay stable. Destination and passenger markers use the same transformed coordinates as refueling markers.

Modified files: `camera_3d.gd`, `minimap.gd`, and `project.godot`. No scene restructuring or fuel/economy logic changes are needed. New regression fixture: `tests/test_view_rotation_refuel.gd`.

Validation: headless checks cover real M input, synchronized views, the removed N binding, paused input, camera heading, map heading, rotated texture coverage at world borders, padded player bounds, refueling marker color/position/edge bounds/removal, and restoration of fixed views. The existing minimap-bounds regression suite also runs unchanged. Rendered gameplay still needs a manual check: toggle M while steering near a world border, drive toward an orange station, and check the existing destination direction arrow with the rotating camera.
