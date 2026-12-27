extends CanvasLayer
## Draw the actual service view under an opaque cover. A resource load alone
## cannot initialize the driver's compute kernels or the first generated frame.
const UI=preload("res://scripts/atlas_ui.gd")
const Video=preload("res://scripts/video_settings.gd")
const MIN_DRAWS:=12
const QUIET_DRAWS:=4
const MAX_DRAWS:=60 # Bound the wait if new variants keep appearing.
var caption:Label
var draws:=0
var peak_us:=0
var quiet:=0
var compiled:=0
var samples:Node3D

func display(restaurant:String) -> void:
	layer=100
	var backdrop:=TextureRect.new()
	backdrop.texture=preload("res://assets/ui/title.png")
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade:=ColorRect.new()
	shade.color=Color("061e2de6")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var title:=Control.new()
	title.custom_minimum_size=Vector2(760,200)
	center.add_child(title)
	UI.mark(title,"server",348,0,64)
	for x in [260,430]:UI.block(title,Rect2(x,35,70,2),UI.GOLD)
	UI.text(title,Rect2(0,74,760,62),restaurant,42,UI.PAPER,720,HORIZONTAL_ALIGNMENT_CENTER,true)
	caption=UI.text(title,Rect2(0,144,760,36),"Setting up the room",21,UI.MINT,580,HORIZONTAL_ALIGNMENT_CENTER)

func _input(_event:InputEvent) -> void:
	# Covers keyboard shortcuts and captured mouse input as well as GUI clicks.
	if visible:get_viewport().set_input_as_handled()

static func pipeline_count() -> int:
	return preload("res://scripts/frame_hitches.gd")._pipelines()

# Compile the actual cooking, steam and serving passes behind the loading
# screen. Keep them off the room, mirror and simulation registries.
func prime_kitchen(room) -> void:
	clear_samples()
	if not room.playable or room.residential:return
	for appliance in room.placed.values():
		if not room.grill.capacity(appliance):continue
		samples=Node3D.new()
		samples.name="FirstService"
		room.lens.add_child(samples)
		samples.position.z=-maxf(.65,room.lens.near+.4)
		var index:=0
		for mesh:Mesh in room.grill.first_service():
			var node:=MeshInstance3D.new()
			node.mesh=mesh
			node.layers=room.MirrorBank.MAIN_ONLY
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			samples.add_child(node)
			node.position.x=(index-1)*.26
			index+=1
		break

func clear_samples() -> void:
	if is_instance_valid(samples):samples.free()
	samples=null

func _exit_tree() -> void:
	clear_samples()

func warm(room,walk_in:=false) -> void:
	var view:SubViewport=room.viewport_3d
	var previous_mode:=view.render_target_update_mode
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	room.set_meta("loading_phase","shaders")
	if caption:caption.text="Preparing shaders"
	var start:=Time.get_ticks_usec()
	var previous:=start
	var last_count:=pipeline_count()
	var last_size:=view.size
	var limit:=50000 if Engine.max_fps<=0 else maxi(50000,ceili(2000000./Engine.max_fps))
	var generation:bool=Video.generation_available and view.call("get_frame_generation")
	if not walk_in:prime_kitchen(room)
	# Streamline may do most of its work on draws 6 and 7, well after a
	# seemingly fast first draw. A long frame never counts as extra draws.
	while draws<MAX_DRAWS:
		await RenderingServer.frame_post_draw
		if not is_instance_valid(view) or not view.is_inside_tree() or not is_inside_tree():
			clear_samples()
			return
		draws+=1
		if draws==2:clear_samples()
		var now:=Time.get_ticks_usec()
		var elapsed:=now-previous
		peak_us=maxi(peak_us,elapsed)
		previous=now
		var count:=pipeline_count()
		compiled+=maxi(0,count-last_count)
		var stable:=count==last_count and elapsed<=limit and last_size==view.size
		quiet=quiet+1 if stable else 0
		last_count=count
		last_size=view.size
		if draws==3 and generation:
			if caption:caption.text="Starting frame generation"
			room.set_meta("loading_phase","frame_generation")
		if draws>=MIN_DRAWS and quiet>=QUIET_DRAWS:break
	if is_instance_valid(view):view.render_target_update_mode=previous_mode
	print("Room warmup ",JSON.stringify({"draws":draws,"pipelines":compiled,"elapsed_ms":(previous-start)*.001,
		"peak_ms":peak_us*.001,"quiet":quiet,"generation":generation,"size":str(last_size)}))
	room.set_meta("loading_phase","sync")
	if caption:caption.text="Updating tables"
