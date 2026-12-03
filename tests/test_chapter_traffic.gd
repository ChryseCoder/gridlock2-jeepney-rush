extends SceneTree
var checks:=0
var failures:=0
var population:Node
func _initialize():call_deferred("run")
func check(ok:bool,message:String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n:int):
 for i in n:await physics_frame
func chapter(n:int):
 change_scene_to_file("res://3D/Scenes/Campaign/Chapter%d.tscn"%n);await scene_changed;await frames(4)
 current_scene.get_node("HUD/Hud").running=false
 current_scene.get_node("MissionManager").set_process(false)
 current_scene.get_node("Player").set_physics_process(false)
 population.spawning_enabled=false
 root.get_node("DialogueManager").cancel_dialogue()
func barrier_hits(path:Path3D,grid:GridMap)->int:
 var points:PackedVector3Array=population.route_points(path)
 var footprint:Dictionary=population._footprint(load("res://3D/Scenes/NPC/npc_vehicle_1.tscn"))
 var shape:=BoxShape3D.new();shape.size=footprint.size
 var hits:=0
 for i in range(1,points.size(),4):
  var heading:=Basis.looking_at((points[i]-points[i-1]).normalized(),Vector3.UP)
  var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.transform=Transform3D(heading,points[i]+heading*footprint.offset)
  for hit in current_scene.get_world_3d().direct_space_state.intersect_shape(query,32):
   if hit.collider==grid:hits+=1;break
 return hits
