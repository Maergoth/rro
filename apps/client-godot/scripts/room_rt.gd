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
var selection_eye:=Vector3.INF
var last_fill:=-1.
var room_ref:WeakRef

func stop(view) -> void:
	if not effect:return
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
	lamps.clear()

func _disable(reason:String) -> void:
	if not room_ref:return
	var view=room_ref.get_ref()
	if not is_instance_valid(view) or not view.is_inside_tree():return
	push_warning("Hardware ray tracing unavailable for this session. "+reason)
	Video.disable_hardware_rt()
	Video.apply_quality(view.get_window())

func configure(view) -> void:
	var active:bool=view.eye_view if view.residential else not view.reflections.layout.is_empty()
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

func collect_lights(view) -> bool:
	var eye:Vector3=view.lens.global_position
	var stamp:=[Video.rt_mask(),view.map_hash,view.mirrors.active,view.house_gain,
		not view.overhead.is_empty() and view.overhead[0].visible,
		view.weather.sun,view.weather.sunlight,view.weather.daylight,view.weather.cloud,view.weather.rain]
	var count:int=view.ray_lights.size() if view.residential else view.overhead.size()+view.weather.windows.size()
	if view.residential:stamp.append(view.light_revision)
	if count>Effect.MAX_LIGHTS:
		# Reorder a crowded light list after actual travel. Swaying across
		# an integer coordinate must not sort every lamp each frame.
		if selection_eye.distance_squared_to(eye)>=1.:selection_eye=eye
		stamp.append(selection_eye)
	if lamp_stamp==stamp:return false
	lamp_stamp=stamp
	# Include spill from exterior bays even when the restaurant is dimmed.
	# Filter first, so dark fixtures cannot crowd out lit ones at the cap.
	var nearby:Array=view.ray_lights if view.residential else view.overhead+view.weather.windows
	if nearby.size()>Effect.MAX_LIGHTS:
		nearby=nearby.filter(func(light):return light.visible and light.light_energy>0.)
	if nearby.size()>Effect.MAX_LIGHTS:
		nearby.sort_custom(func(a,b):return eye.distance_squared_to(a.global_position)<eye.distance_squared_to(b.global_position))
		nearby.resize(Effect.MAX_LIGHTS)
	lamps=PackedFloat32Array()
	for light:Light3D in nearby:
		if not light.visible or light.light_energy<=0.:continue
		var p:=light.global_position
		var rgb:=light.light_color.srgb_to_linear()*light.light_energy
		if light is SpotLight3D:
			var axis:=light.global_basis.z.normalized()
			lamps.append_array(PackedFloat32Array([p.x,p.y,p.z,light.spot_range,rgb.r,rgb.g,rgb.b,
				cos(deg_to_rad(light.spot_angle)),axis.x,axis.y,axis.z,light.spot_attenuation*.5]))
		elif light is OmniLight3D:
			lamps.append_array(PackedFloat32Array([p.x,p.y,p.z,light.omni_range,rgb.r,rgb.g,rgb.b,
				-1.,0.,0.,0.,light.omni_attenuation*.5]))
	return true

func update(view,_delta:float) -> void:
	if not effect:return
	var fill:float=view.lens.environment.ambient_light_energy
	if collect_lights(view):
		last_fill=fill
		var features:=Video.rt_mask()|(HOME if view.residential else 0)
		var bounds:=Vector3(view.map_size.x,view.WALL_HEIGHT,view.map_size.y)
		RenderingServer.call_on_render_thread(effect.update_lights.bind(features,fill,lamps,view.mirrors.active,
			view.weather.sun,view.weather.sunlight,bounds))
	elif last_fill!=fill:
		last_fill=fill
		RenderingServer.call_on_render_thread(effect.update_fill.bind(fill))
	# Sample after this frame's animation, on the same clock as the camera.
	# Stationary scenes still skip the GPU acceleration structure build.
	var room:={}
	var layout:int=view.ray_layout if view.residential else view.map_hash
	if signature!=layout:
		signature=layout
		seating=view.diners.positions_key
		room=geometry.build(view)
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
	RenderingServer.call_on_render_thread(effect.update_scene.bind(room,doors,persons))
