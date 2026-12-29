extends RefCounted
## Scene-tree sampling lives here. RT resources and dispatches live exclusively
## on the render thread in rt_pass.gd. Only live shifts and first-person
## homes own a pass, and only when the driver exposes hardware ray queries.
const Video=preload("res://scripts/video_settings.gd")
const Effect=preload("res://scripts/rt_pass.gd")
const Scene=preload("res://scripts/rt_scene.gd")
const HOME:=2
var effect:Effect
var geometry:Scene
var signature:=-1
var seating:=-1
var previous:={}
var previous_doors:={}
var last_blinds:={}
var lamp_stamp:=[]
var lamps:=PackedFloat32Array()
var packed_fixtures:={}
var selection_eye:=Vector3.INF
var last_fill:=-1.
var room_ref:WeakRef
var pending_room:={}
var pending_doors:={}
var pending_people:={}

func stop(view) -> void:
	if not effect:return
	if RenderingServer.frame_pre_draw.is_connected(_submit_scene):
		RenderingServer.frame_pre_draw.disconnect(_submit_scene)
	pending_room={}
	pending_doors={}
	pending_people={}
	view.lens.compositor=null
	effect.unavailable.disconnect(_disable)
	RenderingServer.call_on_render_thread(effect.release)
	effect=null
	geometry=null
	room_ref=null
	signature=-1
	previous={}
	previous_doors={}
	last_blinds={}
	lamp_stamp.clear()
	packed_fixtures.clear()
	lamps.clear()

func _disable(reason:String) -> void:
	if not room_ref:return
	var view=room_ref.get_ref()
	if not is_instance_valid(view) or not view.is_inside_tree():return
	push_warning("Hardware ray tracing unavailable for this session. "+reason)
	Video.disable_hardware_rt()
	Video.apply_quality(view.get_window())

func configure(view) -> void:
	var active:bool=view.camera_active() and (view.residential or not view.reflections.layout.is_empty())
	if not Video.rt_mask() or not active:
		stop(view)
		return
	if not effect:
		geometry=Scene.new()
		room_ref=weakref(view)
		effect=Effect.new()
		effect.unavailable.connect(_disable,CONNECT_DEFERRED)
		var compositor:=Compositor.new()
		compositor.compositor_effects=[effect]
		view.lens.compositor=compositor
	lamp_stamp.clear()
	update(view,1.)

static func _pack(light:Light3D) -> PackedFloat32Array:
	var p:=light.global_position
	var rgb:=light.light_color.srgb_to_linear()*light.light_energy
	if light is SpotLight3D:
		var axis:=light.global_basis.z.normalized()
		return PackedFloat32Array([p.x,p.y,p.z,light.spot_range,rgb.r,rgb.g,rgb.b,
			cos(deg_to_rad(light.spot_angle)),axis.x,axis.y,axis.z,light.spot_attenuation*.5])
	if light is OmniLight3D:
		return PackedFloat32Array([p.x,p.y,p.z,light.omni_range,rgb.r,rgb.g,rgb.b,
			-1.,0.,0.,0.,light.omni_attenuation*.5])
	return PackedFloat32Array()

