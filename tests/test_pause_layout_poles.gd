extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,message:String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n:int):
 for i in n:await process_frame
func run():
 create_timer(60).timeout.connect(func():push_error("UI/pole test timed out");quit(1))
 var map=load("res://3D/Scenes/World/GameMap.tscn").instantiate();map.spawning_enabled=false;root.add_child(map);current_scene=map
 map.get_node("Player").set_physics_process(false);map.get_node("HUD/Hud").running=false
 await frames(4)
 var economy:Control=map.get_node("HUD/EconomyHUD")
 var pause_ui:Control=map.get_node("HUD/PauseMenu")
 var pause_layer:CanvasLayer=pause_ui.get_node("PauseLayer")
 var dialogue=root.get_node("DialogueManager")
 var lines:Array[String]=["The dialogue must remain below pause and keep its readable screen position."]
 dialogue.cancel_dialogue();dialogue.start_dialog(Vector2.ZERO,lines)
 await frames(3)
 check(pause_layer.layer>dialogue.layer and pause_layer.layer>map.get_node("HUD").layer,"pause CanvasLayer is above both dialogue and economy HUD")
 check(not pause_layer.visible,"pause overlay starts hidden")
 var before:float=dialogue._line_hold_left
 var letter_before:int=dialogue.text_box.letter_index
 pause_ui.pause_game();await frames(3)
 check(paused and pause_layer.visible and economy.visible and dialogue.text_box.visible,"pause covers existing economy and dialogue without destroying them")
 check(dialogue._line_hold_left==before and dialogue.text_box.letter_index==letter_before,"paused dialogue does not advance underneath the overlay")
 await pause_ui.resume_game();await frames(2)
 check(not paused and not pause_layer.visible and dialogue.is_dialog_active,"resume restores normal layers and dialogue state")
 var panel:Control=pause_ui.get_node("PauseLayer/PanelContainer")
 check(economy.size.x<=362 and economy.size.y<110,"economy display is compact enough for the top center")
 for window_size in [Vector2i(1152,648),Vector2i(1280,720),Vector2i(1920,1080),Vector2i(1280,960)]:
  root.size=window_size;await frames(3)
  var rect:=root.get_visible_rect()
  check(absf(economy.get_global_rect().get_center().x-rect.size.x/2)<2 and economy.position.y>=0 and economy.position.y<20,"economy stays top-center at window size %s"%window_size)
  check(absf(panel.get_global_rect().get_center().x-rect.size.x/2)<2 and absf(panel.get_global_rect().get_center().y-rect.size.y/2)<2,"pause panel stays centered at window size %s"%window_size)
  var box:Control=dialogue.text_box
  check(box.position.x>=0 and box.position.y>=0 and box.get_global_rect().end.x<=rect.size.x+1 and box.get_global_rect().end.y<=rect.size.y+1,"dialogue stays on-screen at window size %s"%window_size)
 var grid:GridMap=map.get_node("Poles")
 for item in grid.mesh_library.get_item_list():
  var data:=grid.mesh_library.get_item_shapes(item)
  check(data.size()==2 and data[0] is CylinderShape3D,"pole item %d has one base cylinder, with no wire/crossarm collision"%item)
  var cylinder:CylinderShape3D=data[0];var t:Transform3D=data[1]
  check(absf(cylinder.radius*.4-.088)<.001 and absf(cylinder.height*.4-1.4)<.001 and absf(t.origin.y-cylinder.height/2)<.001,"pole item %d collider has the intended narrow grounded dimensions"%item)
 # Isolate the target grid while testing the jeepney's real collision shape.
 grid.collision_layer |= 1<<30
 map.get_node("Player").collision_mask = 1<<30
 var cell:Vector3i=grid.get_used_cells()[0]
 var local_shape:Transform3D=grid.mesh_library.get_item_shapes(grid.get_cell_item(cell))[1]
 var pose:=grid.global_transform*Transform3D(grid.get_cell_item_basis(cell),grid.map_to_local(cell))*local_shape
 var player=map.get_node("Player")
 player.global_position=pose.origin+Vector3(0,0,4)
 await physics_frame;await physics_frame
 var hit_pole:=false
 for i in 40:
  var hit=player.move_and_collide(Vector3(0,0,-.2))
  if hit and hit.get_collider()==grid:hit_pole=true;break
 check(hit_pole,"the real jeepney physically collides with an electrical pole base")
 # Keep this body isolated from authored roads to verify sensor filtering explicitly.
 var point:=pose.origin+Vector3(3,0,0)
 var query:=PhysicsRayQueryParameters3D.create(point,pose.origin,1<<30)
 var hit:=grid.get_world_3d().direct_space_state.intersect_ray(query)
 check(not hit.is_empty() and hit.collider==grid,"pole bases are visible to normal physics/pathfinding queries")
 check(ProjectSettings.get_setting("physics/jolt_physics_3d/limits/max_bodies")==32768,"Jolt body limit remains at 32768")
 dialogue.cancel_dialogue();map.free();await frames(2)
 print("PAUSE/LAYOUT/POLE CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
