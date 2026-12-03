extends SceneTree
func _initialize():call_deferred("run")
func run():
 var results:=[]
 var failed:=0
 for n in range(1,6):
  var map=load("res://3D/Scenes/Campaign/Chapter%d.tscn"%n).instantiate()
  map.spawning_enabled=false
  map.tree_entered.connect(func():
   var jam=map.get_node_or_null("StoryEvents/TemporaryTrafficJam")
   if jam!=null:jam.queue_distances=PackedFloat32Array())
  root.add_child(map);current_scene=map;root.get_node("TrafficPopulation").spawning_enabled=false;map.get_node("Player").set_physics_process(false);map.get_node("HUD/Hud").running=false
  var poles:GridMap=map.get_node("Poles");poles.collision_layer=1<<30
  for i in 3:await physics_frame
  var conflicts:=[];var actors:=get_nodes_in_group("MinimapPassengers");actors.append(map.get_node("Player"))
  for actor in actors:
   var collision:=actor.get_node_or_null("CollisionShape3D") as CollisionShape3D
   if collision==null:continue
   var q:=PhysicsShapeQueryParameters3D.new();q.shape=collision.shape;q.transform=collision.global_transform;q.collision_mask=1<<30
   if not map.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():conflicts.append(str(actor.get_path()))
   if n==2 and actor.name==&"DummyPassenger4":
    q.collision_mask=1;q.exclude=[actor.get_rid()]
    if not map.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():conflicts.append("Adjusted rival passenger overlaps another obstacle")
  var sphere:=SphereShape3D.new();sphere.radius=.3
  for destination in get_nodes_in_group("PassengerDestination"):
   var q:=PhysicsShapeQueryParameters3D.new();q.shape=sphere;q.transform.origin=destination.entry_point.global_position;q.collision_mask=1<<30
   if not map.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():conflicts.append(str(destination.get_path()))
   if n==5 and destination.name==&"Destination1":
    q.collision_mask=1
    if not map.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():conflicts.append("Adjusted entry point overlaps another obstacle")
  results.append({"chapter":n,"conflicts":conflicts})
  if not conflicts.is_empty():failed+=1;push_error("Authored actor/entry positions overlap pole cylinders: %s"%conflicts)
  map.free()
  await physics_frame
 print("POLE_OBJECTIVES ",JSON.stringify(results))
 print("POLE OBJECTIVE CHECKS: 5; FAILURES: ",failed)
 quit(0 if failed==0 else 1)