func collect_lights(view) -> bool:
	var eye:Vector3=view.lens.global_position
	var stamp:=[Video.rt_mask(),view.map_hash,view.mirrors.active,view.house_gain,
		not view.overhead.is_empty() and view.overhead[0].visible,
		view.weather.sun,view.weather.sunlight,view.weather.daylight,view.weather.cloud,view.weather.rain]
	var count:int=view.ray_lights.size() if view.residential else view.overhead.size()+view.weather.windows.size()
	if view.residential:stamp.append(view.light_revision)
	elif view.commercial:stamp.append(view.room.global_transform)
	var crowded:=count>Effect.MAX_LIGHTS
	var moved:=false
	if crowded:
		# Reorder a crowded light list after actual travel. Swaying across
		# an integer coordinate must not sort every lamp each frame.
		moved=selection_eye.distance_squared_to(eye)>=1.
		if moved:selection_eye=eye
		stamp.append(count)
		stamp.append(view.room.global_transform)
		stamp.append(view.weather._stamp)
	var dirty:=lamp_stamp!=stamp
	if dirty:
		lamp_stamp=stamp
		packed_fixtures.clear()
	elif not moved:return false
	# Include spill from exterior bays even when the restaurant is dimmed.
	# Filter first, so dark fixtures cannot crowd out lit ones at the cap.
	var nearby:Array=view.ray_lights if view.residential else view.overhead+view.weather.windows
	if crowded:
		nearby=nearby.filter(func(light):return light.visible and light.light_energy>0.)
	if nearby.size()>Effect.MAX_LIGHTS:
		# Keep the original permutation on ties. Sample each distance
		# once instead of querying scene transforms for every comparison.
		var distances:=PackedFloat64Array()
		var order:=range(nearby.size())
		for light:Light3D in nearby:distances.append(eye.distance_squared_to(light.global_position))
		order.sort_custom(func(a:int,b:int):return distances[a]<distances[b])
		var selected:=[]
		for i in Effect.MAX_LIGHTS:selected.append(nearby[order[i]])
		nearby=selected
	var next:=PackedFloat32Array()
	for light:Light3D in nearby:
		if not light.visible or light.light_energy<=0.:continue
		if crowded:
			# Keep only exact packets. A prop can move independently of the
			# shell, even while the circuit and weather stamps stay stable.
			var shape:=[light.global_transform,light.light_color,light.light_energy]
			if light is SpotLight3D:
				shape.append(Vector3(light.spot_range,light.spot_angle,light.spot_attenuation))
			elif light is OmniLight3D:
				shape.append(Vector2(light.omni_range,light.omni_attenuation))
			var packet:Array=packed_fixtures.get(light,[])
			if not packet or packet[0]!=shape:
				packet=[shape,_pack(light)]
				packed_fixtures[light]=packet
			next.append_array(packet[1])
		else:next.append_array(_pack(light))
	if not dirty and next==lamps:return false
	lamps=next
	return true

func update(view,_delta:float) -> void:
	if not effect:return
	var fill:float=view.lens.environment.ambient_light_energy
	if collect_lights(view):
		last_fill=fill
		var features:=Video.rt_mask()|(HOME if view.residential else 0)
		var bounds:=Vector3(view.map_size.x,view.WALL_HEIGHT,view.map_size.y)
		if view.commercial:bounds.y+=view.commercial.upper.size()*view.commercial.RISE
		RenderingServer.call_on_render_thread(effect.update_lights.bind(features,fill,lamps,view.mirrors.active,
			view.weather.sun,view.weather.sunlight,bounds))
	elif last_fill!=fill:
		last_fill=fill
		RenderingServer.call_on_render_thread(effect.update_fill.bind(fill))
	# Sample after this frame's animation, on the same clock as the camera.
	# Stationary scenes still skip the GPU acceleration structure build.
	var room:={}
	var layout:int=view.ray_layout if view.residential else view.map_hash
	if view.commercial:layout=hash([layout,view.room.global_transform])
	if signature!=layout:
		signature=layout
		seating=view.diners.positions_key
		room=geometry.build(view)
		# A newly purchased yard can have no room geometry yet. Submitting
		# an empty static BLAS would disable hardware RT for the session.
		if room.colors.is_empty():
			stop(view)
			return
	elif seating!=view.diners.positions_key:
		seating=view.diners.positions_key
		room=geometry.reposition()
	# Only reflected rays include people. A lighting-only home has no
	# per-frame dynamic geometry to sample or upload.
	var doors:={}
	if view.residential:
		if last_blinds!=view.lowered:
			last_blinds=view.lowered.duplicate()
			doors=geometry.blinds(last_blinds)
	else:
		doors=geometry.doors(view)
		if previous_doors==doors:doors={}
		else:previous_doors=doors
	var persons:={} if view.residential and (Video.rt_mask()&4)==0 else geometry.actors(view)
	if previous==persons:persons={}
	else:previous=persons
	if not room and not doors and not persons:return
	# Showing a floor and replacing its layout can both happen before the
	# next draw. Never queue a second build that can replace buffers the
	# first build still references. Each packet is a complete replacement
	# for its group. A packet with zero triangles explicitly clears it.
	if room:pending_room=room
	if doors:pending_doors=doors
	if persons:pending_people=persons
	if not RenderingServer.frame_pre_draw.is_connected(_submit_scene):
		RenderingServer.frame_pre_draw.connect(_submit_scene,CONNECT_ONE_SHOT)

func _submit_scene() -> void:
	RenderingServer.call_on_render_thread(effect.update_scene.bind(pending_room,pending_doors,pending_people))
	pending_room={}
	pending_doors={}
	pending_people={}
