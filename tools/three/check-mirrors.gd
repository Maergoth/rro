extends SceneTree
## Tiny offline fixture. Headless checks the lifecycle, a GPU also checks
## the side and position of an off-screen red object in the glass.
const Video=preload("res://scripts/video_settings.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var bank:=room.mirrors
var failed:=false

func _initialize() -> void:
	root.unfocusable=true
	create_timer(20.).timeout.connect(quit.bind(1))
	run.call_deferred()

func expect(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failed=true

func check_capture() -> void:
	var size:=bank.capture.size
	var aspect:=bank.span.x/bank.span.y
	expect(size.x>=1920 and size.y>=1080,"Mirror bank below 1080p")
	expect(absf(size.x-size.y*aspect)<maxf(1.,aspect),"Mirror aspect changed")
	print(bank.panes.size()," sink(s)   ",size,"   ",size.x*size.y," pixels")

func sample(label:String) -> Image:
	if room.hardware.effect:room.hardware.update(room,.2)
	for i in 3:await RenderingServer.frame_post_draw
	var image:=room.viewport_3d.get_texture().get_image()
	if OS.get_cmdline_user_args():
		var folder:=OS.get_cmdline_user_args()[0]
		image.save_png(folder.path_join(label+".png"))
		bank.capture.get_texture().get_image().save_png(folder.path_join(label+"-texture.png"))
	return image

func badge() -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(.075,.075,.075)
	var paint:=StandardMaterial3D.new()
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color=Color.RED
	mesh.material=paint
	part.mesh=mesh
	room.room.add_child(part)
	return part

func check_point(image:Image,marker:MeshInstance3D,visible:bool) -> void:
	var virtual:Vector3=bank.surface.inverse()*marker.position
	virtual.z*=-1.
	var pixel:=Vector2i(room.lens.unproject_position(bank.surface*virtual))
	var reflected:=image.get_pixelv(pixel)
	expect((reflected.r>.65 and reflected.g<.2)==visible,"Reflection at "+str(pixel)+" sampled "+str(reflected))

func run() -> void:
	Video.detect_features()
	Video.values={"fps":45,"vsync":false,"cel":1,"ink":1,"rim":0,"lighting":2,"shadows":1,"surfaces":1,"aa":0,"scale":100}
	var hardware:="hardware-rt" in OS.get_cmdline_user_args()
	if hardware:
		expect(Video.hardware_rt,"Ray queries unavailable")
		Video.values.reflections=3
	Video.apply_quality(root)
	room.playable=true
	root.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.set_process(false)
	room.load_supplies()
	var layout:={"width":12,"height":4,"janitorDock":{"x":1,"y":5},"cells":[],"walls":[],"objects":[],
		"restroom":{"x":0,"y":0,"width":4,"height":4}}
	for x in layout.width:
		for y in layout.height:
			layout.cells.append({"x":x,"y":y,"roomTag":"restroom","surfaceId":"quarry-tile"})
			for edge in ["north","south","west","east"]:
				if (edge=="north" and y!=0) or (edge=="south" and y!=3):continue
				if (edge=="west" and x!=0) or (edge=="east" and x!=11):continue
				layout.walls.append({"x":x,"y":y,"edge":edge,"openingType":"solid","wallStyleId":"subway-tile"})
	room.stage(layout)
	room.eye_level(true)
	room.resized.disconnect(room.refresh_quality)
	root.size_changed.disconnect(room.refresh_quality)
	room.viewport_3d.size=Vector2i(640,400)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	room.lens.keep_aspect=Camera3D.KEEP_HEIGHT
	room.lens.fov=67.
	room.lens.position=bank.surface*Vector3(.12,-.06,.75)
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.2,false)
	expect(bank.panes.size()==1 and bank.lamps.size()==1 and not bank.capture,"Off should leave a single framed pane and no capture")
	var player:=room.staff({"x":2,"y":3},[])
	player.hide()
	room.actors.test={"actor":player,"stride":0.,"weight":0.}
	bank.viewer_id="test"
	var marker:=badge()
	marker.position=bank.surface*Vector3(-.38,.22,1.4)
	bank.update(room,.2,true)
	expect(bank.active and bank.camera.get_world_3d()==room.lens.get_world_3d(),"Mirror camera should see the real room")
	check_capture()
	expect(bank.body.visible and not player.visible and not bank.clothing.is_empty(),"Missing the player's own reflection")
	expect(not bank.camera.cull_mask&bank.panes[0].layers and not room.lens.cull_mask&room.MirrorBank.REFLECTION_ONLY,"Recursive layer or player clipping")
	var wrist:int=player.bind.Hand_L[0]
	var idle:Transform3D=player.rig.get_bone_global_pose(wrist)
	room.actors.test.wash_until=Time.get_ticks_msec()+3000
	bank.update(room,.016,true)
	var scrub:Transform3D=player.rig.get_bone_global_pose(wrist)
	expect(scrub.origin.distance_to(idle.origin)>.12,"Reflection did not reach for the sink")
	room.actors.test.wash_until-=145
	bank.update(room,.016,true)
	expect(player.rig.get_bone_global_pose(wrist).origin.distance_to(scrub.origin)>.01,"Reflected hands stopped scrubbing")
	room.actors.test.erase("wash_until")
	bank.update(room,.016,true)
	expect(player.rig.get_bone_global_pose(wrist).is_equal_approx(idle),"Interrupted wash left arms raised")
	var gpu:=DisplayServer.get_name()!="headless"
	for i in 2:
		room.lens.position=bank.surface*Vector3(.12-i*.21,-.06,.75)
		room.lens.look_at(bank.surface.origin)
		bank.update(room,.2,true)
		if gpu:
			var image:=await sample("single"+str(i))
			check_point(image,marker,true)
		for hz in [60,144,240]:
			var previous:=bank.camera.global_transform
			room.lens.position.z+=.003
			bank.capture.render_target_update_mode=SubViewport.UPDATE_DISABLED
			bank.update(room,1./hz,true)
			expect(previous!=bank.camera.global_transform and bank.capture.render_target_update_mode==SubViewport.UPDATE_ONCE,"Mirror skipped a visible frame at "+str(hz)+" Hz")
			expect(bank.body.global_position.z==room.lens.global_position.z,"Player reflection lagged behind the camera")
	if gpu:
		var occluder:=badge()
		occluder.mesh.material.albedo_color=Color.BLACK
		occluder.position=marker.position.lerp(bank.camera.position,.1)
		occluder.scale=Vector3.ONE*2.
		bank.update(room,.2,true)
		check_point(await sample("blocked"),marker,false)
		occluder.free()
	var first_capture:=bank.capture
	var first_glass:=bank.panes[0].material_override
	var first_body:=bank.body
	room.lens.rotate_y(PI)
	bank.update(room,.001,true)
	expect(not bank.active and not bank.panes[0].material_override and not bank.body.visible and bank.capture.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Facing away should suspend updates")
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.001,true)
	expect(bank.active and first_capture==bank.capture and first_glass==bank.panes[0].material_override and first_body==bank.body and bank.body.visible,"A quick turn should reuse the same camera, glass and outfit")
	# Only a narrow slice of glass is visible. None of the corners or
	# the centre is in frame at this focal length.
	room.lens.fov=10.
	room.lens.look_at(bank.surface*Vector3(.19,0,0))
	bank.update(room,.001,true)
	expect(bank.active,"A partially visible mirror should keep reflecting")
	room.lens.fov=67.
	room.lens.position=Vector3(-.5,1.3,1.1)
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.2,true)
	expect(not bank.active,"Closed door should cull the mirror")
	room.washroom.opening=1.
	bank.update(room,.001,true)
	expect(bank.active,"Open door should reveal the mirror immediately")
	room.hide()
	bank.update(room,.001,true)
	expect(not bank.active,"Hidden floor should suspend updates")
	room.show()
	room.lens.position=Vector3(-.5,1.3,-.1)
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.001,true)
	expect(not bank.active,"The wall next to an open door should still occlude the mirror")
	room.lens.position=Vector3(-3.,1.3,1.1)
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.001,true)
	expect(not bank.active,"Distant mirror should suspend updates")
	room.washroom.opening=0.
	layout.restroom={"x":0,"y":0,"width":12,"height":4,"sinks":[{"x":1},{"x":3}],"stalls":[{"x":5},{"x":7},{"x":9},{"x":11}]}
	room.stage(layout)
	marker.position=Vector3(.15,1.6,1.7)
	var other:=badge()
	other.position=Vector3(1.85,1.6,1.7)
	room.lens.position=Vector3(1.18,1.31,1.34)
	room.lens.look_at(bank.surface.origin)
	bank.update(room,.2,true)
	expect(bank.panes.size()==2 and bank.lamps.size()==2 and bank.active,"Paired mirrors should share a view")
	check_capture()
	if gpu:
		var pair:=await sample("pair")
		check_point(pair,marker,true)
		check_point(pair,other,true)
	bank.update(room,.2,false)
	expect(not bank.active and not is_instance_valid(bank.capture),"Off must release the capture")
	if hardware:expect(room.hardware.effect and room.hardware.effect.dispatches>0,"No hardware pass at the sinks")
	room.queue_free()
	await process_frame
	if not failed:print("PASS vanity mirrors ",RenderingServer.get_current_rendering_method()," GPU pixel test ",gpu)
	quit(1 if failed else 0)
