extends SceneTree
## Exercise the geometry used by hardware ray queries without requiring an
## RTX device. Run after staging the room and wardrobe assets.
const Scene=preload("res://scripts/rt_scene.gd")
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var scene:=Scene.new()
var failed:=false

class Recorder:
	extends "res://scripts/rt_pass.gd"
	var latest:={}
	func update_scene(surfaces:Dictionary,panels:Dictionary,persons:Dictionary) -> void:
		builds+=1
		latest={"room":surfaces.colors.size(),"doors":panels.colors.size(),"people":persons.colors.size()}

func _initialize() -> void:
	create_timer(20.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,label:String) -> void:
	if ok:return
	push_error(label)
	failed=true

func hit(batch:Dictionary,p:Vector3,q:Vector3,material:=-1) -> bool:
	var v:PackedVector3Array=batch.vertices
	for i in batch.colors.size():
		if material>=0 and batch.colors[i].a!=material:continue
		if Geometry3D.segment_intersects_triangle(p,q,v[3*i],v[3*i+1],v[3*i+2])!=null:return true
	return false

func check_bar() -> void:
	var art:=preload("res://scripts/bar_well.gd").new()
	var model:=Scene.Batch.new()
	scene._surface(model,art._counter(false),0)
	var steel:=Color(art.STEEL).srgb_to_linear()
	var liner:=Color("24465b").srgb_to_linear()
	check(model.colors.has(Color(steel,Scene.STEEL)),"Bar steel needs a linear reflection pigment and steel tag")
	check(model.colors.has(Color(liner,0.)),"Ice liner should retain its own finish")
	var count:=model.colors.size()
	scene._surface(model,art._cubes(36),0)
	scene._surface(model,art._glassware(),0)
	check(model.colors.size()==count,"Transparent rack or loose ice became a solid ray blocker")

