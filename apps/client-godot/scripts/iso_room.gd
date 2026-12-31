extends "res://scripts/world_surface.gd"
## Shared orthographic restaurant. In a live shift the snapshot owns every position.
signal camera_changed
signal eye_changed(first:bool)
signal guest_parking_changed(spaces:Array)
const Hitches:=preload("res://scripts/frame_hitches.gd")
# Floor only. The creator's 150% heads, outfits and bone attachments stay
# in their native proportions. Walkers of every kind share one stride scale.
const ACTOR_SCALE:float=preload("res://scripts/world_scale.gd").ACTOR
const DoorCuts=preload("res://scripts/home_door.gd")
var doorway_fit:=1.
var wall_cuts:={}
const RoomPlan=preload("res://scripts/room_plan.gd")
const OPENINGS:Array=RoomPlan.OPENINGS
var incoming:RoomPlan
const WALL_HEIGHT:=2.65
const MODEL_ROOT := "res://runtime3d/data/"
const LIBRARY := "res://runtime3d/library.gd"
const OutfitGear=preload("res://runtime3d/outfit_gear.gd")
const BusTub=preload("res://scripts/bus_tub.gd")
const Facilities=preload("res://scripts/restroom.gd")
var washroom:=Facilities.new()
const MirrorBank=preload("res://scripts/vanity_mirrors.gd")
var mirrors:=MirrorBank.new()
var reflections:=preload("res://scripts/room_reflections.gd").new()
var hardware:=preload("res://scripts/room_rt.gd").new()
var breaks:=preload("res://scripts/break_areas.gd").new()
var grill:=preload("res://scripts/world_grill.gd").new()
const GuestView=preload("res://scripts/guest_view.gd")
const Walk=preload("res://scripts/movement.gd")
const Turn=preload("res://scripts/character_turn.gd")
var library
var finishes:=preload("res://scripts/finishes.gd").new()
var renderer
var wardrobe
var gear
var appearance
# A room is moved as a unit between the local editor, the block and upper
# storeys. Update its finishes on that move, without per-frame polling.
class RoomFrame extends Node3D:
	var relief

	func _notification(what:int) -> void:
		if what==NOTIFICATION_TRANSFORM_CHANGED and relief and is_inside_tree():
			relief.align_room(global_transform)

var room := RoomFrame.new()
var dressing := Node3D.new()
var lens := Camera3D.new()
var plan_in_street:=false
var viewport_3d := SubViewport.new()
var ids: Dictionary = {}
var street_catalog:Dictionary={}
var walls: Array = []
var wall_occluder:OccluderInstance3D
var passages: Array = []
var cutaway:=StandardMaterial3D.new()
var lot:=Node3D.new()
var scenery:=preload("res://scripts/scenery.gd").new()
var street_sight:=preload("res://scripts/street_sight.gd").new()
var zoom_limit:=1.65
var zoom_min:=.24
var playable:=false
var residential:=false
var equipment:=preload("res://scripts/floor_equipment.gd").new()
var parked:={}
var mounts:={}
var supply_index:={}
var site_width:=0.
var site_depth:=0.
var street:=0.
var outside:={}
var obstacles:={}
var supply_goods:={}
var frontage_hash:=-1
var placed: Dictionary = {}
var actors: Dictionary = {}
var guest_view
var diners:=preload("res://scripts/live_diners.gd").new()
var arrivals:=preload("res://scripts/service_arrivals.gd").new()
var lobby:=preload("res://scripts/host_door.gd").new()
var chatter:=preload("res://scripts/table_chatter.gd").new()
var foley:=preload("res://scripts/room_foley.gd").new()
var interiors:=preload("res://scripts/room_interiors.gd").new()
var coworkers:=preload("res://scripts/live_coworkers.gd").new()
var alerts: Dictionary = {}
var events:=preload("res://scripts/floor_events.gd").new()
var serving_trays:=preload("res://scripts/carried_tray.gd").new()
var map_hash: int = -1
var staged_cells:Array=[]
const Commercial=preload("res://scripts/commercial_structure.gd")
var commercial:Commercial
var street_room:=false
var street_canopy:Node3D
var prepared_room:Dictionary={}
const RoomImports=preload("res://scripts/room_imports.gd")
var imports:RoomImports
var angle := PI*.25
var zoom := 1.0
var pan := Vector3.ZERO
var focus := Vector3.ZERO
var map_size := Vector2.ZERO
var elapsed := 0.0
var is_panning := false
var sunlight: DirectionalLight3D
var weather:=preload("res://scripts/room_weather.gd").new()
var overhead: Array[SpotLight3D] = []
var house_lights: Array[SpotLight3D] = []
var house_gain:=1.
var shadow_candidates: Array[SpotLight3D] = []
var shadow_owner: SpotLight3D
const Raster=preload("res://scripts/fixture_shadow_maps.gd")
var fixture_shadows:=preload("res://scripts/restaurant_shadows.gd").new()
var fixed_shadows:=preload("res://scripts/fixture_shadow_cache.gd").new()
var light_level:=2
var fixture_fill:Array

func preview_dimmer(level:float) -> void:
	# A drag updates the slider and light energy only. Shadow maps and
	# fixture selection stay untouched until the room itself changes.
	var step:=mini(1,floori(level))
	var fraction:=level-step
	# The dining circuit drives its pendants and shades. Only a small part
	# of their bounce reaches the whole room, including the work surfaces.
	var intensity:=[.54,.76,1.]
	lens.environment.ambient_light_energy=lerpf(fixture_fill[step],fixture_fill[step+1],fraction)
	house_gain=lerpf(intensity[step],intensity[step+1],fraction)
	for light in house_lights:light.light_energy=float(light.get_meta("base_energy"))*house_gain
	if fixed_shadows.entries:fixed_shadows.refresh()
	if playable:interiors.dim_bulbs(house_gain)
	if is_instance_valid(interiors.dimmer):interiors.dimmer.position.y=-.073+.053*level
var eye_view:=false

func _update_eye_fixtures() -> void:
	if commercial:commercial.high.visible=eye_view or street_room
	viewport_3d.use_occlusion_culling=eye_view and is_instance_valid(wall_occluder)
	if is_instance_valid(interiors.high):interiors.high.visible=eye_view
	for span in walls:
		var wall:Node3D=span[0]
		if eye_view:wall.visible=true
		if wall.has_meta("cut_height"):
			wall.scale.y=float(wall.get_meta("cut_height"))*(wall_top()/.98 if eye_view else 1.)

func eye_level(on:bool) -> void:
	if eye_view==on:return
	eye_view=on
	eye_changed.emit(on)
	_update_eye_fixtures()
	scenery.preview_activity(not on)
	if on:
		# The skyline may have been hidden for the last overhead angle.
		scenery.view(Vector3.BACK)
	elif playable:_show_frontage(true)
	_configure_fixtures()

func _show_frontage(on:bool) -> void:
	if scenery.visible!=on:scenery.visible=on
	if lot.visible!=on:lot.visible=on
	# Rain belongs to the room, so it survives a change to the parked
	# vehicles. The daylight fixtures must stay active with the street hidden.
	if is_instance_valid(weather._shower):weather._shower.visible=on and weather.rain>.005

func _check_frontage(delta:=1.) -> void:
	if not is_visible_in_tree() or not eye_view:return
	var started:=Time.get_ticks_usec()
	if shadow_owner:fixture_shadows.update(self,lens,delta)
	if not playable:return
	Hitches.record(&"room_lighting",started)
	# Allow the real exterior materials to warm under the loading screen.
	var show_all:=has_meta("loading_phase") or lens.projection!=Camera3D.PROJECTION_PERSPECTIVE
	_show_frontage(commercial!=null or show_all or street_sight.can_see(lens,map_size,WALL_HEIGHT))

static func available() -> bool:
	return FileAccess.file_exists(MODEL_ROOT+"catalog.json") and ResourceLoader.exists(LIBRARY) and ResourceLoader.exists("res://runtime3d/wardrobe.gd") and FileAccess.file_exists(MODEL_ROOT+"wear-person.bin")

