extends SceneTree
var checks := 0
var failures := 0
var population: Node
var level: Node3D
var camera: Camera3D
var path: Path3D
var scene := preload("res://3D/Scenes/NPC/npc_vehicle_1.tscn")
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n: int):
 for i in n:await physics_frame
func run():
 create_timer(30).timeout.connect(func():push_error("Local traffic test timed out");quit(1))
 seed(314159)
 population=root.get_node("TrafficPopulation")
 check(not population.localized_spawning_enabled,"localized prototype defaults off")
 level=Node3D.new();root.add_child(level);current_scene=level
 var player:=Node3D.new();player.add_to_group("Player");level.add_child(player)
 camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=30
 level.add_child(camera);camera.position=Vector3(0,60,0);camera.look_at(Vector3.ZERO,Vector3.FORWARD)
 path=Path3D.new();path.curve=Curve3D.new();path.curve.add_point(Vector3(-150,2.3,-45));path.curve.add_point(Vector3(150,2.3,-45));level.add_child(path)
 await frames(2)
 var points:PackedVector3Array=population.route_points(path)
 var request:Dictionary=population.request_local_spawn(path,camera,scene)
 check(not request.is_empty() and request.start_index>0,"nearby request selects a point inside the existing route")
 var chosen:Vector3=points[request.start_index]
 check(chosen.distance_to(player.global_position)>=population.local_min_distance and chosen.distance_to(player.global_position)<=population.local_max_distance,"candidate is within the configured player distance band")
 var car=scene.instantiate();car.path_node=path;car.spawn_reservation=request.token;car.require_hidden_exit=true;level.add_child(car)
 car.set_physics_process(false)
 check(car.global_position.distance_to(chosen)<.001 and car.current_point_index==request.start_index+1,"vehicle starts at its reserved point with the matching next waypoint")
 check(population.vehicles.size()==1 and population._reservations[request.token].vehicle_id==car.get_instance_id(),"mid-route vehicle occupies one population slot and its entrance reservation")
 check(population.request_spawn(path,camera,scene,2,request.start_index).is_empty(),"same-frame overlapping entrance is rejected")
 population.max_vehicles=2
 var second:Dictionary=population.request_local_spawn(path,camera,scene)
 check(not second.is_empty(),"a second separated local entrance can reserve the remaining slot")
 check(population.request_local_spawn(path,camera,scene).is_empty(),"pending local reservations cannot exceed the cap")
 population.cancel_spawn(second.token);car.free();await frames(2)
 check(population.vehicles.is_empty() and population.snapshot().reservations==0,"removal releases both the local population slot and reservation")
 # The chosen location is occupied by a real physics body.
 var wall:=StaticBody3D.new();var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(3,3,3);collision.shape=box;wall.add_child(collision);wall.position=chosen;level.add_child(wall)
 await frames(2)
 check(population.request_spawn(path,camera,scene,2,request.start_index).is_empty() and population.stats.rejected.get(&"occupied",0)>0,"physical obstruction rejects a mid-route spawn")
 wall.free();await frames(2)
 camera.global_position=chosen+Vector3.UP*60;camera.look_at(chosen,Vector3.FORWARD)
 check(population.request_spawn(path,camera,scene,2,request.start_index).is_empty(),"visible mid-route candidates are rejected")
 camera.global_position=Vector3(0,60,0);camera.look_at(Vector3.ZERO,Vector3.FORWARD)
 var junction=load("res://3D/Scenes/Environment/UnsignalizedJunction.tscn").instantiate();junction.position=chosen;level.add_child(junction)
 await frames(2)
 check(population.request_spawn(path,camera,scene,2,request.start_index).is_empty() and population.stats.rejected.get(&"junction",0)>0,"junction cores and approach zones reject mid-route spawning")
 junction.junction.holder=12345
 check(population.request_staged_spawn(path,camera,scene,request.start_index).is_empty(),"authored staging cannot replace an existing junction reservation")
 junction.junction.holder=0
 var staged_request:Dictionary=population.request_staged_spawn(path,camera,scene,request.start_index)
 check(not staged_request.is_empty(),"authored setup may reserve an otherwise empty junction core")
 check(population.request_staged_spawn(path,camera,scene,request.start_index).is_empty(),"a pending staged entrance protects its core from another setup request")
 var occupant=scene.instantiate();occupant.path_node=path;occupant.spawn_reservation=staged_request.token;level.add_child(occupant);occupant.set_physics_process(false)
 await frames(2)
 check(population.request_staged_spawn(path,camera,scene,request.start_index).is_empty(),"physical junction occupancy rejects further authored staging")
 occupant.free();junction.free();await frames(2)
 var spawner=load("res://3D/Scenes/NPC/TrafficSpawner.tscn").instantiate();spawner.traffic_path=path;spawner.camera=camera;spawner.enabled=false;level.add_child(spawner)
 spawner._on_timer_timeout()
 check(spawner.spawn_timer.is_stopped() and population.vehicles.is_empty(),"disabled spawners cannot fire even if a timeout is invoked")
 spawner.set_enabled(true);spawner._on_timer_timeout();spawner.set_enabled(false)
 var original:Node=population.vehicles.values()[0].get_ref()
 check(original.global_position.distance_to(points[0])<.001,"prototype off preserves authored-start spawning")
 original.free();await frames(2)
 population.localized_spawning_enabled=true;spawner.set_enabled(true);spawner._on_timer_timeout();spawner.set_enabled(false)
 var local:Node=population.vehicles.values()[0].get_ref();local.set_physics_process(false)
 check(local.current_point_index>1 and local.require_hidden_exit,"prototype on integrates local selection and safe endpoint behavior")
 # Visible/near-player endpoints stay; hidden endpoints leave only after clearance.
 local.global_position=points[-1];local.current_point_index=points.size();player.global_position=points[-1]
 local._physics_process(.1)
 check(not local.is_queued_for_deletion(),"a local-route endpoint cannot disappear near the player")
 player.global_position=Vector3.ZERO;local.obstruction_reason=&"vehicle";local._physics_process(.1)
 check(local.is_queued_for_deletion() and local.despawn_reason==&"natural","a hidden completed route exits after refreshing stale leader state")
 await frames(2)
 population.localized_spawning_enabled=false;population.max_vehicles=20
 var rejected:Dictionary=population.request_spawn(path,camera,scene)
 var other:=Path3D.new();other.curve=path.curve.duplicate();level.add_child(other)
 var wrong=scene.instantiate();wrong.path_node=other;wrong.spawn_reservation=rejected.token;level.add_child(wrong)
 await frames(2)
 check(population.vehicles.is_empty() and population.snapshot().reservations==0,"a token for another route is rejected and released")
 var staged_scene=load("res://3D/Scenes/Campaign/StagedTrafficVehicle.tscn")
 var stage_request:Dictionary=population.request_spawn(path,camera,staged_scene)
 var staged=staged_scene.instantiate();staged.path_node=path;staged.spawn_reservation=stage_request.token;staged.require_hidden_exit=true;level.add_child(staged)
 check(population.vehicles.has(staged.get_instance_id()),"inherited story vehicles share normal admission and population accounting")
 var natural_before:int=population.level_diagnostics.natural
 staged.holding=false;staged.global_position=points[-1];staged.current_point_index=points.size();staged._physics_process(.1)
 await frames(2)
 check(population.level_diagnostics.get(&"story",0)==1 and population.level_diagnostics.natural==natural_before,"hidden story departures are counted separately from natural traffic throughput")
 level.free()
 check(population.snapshot().routes==0,"level teardown releases localized route caches")
 print("LOCALIZED TRAFFIC CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