func run():
 create_timer(120).timeout.connect(func():push_error("Chapter traffic test timed out");quit(1))
 seed(314159);Engine.time_scale=5
 population=root.get_node("TrafficPopulation")
 await chapter(3)
 var disabled:=[]
 for spawner in current_scene.get_node("Traffic&Paths").find_children("*","Node3D",true,false):
  if "enabled" in spawner and not spawner.enabled:
   disabled.append(str(spawner.traffic_path.name))
   check(spawner.spawn_timer.is_stopped(),"blocked entrance timer stopped: "+str(spawner.traffic_path.name))
 check(disabled.size()==10,"exactly the ten blocked full routes are disabled in Chapter 3")
 check(current_scene.get_node("ChapterTraffic").get_child_count()==8,"four local route/entrance pairs replace blocked portions")
 var grid:GridMap=current_scene.get_node("StoryEvents/Chapter3Barriers")
 check(barrier_hits(current_scene.get_node("Traffic&Paths/North3/North3"),grid)>0,"closure fixture detects the original route's physical barricade collision")
 for path in current_scene.get_node("ChapterTraffic").get_children():
  if path is Path3D:
   check(barrier_hits(path,grid)==0,"verified open route window: "+str(path.name))
   var points:PackedVector3Array=population.route_points(path)
   var pose:=Transform3D(Basis.looking_at(points[1]-points[0]),points[0])
   check(population.junction_spawn_clear(pose*AABB(Vector3(-.6,-.3,-1),Vector3(1.2,.6,2))),"local entrance is outside junctions/approaches: "+str(path.name))
 var local:Path3D=current_scene.get_node("ChapterTraffic/North3Local")
 var original:Path3D=current_scene.get_node("Traffic&Paths/North3/North3")
 var player:Node3D=current_scene.get_node("Player")
 check(population.route_points(local)[0].distance_to(player.global_position)<population.route_points(original)[0].distance_to(player.global_position),"Chapter 3 entrance is closer to the opening trip")
 check(not population.localized_spawning_enabled,"shipped Chapter 3 keeps the prototype off")
 await chapter(4)
 var jam=current_scene.get_node("StoryEvents/TemporaryTrafficJam")
 check(jam.staged_vehicles.size()==3 and population.vehicles.size()==3,"three staged cars count toward the shared population cap")
 var controller=current_scene.get_node("TrafficLights/IntersectionController17")
 var rect:Rect2=controller.junction.core()
 var initial:=[]
 var holds:=true
 for car in jam.staged_vehicles:
  initial.append(car.global_position)
  holds=holds and car.holding
 check(holds and not jam.triggered,"staged cars hold before player arrival")
 var lead=jam.staged_vehicles[0]
 check(rect.has_point(Vector2(lead.global_position.x,lead.global_position.z)) and absf(lead.global_position.z-rect.get_center().y)<.25 and absf(lead.global_position.x+348)<.01,"front car stages at the intersection center along North12")
 check(jam.staged_vehicles.slice(1).all(func(c):return c.global_position.z<rect.position.y),"remaining staged cars queue behind the core")
 jam._stage_queue()
 check(jam.staged_vehicles.size()==3 and population.vehicles.size()==3,"authored staging cannot repeat during the same level attempt")
 var cross_path:=Path3D.new();cross_path.curve=Curve3D.new()
 cross_path.curve.add_point(Vector3(-370,2.3,-328));cross_path.curve.add_point(Vector3(-325,2.3,-328));current_scene.add_child(cross_path)
 var cross=load("res://3D/Scenes/NPC/npc_vehicle_1.tscn").instantiate();cross.path_node=cross_path;current_scene.add_child(cross)
 controller.green_time=1000;controller._set_phase(controller.Phase.EAST_WEST_GREEN)
 player=current_scene.get_node("Player");player.global_position=Vector3(-361,2.3,-345)
 await frames(90)
 var still:=true
 for i in jam.staged_vehicles.size():still=still and jam.staged_vehicles[i].global_position.distance_to(initial[i])<.001
 check(jam.triggered and not jam.released and still,"approach starts the timed hold without moving the staged cars")
 check(cross.global_position.x<rect.position.x and cross.current_speed<.1 and controller.junction.waiting.has(cross.get_instance_id()),"conflicting green approach remains stopped while the staged car occupies the core")
 check(controller.junction.holder==0,"an occupied staged core cannot grant conflicting green traffic")
 check(jam.staged_vehicles[0].recovery.state==&"story_wait" and population.level_diagnostics.attempts==0,"story holds are legitimate waits and never trigger stuck recovery")
 await frames(110)
 check(jam.released and jam.staged_vehicles.all(func(c):return not c.holding),"hold releases once after its configured duration")
 check(lead.global_position.z>initial[0].z and jam.staged_vehicles.slice(1).all(func(c):return c.global_position.z<rect.position.y),"center car clears after its hold while queued arrivals still obey red")
 controller._set_phase(controller.Phase.NORTH_SOUTH_GREEN)
 for i in 800:
  if jam.staged_vehicles.all(func(c):return c.global_position.z>-318):break
  await frames(1)
 check(jam.staged_vehicles.all(func(c):return c.global_position.z>-318),"all staged cars resume normal following and clear the intersection on green")
 check(controller.junction.holder==0,"staged departures release the junction reservation")
 var ids:Array=jam.staged_vehicles.map(func(c):return c.get_instance_id())
 await chapter(4)
 jam=current_scene.get_node("StoryEvents/TemporaryTrafficJam")
 check(jam.staged_vehicles.size()==3 and jam.staged_vehicles.all(func(c):return c.holding and c.get_instance_id() not in ids),"retry rebuilds the staged queue without old vehicles")
 check(population.vehicles.size()==3 and population.snapshot().reservations==3,"retry does not leak population or entrance reservations")
 population.localized_spawning_enabled=true
 await chapter(1)
 var enabled:=true
 for entrance in current_scene.get_node("Traffic&Paths").find_children("*","Node3D",true,false):
  if "enabled" in entrance:enabled=enabled and entrance.enabled
 check(enabled and current_scene.get_node_or_null("ChapterTraffic")==null,"Chapter 3 route filtering does not leak into other chapters")
 check(population.localized_spawning_enabled==current_scene.localized_traffic_enabled and current_scene.get_node_or_null("StoryEvents/TemporaryTrafficJam")==null,"chapter traffic mode follows the current scene and old story state resets")
 current_scene.free()
 check(population.vehicles.is_empty() and population.snapshot().reservations==0 and population.snapshot().routes==0,"level teardown releases traffic slots, entrance reservations and route caches")
 print("CHAPTER TRAFFIC CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
