extends SceneTree
## Run with a staged Forward+ client for pixel checks. A headless run
## exercises geometry and the dimmer without forcing a display setting.
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failed:=false

func _initialize() -> void:
	root.unfocusable=true
	create_timer(35.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failed=true

func run() -> void:
	Video.read_preferences(ConfigFile.new(),root)
	Video.values.aa=0
	Video.values.scale=100
	Video.values.reflections=0
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.load_supplies()
	var layout:={"width":12,"height":8,"cells":[],"walls":[],"objects":[
		{"id":"a","definitionId":"prep","x":4,"y":2,"rotation":0},
		{"id":"b","definitionId":"range","x":7,"y":1,"rotation":0}]}
	for x in layout.width:
		for y in layout.height:
			layout.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
			for edge in ["north","south","west","east"]:
				if (edge=="north" and y!=0) or (edge=="south" and y!=7):continue
				if (edge=="west" and x!=0) or (edge=="east" and x!=11):continue
				layout.walls.append({"x":x,"y":y,"edge":edge,"openingType":"solid","wallStyleId":"stainless-kitchen"})
	room.stage(layout)
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=62.
	room.lens.position=Vector3(2.84,1.36,2.28)
	room.lens.look_at(Vector3(3.,.82,1.3))
	var rays:=room.reflections
	check(not rays.texture,"Off allocated the room grid")
	rays.enable(room,true)
	check(rays.base.get_pixel(24,10).a>.18,"Missing worktop")
	check(rays.base.get_pixel(12,0).a>.6,"Missing wall")
	check(rays.base.get_pixel(24,24).a==0.,"Aisle should be clear")
	var worker:=Node3D.new()
	room.room.add_child(worker)
	room.actors.test={"actor":worker}
	worker.position=Vector3(3.,0.,3.)
	rays.update(room,1.)
	check(rays.frame.get_pixel(24,24).a>.4,"Missing worker")
	worker.position.x+=1.
	rays.update(room,1.)
	check(rays.frame.get_pixel(24,24).a==0.,"Worker left a reflection")
	if Video.reflection_limit>=2:
		var prior:=PackedByteArray()
		for mode in [0,1,2,0]:
			Video.values.reflections=mode
			Video.apply_quality(root)
			room.viewport_3d.size=Vector2i(640,400)
			check(room.lens.environment.ssr_enabled==(mode!=0),"Screen reflections switch")
			check(is_instance_valid(rays.texture)==(mode==2),"World reflections switch")
			for j in 10:await RenderingServer.frame_post_draw
			var capture:=room.viewport_3d.get_texture().get_image()
			var pixels:=capture.get_data()
			if OS.get_cmdline_user_args():
				capture.save_png(OS.get_cmdline_user_args()[0].path_join("steel%d.png"%mode))
			if prior:
				var changed:=0
				for j in range(0,pixels.size(),4):
					if absi(pixels[j]-prior[j])>3:changed+=1
				print("Mode ",mode,": ",changed," pixels changed")
				check(changed>250,"No measurable change in the kitchen")
			prior=pixels
	rays.disable()
	room.queue_free()
	await process_frame
	if not failed:print("PASS reflection grid, moving actor and settings. GPU level ",Video.reflection_limit)
	quit(1 if failed else 0)