func player_camera() -> bool:
	return playable

func configure_sampling() -> void:
	if not plan_in_street or eye_view:
		super.configure_sampling()
		return
	# The plan needs an alpha channel to show the street through empty
	# pixels. Temporal upscalers resolve an opaque player view.
	surface.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
	surface.scaling_3d_scale=1.
	surface.msaa_3d=Video.antialiasing()

func _camera_visibility() -> void:
	super._camera_visibility()
	if not library:return
	if camera_active():
		Hitches.watch(self)
		hardware.configure(self)
	else:
		Hitches.stop(self)
		hardware.stop(self)

func _ready() -> void:
	var before:=Time.get_ticks_usec()
	chatter.turn.connect(diners.converse)
	cutaway.vertex_color_use_as_albedo=true
	cutaway.albedo_color=Color(1,1,1,.18)
	cutaway.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	if residential or street_room:viewport_3d.world_3d=World3D.new()
	else:viewport_3d.own_world_3d=true
	viewport_3d.audio_listener_enable_3d=true
	mount(viewport_3d)
	viewport_3d.add_child(room)
	room.add_child(dressing)
	room.add_child(lot)
	room.add_child(scenery)
	room.add_child(lens)
	lens.add_child(preload("res://scripts/car_plate.gd").new())
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.near=.05
	lens.far=140
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#102e2b")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#f6f9ff")
	env.ambient_light_energy=.54
	lens.environment=env
	weather.setup(env)
	# Only the roofless site editor has a directional key. OpenGL ignores
	# its light cull mask, so never rely on a mask or a shadow for the roof.
	sunlight=DirectionalLight3D.new()
	sunlight.light_energy=.33
	sunlight.light_color=Color("#ffefdc")
	sunlight.directional_shadow_max_distance=76
	sunlight.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	room.add_child(sunlight)
	add_to_group("room_lights")
	refresh_lighting()
	if street_room:before=Hitches.record(&"venue_world",before)
	library=load(LIBRARY).new(MODEL_ROOT,street_catalog)
	library.resource_time=Hitches.record
	room.relief=library.relief
	room.set_notify_transform(true)
	room.relief.align_room(room.global_transform)
	wardrobe=load("res://runtime3d/wardrobe.gd")
	appearance=load("res://runtime3d/appearance.gd")
	gear=OutfitGear.new(library)
	renderer=load("res://runtime3d/look_render.gd").new()
	room.add_child(renderer)
	if street_room:before=Hitches.record(&"venue_library",before)
	renderer.shaders(playable or residential,residential)
	if playable and not residential:diners.outfits.prefetch(true)
	if street_room:before=Hitches.record(&"venue_programs",before)
	renderer.strokes.set_shader_parameter("enabled",true)
	# Never project the main lens's screen effects into a secondary view.
	for node in renderer.get_children():
		if node is MeshInstance3D and node.material_override==renderer.strokes:node.layers=MirrorBank.MAIN_ONLY
	lens.cull_mask&=~MirrorBank.REFLECTION_ONLY
	_register_models()
	resized.connect(refresh_camera)
	if street_room:Hitches.record(&"venue_registry",before)

func _register_models() -> void:
	# The library has its own index and private POS bounds. Never
	# transfer room meshes, paint or light uniforms in this registry.
	if street_room and street_catalog:
		ids=street_catalog.ids.duplicate()
		finishes._aliases=street_catalog.aliases.duplicate()
		return
	var terminals:Array[Dictionary]=[]
	for m in library.data.models:
		if m.key==m.code:ids[m.id]=m.key
		if m.id=="pos-terminal":terminals.append(m)
	dining_art.register(ids,library.index)
	bar_seating.register(ids,library.index)
	parlor_art.register(ids,library.index)
	finishes.register(ids,library.index)
	for sku in CLEANING_GEAR:
		ids[sku]=sku
		library.index[sku]={"id":sku,"footprint":[1,1],"max":[.23,.23,1.32],"min":[-.23,-.23,0.],"seats":[]}
	ids["bain-marie"]="bain-marie"
	library.index["bain-marie"]={"id":"bain-marie","footprint":[3,1],"max":[.75,.25,.94],"min":[-.75,-.25,0.],"seats":[]}
	ids["bar-well"]="bar-well"
	for key in ["bar-well","bar-well-alt"]:
		library.index[key]={"id":"bar-well","footprint":[4,2],"max":[1.,.5,1.29],"min":[-1.,-.5,0.],"seats":[]}
	if street_room:
		street_catalog={"ids":ids.duplicate(),"models":library.index.duplicate(),"aliases":finishes._aliases.duplicate(),"terminals":terminals}
		for entry:Dictionary in terminals:street_catalog.models.erase(entry.key)
		for entries in street_catalog.values():entries.make_read_only()
		street_catalog.make_read_only()

func refresh_lighting() -> void:
	if library:
		library.refresh_surfaces()
		finishes.refresh(library)
		parlor_art.refresh_surfaces(library.relief)
		interiors.refresh_surfaces(library.relief)
		if commercial:commercial.refresh(library.relief)
		if washroom.cabinet:washroom.cabinet.refresh_surfaces(library.relief)
	Video.configure_reflections(lens.environment)
	if playable and library:
		reflections.enable(self,lens.environment.ssr_enabled and Video.values.get("reflections",0)==2)
	var quality := int(Video.values.get("shadows",2))
	sunlight.shadow_enabled = quality > 0
	sunlight.shadow_bias = .045
	sunlight.shadow_normal_bias = .6
	_configure_fixtures()
	if playable and library:hardware.configure(self)

func _configure_fixtures() -> void:
	var mode:=int(Video.values.get("lighting",2))
	var local_lights:=mode>0 and not overhead.is_empty()
	var building:=not playable and not eye_view
	sunlight.visible=building
	# Ultra contact rays point up to the fixtures in the live restaurant.
	sunlight.rotation_degrees=Vector3(-54,-28,0) if building else Vector3(-90,0,0)
	lens.environment.background_mode=Environment.BG_SKY if eye_view and lens.environment.sky else Environment.BG_COLOR
	if building:
		fixture_fill=[.30,.37,.43]
		lens.environment.ambient_light_color=Color("f6f9ff")
	elif playable and not residential:
		# One shared floor for all sightlines. The kitchen's stronger lamps
		# stay on a separate circuit. Compensate when Performance omits them.
		fixture_fill=[.25,.28,.32] if local_lights else [.48,.54,.60]
		lens.environment.ambient_light_color=weather.indoor_bounce()
	else:
		fixture_fill=[.03,.072,.16] if local_lights else [.13,.22,.32]
		lens.environment.ambient_light_color=weather.bounce
	preview_dimmer(light_level)
	for light in overhead:
		light.visible=mode>0
	# Homes select from switched lights after applying the blinds and circuits.
	if residential:return
	var cast_local:bool=mode>0 and Video.values.get("shadows",2)==3
	var multiple:=eye_view and overhead.size()+weather.windows.size()>1
	Raster.configure(viewport_3d,(Raster.SIZE if multiple else 1024) if cast_local else 0)
	# The cutaway keeps its stable anchor. In first person the same raster
	# budget applies with and without a hardware bounce-light pass.
	if not cast_local or not eye_view:
		fixture_shadows.clear()
		fixed_shadows.clear()
	var center:=map_size*.5
	var distance:=INF
	var best:SpotLight3D
	if cast_local:
		for light in shadow_candidates:
			var score:=Vector2(light.position.x,light.position.z).distance_squared_to(center)
			if score<distance:
				distance=score
				best=light
	if best==shadow_owner:return
	if is_instance_valid(shadow_owner):shadow_owner.shadow_enabled=false
	shadow_owner=best
	if best:best.shadow_enabled=true
	if eye_view and best and not prepared_room:fixed_shadows.ensure(self)

