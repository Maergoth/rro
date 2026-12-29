extends SceneTree
## Isolated device check. Requires the Vulkan ray-query renderer.
const Video=preload("res://scripts/video_settings.gd")
const IsoRoom=preload("res://scripts/iso_room.gd")
var room:IsoRoom
var failed:=false

func make_room() -> IsoRoom:
	return IsoRoom.new()

func _initialize() -> void:
	root.unfocusable=true
	room=make_room()
	create_timer(45.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failed=true

func sample(key:String) -> Image:
	for i in 8:await RenderingServer.frame_post_draw
	var capture:=room.viewport_3d.get_texture().get_image()
	if OS.get_cmdline_user_args():
		capture.save_png(OS.get_cmdline_user_args()[0].path_join("rt-"+key+".png"))
	return capture

func changed(a:Image,b:Image) -> int:
	# Opaque viewports can return RGB8. Always count actual pixels,
	# including when the crop has an odd width and height.
	if a.get_format()!=Image.FORMAT_RGBA8:a.convert(Image.FORMAT_RGBA8)
	if b.get_format()!=Image.FORMAT_RGBA8:b.convert(Image.FORMAT_RGBA8)
	if a.get_size()!=b.get_size():
		check(false,"Cannot compare frames with different dimensions")
		return 0
	var before:=a.get_data()
	var after:=b.get_data()
	var count:=0
	for i in range(0,before.size(),4):
		if absi(after[i]-before[i])+absi(after[i+1]-before[i+1])+absi(after[i+2]-before[i+2])>4:count+=1
	return count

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
				layout.walls.append({"x":x,"y":y,"edge":edge,"openingType":"solid","wallStyleId":"painted-plaster" if edge=="west" else "stainless-kitchen"})
	room.stage(layout)
	room.eye_level(true)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=62.
	room.lens.position=Vector3(2.84,1.36,2.28)
	room.lens.look_at(Vector3(3.,.82,1.3))
	if not Video.hardware_rt:
		print("Hardware ray queries unavailable")
		room.queue_free()
		quit(1)
		return
	var worker:=Node3D.new()
	room.room.add_child(worker)
	room.actors.test={"actor":worker}
	worker.position=Vector3(3.,0.,2.98)
	# Known light over the worktop and a head-height occluder off camera.
	room._downlight(Vector3(3.,2.31,1.9),Color("fff1cd"),1.9,3.,46.)
	var control:Image
	var shadow_maps:Array=[]
	for mask in [0,1,4,5]:
		Video.values.lighting=4 if mask&1 else 2
		Video.values.shadows=3
		Video.values.reflections=3 if mask&4 else 0
		Video.apply_quality(root)
		room.viewport_3d.size=Vector2i(640,400)
		room._check_frontage()
		check(Video.rt_mask()==mask,"Feature mask mismatch")
		check(room.shadow_owner and room.shadow_owner.shadow_enabled,"The anchor lamp lost its shadow")
		var selected:=(room.overhead+room.weather.windows).filter(func(lamp):return lamp.shadow_enabled)
		if not mask:shadow_maps=selected
		check(selected==shadow_maps and selected.size()>=2 and selected.size()<=8,"Hardware features changed restaurant fixture shadows")
		check(Engine.get_meta("rro_video").rays==(2 if mask&1 else 1),"Missing contact shadows")
		check(not room.reflections.texture and not room.lens.environment.ssr_enabled,"Software fallback still active")
		var image:=await sample(str(mask))
		if not mask:
			control=image
			continue
		var effect=room.hardware.effect
		if not effect or not effect.dispatches:
			check(false,"No hardware ray dispatch")
			break
		var count:=changed(control,image)
		print("RT ",mask," changed pixels ",count," dispatches ",effect.dispatches," triangles ",effect.fixed.triangles," lights ",room.overhead.size())
		check(count>50,"No measurable effect for "+str(mask))
	if room.hardware.effect:
		var effect=room.hardware.effect
		var builds:int=effect.builds
		worker.position=Vector3(3.,0.,1.86)
		room.hardware.update(room,1./240.)
		await sample("moved")
		check(effect.builds==builds+1,"Moving worker did not update TLAS")
		room.actors.clear()
		room.hardware.update(room,1./240.)
		await sample("empty")
		check(effect.moving.triangles==0,"Departed worker still traced")
		# An invisible first-person body stands between the plaster and
		# the room. Its proxy must not project skin or shirt colours onto
		# the wall, even with hardware lighting and reflections together.
		Video.values.shadows=2
		Video.apply_quality(root)
		room.lens.position=Vector3(.43,1.36,2.28)
		room.lens.look_at(Vector3(0.,1.36,2.28))
		room.hardware.update(room,1./240.)
		var plaster:=await sample("wall")
		room.actors.test={"actor":worker}
		worker.position=Vector3(.51,0.,2.28)
		room.hardware.update(room,1./240.)
		var delta:=changed(plaster,await sample("wall-near"))
		print("RT plaster changed pixels with nearby actor ",delta)
		check(effect.moving.triangles>0 and delta<10,"An actor's proxy tinted a matte wall")
		room.actors.clear()
		Video.values.shadows=3
		Video.values.aa=4
		Video.apply_quality(root)
		room.viewport_3d.size=Vector2i(641,399)
		room.lens.position=Vector3(2.84,1.36,2.28)
		room.lens.look_at(Vector3(3.,.82,1.3))
		room.hardware.update(room,.016)
		var frames:int=effect.dispatches
		var msaa:=await sample("msaa")
		check(effect.dispatches>frames and not effect.failed,"MSAA or resize broke hardware RT")
		# An early compute pass can report valid dispatches whose result
		# is entirely overwritten by the final multisample resolve.
		Video.values.reflections=0
		room.hardware.update(room,.016)
		var difference:=changed(msaa,await sample("msaa-light-only"))
		check(effect.mask==1 and difference>50,"MSAA lost the reflection pass")
		print("MSAA reflection changed pixels ",difference)
		Video.preset("High")
		Video.apply_quality(root)
		await process_frame
		check(not room.hardware.effect and room.lens.compositor==null,"Effect still attached")
		check(effect.stopped,"Device resources not released")
	room.queue_free()
	await process_frame
	await process_frame
	if not failed:print("PASS hardware light, shadow, reflection, movement, resize and teardown")
	quit(1 if failed else 0)
