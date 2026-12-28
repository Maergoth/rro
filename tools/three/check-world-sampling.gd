extends "check-home-builder.gd"
## Headless only, after home-fixtures.mjs. Emulate the optional presentation
## hooks on standard Godot and use a supported mode ID in place of DLSS.
const Hitches=preload("res://scripts/frame_hitches.gd")
const Street=preload("res://scripts/commute_street.gd")
const Home=preload("res://scripts/home_room.gd")
const RoomRT=preload("res://scripts/room_rt.gd")

class PassProbe extends RoomRT:
	# Keep the real compositor lifecycle, without dispatching any GPU work.
	var mask:=0
	func update(_view,_delta:float) -> void:
		mask=Video.rt_mask()

class Driver extends SubViewport:
	var generating:=false
	func get_frame_generation() -> bool:return generating
	func set_frame_generation(value:bool) -> void:generating=value

func driver(room) -> Driver:
	room.viewport_3d.free()
	room.viewport_3d=Driver.new()
	return room.viewport_3d

func owns(view:Driver) -> bool:
	return Video.generation.source==view and view.generating and view.msaa_3d==Viewport.MSAA_DISABLED \
		and is_equal_approx(view.scaling_3d_scale,Video.RATIOS[2])

func run() -> void:
	if DisplayServer.get_name()!="headless" or not FileAccess.file_exists(fixture_path("furnished")):
		push_error("Run headless with the housing fixtures.")
		quit(1)
		return
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	root.content_scale_size=Vector2i(1600,900)
	Video.fsr_available=true
	Video.dlss_mode=Viewport.SCALING_3D_MODE_BILINEAR
	Video.generation_available=true
	Video.values.merge({"frame_gen":true,"dlss":2,"fsr":0},true)
	var street:=Street.Screen.new()
	var exterior:=Driver.new()
	root.add_child(street)
	street.size=Vector2(1600,900)
	street.mount(exterior)
	check(owns(exterior),"Active street skipped temporal sampling")
	var listing:=Offline.new()
	var preview:=driver(listing.view)
	root.add_child(listing)
	listing.setup(self,fixture("furnished"),false,true)
	check(listing.view.eye_view and not preview.generating and owns(exterior),"Real estate tour took over street motion")
	listing.free()
	var staged:=Home.new()
	var probe:=PassProbe.new()
	staged.hardware=probe
	var interior:=driver(staged)
	staged.live_address=true
	staged.hide()
	staged.process_mode=Node.PROCESS_MODE_DISABLED
	root.add_child(staged)
	staged.size=street.size
	interior.render_target_update_mode=SubViewport.UPDATE_DISABLED
	interior.size=Vector2i(2,2)
	var draft:=Draft.new()
	draft.setup(fixture("furnished"))
	staged.setup(draft,true)
	staged.perspective(true)
	Video.apply_quality(root)
	check(owns(exterior) and Hitches.owner_id==0 and not interior.generating,"Approach stole presentation or the hitch log")
	check(interior.render_target_update_mode==SubViewport.UPDATE_DISABLED and interior.size==Vector2i(2,2),"Preset woke a staged target")
	street.hide()
	exterior.render_target_update_mode=SubViewport.UPDATE_DISABLED
	exterior.size=Vector2i(2,2)
	check(not exterior.generating and not Video.generation.source,"Hidden street retained presentation")
	var b:=Offline.new(staged)
	root.add_child(b)
	b.setup(self,fixture("furnished"),false,false,{"ownerId":"host","visitId":"","people":[],"canMove":true,"access":"owner"})
	Video.apply_quality(root)
	check(owns(interior) and Hitches.owner_id==staged.get_instance_id(),"Joined home failed to take ownership")
	check(not exterior.generating and exterior.render_target_update_mode==SubViewport.UPDATE_DISABLED and exterior.size==Vector2i(2,2),"Preset woke the street indoors")
	Hitches.prev=Time.get_ticks_usec()-43000
	Hitches.boundary()
	if Hitches.pending:
		var scene:Dictionary=Hitches.pending.back().scene
		check(scene.zone=="home" and scene.frame_generation and scene.internal_scale==.667 and scene.msaa==0 and scene.level==1,"Wrong home sampling metrics")
	else:check(false,"First slow home frame was missed")
	Video.hardware_rt=true
	Video.reflection_limit=3
	Video.preset("Ultra RT")
	Video.apply_quality(root)
	check(probe.mask==5 and staged.lens.compositor!=null,"RT did not attach to the active camera on refresh")
	Video.values.reflections=0
	Video.apply_quality(root)
	check(probe.mask==1,"RT feature mask did not update")
	b.switch_view(false)
	check(not interior.generating and not Hitches.owner_id and not Video.generation.source and not probe.effect,"Plan kept first-person presentation")
	b.switch_view(true)
	check(owns(interior) and probe.effect!=null,"First-person camera did not regain presentation")
	Video.values.lighting=3
	Video.apply_quality(root)
	check(not probe.effect and not staged.lens.compositor,"Disabling RT left the compositor attached")
	Video.generation.paused=true
	Video.apply_quality(root)
	check(not interior.generating and is_equal_approx(interior.scaling_3d_scale,Video.RATIOS[2]),"Paused generation lost temporal upscaling")
	Video.generation.paused=false
	b.hide()
	b.show()
	check(owns(interior),"Restored home did not regain presentation")
	staged.stow(b.interactions)
	Video.apply_quality(root)
	check(not interior.generating and not Hitches.owner_id and interior.size==Vector2i(2,2),"Retained home kept first-person resources")
	exterior.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	street.show()
	check(owns(exterior),"Returned street did not regain presentation")
	b.free()
	street.free()
	check(not Video.generation.source,"Freed view retained presentation")
	print("World sampling checks completed with ",errors.size()," failures")
	quit(int(not errors.is_empty()))