# Directional shades need only the cone below them. A shadowed omni light
# would draw the ceiling and the whole room around every bulb as well.
func _downlight(at:Vector3,tint:Color,energy:float,reach:float,angle_deg:float,wall:=false) -> void:
	var light:=SpotLight3D.new()
	light.rotation_degrees.x=-90.
	light.position=at
	light.spot_range=reach
	light.spot_angle=angle_deg
	light.spot_angle_attenuation=1.25
	light.spot_attenuation=1.15
	light.light_energy=energy
	light.light_color=tint
	# Keep the dining dimmer independent of prep lighting. Blend the
	# colour of the fixed lamps at the pass once, never as the eye moves.
	var zone:=interiors.space_at(at)
	if zone=="bar":
		light.light_color=tint.lerp(Color("fff3da"),.36)
		light.spot_angle=maxf(angle_deg,43.)
	elif zone=="dining" and not wall and interiors.near_kitchen(at):
		light.light_color=tint.lerp(Color("fff7ea"),.47)
	light.light_specular=.62 if zone=="bar" else .38
	light.shadow_bias=.025
	light.shadow_normal_bias=.4
	light.set_meta("base_energy",energy)
	room.add_child(light)
	overhead.append(light)
	if not interiors.in_kitchen(at):house_lights.append(light)
	if not wall:shadow_candidates.append(light)

func place_lights(layout: Dictionary) -> void:
	fixture_shadows.clear()
	shadow_owner=null
	shadow_candidates.clear()
	for lamp in overhead:lamp.free()
	overhead.clear()
	house_lights.clear()
	if commercial:
		for bulb in commercial.upper_pendants:_downlight(bulb,Color("ffdc9b"),2.15,2.54,36.)
		for point in commercial.recessed:
			if interiors.in_kitchen(point):_downlight(point,Color("fffaf1"),3.05,4.25,62.)
			else:_downlight(point,Color("fff2e3"),1.9,3.38,43.)
	for obj in layout.objects:
		if placed.has(obj.id) and placed[obj.id].has_meta("hanger"):
			var fixture:Node3D=placed[obj.id]
			var model:Dictionary=library.index[fixture.get_meta("model_key")]
			var bottom:float=model.min[2]
			_downlight(fixture.position+Vector3.UP*(bottom-.025),Color("ffdc9b"),2.15,2.54,36.)
	# Tight pools keep neighboring cones from exhausting the compatibility
	# renderer's per-mesh light limit and dropping the table's own lamp.
	if playable:
		for point in interiors.pendants:
			_downlight(point,Color("ffdbab"),2.4,2.54,36.)
		for point in interiors.diffusers:
			# At counter height the old 43° pools missed corners on a 3 m grid.
			if interiors.in_kitchen(point):_downlight(point,Color("fffaf1"),3.05,4.25,62.)
			else:_downlight(point,Color("fff2e3"),1.9,3.38,43.)
		for point in interiors.hood_lights:
			if interiors.in_kitchen(point):_downlight(point,Color("fff7e8"),1.12,2.25,53.)
			else:_downlight(point,Color("fff1cf"),.66,2.,45.)
		for point in interiors.sconces:
			_downlight(point,Color("ffb467"),1.26,1.88,58.,true)
		for point in mirrors.lamps:
			_downlight(point,Color("ffe4c3"),.61,1.47,57.,true)
	refresh_lighting()

func place(parent: Node3D, key: String, point: Vector3, yaw:=0.0) -> Node3D:
	var model: Node3D=finishes.instantiate(library,key)
	parent.add_child(model)
	model.position=point
	model.rotation.y=yaw
	return model

const CLEANING_GEAR:={"mop-bucket":"wringer-bucket-01","broom":"push-broom-01","vacuum":"upright-vacuum-01"}
var worktops:=preload("res://scripts/worktop_base.gd").new()
var warmer:=preload("res://scripts/hot_hold.gd").new()
var bar_art:=preload("res://scripts/bar_well.gd").new()
var ice_machine:=preload("res://scripts/ice_machine.gd").new()
var dining_art:=preload("res://scripts/dining_tables.gd").new()
var parlor_art:=preload("res://scripts/parlor_art.gd").new()
var bar_seating:=preload("res://scripts/bar_seating.gd").new()

func place_furniture(parent:Node3D,id:String,point:Vector3,entry:Dictionary) -> Node3D:
	var key:String=ids[id]+("-alt" if entry.get("variant")=="alternate" else "")
	var model:Node3D
	if id in CLEANING_GEAR:
		load_supplies()
		model=Node3D.new()
		parent.add_child(model)
		model.position=point
		mounted_art(model,CLEANING_GEAR[id],Vector3.ZERO)
		if id=="mop-bucket":
			var mop:=mounted_art(model,"string-mop-01",Vector3(-.08,.13,0))
			mop.name="StringMop"
			mop.rotation.z=.13
		model.scale=Vector3.ONE*(1.+.018*(float(entry.get("rank",1))-1.))
	elif id in parlor_art.SIZES:
		model=parlor_art.place(parent,point,id,library.relief)
	elif id=="bar-well":
		model=bar_art.place(parent,point,int(entry.get("rank",1)))
	elif library.index[key].get("counter",false):
		model=bar_seating.place(parent,point,library.index[key])
	elif library.index[key].has("top_radius"):
		model=dining_art.place(parent,point,library,library.index[key])
	elif id=="bain-marie":
		var counter:=MeshInstance3D.new()
		counter.mesh=warmer.counter()
		parent.add_child(counter)
		counter.position=point
		model=counter
	elif id=="pos-terminal":
		var kiosk:=interiors.service_terminal(parent,point,0.,entry.get("variant")=="alternate")
		library.index[key].max[2]=kiosk.get_aabb().end.y
		model=kiosk
	else:
		model=place(parent,key,point)
		if id in ["pendants","pendant-light"] or id.ends_with("-acoustic-light"):
			# Mount the entire fixture, including acoustic variants, on the
			# same ceiling in the editor, the walkthrough and the live room.
			var art:Dictionary=library.index[key]
			var offset:=WALL_HEIGHT-float(art.max[2])
			model.set_meta("hanger",offset)
			model.set_meta("hanging_bottom",float(art.min[2]))
			model.position.y+=offset
		elif not residential:worktops.mount(model,library.index[key])
	if id in ["banquette","precision-dining-booth"]:
		# Fit the occupied set between the .73 m stops, leaving 6 cm for
		# the lens. The banquette has a bench behind and loose chairs in
		# front. Their parked slide is in cells. The art bounds are metres.
		var art:Dictionary=library.index[key]
		var chair_slide:=0.
		for seat in art.seats:chair_slide=maxf(chair_slide,seat.park*.5)
		var front:float=-art.min[1]+chair_slide
		var rear:float=art.max[1]
		model.scale.z*=minf(1.,1.34/(front+rear))
		model.set_meta("seat_offset",(rear-front)*.5)
	if id not in CLEANING_GEAR and entry.get("rank",1)>1:
		var base:Array=library.index[key].footprint
		model.scale*=Vector3(float(entry.get("width",base[0]))/base[0],1.,float(entry.get("height",base[1]))/base[1])
	if id in ["bar-well","bain-marie"] or id in bar_seating.SIZES:library.finish_counter((model as MeshInstance3D).mesh)
	model.set_meta("model_key",key)
	return model

# The same transform carries the seats, menus and service props. Use it
# for the editor ghost too, including when a placed model is rotated.
static func center_furniture(model:Node3D,center:Vector3) -> void:
	var lift:=float(model.get_meta("hanger",model.get_meta("base_height",0.)))
	model.position=center+model.basis.z*float(model.get_meta("seat_offset",0.))+Vector3.UP*lift

