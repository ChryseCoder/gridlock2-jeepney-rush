extends SceneTree
func _initialize():call_deferred("run")
func run():
 var map=load("res://3D/Scenes/World/GameMap.tscn").instantiate();map.spawning_enabled=false;root.add_child(map);current_scene=map
 map.get_node("Player").set_physics_process(false);map.get_node("HUD/Hud").running=false
 for i in 3:await physics_frame
 var poles:GridMap=map.get_node("Poles")
 poles.collision_layer |= 1<<30
 await physics_frame
 await physics_frame
 var stats:={"placements":poles.get_used_cells().size(),"octants":0,"grid_octants_total":0,"body_nodes":map.find_children("*","PhysicsBody3D",true,false).size(),"routes":[],"route_count":0,"sensor_conflicts":[]}
 for grid in map.find_children("*","GridMap",true,false):
  var octants:={}
  for cell in grid.get_used_cells():octants[Vector3i(floori(float(cell.x)/grid.cell_octant_size),floori(float(cell.y)/grid.cell_octant_size),floori(float(cell.z)/grid.cell_octant_size))]=true
  stats.grid_octants_total+=octants.size()
  if grid==poles:stats.octants=octants.size()
 var shape:=BoxShape3D.new();shape.size=Vector3(.793,.567,2.025)
 for path in map.get_node("Traffic&Paths").find_children("*","Path3D",true,false):
  stats.route_count+=1
  var points:PackedVector3Array=root.get_node("TrafficPopulation").route_points(path)
  var hits:=[];var sensor_hits:=[];var travel:=0.
  for i in range(1,points.size()):
   travel+=points[i].distance_to(points[i-1])
   if travel<.5:continue
   travel=0
   var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape
   query.transform=Transform3D(Basis.looking_at((points[i]-points[i-1]).normalized()),points[i]+Vector3.UP*.144)
   query.collision_mask=1<<30
   for hit in map.get_world_3d().direct_space_state.intersect_shape(query,16):
    if hit.collider==poles:
     hits.append(str(points[i]));break
   var direction:Vector3=(points[i]-points[i-1]).normalized()
   var sensing:=PhysicsShapeQueryParameters3D.new()
   var sensor:=BoxShape3D.new();sensor.size=Vector3(.65,.35,.1);sensing.shape=sensor
   sensing.transform=Transform3D(Basis.looking_at(direction),points[i]+Vector3.UP*.144+direction*1.067)
   sensing.motion=direction*8;sensing.collision_mask=1<<30
   var cast:PackedFloat32Array=map.get_world_3d().direct_space_state.cast_motion(sensing)
   if cast[0]*8<1.55:sensor_hits.append(str(points[i]))
  if not sensor_hits.is_empty():stats.sensor_conflicts.append({"route":str(path.name),"first":sensor_hits[0]})
  if not hits.is_empty():stats.routes.append({"route":str(path.name),"count":hits.size(),"first":hits[0]})
 print("POLE_REPORT ",JSON.stringify(stats))
 var ok:bool=stats.routes.is_empty() and stats.sensor_conflicts.is_empty() and stats.route_count>0
 if not ok:push_error("Pole bases obstruct one or more authored traffic routes")
 print("POLE ROUTE CHECKS: %d; FAILURES: %d"%[stats.route_count*2,stats.routes.size()+stats.sensor_conflicts.size()])
 map.free()
 quit(0 if ok else 1)
