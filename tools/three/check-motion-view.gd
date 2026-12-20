extends SceneTree
## Opt-in only, with an isolated APPDATA. Uses the same final pose for walking
## and turning. Time the frames before the readback, never the file writes.
const Video=preload("res://scripts/video_settings.gd")
const Walk=preload("res://scripts/movement.gd")
var live:=preload("res://scripts/iso_room.gd").new()
var pose:Transform3D

func _initialize()->void:
	if DisplayServer.get_name()=="headless" or "--rendered" not in OS.get_cmdline_user_args():
		live.free()
		quit()
		return
	create_timer(90.).timeout.connect(quit.bind(1))
	run.call_deferred()

func capture(label:String)->float:
	var image:=live.surface.get_texture().get_image()
	assert(image.save_png("user://"+label+".png")==OK)
	# A repeatable proxy for edge softness. Sample the static room and
	# tabletop, avoiding the moving person at the right of the frame.
	var total:=0.
	var count:=0
	for y in range(80,image.get_height()-20,4):
		for x in range(80,int(.65*image.get_width()),4):
			var p:=image.get_pixel(x,y).get_luminance()
			total+=absf(image.get_pixel(x+1,y).get_luminance()-p)+absf(image.get_pixel(x,y+1).get_luminance()-p)
			count+=1
	return total/count

func motion(label:String,walk:bool)->void:
	var player:=Walk.new()
	var cells:=[]
	cells.resize(256)
	cells.fill(0)
	player.reconcile({"width":16,"height":16,"speed":2,"cells":cells,"boxes":[]},{"x":4,"y":4})
	var timings:Array[int]=[]
	var previous:=Time.get_ticks_usec()
	for frame in 90:
		live.lens.transform=pose
		if walk:
			player.sample(Vector2.RIGHT)
			var eye:=player.eye_point(0.,1./60.)
			live.lens.position+=pose.basis.x*((eye.x-4.)*.5-89./60.)
		else:live.lens.rotate_y((89-frame)*.004)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if frame>=20:timings.append(now-previous)
		previous=now
	timings.sort()
	assert(live.lens.position.distance_to(pose.origin)<.001)
	var moving:=capture(label)
	for frame in 16:await RenderingServer.frame_post_draw
	var held:=capture(label+"-held")
	print(label," median/p95/max ms ",timings[35]*.001," / ",timings[66]*.001," / ",timings.back()*.001," edge ratio ",snappedf(moving/held,.001))

func run()->void:
	var prefs:=ConfigFile.new()
	Video.read_preferences(prefs,root)
	Video.preset("Ultra RT" if Video.hardware_rt else "Ultra")
	Video.values.merge({"fps":60,"vsync":false,"rim":0,"scale":100,"frame_gen":false},true)
	Video.apply_quality(root)
	live.playable=true
	root.add_child(live)
	live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path:=ProjectSettings.globalize_path("res://../../../run/models/profile-lamps/scene.json").simplify_path()
	live.update_snapshot(JSON.parse_string(FileAccess.get_file_as_string(path)))
	live.eye_level(true)
	live.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	live.lens.position=Vector3(6.48,1.31,2.15)
	live.lens.look_at(Vector3(1.41,.95,5.3))
	live.lens.rotate_y(.298)
	pose=live.lens.transform
	for mask in ([0,1,4,5] if Video.hardware_rt else [0]):
		Video.values.lighting=4 if mask&1 else 3
		Video.values.reflections=3 if mask&4 else 0
		Video.apply_quality(root)
		for frame in 35:await RenderingServer.frame_post_draw
		assert(mask==Video.rt_mask())
		print("RT mask ",mask,". Edge ",capture("room-"+str(mask)))
	for mode in ([0,1,2] if Video.dlss_mode>=0 else [0]):
		Video.values.dlss=mode
		Video.apply_quality(root)
		for frame in 25:await RenderingServer.frame_post_draw
		await motion("walk-"+str(mode),true)
		await motion("look-"+str(mode),false)
	if Video.generation_available:
		Video.values.frame_gen=true
		Video.apply_quality(root)
		for frame in 40:await RenderingServer.frame_post_draw
		for i in 6:
			root.size+=Vector2i(8 if i%2 else -8,0)
			for frame in 6:await RenderingServer.frame_post_draw
		print("After 6 display resets, FG paused ",Video.generation.paused," DLSS ",Video.dlss_enabled()," FG ",live.surface.call("get_frame_generation")," resets ",Video.generation.resets)
		assert(Video.dlss_enabled())
		if Video.generation.resets>=3:assert(Video.generation.paused and not live.surface.call("get_frame_generation"))
	print("Finished rendered comparisons")
	quit()