func place_walls(edges: Array,restroom:Dictionary={},panels=null,preview:Node3D=null,cover:Dictionary={},deferred:Dictionary={}) -> void:
	var job:Dictionary=deferred.get("walls",{})
	if not job:
		job=RoomPlan.wall_plan(edges,restroom,ids,Vector2i((map_size*2.).round()),doorway_fit,commercial!=null,cover)
	var spans:Dictionary=job.spans
	var cuts:Dictionary=job.cuts
	if not preview:
		wall_cuts=cuts
		library.relief.place_walls(map_size,spans)
		weather.place_windows(self,spans)
		street_sight.build(self,spans)
	elif commercial:weather.place_windows(self,spans,preview.position.y)
	if playable and panels and not preview and map_size.x*map_size.y>=300.:
		wall_occluder=panels.occluder(self,spans)
	# Keep all neighbours available for exact cuts, even when the next
	# frame starts partway through a contiguous run of doors.
	if deferred:deferred.walls=job
	else:_wall_slice(job,panels,preview,0)

func wall_top(_preview:Node3D=null) -> float:
	return WALL_HEIGHT

func _wall_slice(job:Dictionary,panels,preview:Node3D,until:int) -> bool:
	var top:=wall_top(preview)
	var spans:Dictionary=job.spans
	var cuts:Dictionary=job.cuts
	var first_panel:int=job.cursor
	# An isolated door needs space on both sides of its centre for shoulders.
	# Recess neighbouring panels by exactly what the frame takes. Merge
	# consecutive passage cells so there is never a post in the walking path.
	while job.cursor<job.keys.size():
		if job.cursor>first_panel and until and Time.get_ticks_usec()>=until:return false
		var at:Vector2i=job.keys[job.cursor]
		job.cursor+=1
		var span: Dictionary=spans[at]
		var step: Vector2i=span.axis
		if span.open and spans.get(at-step,{}).get("open",false):continue
		var end:=at
		while span.open and spans.get(end+step,{}).get("open",false):end+=step
		var first:=DoorCuts.edge_offset(cuts,at,-step)
		var last:=DoorCuts.edge_offset(cuts,end,step)
		var middle:=Vector2(at+end)*.125+Vector2(step)*.25*(last-first)
		var normal: Vector3=span.normal
		var inner:=middle.x>.01 and middle.x<map_size.x-.01 and middle.y>.01 and middle.y<map_size.y-.01
		if commercial:inner=not span.exterior
		var width:=.5+Vector2(end-at).length()*.25+first+last
		var point:=Vector3(middle.x,0,middle.y)
		var yaw:=atan2(-normal.x,-normal.z)
		var exterior:=commercial!=null and street_room and not inner
		var wall:Node3D
		if preview:
			if panels and span.solid and width==.5:wall=panels.panel(preview,span.key,point,yaw,exterior)
			else:wall=place(preview,span.key,point,yaw)
			if exterior:commercial.facade.append(wall)
			wall.scale=Vector3(width/.5,top/float(library.index[span.key].max[2]),1.)
			if commercial:commercial.upper.back().spans.append([wall,normal])
			continue
		if panels and span.solid and width==.5:
			wall=panels.panel(dressing,span.key,point,yaw,exterior)
		else:wall=place(dressing,span.key,point,yaw)
		if exterior:commercial.facade.append(wall)
		# Only cut down opaque dividers. The actual service lintel has to
		# clear hair, and kitchen staff must remain visible across the wall.
		var height:=.98 if inner and not span.open else top
		wall.scale=Vector3(width/.5,height/float(library.index[span.key].max[2]),1.)
		if height<top:wall.set_meta("cut_height",wall.scale.y)
		walls.append([wall,normal,inner])
		if inner and span.open:
			passages.append({"at":wall.position,"normal":normal,"across":wall.basis.x.normalized(),
				"half":width*.5,"meshes":wall.find_children("*","MeshInstance3D",true,false),"faded":false})
	return true

# A full-height header can hide a cook several steps behind the pass. Only
# fade a frame when the ray from a crew member's head intersects it.
func _see_through() -> void:
	if passages.is_empty():return
	var team: Array=actors.values()+coworkers.crew.values()
	var back:=lens.basis.z
	for frame in passages:
		var dot: float=frame.normal.dot(back)
		var blocked:=false
		if absf(dot)>.01 and not eye_view:
			for worker in team:
				var delta: Vector3=worker.actor.to_global(Vector3.UP*1.7)-frame.at
				var depth: float=-delta.dot(frame.normal)/dot
				if depth<=0.:continue
				var strike:=delta+back*depth
				var x:=absf(strike.dot(frame.across))
				if x<frame.half+.08 and strike.y<WALL_HEIGHT+.12 and (strike.y>2.04 or x>frame.half*.71-.08):
					blocked=true
					break
		if blocked==frame.faded:continue
		for mesh in frame.meshes:mesh.material_override=cutaway if blocked else null
		frame.faded=blocked

func _edge_offset(_spans: Dictionary,at: Vector2i,step: Vector2i) -> float:
	return DoorCuts.edge_offset(wall_cuts,at,step)

func floor_base() -> Mesh:
	var box:=BoxMesh.new()
	box.size=Vector3(map_size.x+.035,.158,map_size.y+.035)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#ad814a")
	box.material=mat
	return box

func surface_finishes(layout:Dictionary,venue:Dictionary) -> Dictionary:
	return preload("res://scripts/venue_finishes.gd").materials(layout,venue)

func layout_signature(layout:Dictionary,venue:Dictionary) -> int:
	return RoomPlan.signature(layout,venue,playable)

func stage(layout: Dictionary,venue:Dictionary={},incremental:=false) -> void:
	if layout.is_empty():return
	var before:=Time.get_ticks_usec()
	# Only compact socket packets reuse this exact array. A full replacement,
	# preview, or in-place edit in the builder still checks the full signature.
	if playable and layout.get("_compact_geometry",false) and is_same(staged_cells,layout.cells):return
	staged_cells=layout.cells if playable or residential else []
	var plan:Dictionary={}
	if incoming:
		if incremental and incoming.ready():plan=incoming.result
		else:incoming.cancel()
		incoming=null
	var signature:int=plan.signature if plan else layout_signature(layout,venue)
	if signature==map_hash:return
	fixed_shadows.stage(self,venue)
	_stop_imports()
	prepared_room.clear()
	map_hash=signature
	walls.clear()
	wall_occluder=null
	passages.clear()
	mirrors.reset(layout.get("restroom"))
	placed.clear()
	ice_machine.reset()
	bar_art.stations.clear()
	bar_art.displayed.clear()
	for old in dressing.get_children():old.free()
	commercial=Commercial.new() if layout.has("site") else null
	map_size=Vector2(layout.width,layout.height)*.5
	focus=Vector3(map_size.x*.5,1.27,map_size.y*.5)
	if map_size==Vector2.ZERO:return
	if incremental:before=Hitches.record(&"venue_reset",before)
	if incremental and playable and not residential:
		imports=RoomImports.new()
		imports.prepare(self,layout.objects)
		library.prepared_geometry=imports.take
	var slab:=floor_base() if not commercial else null
	if slab:
		var base:=MeshInstance3D.new()
		base.mesh=slab
		dressing.add_child(base)
		base.position=Vector3(focus.x,-.119,focus.z)
	var panels=preload("res://scripts/wall_tiles.gd").new() if playable else null
	var finishes_for_room:Dictionary=plan.finishes if plan else surface_finishes(layout,venue)
	if imports:imports.prepare_floors(self,finishes_for_room.cells)
	if incremental:before=Hitches.record(&"venue_imports",before)
	if commercial:
		commercial.start(self,layout,venue,finishes_for_room)
		# The district can stage the public layout without a shift snapshot.
		if street_room and layout.has("lot"):
			load_supplies()
			set_frontage(venue.get("frontage",{}),layout.get("parking",[]),layout.get("outside",[]),layout.lot,layout.get("restaurantId",""))
	prepared_room={"plan":layout,"panels":panels,"finishes":finishes_for_room,"cursor":0,"phase":0}
	if plan.has("walls"):prepared_room.walls=plan.walls
	if incremental:before=Hitches.record(&"venue_slabs",before)
	place_walls(finishes_for_room.walls,layout.restroom if layout.get("restroom") else {},panels,null,commercial.roof if commercial else {},prepared_room if incremental else {})
	if incremental:before=Hitches.record(&"venue_walls",before)
	for zone in layout.get("rooms",[]):
		var plaque:=Node3D.new()
		dressing.add_child(plaque)
		plaque.position=Vector3(zone.door.x*.5,2.42,zone.door.y*.5)
		var spans_x:bool=zone.door.y==zone.y
		if spans_x:plaque.rotation.y=PI*.5
		var width:=1.5 if zone.name=="Private dining" else 1.04
		# Set the face just proud of the lintel so oblique views stay legible.
		washroom.sign_at(plaque,Vector3(-.12,0,0),zone.name.to_upper(),Color("193b52"),width)
	if incremental:Hitches.record(&"venue_plaques",before)
	if not incremental:
		while not furnish_slice(0):pass