func check_restage(layout:Dictionary) -> void:
	# Record the actual render-thread submissions, without allocating a
	# device acceleration structure. Replace a visible room before draw.
	var queued:=preload("res://scripts/room_rt.gd").new()
	var recorder:=Recorder.new()
	queued.geometry=Scene.new()
	queued.effect=recorder
	recorder.unavailable.connect(queued._disable)
	queued.update(room,.016)
	var first:int=queued.pending_room.colors.size()
	layout.restroom={"x":10,"y":4,"width":6,"height":4,"sinks":[{"x":1},{"x":3}],"stalls":[{"x":5}]}
	room.stage(layout)
	queued.update(room,.016)
	var next:int=queued.pending_room.colors.size()
	var panels:int=queued.pending_doors.colors.size()
	check(first!=next and panels>0,"Restage did not replace the room and doors")
	var actor:Node3D=room.actors.test.actor
	room.actors.clear()
	queued.update(room,.016)
	check(recorder.builds==0,"Submitted transient geometry before draw")
	# The dummy renderer does not draw frames automatically.
	if DisplayServer.get_name()=="headless":RenderingServer.frame_pre_draw.emit()
	await process_frame
	await process_frame
	print("Room builds ",recorder.builds," latest ",recorder.latest," expected ",next," and ",panels)
	check(recorder.builds==1 and recorder.latest=={"room":next,"doors":panels,"people":0},"Restage lost the final geometry or sent more than one build")
	room.actors.test={"actor":actor}
	queued.update(room,.016)
	check(not queued.pending_people.is_empty(),"Missing pending person")
	queued.stop(room)
	if DisplayServer.get_name()=="headless":RenderingServer.frame_pre_draw.emit()
	await process_frame
	check(recorder.builds==1 and queued.pending_people.is_empty(),"Stopped room submitted a stale actor")

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.load_supplies()
	var layout:={"width":16,"height":10,"cells":[],"walls":[],
		"janitorDock":{"x":11,"y":3},"restroom":{"x":12,"y":4,"width":4,"height":4},
		"objects":[{"id":"prep","definitionId":"prep","x":3,"y":2,"rotation":0},
			{"id":"top","definitionId":"table-round-4","x":1,"y":5,"rotation":0}]}
	for x in layout.width:
		var opening:="door" if x==4 else "window" if x==9 else "solid"
		layout.walls.append({"x":x,"y":0,"edge":"north","openingType":opening,"wallStyleId":"stainless-kitchen"})
		for z in layout.height:
			layout.cells.append({"x":x,"y":z,"roomTag":"dining","surfaceId":"oak-plank"})
	room.stage(layout)
	room.eye_level(true)
	var fixed:=scene.build(room)
	check_bar()
	check(fixed.vertices.size()==3*fixed.colors.size(),"One pigment is required for each triangle")
	var tags:={}
	for tint:Color in fixed.colors:
		check(tint.r>=0. and tint.g>=0. and tint.b>=0.,"Invalid surface pigment")
		tags[int(tint.a)]=true
	for tag in [0,Scene.FLOOR,Scene.STEEL,Scene.GLASS,Scene.MIRROR,Scene.LAMP]:
		check(tags.has(tag),"Missing surface %d"%tag)
	for x in [2.25,4.75]:
		check(not hit(fixed,Vector3(x,1.37,.08),Vector3(x,1.37,-.08)),"Opening was filled at %.2f"%x)
	check(hit(fixed,Vector3(.26,1.37,.08),Vector3(.26,1.37,-.08),Scene.STEEL),"Solid panel missing")
	check(hit(fixed,Vector3(1.56,1.,3.57),Vector3(1.56,.62,3.57)),"Dining surface missing")
	check(scene.reposition().is_empty(),"Static table triggered an extra rebuild")
	room.placed.top.position.x+=2.
	var joined:=scene.reposition()
	check(not hit(joined,Vector3(1.56,1.,3.57),Vector3(1.56,.62,3.57)),"Old table still casts a shadow")
	check(hit(joined,Vector3(3.56,1.,3.57),Vector3(3.56,.62,3.57)),"Moved table missing")
	check(hit(fixed,Vector3(1.56,.1,3.57),Vector3(1.56,-.1,3.57),Scene.FLOOR),"Floor missing")
	check(hit(fixed,Vector3(2.42,1.,1.21),Vector3(2.42,.56,1.21),Scene.STEEL),"Steel counter missing")
	var mirror:Transform3D=room.mirrors.surface
	check(hit(fixed,mirror*Vector3(.05,.08,.04),mirror*Vector3(.05,.08,-.04),Scene.MIRROR),"Glass did not match its frame")
	var a:=Vector3(5.78,1.3,3.13)
	var b:=Vector3(6.22,1.3,3.13)
	check(not hit(fixed,a,b),"Sliding panel baked into the room")
	check(hit(scene.doors(room),a,b),"Closed restroom door missing")
	check(scene.actors(room).vertices.is_empty(),"A door was classified as an actor")
	room.washroom.door.get_child(1).position.z=.879
	check(not hit(scene.doors(room),a,b),"Open restroom door still blocks the entrance")
	var player:=room.staff({"x":8.,"y":6.},[])
	player.hide()
	room.actors.test={"actor":player}
	room.lens.position=player.global_position+Vector3.UP*1.3
	var person:=scene.actors(room)
	check(person.vertices.size()==3*person.colors.size(),"Dynamic triangle data mismatch")
	a=Vector3(4.01,.94,2.73)
	b=Vector3(4.01,.94,3.27)
	check(hit(person,a,b),"Missing first-person body")
	player.position.x+=1.
	check(not hit(scene.actors(room),a,b),"Player moved but left a reflection behind")
	await check_restage(layout)
	room.queue_free()
	await process_frame
	if not failed:print("PASS room ray geometry, six material types, openings, sliding doors and player motion")
	quit(1 if failed else 0)
