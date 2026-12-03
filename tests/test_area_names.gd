extends SceneTree
var checks:=0
var failures:=0
var world:Node3D
var player:CharacterBody3D
var manager:Node3D
var label:Label
var announced:Array[String]=[]
var area_a:Area3D
var area_b:Area3D
var campus:Area3D
var annex:Area3D
func _initialize():call_deferred("run")
func check(ok:bool,message:String):
 checks+=1
 if ok:print("PASS: ",message)
 else:failures+=1;push_error(message)
func frames(n:int):
 for i in n:await physics_frame
func wait_seconds(seconds:float):await frames(ceili(seconds*60)+2)
func zone(title:String,x:float,width:float,priority:int=0)->Area3D:
 var a=load("res://3D/Scripts/HUD/area_name_zone.gd").new()
 a.name=title;a.position=Vector3(x,2.3,0);a.collision_layer=0;a.display_priority=priority
 var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(width,3,10);collision.shape=box;a.add_child(collision);manager.add_child(a)
 return a
func move_to(x:float):player.global_position=Vector3(x,2.3,0);await frames(3)
func fixture():
 world=Node3D.new();label=Label.new();label.name="Label";world.add_child(label)
 player=CharacterBody3D.new();player.add_to_group("Player");player.position=Vector3(0,2.3,0)
 var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3.ONE;collision.shape=shape;player.add_child(collision);world.add_child(player)
 manager=load("res://3D/Scripts/HUD/area_name_display.gd").new();manager.label_path=NodePath("../Label");world.add_child(manager)
 area_a=zone("Alpha",0,12);area_b=zone("Beta",8,12)
 campus=zone("CampusZone",18,8,5);campus.display_name="Campus"
 annex=zone("CampusAnnex",24,8,5);annex.display_name="Campus"
 var duplicate:=CollisionShape3D.new();duplicate.shape=area_a.get_child(0).shape;area_a.add_child(duplicate)
 var npc:=CharacterBody3D.new();npc.add_to_group("npc_vehicles");npc.position=Vector3(10,2.3,0)
 var npc_shape:=CollisionShape3D.new();npc_shape.shape=shape;npc.add_child(npc_shape);world.add_child(npc)
 manager.area_announced.connect(func(name):announced.append(name))
 root.add_child(world);current_scene=world