func _stop_imports() -> void:
	if imports:
		library.prepared_geometry=Callable()
		imports.cancel()
		imports=null

func _fixture(obj:Dictionary,storey:Node3D=null) -> Node3D:
	var code: String=ids.get(obj.definitionId,"")
	if code.is_empty():return null
	var key:=code+("-alt" if obj.get("variant","")=="alternate" else "")
	var footprint: Array=library.index[key].footprint
	var size_cells:=Vector2(obj.get("width",footprint[0]),obj.get("height",footprint[1]))
	if int(obj.rotation)%180==90:size_cells=Vector2(size_cells.y,size_cells.x)
	var center:=Vector3(obj.x+size_cells.x*.5,0,obj.y+size_cells.y*.5)*.5
	var yaw:float=-deg_to_rad(obj.rotation)
	var parent:=storey if storey else dressing
	if commercial and not commercial.editing and not storey and obj.get("level",0):
		# Keep positions in room space for seat anchors, aim tests and work
		# surfaces. The upper cutaway root itself has no vertical offset.
		parent=commercial.fixtures_at(int(obj.level))
		center.y=float(obj.level)*Commercial.RISE
	var model:=place_furniture(parent,obj.definitionId,center,obj)
	model.rotation.y=yaw
	if model.has_meta("seat_offset"):center_furniture(model,center)
	if storey:return model
	placed[obj.id]=model
	if obj.definitionId=="bar-well":bar_art.stations[obj.id]=model.get_meta("rail")
	if obj.has("tabletop"):
		var socket: Dictionary=obj.tabletop
		if socket.sku and supply_index.has(socket.sku):
			var part:=mounted_art(model,socket.sku,Vector3.UP*float(socket.height))
			part.name="Tabletop"
	if not playable and obj.get("state","operational") not in ["placed","operational"]:badge(model,"Repair",library.index[key].max[2]+.21,Color("#ffcc6e"))
	return model

# Budget furnishing on approach, one phase per frame for the heavier pieces.
# Editor and live floor builds drain the same work synchronously.
func furnish_slice(budget:int) -> bool:
	if not prepared_room:return true
	var layout:Dictionary=prepared_room.plan
	var until:=Time.get_ticks_usec()+budget
	# Decode the actual floor finishes while wall runs and appliances
	# assemble. No blocking joins if a player steps directly inside.
	var floors_ready:=true
	if budget and imports:
		floors_ready=imports.floors.advance(library.relief,until)
		if Time.get_ticks_usec()>=until:return false
	if prepared_room.has("walls"):
		if not _wall_slice(prepared_room.walls,prepared_room.panels,null,until if budget else 0):return false
		prepared_room.erase("walls")
		if budget and Time.get_ticks_usec()>=until:return false
	while prepared_room.cursor<layout.objects.size():
		var fixture:Dictionary=layout.objects[prepared_room.cursor]
		if budget and imports and (fixture.definitionId=="bar-well" or fixture.definitionId in bar_seating.SIZES):
			if not imports.counters_ready(self):return false
		if budget and fixture.definitionId=="bar-well" and not bar_art.prepare(int(fixture.get("rank",1)),until):return false
		if budget and imports and imports.fixtures.has(prepared_room.cursor):
			if not imports.ready(imports.fixtures[prepared_room.cursor],until):return false
		var building:=Time.get_ticks_usec()
		_fixture(fixture)
		if budget:Hitches.record(StringName("build_"+str(fixture.definitionId)),building)
		prepared_room.cursor+=1
		if budget and Time.get_ticks_usec()>=until:return false
	if prepared_room.phase==0:
		if not floors_ready:return false
		_stop_imports()
		if not prepared_room.has("interior"):
			while int(prepared_room.get("fitting",0))<4:
				var index:=int(prepared_room.get("fitting",0))
				if budget and index==1 and not breaks.prepare(layout,until):return false
				var mounting:=Time.get_ticks_usec()
				_fitting(layout,index)
				if budget:Hitches.record([&"mount_restroom",&"mount_breaks",&"mount_ice",&"mount_spaces"][index],mounting)
				prepared_room.fitting=index+1
				if budget and Time.get_ticks_usec()>=until:return false
			prepared_room.interior={}
		if playable:
			if not interiors.advance(self,layout,prepared_room.interior,until if budget else 0):return false
			_update_eye_fixtures()
			reflections.layout=layout
		prepared_room.phase=1
		if budget:return false
	if prepared_room.phase==1:
		if not prepared_room.has("tiles"):
			if commercial:
				if not commercial.advance(self,layout,until if budget else 0):return false
				commercial.ground_lights(self)
			place_lights(layout)
			prepared_room.tiles=preload("res://scripts/floor_tiles.gd").new()
			if commercial and street_room:
				prepared_room.tiles.cover=commercial.roof
				prepared_room.tiles.district=true
			if budget and Time.get_ticks_usec()>=until:return false
		if prepared_room.panels and not prepared_room.panels.advance(self,until if budget else 0):return false
		prepared_room.phase=2
		if budget:return false
	if prepared_room.phase==2:
		if not prepared_room.tiles.advance(self,prepared_room.finishes.cells,until if budget else 0):return false
		if commercial and street_room:commercial.light_facade()
		prepared_room.phase=3
		if budget:return false
	if shadow_owner and eye_view and not fixed_shadows.ensure(self,until if budget else 0):return false
	prepared_room.clear()
	refresh_camera()
	return true

func _fitting(layout:Dictionary,index:int) -> void:
	match index:
		0:washroom.place(self,layout)
		1:breaks.place(self,layout)
		2:
			if not residential:ice_machine.place(self,layout)
		3:interiors.index_spaces(layout)

func refresh_camera() -> void:
	if not is_inside_tree() or (map_size==Vector2.ZERO and site_width==0.):return
	if eye_view:
		# The player's eye or the guest's chair owns this lens, even on resize.
		if is_instance_valid(guest_view):guest_view.camera()
		return
	var w:=maxf(size.x,1)
	var h:=maxf(size.y,1)
	var width:=absf(cos(angle))*maxf(map_size.x,site_width)+absf(sin(angle))*(map_size.y+lot_depth())
	var depth:=absf(sin(angle))*maxf(map_size.x,site_width)+absf(cos(angle))*(map_size.y+lot_depth())
	var fitted:=maxf(width+1.25,(depth*.5+3.24)*w/h)
	var back:=Vector3(sin(angle)*cos(PI/6),.5,cos(angle)*cos(PI/6))
	var center:=focus
	if site_width>0 and site_depth>0:
		# At the far stop the restaurant spans about 30% of the limiting
		# screen dimension. Frame the lot instead while it is still vacant.
		var projected:=absf(cos(angle))*map_size.x+absf(sin(angle))*map_size.y
		var high:=(.5*(absf(sin(angle))*map_size.x+absf(cos(angle))*map_size.y)+2.6)*w/h
		var subject:=maxf(projected,high) if map_size!=Vector2.ZERO else fitted
		if playable and map_size!=Vector2.ZERO:
			fitted=subject/.81
			var interior:=Vector3(map_size.x*.5,focus.y,map_size.y*.5)
			center=interior.lerp(focus,smoothstep(1.,.81/.30,zoom))
		zoom_limit=clampf(subject/(fitted*.30),1.55,3.34)
		zoom=minf(zoom,zoom_limit)
		pan.x=clampf(pan.x,-center.x,site_width-center.x)
		pan.z=clampf(pan.z,-center.z,site_depth-center.z)
		scenery.view(back)
	lens.size=fitted*zoom
	var distance:=maxf(55.,lens.size*h/w+24.)
	lens.far=maxf(140.,distance*2.1)
	lens.position=center+pan+back*distance
	lens.look_at(room.to_global(center+pan),Vector3.UP)
	# Keep short screen-space shadows aligned with the sun during rotation.
	renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*sunlight.basis.z)
	for segment in walls:segment[0].visible=segment[2] or segment[1].dot(back)<.01
	camera_changed.emit()

