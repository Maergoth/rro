extends SceneTree
## Run with --headless for the logic checks, or render a fixed camera sweep.
## Pass an optional isolated coworker fixture JSON after -- for a full room.
const Video=preload("res://scripts/video_settings.gd")
const Room=preload("res://scripts/iso_room.gd")
var room:=Room.new()
var output:=ProjectSettings.globalize_path("res://../../run/models").simplify_path()
var fixture:Dictionary={}
var prefix:="weather-"

func _initialize() -> void:
	root.unfocusable=true
	create_timer(40.).timeout.connect(quit.bind(1))
	run.call_deferred()

func sample_layout() -> Dictionary:
	var cells:=[]
	var walls:=[]
	for x in 24:
		for y in 16:
			cells.append({"x":x,"y":y,"roomTag":"dining" if x<14 else "kitchen","surfaceId":"oak-plank"})
			for edge in ["north","south","west","east"]:
				if (edge=="north" and y!=0) or (edge=="south" and y!=15):continue
				if (edge=="west" and x!=0) or (edge=="east" and x!=23):continue
				var window:bool=edge=="south" and x>=5 and x<=9
				walls.append({"x":x,"y":y,"edge":edge,"openingType":"window" if window else "solid","wallStyleId":"exposed-brick"})
	# An interior window is not a daylight source.
	walls.append({"x":13,"y":5,"edge":"east","openingType":"window","wallStyleId":"painted-plaster"})
	var objects:=[]
	for item in [["table-four",3,3],["table-two",9,3],["table-two",2,8],["table-four",9,8],["banquette",1,13],["banquette",8,13],["range",18,4]]:
		objects.append({"id":str(objects.size()),"x":item[1],"y":item[2],"definitionId":item[0],"rotation":0})
	return {"width":24,"height":16,"walls":walls,"cells":cells,"objects":objects}

func change(local:String,cloud:=0.,rain:=0.) -> void:
	var service:={"localTime":local,"weather":{"sunrise":6.5,"sunset":18.5,"cloud":cloud,"rain":rain}}
	if fixture:
		fixture.shift.service=service
		room.update_snapshot(fixture)
	else:room.weather.update(room,service)

func camera(at:Vector3,to:Vector3) -> void:
	room.lens.position=at
	room.lens.look_at(to)
	room.renderer.strokes.set_shader_parameter("key_direction",room.lens.basis.inverse()*room.sunlight.basis.z)

