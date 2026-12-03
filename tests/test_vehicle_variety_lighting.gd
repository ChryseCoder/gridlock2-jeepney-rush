extends SceneTree
var checks:=0
var failures:=0
var level:Node3D
var population:Node
func _initialize():call_deferred("run")
func check(ok:bool,message:String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n:int):
 for i in n:await physics_frame
func run():
 create_timer(90).timeout.connect(func():push_error("Variety/lighting test timed out");quit(1))
 Engine.time_scale=4
 population=root.get_node("TrafficPopulation")
 level=Node3D.new();root.add_child(level);current_scene=level
 var camera:=Camera3D.new();level.add_child(camera);camera.position=Vector3(0,1000,0);camera.look_at(Vector3(0,2000,0),Vector3.FORWARD)
 var spawner=load("res://3D/Scenes/NPC/TrafficSpawner.tscn").instantiate();spawner.enabled=false;spawner.camera=camera;level.add_child(spawner)
 check(spawner.vehicle_scenes.size()==7,"shared spawner offers seven configured type/color/size choices")
 seed(2345);var expected:=randf();seed(2345)
 var selected:={}
 for i in 200:
  var pick:PackedScene=spawner.choose_vehicle_scene();selected[pick.resource_path]=true
 check(selected.size()==7,"weighted random selection reaches all configured vehicle variants")
 check(randf()==expected,"vehicle variety uses a private RNG and does not change traffic randomness")
 spawner.vehicle_weights=PackedFloat32Array([0,1,0,0,0,0,0])
 var all_forced:=true
 for i in 20:all_forced=all_forced and spawner.choose_vehicle_scene()==spawner.vehicle_scenes[1]
 check(all_forced,"Inspector weights can select one model and disable other variants")
 spawner.vehicle_weights=PackedFloat32Array([0,0,0,0,0,0,0])
 check(spawner.choose_vehicle_scene()==spawner.npc_car_scene,"empty or disabled variant pools retain the legacy scene fallback")
 var widths:=[];var lengths:=[];var cars:=[]
 for i in spawner.vehicle_scenes.size():
  var scene:PackedScene=spawner.vehicle_scenes[i]
  var footprint:Dictionary=population._footprint(scene)
  var actor=scene.instantiate()
  var collision:CollisionShape3D=actor.get_node("CollisionShape3D")
  var physical_size:Vector3=collision.shape.size*actor.scale
  var physical_offset:Vector3=collision.position*actor.scale
  check(footprint.size.distance_to(physical_size)<.001 and footprint.offset.distance_to(physical_offset)<.001,"reservation matches actual inherited body and offset: "+scene.resource_path.get_file())
  check(physical_size.x<1.0 and physical_size.z<2.1,"configured model stays within modest lane-safe dimensions: "+scene.resource_path.get_file())
  widths.append(physical_size.x);lengths.append(physical_size.z)
  var path:=Path3D.new();path.position.x=i*10;path.curve=Curve3D.new();path.curve.add_point(Vector3(0,2.3,0));path.curve.add_point(Vector3(0,2.3,-100));level.add_child(path)
  var request:Dictionary=population.request_spawn(path,camera,scene)
  check(not request.is_empty(),"the selected physical variant can reserve an entrance")
  actor.path_node=path;actor.spawn_reservation=request.token;level.add_child(actor);cars.append(actor)
 check(lengths.max()-lengths.min()>.3 and widths.max()>widths.min(),"default traffic includes real physical size differences")
 await frames(100)
 var speed_ok:=true
 for actor in cars:speed_ok=speed_ok and absf(actor.current_speed-6.4)<.03
 check(speed_ok,"compact, sedan, van and pickup keep the intended world-space speed")
 level.free();await frames(2)
 # Confirm a large-body admission check does not merely reuse the sedan footprint.
 level=Node3D.new();root.add_child(level);current_scene=level
 camera=Camera3D.new();level.add_child(camera);camera.position=Vector3(0,1000,0);camera.look_at(Vector3(0,2000,0),Vector3.FORWARD)
 var path:=Path3D.new();path.curve=Curve3D.new();path.curve.add_point(Vector3(0,2.3,0));path.curve.add_point(Vector3(0,2.3,-100));level.add_child(path)
 var wall:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(2,.5,.05);shape.shape=box;wall.add_child(shape);wall.position=Vector3(0,2.45,-1.15);level.add_child(wall)
 await frames(2)
 var sedan:PackedScene=load("res://3D/Scenes/NPC/npc_vehicle_1.tscn")
 var pickup:PackedScene=load("res://3D/Scenes/NPC/Variants/PickupGray.tscn")
 var small:Dictionary=population.request_spawn(path,camera,sedan)
 if not small.is_empty():population.cancel_spawn(small.token)
 var big:Dictionary=population.request_spawn(path,camera,pickup)
 check(not small.is_empty() and big.is_empty(),"clearance checks reject a pickup where only the shorter sedan fits")
 if not big.is_empty():population.cancel_spawn(big.token)
 wall.free();await frames(2)
 var actual=load("res://3D/Scenes/NPC/TrafficSpawner.tscn").instantiate();actual.enabled=false;actual.traffic_path=path;actual.camera=camera
 actual.vehicle_weights=PackedFloat32Array([0,0,0,0,0,0,1]);level.add_child(actual)
 actual.set_enabled(true);actual._on_timer_timeout();actual.set_enabled(false)
 var spawned:CharacterBody3D
 for child in actual.get_children():
  if child is CharacterBody3D:spawned=child
 check(spawned!=null and spawned.scene_file_path.ends_with("PickupGray.tscn"),"actual spawner instantiates the same weighted type it checked for clearance")
 actual.free();await frames(2)
 var leader=pickup.instantiate();leader.path_node=path;level.add_child(leader);leader.set_physics_process(false)
 var points:PackedVector3Array=population.route_points(path)
 for i in points.size():
  if points[i].z<=-12:leader.global_position=points[i];leader.current_point_index=i+1;break
 var follower=load("res://3D/Scenes/NPC/Variants/CompactBlue.tscn").instantiate();follower.path_node=path;level.add_child(follower)
 var minimum_gap:=INF
 for i in 120:
  await frames(1)
  minimum_gap=minf(minimum_gap,follower.global_position.z-.7933-(leader.global_position.z+1.0121))
 check(minimum_gap>1 and follower.current_speed<.1,"compact cars maintain a safe bumper gap behind a stationary larger pickup")
 leader.set_physics_process(true);await frames(100)
 check(follower.current_speed>1 and leader.global_position.z<follower.global_position.z,"mixed-size traffic resumes when its leading vehicle moves")
 level.free();await frames(2)
 var directions:=[];var tints:=[];var environments:=[]
 for number in range(1,6):
  var chapter=load("res://3D/Scenes/Campaign/Chapter%d.tscn"%number).instantiate()
  chapter.spawning_enabled=false
  chapter.tree_entered.connect(func():
   var jam=chapter.get_node_or_null("StoryEvents/TemporaryTrafficJam")
   if jam!=null:jam.queue_distances=PackedFloat32Array())
  root.add_child(chapter);current_scene=chapter
  chapter.get_node("HUD/Hud").running=false;chapter.get_node("Player").set_physics_process(false)
  await frames(3)
  var sun:DirectionalLight3D=chapter.get_node("DirectionalLight3D")
  directions.append(-sun.global_basis.z);tints.append(sun.light_color)
  var env:Environment=chapter.get_node("WorldEnvironment").environment
  environments.append(env)
  check(sun.shadow_enabled and (-sun.global_basis.z).y<0 and sun.light_energy>=.8,"chapter %d has downward daylight, shadows and readable brightness"%number)
  check(env!=null and env.sky!=null and env.ambient_light_energy>=.4,"chapter %d has its own readable environment preset"%number)
  if number==3:
   var local=chapter.get_node("ChapterTraffic/North3Entrance")
   check(local.vehicle_scenes.size()==7,"Chapter 3 local entrances retain the source spawner's vehicle pool")
  chapter.free();await frames(2)
 var unique:=true
 for i in 5:
  for j in range(i+1,5):unique=unique and directions[i].distance_to(directions[j])>.05 and tints[i]!=tints[j] and environments[i]!=environments[j]
 check(unique,"all five chapters have distinct sun directions, subtle colors and environment resources")
 check(absf(directions[2].y)>absf(directions[0].y) and directions[0].x*directions[4].x<0,"noon has a high sun and sunrise/sunset cast from opposite directions")
 await create_timer(1.0).timeout
 print("VARIETY/LIGHTING CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