func grid_to_screen(point: Vector2, elevation: float) -> Vector2:
	# A grid cell spans half a metre in the furnished room.
	return project_to_floor(Vector3(point.x * .5, elevation, point.y * .5))

func project_to_floor(point: Vector3) -> Vector2:
	# Editor marks use lot coordinates. Staff, equipment and diners already
	# pass world positions, including inside street-mounted restaurants.
	var pixel := lens.unproject_position(room.to_global(point) if plan_in_street else point)
	return pixel * size / Vector2(viewport_3d.size).max(Vector2.ONE)

func on_floor(pixel: Vector2) -> Vector3:
	pixel *= Vector2(viewport_3d.size) / size.max(Vector2.ONE)
	var origin:=room.to_local(lens.project_ray_origin(pixel))
	var dir:=room.global_basis.inverse()*lens.project_ray_normal(pixel)
	return origin-dir*origin.y/dir.y

func camera_input(event: InputEvent) -> bool:
	if eye_view:return false
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			is_panning=event.pressed
			return true
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var old:=on_floor(event.position)
			zoom=clampf(zoom*(.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),zoom_min,zoom_limit)
			refresh_camera()
			pan+=old-on_floor(event.position)
			refresh_camera()
			return true
	if event is InputEventMouseMotion and is_panning and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		pan+=on_floor(event.position-event.relative)-on_floor(event.position)
		refresh_camera()
		return true
	return false

func key_input(code: int) -> void:
	if eye_view:return
	if code==KEY_Q:angle-=PI/2
	elif code==KEY_E:angle+=PI/2
	elif code==KEY_HOME:
		pan=Vector3.ZERO
		angle=PI/4
		zoom=1
	else:return
	refresh_camera()

func badge(parent: Node3D, text: String, height: float, color: Color) -> Label3D:
	var tag:=Label3D.new()
	tag.layers=MirrorBank.MAIN_ONLY
	tag.text=text
	tag.position.y=height
	tag.pixel_size=.0036
	tag.font_size=41
	tag.outline_size=13
	tag.modulate=color
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test=true
	parent.add_child(tag)
	return tag

func staff(p: Dictionary, kit: Array) -> Node3D:
	var actor=wardrobe.new()
	room.add_child(actor)
	# The first snapshot can already be upstairs. Attach carried items
	# at the confirmed height even before the first animation update.
	actor.position=Vector3(p.x*.5,float(p.get("elevation",0.)),p.y*.5)
	actor.scale=Vector3.ONE*ACTOR_SCALE
	actor.setup(renderer.load_art)
	var data: Dictionary=appearance.account(p)
	gear.prepare(data,kit)
	actor.equip(wardrobe.outfit(data))
	actor.style(data)
	gear.fit(actor,kit)
	actor.pose(0,0.)
	renderer.contours.clear()
	var epic:=false
	var legendary:=false
	for item in kit:
		if not gear.editions.has(item):continue
		if gear.editions[item].set:epic=true
		else:legendary=true
	var mark:=("★ " if legendary else "")+("◆ " if epic else "")
	var tint:=Color("#ffb658") if legendary else Color("#e5baff") if epic else Color("#fff4ca")
	if not playable:badge(actor,mark+str(p.name),2.04,tint)
	return actor

func lot_block(span: Vector3,origin: Vector3,tone: Color) -> void:
	var piece:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=span
	box.material=scenery.paving(tone)
	piece.mesh=box
	piece.position=origin
	lot.add_child(piece)

func mounted_art(parent: Node3D,sku: String,origin: Vector3,turn:=false,paint_seed:=0) -> Node3D:
	var entry: Dictionary=supply_index[sku]
	var model:=preload("res://scripts/vehicle_art.gd").instance(renderer,entry.code,entry.index,null,paint_seed)
	parent.add_child(model)
	model.position=origin
	if turn:model.rotation.y=PI*.5
	return model

func load_supplies() -> void:
	if supply_index.is_empty():
		var cfg: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MODEL_ROOT+"supply.json"))
		for item in cfg.items:
			supply_goods[item.code]=item
			for v in item.variants.size():
				supply_index[item.variants[v].key]={"code":item.code,"index":v,"size":item.variants[v].size,"recipe":item.recipe}
		# The book contains definitions only. Purchases, installed fixtures
		# and quantities all belong to separate venue and shift records.
		supply_index.make_read_only()
		supply_goods.make_read_only()

# Both variants are packed into one file. Keep only their mesh references for
# the duration of this build. Clearing a plot releases every unused variant.
static func landform(art,paint:ShaderMaterial,cache:Dictionary,kind:String,variant:int) -> MeshInstance3D:
	if not cache.has(kind):
		var pack:Node3D=art._model(MODEL_ROOT+"land-"+kind+".bin")
		cache[kind]=[]
		for i in 2:
			var body:MeshInstance3D=pack.get_node("V%d"%i).get_child(0)
			cache[kind].append([body.mesh,body.transform])
		pack.free()
	var instance:=MeshInstance3D.new()
	instance.mesh=cache[kind][variant][0]
	instance.transform=cache[kind][variant][1]
	instance.material_override=paint
	return instance