func run():
 create_timer(90).timeout.connect(func():push_error("Area name test timed out");quit(1))
 fixture()
 await wait_seconds(.8)
 check(announced==["Alpha"] and manager.current_area==area_a,"starting inside a zone announces its node name once, including multiple shapes")
 check(label.visible and label.modulate.a>0 and label.modulate.a<1,"announcement fades in")
 await wait_seconds(.4)
 check(is_equal_approx(label.modulate.a,1),"name reaches full opacity")
 await move_to(4);await wait_seconds(.7)
 check(announced.size()==1 and manager.current_area==area_a,"equal-priority overlaps keep the current area without callback-order flicker")
 await move_to(10);await wait_seconds(.7)
 check(announced==["Alpha","Beta"] and label.text=="Beta","a new area replaces the old announcement in one label")
 check(manager._zones.size()==4,"NPC overlaps never become player announcements")
 for i in 10:
  await move_to(1 if i%2==0 else 8)
  await wait_seconds(.06)
 check(announced.size()==2 and manager.current_area==area_b,"rapid border oscillation does not stack or restart announcements")
 await move_to(14.2);await wait_seconds(.7)
 check(manager.current_area==campus and label.text=="Campus","higher-priority overlapping areas win and support a display-name override")
 var campus_start:float=manager._last_shown["Campus"]
 await move_to(25);await wait_seconds(.7)
 check(manager.current_area==annex and announced.size()==3 and manager._last_shown["Campus"]==campus_start,"same-name zone transitions do not restart the display lifetime")
 # Pause must suspend the label and repeat cooldown, just like gameplay.
 var alpha:float=label.modulate.a;var clock:float=manager._clock
 paused=true
 for i in 30:await process_frame
 check(label.modulate.a==alpha and manager._clock==clock,"pause freezes fade and area cooldown timing")
 paused=false
 while manager._clock-campus_start<4.7:await frames(1)
 await frames(2)
 check(label.visible and label.modulate.a>0 and label.modulate.a<1,"announcement fades out near the end of its five-second lifetime")
 await wait_seconds(.5)
 check(not label.visible and label.text.is_empty(),"label clears after five seconds including both fades")
 await move_to(60);await wait_seconds(.6)
 await move_to(25);await wait_seconds(.7)
 check(announced.size()==3 and not label.visible,"rapid re-entry of a recently announced name is suppressed rather than queued")
 await move_to(60);await wait_seconds(5)
 await move_to(25);await wait_seconds(.7)
 check(announced.size()==4 and label.text=="Campus","a later genuine revisit can announce the area again")
 world.free();await frames(1);announced.clear();fixture();await wait_seconds(.8)
 check(announced==["Alpha"],"new scene attempts reset notification history without stale tweens")
 world.free();await frames(1)
 # Verify scene persistence, not merely the runtime spawner state.
 var packed:PackedScene=load("res://3D/Scenes/Campaign/Chapter3.tscn")
 var state:=packed.get_state();var saved:=PackedStringArray()
 for i in state.get_node_property_count(0):
  if state.get_node_property_name(0,i)==&"disabled_traffic_routes":saved=state.get_node_property_value(0,i)
 check(saved==PackedStringArray(["North3","North5","North6","North7","South4","South5","South9","wf2","ew1","ce1"]),"Chapter 3 scene explicitly persists all ten required disabled routes")
 var original=packed.instantiate();var repacked:=PackedScene.new()
 var packed_ok:=repacked.pack(original)==OK
 var roundtrip=repacked.instantiate() if packed_ok else null
 check(roundtrip!=null and roundtrip.disabled_traffic_routes==saved,"PackedScene save/load round-trip preserves the disabled-route list")
 if roundtrip!=null:roundtrip.free()
 original.free()
 var chapter=packed.instantiate();chapter.spawning_enabled=false;root.add_child(chapter);current_scene=chapter
 chapter.get_node("Player").set_physics_process(false);chapter.get_node("HUD/Hud").running=false
 var live_manager=chapter.get_node("AreaNames")
 check(live_manager._zones.size()==14 and live_manager._label==chapter.get_node("HUD/Minimap/AreaNameLabel"),"all fourteen authored GameMap areas connect to the shared HUD label")
 # The title follows the minimap rather than proportional screen anchors.
 for window_size in [Vector2i(1152,648),Vector2i(1920,1080),Vector2i(1280,960)]:
  root.size=window_size
  await frames(2)
  var title:Label=live_manager._label
  title.text="M Voltra Street";title.show()
  var title_rect:=title.get_global_rect()
  var map_rect:Rect2=chapter.get_node("HUD/Minimap/MapClip").get_global_rect()
  check(absf(title_rect.get_center().x-map_rect.get_center().x)<.1 and absf(title_rect.end.y-(map_rect.position.y-8))<.1 and title.horizontal_alignment==HORIZONTAL_ALIGNMENT_CENTER,"area title remains centered eight pixels above minimap at %s"%window_size)
 live_manager._clear_label()
 var stopped:=0
 for entrance in chapter.get_node("Traffic&Paths").find_children("*","Node3D",true,false):
  if "enabled" in entrance and not entrance.enabled and entrance.spawn_timer.is_stopped():stopped+=1
 check(stopped==10,"restored Chapter 3 list stops its actual spawner timers")
 var target:CollisionShape3D=chapter.get_node("AreaNames/Orchid Homes/CollisionShape3D")
 chapter.get_node("Player").global_position=Vector3(target.global_position.x,2.3,target.global_position.z)
 await wait_seconds(.8)
 check(live_manager.current_area!=null and live_manager._label.visible and not live_manager._label.text.is_empty(),"actual jeepney physics detects the existing authored area geometry")
 chapter.free();await frames(1)
 print("AREA NAME CHECKS: %d; FAILURES: %d"%[checks,failures]);quit(1 if failures else 0)
