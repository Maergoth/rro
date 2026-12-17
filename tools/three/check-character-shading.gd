extends "check-hardware-rt.gd"
## Fixed view of an employee in a kitchen. Compare the actual face, not the room.
const Face=preload("res://scripts/face_hint.gd")
const Appearance=preload("res://runtime3d/appearance.gd")

func capture(key:String,quality:int,hardware:bool) -> Image:
	Video.values.characters=quality
	Video.values.lighting=4 if hardware else 3
	Video.values.reflections=3 if hardware else 0
	Video.apply_quality(root)
	room.viewport_3d.size=Vector2i(800,800)
	return await sample(key)

func portrait(key:String,quality:int,hardware:bool) -> Image:
	var frame:=await capture(key,quality,hardware)
	return frame.get_region(Rect2i(328,317,144,140))

func check_guest() -> void:
	# The crowd uses one surface per garment, with finish tags in UV2.
	var actor=room.wardrobe.new()
	room.room.add_child(actor)
	actor.setup(room.renderer.load_art)
	var data:=Appearance.visitor("fixture",0)
	data.merge({"head":10,"tone":4,"hair":8,"hair_primary":"d19d5a","hair_secondary":"e9be78",
		"top":3,"primary":"3d5b43","secondary":"273c34","beard":0,"broad":false},true)
	room.diners.outfits.dress(room,actor,data)
	actor.scale=Vector3.ONE*room.ACTOR_SCALE
	actor.position=Vector3(2.5,0.,3.04)
	actor.pose(0,0.)
	room.actors.test={"actor":actor}
	var target:Vector3=actor.to_global(Vector3(0.,1.41,.04))
	room.lens.position=target+Vector3(-.22,.19,.86)
	room.lens.look_at(target,Vector3.UP)
	var control:=await capture("guest",2,false)
	if Video.hardware_rt:
		var traced:=await capture("guest-traced",2,true)
		for pair in [["shirt",Rect2i(324,452,146,116)],["sleeve",Rect2i(200,435,49,100)],
				["hair",Rect2i(265,198,55,65)],["face",Rect2i(357,100,80,52)]]:
			var drift:=changed(control.get_region(pair[1]),traced.get_region(pair[1]))
			print("Guest ",pair[0]," pixels changed by RT ",drift)
			check(drift<20,"Hardware lighting changed matte "+pair[0])

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.aa=0
	Video.values.scale=100
	Video.values.rim=0
	Video.values.shadows=3
	Video.values.fps=60
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.load_supplies()
	var layout:={"width":10,"height":8,"cells":[],"walls":[],"objects":[
		{"id":"a","definitionId":"prep","x":4,"y":1,"rotation":0},
		{"id":"c","definitionId":"prep","x":4,"y":7,"rotation":180},
		{"id":"b","definitionId":"range","x":7,"y":1,"rotation":0}]}
	for x in layout.width:
		for y in layout.height:
			layout.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
			for edge in ["north","south","west","east"]:
				if (edge=="north" and y!=0) or (edge=="south" and y!=7):continue
				if (edge=="west" and x!=0) or (edge=="east" and x!=9):continue
				layout.walls.append({"x":x,"y":y,"edge":edge,"openingType":"solid","wallStyleId":"painted-plaster"})
	room.stage(layout)
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=42.
	var actor=room.wardrobe.new()
	room.room.add_child(actor)
	actor.position=Vector3(2.5,0.,3.04)
	actor.scale=Vector3.ONE*room.ACTOR_SCALE
	actor.setup(room.renderer.load_art)
	var data:=Appearance.DEFAULT.duplicate()
	data.merge({"head":3,"tone":7,"hair":0,"hair_primary":"ac613c","hair_secondary":"bf7751",
		"top":1,"primary":"6f2838","secondary":"e5c6a5","tray":false},true)
	actor.equip(room.wardrobe.outfit(data))
	actor.style(data)
	actor.pose(0,0.)
	room.actors.test={"actor":actor}
	var target:Vector3=Face.head_pose(actor)*Face.SKULL
	room.lens.position=target+Vector3(-.155,.015,.52)
	room.lens.look_at(target,Vector3.UP)
	room._downlight(Vector3(2.8,2.31,3.76),Color("fff1cd"),1.9,3.,46.)
	var detailed:=await portrait("detailed",2,false)
	if Video.hardware_rt:
		var traced:=await portrait("traced",2,true)
		check(room.hardware.effect and room.hardware.effect.dispatches>0,"Hardware lighting never dispatched")
		var drift:=changed(detailed,traced)
		print("Face pixels changed by RT ",drift)
		check(drift<20,"Hardware lighting projected the room onto the face")
	var soft:=await portrait("soft",1,false)
	var flat:=await portrait("flat",0,false)
	print("Changed face pixels with detail ",changed(detailed,soft)," and shading ",changed(soft,flat))
	check(changed(detailed,soft)>50 and changed(soft,flat)>500,"Missing character quality transitions")
	actor.free()
	room.actors.clear()
	await check_guest()
	room.actors.clear()
	room.queue_free()
	await process_frame
	await process_frame
	if not failed:print("PASS matte portrait and live quality transitions")
	quit(1 if failed else 0)