func set_frontage(items: Dictionary,bays: Array,props: Array,site: Dictionary,restaurant_id:="") -> void:
	var signature:=hash([map_size,items,bays,props,site,restaurant_id])
	if commercial:signature=hash([signature,commercial.level])
	site_width=float(site.get("width",map_size.x*2))*.5
	site_depth=float(site.get("height",map_size.y*2))*.5
	street=float(site.get("street",map_size.y))
	focus.x=maxf(map_size.x,site_width)*.5
	if signature==frontage_hash:
		focus.z=(map_size.y+lot_depth())*.5
		return
	frontage_hash=signature
	if street_room and not commercial:return # Starter street parking lives in the district.
	if not street_room and not plan_in_street:scenery.rebuild(self,site,Vector2(site_width,site_depth))
	for previous in lot.get_children():previous.free()
	parked.clear()
	mounts.clear()
	outside.clear()
	obstacles.clear()
	if (commercial and not commercial.level) or not bays.is_empty():
		if commercial:scenery.commercial_ground(lot,Vector2(site_width,site_depth),bays)
		else:lot_block(Vector3(site_width,.15,site_depth),Vector3(site_width*.5,-.112,site_depth*.5),Color("897864"))
		var land:Dictionary={}
		for ob in site.get("obstacles",[]):
			var variant:=1-int(ob.x*2+ob.z*2)%2
			var obstacle:=landform(renderer,scenery._paint,land,ob.kind,variant)
			lot.add_child(obstacle)
			var bounds:=obstacle.get_aabb()
			var center:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
			var contact:=Node3D.new()
			obstacle.add_child(contact)
			contact.position=center
			var footprint:=Vector2(bounds.size.x,bounds.size.z)*(.57 if ob.kind=="Tree" else 1.08)
			preload("res://scripts/vehicle_art.gd").contact(contact,footprint,.001,true)
			obstacle.position+=Vector3(ob.x,-.028,ob.z)
			obstacles[ob.id]=obstacle
		if not commercial:
			for i in ceili(site_width):
				lot_block(Vector3(.018,.008,site_depth),Vector3(i,-.034,site_depth*.5),Color("746354"))
			for i in ceili(site_depth):
				lot_block(Vector3(site_width,.008,.018),Vector3(site_width*.5,-.034,i),Color("746354"))
			lot_block(Vector3(site_width,.08,.38),Vector3(site_width*.5,-.049,site_depth+.19),Color("ccbf9e"))
			if map_size.x>0:lot_block(Vector3(map_size.x,.09,.91),Vector3(map_size.x*.5,.017,map_size.y+.46),Color("b6b2a7"))
		for p in props:
			if not supply_index.has(p.sku):continue
			var prop:=mounted_art(lot,p.sku,Vector3(p.x,0. if commercial else -.029,p.z))
			prop.rotation.y=-deg_to_rad(p.rotation)
			outside[p.id]=prop
		for bay in bays:
			var x:=float(bay.x)
			var z:=street
			var idx:=int(bay.index)
			var key:=str(idx)+"/"
			if not supply_index.has(bay.space):continue
			var parent:=lot
			var front_z:float=bay.get("frontZ",1.43)
			var side_x:float=bay.get("sideX",1.48)
			if commercial:
				if bay.get("blocked",false):continue
				parent=Node3D.new()
				lot.add_child(parent)
				parent.name="Parking%d"%idx
				var span:=Vector2(8.5,4.) if int(bay.rotation)%180 else Vector2(4.,8.5)
				parent.position=Vector3(bay.x+span.x,0.,bay.y+span.y)*.5
				parent.rotation.y=-deg_to_rad(bay.rotation)
				x=0.
				z=-4.25
				side_x=1.48
			else:lot_block(Vector3(3.985,.07,8.6),Vector3(x,-.046,z+4.3),Color("59616a"))
			var marking:=mounted_art(parent,bay.space,Vector3(x,0,z+4.65),true)
			marking.scale=Vector3(1.40,.1,1.36)
			mounts[key+"space"]=marking
			if supply_index.has(bay.front):
				mounts[key+"front"]=mounted_art(parent,bay.front,Vector3(x,.01,z+front_z))
			if supply_index.has(bay.side):
				mounts[key+"side"]=mounted_art(parent,bay.side,Vector3(side_x,.01,z+front_z),true)
			var occupant: String=bay.vehicle if bay.get("vehicle","") else "driver"+str(int(bay.index))
			var sku: String=items.get(occupant,"")
			if supply_index.has(sku):
				var front: float=z+bay.get("noseZ",1.78)+supply_index[sku].size[0]*.5
				# Display and fleet cars stay tied to this business. Commuters
				# bring their own color even if their assigned bay changes.
				var paint_seed:=int(items.get("paintSeeds",{}).get(occupant,0))
				if occupant in ["display","fleet"]:
					paint_seed=preload("res://runtime3d/coach_finish.gd").business_seed(restaurant_id,sku)
				parked[occupant]=mounted_art(parent,sku,Vector3(x,.015,front),true,paint_seed)
				preload("res://scripts/vehicle_art.gd").damage(parked[occupant],int(items.get("damage",{}).get(occupant,0)))
				preload("res://scripts/vehicle_art.gd").identify(parked[occupant],items.get("plateIds",{}).get(occupant,""))
		if not commercial and map_size.x>0 and items.has("sign") and supply_index.has(items.sign):
			var sign_node:=mounted_art(lot,items.sign,Vector3(minf(map_size.x,site_width)*.5,.075,map_size.y+.46))
			if supply_index[items.sign].recipe in ["open","blade"]:
				sign_node.position.y+=1.38
				lot_block(Vector3(.06,1.40,.06),sign_node.position-Vector3(0,.69,.03),Color("41484f"))
			parked.sign=sign_node
		renderer.contours.clear()
	if commercial and street_room:Commercial.sunlit(lot)
	if playable:scenery.track_frontage(self)
	focus.z=(map_size.y+lot_depth())*.5
	refresh_camera()

func lot_depth() -> float:
	return maxf(0.,site_depth-map_size.y)

func update_snapshot(data: Dictionary,local_id:="",keep_crew:=false,stream_arrivals:=false) -> void:
	var admit:=arrivals.begin(stream_arrivals and playable and not residential and not keep_crew)
	if data.get("layout",{}).is_empty():
		arrivals.refresh({})
		return
	if street_room and data.get("restaurant",{}).has("guestParking"):
		guest_parking_changed.emit(data.restaurant.guestParking)
	mirrors.viewer_id=local_id
	if camera_active():Hitches.watch(self)
	var sample:=Time.get_ticks_usec()
	# Only orient a new shift once. A queue at the usual north door would
	# otherwise be hidden behind a full-height wall throughout prep.
	var shift: Dictionary=data.get("shift",{})
	if playable and map_hash==-1 and (shift.get("prepUntil") or shift.get("openingQueue")):
		var edge: String=data.layout.get("entrance",{}).get("edge","north")
		if edge=="north" or edge=="west":angle=-PI*.75
	if playable and not residential:diners.prioritize_outfits(data)
	load_supplies()
	stage(data.layout,data.get("restaurant",{}))
	sample=Hitches.record(&"stage_floor",sample)
	if breaks.racks:breaks.racks.refresh(data)
	var brightness:=clampi(int(shift.get("lightLevel",2)),0,2)
	if light_level!=brightness:
		light_level=brightness
		_configure_fixtures()
	if playable:interiors.service(data)
	washroom.restock_state(data)
	set_frontage(data.get("restaurant",{}).get("frontage",{}),data.layout.get("parking",[]),data.layout.get("outside",[]),data.layout.get("lot",{}),str(data.layout.get("restaurantId","")))
	if playable:weather.update(self,shift.get("service",{}))
	sample=Hitches.record(&"interior",sample)
	diners.sync(self,data,admit)
	if playable:lobby.sync(self,data)
	sample=Hitches.record(&"sync_guests",sample)
	events.sync(self,data)
	sample=Hitches.record(&"floor_events",sample)
	grill.sync(self,data)
	var prop_time:=Hitches.record(&"grill_sync",sample)
	bar_art.sync(self,data)
	prop_time=Hitches.record(&"bar_sync",prop_time)
	if not residential:ice_machine.sync(self,data)
	Hitches.record(&"ice_sync",prop_time)
	sample=Hitches.record(&"props_kitchen",sample)
	if not keep_crew:
		_sync_players(data,local_id)
		coworkers.sync(self,data,admit)
	arrivals.refresh(data)
	if playable:equipment.sync(self,data,local_id)
	Hitches.record(&"sync_staff",sample)
	if not keep_crew:GuestView.seat_players(self,data)
	var seen: Dictionary={}
	for incident in data.get("incidents",[]):
		# Spills have a footprint and an exact ticket hit area in floor_events.
		if "spill" in str(incident.type):continue
		var id: String=incident.id
		seen[id]=true
		if not alerts.has(id):
			var alert:=place(room,"P023",Vector3.ZERO)
			badge(alert,"!  "+str(incident.type).capitalize(),.46,Color("#ffcc6e")).name="IncidentLabel"
			alerts[id]=alert
		alerts[id].get_node("IncidentLabel").visible=data.get("floorHints",{}).get("incidents",false)
		alerts[id].position=Vector3(incident.x*.5,float(incident.get("elevation",0.))+.002,incident.y*.5)
	for id in alerts.keys():
		if not seen.has(id):
			alerts[id].free()
			alerts.erase(id)

func set_look(worker:String,angles:Vector2) -> void:
	if actors.has(worker):actors[worker].look=angles

func predict(worker: String,point: Vector2,direction: Vector2,elevation:=0.) -> void:
	if not actors.has(worker):return
	var entry: Dictionary=actors[worker]
	entry.goal=Vector3(point.x*.5,elevation,point.y*.5)
	if direction.length()>.05:entry.yaw=atan2(direction.x,direction.y)