func capture(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var img:=room.viewport_3d.get_texture().get_image()
	assert(img.save_png(output.path_join(prefix+label+".png"))==OK)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(output)
	Video.values={"fps":0,"vsync":false,"mode":"Windowed","cel":1,"ink":1,"rim":0}
	Video.preset("High")
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var args:=OS.get_cmdline_user_args()
	if args:
		fixture=JSON.parse_string(FileAccess.get_file_as_string(args[0])).active
		prefix+=args[0].get_file().get_basename()+"-"
		fixture.presences=[]
		fixture.parties=[]
		fixture.layout.crewPositions=[]
		room.update_snapshot(fixture)
	else:
		room.stage(sample_layout())
		room.set_frontage({},[],[],{"width":32,"height":40,"area":"Suburbs"})
		assert(room.weather.windows.size()==1)
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=73.
	room.lens.near=.035
	room.resized.disconnect(room.refresh_quality)
	root.size_changed.disconnect(room.refresh_quality)
	room.viewport_3d.size=Vector2i(1280,720)
	var z:=room.map_size.y
	var x:=7. if room.map_size.x>30. else 0.
	var from:=Vector3(x+5.83,1.31,z-4.5)
	var toward:=Vector3(x+3.45,1.22,z-.45)
	var pane:=Vector3(x+4.6,1.32,z-1.35)
	var outside:=Vector3(x+3.37,1.39,z+.3)
	camera(from,toward)
	for quality in [0,1,2,3]:
		Video.values.shadows=quality
		room.refresh_lighting()
		for lamp in room.room.find_children("*","DirectionalLight3D",true,false):
			assert(not lamp.is_visible_in_tree())
		assert((room.shadow_owner!=null)==(quality==3))
	var stable:=room.shadow_owner
	var first:=room.overhead[0]
	change("12:00")
	var lamp_energy:=first.light_energy
	var spill:=room.weather.windows[0]
	var clear:=spill.light_energy
	assert(clear>0. and spill.visible)
	var bright:=room.lens.environment.ambient_light_energy
	var noon_tint:=room.lens.environment.ambient_light_color
	assert(bright>=.30 and bright<.40)
	room.preview_dimmer(0.)
	var dim:=room.lens.environment.ambient_light_energy
	assert(dim>=.24 and dim<bright*.85)
	assert(first.light_energy>lamp_energy*.45 and first.light_energy<lamp_energy)
	assert(spill.light_energy==clear and room.shadow_owner==stable)
	room.preview_dimmer(1.)
	var soft:=room.lens.environment.ambient_light_energy
	assert(soft>dim and soft<bright)
	room.preview_dimmer(2.)
	assert(room.lens.environment.ambient_light_energy==bright)
	await capture("noon")
	camera(pane,outside)
	await capture("noon-close")
	camera(from,toward)
	change("06:30")
	assert(spill.light_energy>0. and spill.light_energy<clear)
	var dawn:=room.weather.horizon
	await capture("dawn")
	camera(pane,outside)
	await capture("dawn-close")
	camera(from,toward)
	change("18:30")
	assert(room.weather.horizon!=dawn)
	await capture("dusk")
	camera(pane,outside)
	await capture("dusk-close")
	camera(from,toward)
	change("12:00",1.,.9)
	assert(spill.light_energy>0. and spill.light_energy<clear)
	assert(room.weather._shower.visible)
	if DisplayServer.get_name()!="headless":
		var drops:MultiMesh=room.weather._shower.multimesh
		var roof:=Rect2(Vector2.ZERO,room.map_size).grow(.28)
		for i in drops.instance_count:
			var p:=drops.get_instance_transform(i).origin
			assert(not roof.has_point(Vector2(p.x,p.z)))
	await capture("rain")
	camera(pane,outside)
	await capture("rain-close")
	change("00:20")
	assert(not room.weather._shower.visible and not spill.visible)
	assert(room.lens.environment.ambient_light_color!=noon_tint)
	assert(room.lens.environment.ambient_light_energy==bright and room.lens.environment.ambient_light_color.r>.87)
	assert(first.light_energy==lamp_energy and room.shadow_owner==stable)
	await capture("night-close")
	camera(from,toward)
	await capture("night")
	room.preview_dimmer(.2)
	assert(first.light_energy<lamp_energy and not spill.visible and room.shadow_owner==stable)
	await capture("dim")
	room.preview_dimmer(2.)
	camera(Vector3(room.map_size.x-3.05,1.31,4.25),Vector3(room.map_size.x-1.8,1.02,1.3))
	await capture("kitchen")
	room.eye_level(false)
	assert(not room.sunlight.visible)
	room.eye_level(true)
	assert(not room.sunlight.visible)
	Video.values.lighting=0
	room.refresh_lighting()
	room.preview_dimmer(0.)
	assert(not first.visible and not room.sunlight.visible)
	assert(room.lens.environment.ambient_light_energy>soft)
	Video.values.lighting=2
	room.refresh_lighting()
	print("Verified weather and roof at four shadow settings, ",room.overhead.size()," lamps and ",room.weather.windows.size()," exterior light groups.")
	if not fixture:
		var closed:=sample_layout()
		for edge in closed.walls:edge.openingType="solid"
		room.stage(closed)
		change("12:00")
		assert(room.weather.windows.is_empty() and not room.sunlight.visible)
		assert(is_equal_approx(room.weather.daylight,1.))
	room.queue_free()
	await process_frame
	quit()
