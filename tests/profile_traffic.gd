extends SceneTree
## Reproducible headless workload. These monitors are NOT rendered-game FPS.
func _initialize() -> void: call_deferred("run")
func option(key: String, fallback: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(key+"="): return arg.substr(key.length()+1)
	return fallback
func percentile(values: Array, fraction: float) -> float:
	if values.is_empty(): return 0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(sorted.size()-1, int(sorted.size()*fraction))]
func run() -> void:
	var cap := int(option("--cap", "40"))
	var duration := float(option("--seconds", "120"))
	var warmup := float(option("--warmup", "30"))
	var scale_time := float(option("--scale", "1"))
	var seed_value := int(option("--seed", "314159"))
	seed(seed_value)
	Engine.time_scale = scale_time
	var population = root.get_node("TrafficPopulation")
	population.max_vehicles = maxi(1,cap)
	population.spawning_enabled = cap > 0
	var level = load("res://3D/Scenes/World/GameMap.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	level.get_node("HUD/Hud").running = false
	level.get_node("Player").set_physics_process(false)
	level.get_node("Camera3D").set_process(false)
	level.get_node("Camera3D").set_physics_process(false)
	for i in int(warmup*Engine.physics_ticks_per_second/scale_time): await physics_frame
	var physics_times := []
	var process_times := []
	var intervals := []
	var counts := []
	var memory_peak := 0.0
	var bodies_peak := 0.0
	var sensors_peak := 0
	var last := Time.get_ticks_usec()
	var wall_start := last
	var initial: Dictionary = population.level_diagnostics.duplicate()
	for i in int(duration*Engine.physics_ticks_per_second/scale_time):
		await physics_frame
		var now := Time.get_ticks_usec()
		intervals.append(float(now-last)/1000.0)
		last = now
		var count: int = population.vehicles.size()
		assert(count <= population.max_vehicles)
		counts.append(count)
		physics_times.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
		process_times.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		memory_peak = maxf(memory_peak,Performance.get_monitor(Performance.MEMORY_STATIC))
		bodies_peak = maxf(bodies_peak,Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
		sensors_peak = maxi(sensors_peak,count) # One forward ShapeCast per registered sedan.
	var final: Dictionary = population.diagnostic_snapshot()
	var events := {}
	for key in final.level: events[key] = final.level[key]-initial.get(key,0)
	var result := {"mode":"headless-fixed-step", "seed":seed_value, "cap":cap,"simulated_seconds":duration,"warmup_seconds":warmup,"time_scale":scale_time,"wall_seconds":float(Time.get_ticks_usec()-wall_start)/1000000.0,"active_min":counts.min(),"active_max":counts.max(),"active_mean":float(counts.reduce(func(a,b): return a+b,0))/counts.size(),"physics_ms_p50":percentile(physics_times,.5),"physics_ms_p95":percentile(physics_times,.95),"process_ms_p95":percentile(process_times,.95),"loop_interval_ms_p95":percentile(intervals,.95),"static_memory_peak_mib":memory_peak/1048576.0,"active_physics_objects_peak":bodies_peak if bodies_peak > 0 else null,"npc_bodies_peak":sensors_peak,"npc_sensors_peak":sensors_peak,"events":events,"snapshot":final}
	print("TRAFFIC_PROFILE ",JSON.stringify(result))
	level.free()
	assert(population.vehicles.is_empty() and population.snapshot().routes==0 and population.diagnostic_snapshot().level.natural==0)
	quit()