func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	# The first-person HUD and seated guest can move the lens after this
	# node animates. Use the final pose before rendering the frame.
	if eye_view and (playable or shadow_owner):_check_frontage.call_deferred(delta)
	var sample:=Time.get_ticks_usec()
	elapsed+=delta
	# Start during prep. Once guests arrive, LiveDiners continues the same
	# queue on a diner rig. No extra model is loaded just to prepare it.
	if playable and actors and not arrivals.pending and not diners.guests and (not diners.outfits.initialized or diners.outfits.pending):
		var now:=Time.get_ticks_msec()
		if now>=diners.outfits.next_step:
			var rig:Node3D=actors.values().front().actor
			if rig.has_method("cache_part"):diners.outfits.warm(self,rig,now)
			sample=Hitches.record(&"guest_wardrobe",sample)
	if arrivals.pending:
		arrivals.advance(self)
		sample=Time.get_ticks_usec()
	diners.animate(self,delta,null,arrivals.pending.is_empty())
	if playable:lobby.tick(self,delta)
	sample=Hitches.record(&"animate_guests",sample)
	if playable:chatter.update(self,delta)
	sample=Hitches.record(&"chatter",sample)
	if is_instance_valid(guest_view):guest_view.hide_floor_markers()
	coworkers.animate(self,delta)
	if is_instance_valid(guest_view) and equipment.held:equipment.update(self,mirrors.viewer_id)
	_animate_players(delta)
	sample=Hitches.record(&"animate_staff",sample)
	washroom.animate(self,delta)
	if playable:
		mirrors.update(self,delta,lens.environment.ssr_enabled or (Video.rt_mask()&4)!=0)
		if reflections.texture:reflections.update(self,delta)
		if hardware.effect:
			sample=Hitches.record(&"doors_visibility",sample)
			hardware.update(self,delta)
			sample=Hitches.record(&"rt_scene",sample)
	breaks.animate(self,delta)
	grill.animate(delta)
	_see_through()
	Hitches.record(&"doors_visibility",sample)

func _street_ids(data:Dictionary) -> Dictionary:
	var aliases:={}
	for party in data.get("parties",[]):
		if party.get("kind")!="player":continue
		var key:String=appearance.public_party(party.id)
		if party.get("guestCharacterId"):aliases[party.guestCharacterId]=key+"/1"
		for seat in party.get("guestSeats",[]):
			aliases[seat.characterId]=key+"/"+str(int(seat.seat))
	for slot in data.get("dutySlots",[]):
		if slot.get("occupantCharacterId"):
			aliases[slot.occupantCharacterId]=str(slot.roleId)+"-"+str(int(slot.slotIndex))
	return aliases

func player_signature(p:Dictionary) -> int:
	return hash([p.get("creator"),p.get("accessories",[]),p.outfit,p.primaryColor,p.secondaryColor,"" if street_room else p.name,p.get("equippedItemIds",[]),p.get("skinTone"),p.get("hairColor"),p.get("hairStyle")])

func _sync_players(data:Dictionary,local_id:String) -> void:
	var seen: Dictionary={}
	var flights:Array=commercial.stairs if commercial else []
	var aliases:=_street_ids(data) if street_room and local_id else {}
	var loads:={}
	var trays:=serving_trays.loads(data)
	if playable:serving_trays.sync_stacks(self,data,trays)
	for tub in data.get("busTubs",[]):loads[tub.workerId]=int(loads.get(tub.workerId,0))+int(tub.pieces)
	for p in data.get("presences",[]):
		var id: String=p.characterId
		seen[id]=true
		var kit: Array=p.get("equippedItemIds",[])
		var signature:=player_signature(p)
		if actors.has(id) and signature!=actors[id].signature:
			GuestView.unseat(self,actors[id])
			serving_trays.clear(actors[id])
			actors[id].actor.free()
			actors.erase(id)
		var point:=Vector3(p.x*.5,float(p.get("elevation",0.)),p.y*.5)
		if not actors.has(id):
			actors[id]={"actor":staff(p,kit),"signature":signature,"goal":point,"path":[],"stride":0.0,"weight":0.,"coast":0.,"yaw":atan2(p.directionX,p.directionY)}
			actors[id].actor.rotation.y=actors[id].yaw
		if street_room:actors[id].street_key=aliases.get(id,"") if id!=local_id else ""
		BusTub.sync(self,actors[id],int(loads.get(id,0)))
		serving_trays.sync(self,actors[id],{} if loads.has(id) else trays.get(id,{}))
		Walk.track_player(actors[id],p,int(data.get("serverTime",0)),id==local_id,flights)
		if p.get("washingUntil"):
			actors[id].wash_until=Time.get_ticks_msec()+int(p.washingUntil)-int(data.serverTime)
		else:actors[id].erase("wash_until")
		for hit in data.layout.get("impacts",[]):
			if hit.id==id:
				actors[id].stumble={"until":Time.get_ticks_msec()+int(hit.until-data.serverTime),"fall":hit.fall}
		if Vector2(p.directionX,p.directionY).length()>.05:
			actors[id].yaw=atan2(p.directionX,p.directionY)
	for id in actors.keys():
		if not seen.has(id):
			GuestView.unseat(self,actors[id])
			serving_trays.clear(actors[id])
			actors[id].actor.free()
			actors.erase(id)

func _animate_players(delta:float) -> void:
	for entry in actors.values():
		var actor=entry.actor
		if entry.has("seat"):
			if actor.visible:
				entry.seat.clock=elapsed
				if entry.has("look"):
					Turn.advance(entry,actor.rotation.y,delta,true)
					entry.seat.look=Vector2(entry.twist,entry.pitch)
				diners._pose(entry.seat,1.,ACTOR_SCALE)
			continue
		var facing:=Walk.advance_walk(entry,delta)
		var moving:bool=entry.travelled>0.
		Turn.advance(entry,facing,delta)
		entry.coast=.075 if moving else maxf(0.,entry.coast-delta)
		entry.weight=move_toward(entry.weight,1. if entry.coast>0. else 0.,delta*(8. if moving else 5.))
		var step:float=entry.travelled/(wardrobe.STRIDE*ACTOR_SCALE)
		if entry.has("look") and cos(facing-entry.look.x)<-.5:step=-step
		entry.stride=fposmod(entry.stride+step,1.0)
		# The first-person body is hidden. The tray still follows its camera.
		if actor.visible:
			actor.pose(1,entry.stride*TAU,smoothstep(0.,1.,entry.weight),sin(elapsed*2.6))
			Turn.pose(entry,not entry.has("tub") and not entry.has("serving"))
			if entry.has("wash_until"):
				preload("res://scripts/hand_wash.gd").pose(actor,ACTOR_SCALE,entry.wash_until)
		if entry.has("tub"):BusTub.pose(entry,ACTOR_SCALE)
		elif entry.has("serving"):serving_trays.pose(self,entry)
		if entry.has("stumble"):_stumble(entry)

func _exit_tree() -> void:
	if incoming:incoming.cancel()
	_stop_imports()
	hardware.stop(self)
	reflections.disable()

func _stumble(entry: Dictionary) -> void:
	var left:=float(entry.stumble.until-Time.get_ticks_msec())
	if left<=0.:
		entry.erase("stumble")
		return
	var fall:=bool(entry.stumble.fall)
	var duration:=2100. if fall else 800.
	var k:=smoothstep(0.,190.,duration-left)*smoothstep(0.,800. if fall else 420.,left)
	var actor=entry.actor
	# Let the knees take the fall and brace forward. Short checks just break stride.
	var bend:=k*(1.13 if fall else .42)
	var hip:Vector3=actor.rests.Pelvis.origin
	actor.rig.set_bone_pose_position(actor.bind.Pelvis[0],hip+Vector3(0.,-.85*(1.-cos(bend)),0.))
	actor.swing_joint("Pelvis",Basis.IDENTITY)
	actor.orient("Spine",Basis(Vector3.RIGHT,bend*.84))
	actor.orient("Head",Basis(Vector3.RIGHT,-bend*.32))
	for side in ["_R","_L"]:
		actor.orient("Thigh"+side,Basis(Vector3.RIGHT,-bend))
		actor.orient("Shin"+side,Basis(Vector3.RIGHT,bend))
		actor.orient("Foot"+side,Basis.IDENTITY)
		if not entry.has("tub") and not entry.has("serving"):
			actor.orient("UpperArm"+side,Basis(Vector3.RIGHT,-1.1*k))
