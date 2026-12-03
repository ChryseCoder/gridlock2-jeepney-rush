extends SceneTree
## Equivalent Chapter 3 runs: --mode=baseline|chapter|prototype --seconds=120.
## Use --fixed-fps 60. Headless monitor values are not rendered gameplay FPS.
func _initialize():call_deferred("run")
func option(key:String,fallback:String)->String:
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with(key+"="):return arg.substr(key.length()+1)
 return fallback
func run():
 var mode:=option("--mode","chapter")
 var duration:=float(option("--seconds","120"))
 seed(314159)
 var level=load("res://3D/Scenes/Campaign/Chapter3.tscn").instantiate()
 if mode=="baseline":level.disabled_traffic_routes=[];level.local_traffic_windows={}
 level.localized_traffic_enabled=mode=="prototype"
 root.add_child(level);current_scene=level
 await physics_frame
 var player=level.get_node("Player");player.set_physics_process(false)
 level.get_node("HUD/Hud").running=false;level.get_node("MissionManager").set_process(false)
 root.get_node("DialogueManager").cancel_dialogue()
 var camera=level.get_node("Camera3D");camera.set_process(false);camera.set_physics_process(false)
 var population=root.get_node("TrafficPopulation")
 var samples:=[];var elapsed:=0.;var next:=1.;var peak:=0;var physics:=[]
 var began:=Time.get_ticks_usec()
 for frame in ceili(duration*60):
  await physics_frame
  elapsed+=1./60.
  peak=maxi(peak,population.vehicles.size());assert(peak<=20)
  if elapsed<next:continue
  next+=1
  var near50:=0;var near110:=0;var moving:=0
  for ref in population.vehicles.values():
   var car=ref.get_ref()
   var distance:float=car.global_position.distance_to(player.global_position)
   if distance<50:near50+=1
   if distance<110:near110+=1
   if car.current_speed>.1:moving+=1
  samples.append({"seconds":roundi(elapsed),"active":population.vehicles.size(),"near50":near50,"near110":near110,"moving":moving,"natural":population.level_diagnostics.natural})
  physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.)
 physics.sort()
 var result:={"mode":mode,"seed":314159,"simulated_seconds":duration,"physics_delta":1./60.,"wall_seconds":float(Time.get_ticks_usec()-began)/1e6,"peak":peak,"physics_monitor_p95_ms":physics[int(physics.size()*.95)],"mean_near50":0.,"mean_near110":0.,"first30_mean_near50":0.,"samples":samples,"snapshot":population.diagnostic_snapshot()}
 for sample in samples:
  result.mean_near50+=float(sample.near50)/samples.size();result.mean_near110+=float(sample.near110)/samples.size()
  if sample.seconds<=30:result.first30_mean_near50+=float(sample.near50)/mini(30,samples.size())
 print("LOCAL_TRAFFIC_PROFILE ",JSON.stringify(result))
 level.free()
 assert(population.vehicles.is_empty() and population.snapshot().reservations==0 and population.snapshot().routes==0)
 quit()
