extends SceneTree
const CLIP=preload("res://3D/Assets/Audio/enforcer_whistle.wav")
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,message:String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n:int):
 for i in n:await process_frame
func action(name:String):
 var event:=InputEventAction.new();event.action=name;event.pressed=true;return event
func run():
 create_timer(60).timeout.connect(func():push_error("Audio options test timed out");quit(1))
 var settings=root.get_node("AudioSettings")
 settings.set_volume(&"Master",.6);settings.set_volume(&"Music",.3);settings.set_volume(&"SFX",.8)
 var config:=ConfigFile.new()
 check(config.load(settings.SETTINGS_PATH)==OK and is_equal_approx(float(config.get_value("volume","Music")),.3),"mixer settings are persisted without changing unrelated buses")
 AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"),0)
 var reload_settings=load("res://3D/Scripts/Audio/audio_settings.gd").new();root.add_child(reload_settings)
 check(is_equal_approx(settings.volume(&"Music"),.3),"audio preferences restore from disk when the settings service starts")
 reload_settings.free()
 var menu=load("res://3D/Scenes/Menu/main_menu.tscn").instantiate();menu.button_click_sound=CLIP;root.add_child(menu);current_scene=menu
 check(is_equal_approx(menu.get_node("SettingsPanel/VBoxContainer/MasterVolume").value,.6) and is_equal_approx(menu.get_node("SettingsPanel/VBoxContainer/MusicVolume").value,.3) and is_equal_approx(menu.get_node("SettingsPanel/VBoxContainer/SFXVolume").value,.8),"new main-menu sliders reflect actual Master/Music/SFX volumes")
 check(is_equal_approx(settings.volume(&"Music"),.3),"initializing slider values does not overwrite mixer levels")
 menu.get_node("VBoxContainer/SettingsButton").button_down.emit()
 check(settings._click.playing and settings._click.bus==&"SFX","menu button-down plays the configured click on SFX")
 var prepared:AudioStream=settings._click.stream
 settings.configure_click(CLIP)
 check(settings._click.playing and settings._click.stream==prepared,"reopening a menu with the same click clip does not interrupt playback")
 var click:AudioStreamPlayer=settings._click
 menu.free();await frames(2)
 check(is_instance_valid(click) and click.get_parent()==settings,"UI click player survives a scene-changing button")
 var level:=Node3D.new();root.add_child(level);current_scene=level
 var pause_button:=Button.new();level.add_child(pause_button)
 paused=true;click.stop_feature();pause_button.button_down.emit()
 check(click.playing,"button clicks also work in paused menus")
 paused=false
 var player=load("res://3D/Scenes/Player/Player.tscn").instantiate()
 player.gear_shift_up_sound=CLIP;player.gear_shift_down_sound=CLIP;player.horn_sound=CLIP
 level.add_child(player);player.set_physics_process(false)
 player._unhandled_input(action("gear_up"))
 check(player.current_gear==2 and player._gear_up_audio.playing and not player._gear_down_audio.playing,"gear-up input plays only its dedicated sound")
 player._gear_up_audio.stop_feature();player._unhandled_input(action("gear_down"))
 check(player.current_gear==1 and player._gear_down_audio.playing and not player._gear_up_audio.playing,"gear-down input plays only its dedicated sound")
 player._gear_down_audio.stop_feature();player._unhandled_input(action("gear_down"))
 check(not player._gear_down_audio.playing,"gear boundary presses do not trigger a false shift sound")
 check(InputMap.has_action("horn") and InputMap.action_get_events("horn").any(func(e):return e is InputEventKey and e.physical_keycode==KEY_H),"player horn has a remappable H input action")
 player._unhandled_input(action("horn"))
 check(player._horn_audio.playing and not player.honk(),"horn input plays SFX with anti-spam cooldown")
 player._horn_audio.stop_feature();paused=true
 check(not player.honk(),"player cannot honk while paused")
 paused=false;player.free()
 # Positional NPC audio uses local resources and does not disturb traffic RNG.
 var listener:=Node3D.new();listener.add_to_group("Player");level.add_child(listener)
 var path:=Path3D.new();path.curve=Curve3D.new();path.curve.add_point(Vector3(0,2.3,-10));path.curve.add_point(Vector3(0,2.3,-100));level.add_child(path)
 seed(1234);var expected:=randf();seed(1234)
 var npc=load("res://3D/Scenes/NPC/npc_vehicle_1.tscn").instantiate();npc.path_node=path;npc.engine_sound=CLIP;npc.horn_sound=CLIP;level.add_child(npc);npc.set_physics_process(false)
 check(randf()==expected,"NPC audio scheduling does not consume traffic's global random stream")
 var audio=npc.get_node("VehicleAudio");audio._process(.3)
 check(audio.engine is AudioStreamPlayer3D and audio.engine.playing and audio.engine.bus==&"SFX","nearby NPC engines play positionally through SFX")
 check(audio.engine.stream!=CLIP and audio.engine.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and audio.horn.stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,"NPC engine and horn have separate instance-local loop settings")
 npc.traffic_queue_stop=true;audio._horn_wait=0;audio._process(.3)
 check(audio.horn.playing,"a nearby queued NPC honks when its randomized timer expires")
 audio.horn.stop();listener.position=Vector3(1000,0,0);audio._horn_wait=0;audio._process(.3)
 check(not audio.horn.playing and not audio.engine.playing,"distant NPCs stop engine playback and do not honk")
 npc.free();path.free();level.free();await frames(2)
 menu=load("res://3D/Scenes/Menu/main_menu.tscn").instantiate();root.add_child(menu);current_scene=menu
 check(is_equal_approx(menu.get_node("SettingsPanel/VBoxContainer/MusicVolume").value,.3) and is_equal_approx(settings.volume(&"SFX"),.8),"returning from gameplay preserves mixer levels and restores slider positions")
 menu._on_music_volume_value_changed(0)
 check(is_zero_approx(settings.volume(&"Music")) and is_equal_approx(settings.volume(&"SFX"),.8),"music can be silenced independently of sound effects")
 menu.free();await frames(2)
 var tutorial=load("res://3D/Scenes/Menu/VideoTutorial.tscn").instantiate();root.add_child(tutorial)
 check(tutorial.player.bus==&"Music","tutorial video audio follows the Music slider")
 tutorial.free()
 # Existing chapter root exposes a distinct stream slot per inherited chapter.
 var chapter1=load("res://3D/Scenes/Campaign/Chapter1.tscn").instantiate()
 var chapter2=load("res://3D/Scenes/Campaign/Chapter2.tscn").instantiate()
 chapter1.background_music=CLIP
 check(chapter1.background_music==CLIP and chapter2.background_music!=CLIP,"each chapter retains an independent BGM Inspector slot")
 chapter1.free()
 chapter2.spawning_enabled=false
 chapter2.tree_entered.connect(func():
  var actor=chapter2.get_node("StoryEvents/RivalPlaceholder/RivalJeepney")
  actor.engine_sound=CLIP;actor.horn_sound=CLIP)
 root.add_child(chapter2);current_scene=chapter2
 var rival=chapter2.get_node("StoryEvents/RivalPlaceholder/RivalJeepney")
 chapter2.get_node("Player").set_physics_process(false)
 chapter2.get_node("Player").global_position=rival.global_position+Vector3(5,0,0)
 rival.get_node("VehicleAudio")._process(.3)
 check(rival.get_node("VehicleAudio").engine.playing,"scripted rival vehicles expose and play the same positional audio slots")
 chapter2.free();await frames(2)
 print("AUDIO OPTIONS CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
