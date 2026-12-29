extends Node3D
## A city itinerary uses district metres in one World3D. Only facades use
## local frames, so the exact same room also fits on a north/south street.
const Block=preload("res://scripts/commute_block.gd")
const Weather=preload("res://scripts/room_weather.gd")
const Preparation=preload("res://scripts/street_preparation.gd")
const Garden=preload("res://scripts/city_garden.gd")
const Room=preload("res://scripts/iso_room.gd")
var car
var observer
var traffic
var parcels=preload("res://scripts/city_properties.gd").new()
var copses=preload("res://scripts/city_groves.gd").new()
var skyline=preload("res://scripts/city_skyline.gd").new()
var low_roofs=preload("res://scripts/city_skyline.gd").new(true)
var infill_cache:={}
var blocks=preload("res://scripts/city_block_interiors.gd").new()
var origins:={}
var active:={}
var focus:=Vector2.INF
const Tour=preload("res://scripts/city_tour.gd")
var tours:={}
var turn_delta:=0.
const EYE=preload("res://scripts/local_walk.gd").EYE
const WALK_RADIUS:=.30
var paint:=ShaderMaterial.new()
var clock:={"localTime":"15:30","weather":{"cloud":.27}}
var region:String
var trip:Dictionary
var project:Dictionary
var houses:Dictionary
var plan:Dictionary
var ground
var buildings:Array[Block]=[]
var stairs:Block.Apartment
var cafe:Block
var shop:Block.Shop
var host:Transform2D
var dining:Room
var retiring:Room
var retired_visuals:Array[Node3D]=[]
var solver:=preload("res://scripts/movement.gd").new()
var apartment:Block
var carpark:Block
var street_level:=0.
var gallery:=0.
var estate:Dictionary
var planted:Dictionary={}
var center:=Vector2.ZERO
var manor_side:=1.
var service_door:=Vector2.ZERO
var front:=Vector2.ZERO
var exterior:=Environment.new()
var daylight:=Weather.new()
var sun:=DirectionalLight3D.new()

static func point(v:Array) -> Vector2:
	return Vector2(v[0],v[1])

static func flat(p:Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func world(p:Vector2,h:=0.) -> Vector3:
	return Vector3(p.x,h,p.y)

func daylight_setup() -> void:
	exterior.background_mode=Environment.BG_SKY
	daylight.setup(exterior)
	daylight._sample(clock)
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	if region.begins_with("jp-"):
		paint.set_shader_parameter("street_exhibits",load("res://assets/objects/tokyo-displays.svg"))
		paint.set_shader_parameter("street_blades",load("res://assets/objects/tokyo-blades.svg"))
	Preparation.Surfaces.bind(paint)
	paint.set_shader_parameter("sun",daylight.sun)
	paint.set_shader_parameter("horizon",daylight.horizon)
	paint.set_shader_parameter("day",daylight.daylight)
	paint.set_shader_parameter("cloud",daylight.cloud)

func _new_block(level:float,key:String,frame:Transform3D) -> Block:
	var block:=Block.new()
	block.set_process(false)
	block._paint=paint
	block._rng.seed=hash([region,key])
	block.transform=frame
	block.position.y+=level
	return block

func make_block(level:float,key:String,frame:=Transform3D.IDENTITY) -> Block:
	var block:=_new_block(level,key,frame)
	add_child(block)
	buildings.append(block)
	return block

func configure(data:Dictionary,itinerary:Dictionary,catalogue:Dictionary,terrain:Node3D,venue:Dictionary) -> void:
	project=data
	region=data.region
	trip=itinerary
	houses=catalogue
	plan=venue
	daylight_setup()
	ground=terrain
	add_child(ground)
	ground.configure(data,trip,paint)
	ground.install_sun(paint,daylight,sun)
	for lot:Dictionary in project.ordinary:
		if lot.get("tower",false):skyline.index(lot)
		elif data.has("revision") and lot.model in ["house","studio"]:low_roofs.index(lot)
		if lot.id==trip.unit.id:continue
		var key:=Vector2i(floori(lot.x/160.),floori(lot.z/160.))
		if not origins.has(key):origins[key]=[]
		origins[key].append(lot)
	_mount_venue()
	if data.has("revision"):
		parcels.setup(self)
		return
	_build_walkup()
	for lot in project.lots:
		if lot.id!=trip.estate:continue
		estate=lot
		center=Vector2(lot.x+250.,lot.z+250.)
		manor_side=signf(lot.entrance[1]-center.y)
		break

# Build the two inactive blocks while the previous venue still owns the
# street. Parent them here for cleanup on shutdown. Neither is registered
# for lights, collision or interaction until the same tick as the host.
func prepare_parking(venue:Dictionary) -> Block:
	var before:=Time.get_ticks_usec()
	var lot:=_new_block(ground.height_at(venue.bay),"parking",venue.parking_frame)
	lot.hide()
	add_child(lot)
	lot.facade(venue.parking,region)
	lot._bake(lot)
	Room.Hitches.record(&"venue_lot",before)
	return lot

func prepare_front(itinerary:Dictionary,venue:Dictionary) -> Block:
	var before:=Time.get_ticks_usec()
	var facing:Vector2=venue.get("front",point(itinerary.access.doorNormal))
	var layout:Dictionary=itinerary.room.layout
	var level:float=itinerary.access.padCm*.01 if layout.has("site") else ground.height_at(venue.door+facing*2.)
	var building:=_new_block(level,"restaurant",venue.restaurant_frame)
	building.hide()
	add_child(building)
	if layout.has("site"):
		# Foot traffic uses the precise wall and fixture solver instead.
		building.solids.append_array(preload("res://scripts/commercial_paths.gd").vehicle_solids(layout))
		for prop in layout.outside:
			var span:=Vector2(prop.span[0],prop.span[1])
			if int(prop.rotation)%180:span=Vector2(span.y,span.x)
			building.solids.append(Rect2(Vector2(prop.x,prop.z)-span*.5,span))
	else:
		building.facade(venue.restaurant,region)
		building._bake(building)
	Room.Hitches.record(&"venue_front",before)
	return building

func _mount_venue(lot:Block=null,building:Block=null) -> void:
	carpark=lot if lot else prepare_parking(plan)
	cafe=building if building else prepare_front(trip,plan)
	var before:=Time.get_ticks_usec()
	ground.ground.set_shader_parameter("atlas_court",int(trip.venue.cell)+1)
	front=plan.get("front",point(trip.access.doorNormal))
	service_door=plan.door
	street_level=cafe.position.y-plan.restaurant_frame.origin.y
	ground.add_pad(plan.restaurant_bounds,street_level)
	ground.add_pad(plan.parking_bounds,carpark.position.y-plan.parking_frame.origin.y)
	for block in [carpark,cafe]:
		buildings.append(block)
		ground.register_block(block)
		block.show()
	shop=null if trip.room.layout.has("site") else cafe.shops[plan.restaurant.id]
	Room.Hitches.record(&"venue_pads",before)

func replace_venue(itinerary:Dictionary,venue:Dictionary,prepared:Room=null,lot:Block=null,building:Block=null) -> void:
	var before:=Time.get_ticks_usec()
	if is_instance_valid(dining):
		if prepared:_retire(dining)
		else:dining.queue_free()
	for block in [cafe,carpark]:
		buildings.erase(block)
		block.queue_free()
	trip=itinerary
	plan=venue
	host=Transform2D.IDENTITY
	Room.Hitches.record(&"venue_release",before)
	_mount_venue(lot,building)
	open_restaurant(prepared)

# The pavement, solver and observer swap together. Disposing 100 skeletons
# in the same frame as that swap can take longer than building the room.
# Keep one hidden, inactive branch at most. It is still parented here so
# an interrupted trip or application exit releases the whole branch.
func _retire(old:Room) -> void:
	if is_instance_valid(retiring):retiring.queue_free()
	retiring=old
	old.process_mode=PROCESS_MODE_DISABLED
	old.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	old.room.hide()
	old.remove_from_group("room_lights")
	old.remove_from_group("scaled_views")
	if not get_tree().process_frame.is_connected(_drain_room):
		get_tree().process_frame.connect(_drain_room)

func _drain_room() -> void:
	var start:=Time.get_ticks_usec()
	while is_instance_valid(retiring):
		var parent:Node3D=retiring.room
		# Preserve the camera, environment and render controller through
		# _exit_tree, including the hardware lighting shutdown hook.
		if parent.get_child_count() and parent.get_child(-1)==retiring.renderer:parent=retiring.dressing
		if parent.get_child_count()==0:
			retiring.queue_free()
			retiring=null
			break
		var child:=parent.get_child(-1)
		# Large fixture and floor batches are independent of their siblings.
		# A person, including the rig and all attachments, retires as a unit.
		if child.name=="FloorTiles" and child.get_child_count():child=child.get_child(-1)
		child.free()
		if Time.get_ticks_usec()-start>=680:break
	Room.Hitches.record(&"room_retire",start)
	if not is_instance_valid(retiring):get_tree().process_frame.disconnect(_drain_room)

# Visibility and gameplay membership end together. Freeing every old
# car, pedestrian rig and map page in a single deletion flush can spend
# many milliseconds outside the measured stream callbacks.
func retire_visual(node:Node3D) -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		node.queue_free()
		return
	node.hide()
	node.process_mode=PROCESS_MODE_DISABLED
	if not retired_visuals:get_tree().process_frame.connect(_drain_visuals)
	retired_visuals.append(node)

func _drain_visuals() -> void:
	var start:=Time.get_ticks_usec()
	# A rig retires with its skeleton, including unmounted clothing.
	# Cap the trivial pages too, to avoid a burst of GPU resource frees.
	for i in mini(8,retired_visuals.size()):
		var node:Node3D=retired_visuals.pop_front()
		if is_instance_valid(node) and not node.is_queued_for_deletion():node.free()
		if Time.get_ticks_usec()-start>=360:break
	Room.Hitches.record(&"street_retire",start)
	if not retired_visuals:get_tree().process_frame.disconnect(_drain_visuals)

func _exit_tree() -> void:
	if get_tree().process_frame.is_connected(_drain_visuals):get_tree().process_frame.disconnect(_drain_visuals)
	for node in retired_visuals:
		if is_instance_valid(node):node.queue_free()
	retired_visuals.clear()
	if get_tree().process_frame.is_connected(_drain_room):
		get_tree().process_frame.disconnect(_drain_room)

func sync_homes(list:Array,player:=Vector2.INF) -> void:
	parcels.sync_homes(self,list,player)

func start_tour(data:Dictionary) -> void:
	parcels.start_tour(self,data)

func _build_walkup() -> void:
	var lot:Dictionary=trip.unit
	var home:Dictionary=houses.studio
	var place:={"id":lot.id,"kind":"home","name":"Courtyard flats","style":3,
		"x":lot.x+lot.width*.5,"z":lot.road-lot.facing*(10.+lot.get("setback",7.)),"facing":lot.facing,
		"residential":true,"hasGarage":false,"apartmentStories":4,"apartmentFloor":1,
		"mine":true,"lit":true,"accessible":true,"stories":4,"parcelShape":"single",
		"snapshot":home.snapshot,"exterior":home.exterior}
	place.walkAllFloors=true
	apartment=make_block(lot.padCm*.01,lot.id)
	apartment.facade(place,region)
	stairs=apartment.apartments_by_id[lot.id]
	var approach:=stairs.point(2.35,.85)
	var gate:float=lot.road-lot.facing*10.
	var path:String="c7c4ad"+Block.Tag.PAVING
	apartment._box(approach.x,.012,(gate+approach.y)*.5,1.65,.024,absf(gate-approach.y),path)
	apartment._box(approach.x-lot.facing*.84,.012,approach.y,1.9,.024,1.53,path)
	apartment._bake(apartment)
	ground.register_block(apartment)
	apartment.window_detail(true)
	tours[lot.id]=Tour.new()
	tours[lot.id].mount(self,apartment,place,home)

func plant(lot:Dictionary) -> Block:
	if planted.has(lot.id):return planted[lot.id]
	var root:=make_block(lot.padCm*.01,lot.id)
	var garden:=Vector2(lot.x+250.,lot.z+250.)
	var side:=signf(lot.entrance[1]-garden.y)
	var place:=Garden.address(houses.manors[lot.variant],lot.id,lot.variant,garden,side)
	root.facade(place,region)
	Garden.plant(root,region,lot.variant,garden,side)
	root._bake(root)
	ground.register_block(root)
	root.window_detail(true)
	tours[lot.id]=Tour.new()
	tours[lot.id].mount(self,root,place,houses.manors[lot.variant])
	planted[lot.id]=root
	return root

# A replacement gets its own suspended world while the player can still
# see, approach and use the existing restaurant. Only the final handoff
# changes the surveyed lot, collision, host position and active World3D.
func prepare_restaurant(data:Dictionary,incremental:bool) -> Room:
	var next:=restaurant_node(data)
	stage_restaurant(next,data,incremental)
	return next

func restaurant_node(data:Dictionary) -> Room:
	var start:=Time.get_ticks_usec()
	var next:=Room.new()
	var before:=Room.Hitches.record(&"venue_create",start)
	# Reuse neutral meshes and unpainted templates, never identities,
	# skeletons, in-flight worker state or scene nodes from the old venue.
	if is_instance_valid(dining):
		next.street_catalog=dining.street_catalog
		next.supply_index=dining.supply_index
		next.supply_goods=dining.supply_goods
		next.diners.outfits.meshes=dining.diners.outfits.meshes.duplicate()
		next.diners.outfits.separates=dining.diners.outfits.separates.duplicate()
		next.interiors.reuse_fittings(dining.interiors.meshes)
		next.washroom.reuse_fittings(dining.washroom)
		next.breaks.reuse_models(dining.breaks)
		next.ice_machine.meshes=dining.ice_machine.meshes.duplicate()
		next.bar_seating.geometry=dining.bar_seating.geometry.duplicate()
		# The bounded serving cache keys include recipe, modifiers, cooking
		# finish and fill level. Reuse only the geometry, never live trays.
		for key:String in dining.serving_trays.meshes:
			if key.begins_with("plate/") or key.begins_with("glass/"):
				next.serving_trays.meshes[key]=dining.serving_trays.meshes[key]
	next.playable=true
	next.street_room=true
	# The district owns the sky. Replacing a private sky before its first
	# draw leaks the pending radiance textures in the GL renderer.
	next.weather.own_sky=false
	next.process_mode=PROCESS_MODE_DISABLED
	next.hide()
	before=Room.Hitches.record(&"venue_reuse",before)
	add_child(next)
	before=Room.Hitches.record(&"venue_attach",before)
	# Homes use the same wall, floor and furniture programs. Keep the
	# mutable wall footprint, texture bindings and transforms on this room.
	next.library.relief.share_programs(parcels.shell_models.programs)
	if is_instance_valid(dining):next.renderer.wardrobe_templates=dining.renderer.wardrobe_templates.duplicate()
	# A suspended target otherwise inherits the default no-AA scenario.
	# Compile the street's sample count as each mesh joins the private room.
	next.viewport_3d.msaa_3d=get_viewport().msaa_3d
	next.viewport_3d.render_target_update_mode=SubViewport.UPDATE_DISABLED
	next.viewport_3d.size=Vector2i(2,2)
	next.eye_level(true)
	next.light_level=int(data.get("lightLevel",2))
	next.load_supplies()
	Room.Hitches.record(&"venue_camera",before)
	Room.Hitches.record(&"venue_node",start)
	return next

func stage_restaurant(next:Room,data:Dictionary,incremental:bool) -> void:
	var start:=Time.get_ticks_usec()
	if data.layout.has("site"):next.scenery._paint=paint
	if not incremental:next.library.prepared_geometry=parcels.shell_models.venue_loader(next,houses.get("studio",{}).get("layout",{}))
	next.stage(data.layout,data.restaurant,incremental)
	if not incremental:next.library.prepared_geometry=Callable()
	Room.Hitches.record(&"venue_stage",start)

func open_restaurant(prepared:Room=null) -> void:
	var before:=Time.get_ticks_usec()
	var layout:Dictionary=trip.room.layout
	solver.map=layout.collision.duplicate()
	solver.map.erase("pad")
	if layout.has("site"):solver.map.openLot=true
	dining=prepared if prepared else prepare_restaurant(trip.room,false)
	dining.room.transform=cafe.transform*(shop.placement if shop else Transform3D(Basis.IDENTITY,Vector3.UP*.045))
	for obj in layout.objects:
		if obj.definitionId not in ["host-stand","host-stand-pro"]:continue
		var stand:Transform3D=dining.room.transform*dining.placed[obj.id].transform
		var normal:=flat(stand.basis.z).normalized()
		if (service_door-flat(stand.origin)).dot(normal)<0:normal=-normal
		host=Transform2D(normal.orthogonal(),normal,flat(stand.origin))
		break
	if shop:
		dining.street_canopy=shop.canopy
		dining.lobby.bind(shop.leaf)
		dining.lobby.hold=0.
		dining.lobby.sync(dining,{"layout":layout})
	before=Room.Hitches.record(&"venue_placement",before)
	dining.weather.update(dining,clock)
	dining.interiors.service({"shift":{"service":clock,"lightLevel":dining.light_level}})
	dining.lens.environment.sky=exterior.sky
	dining.lens.environment.background_mode=Environment.BG_SKY
	dining.renderer.hide()
	before=Room.Hitches.record(&"venue_lighting",before)
	# Keep the old scenario alive while the viewport detaches.
	var previous_world:=dining.viewport_3d.world_3d
	if previous_world!=get_world_3d():dining.viewport_3d.world_3d=get_world_3d()
	if shop:shop.reveal(true)
	before=Room.Hitches.record(&"venue_world_swap",before)
	dining.diners._routes(dining,layout)
	Room.Hitches.record(&"venue_routes",before)
	if project.has("revision"):return
	var guests:=[]
	for id in dining.diners.tables:
		var count:int=dining.diners.tables[id].entry.seats.size()
		if not count:continue
		guests.append({"id":"lunch-"+str(id),"size":count,"state":"dining","tableObjectId":id,"servicePhase":"entree","platesOnTable":count})
	var frame:={"layout":layout,"restaurant":trip.room.restaurant,"serverTime":Time.get_ticks_msec(),
		"dutySlots":[],"parties":guests,"presences":[]}
	dining.diners.sync(dining,frame)

func tick(p:Vector2,dt:float,camera:Camera3D) -> void:
	if camera and ground:ground.lighting.aim_contacts()
	for tour:Tour in tours.values():
		if p.distance_squared_to(tour.door)<6400.:tour.tick(p,gallery,dt,camera)
	if not dining:return
	_room_light(p,camera,dt)
	var close:=p.distance_to(service_door)
	if shop:
		if close<1.55:dining.lobby.hold=.42
		dining.lobby.tick(dining,dt)
	if observer:
		observer.animate_room(dt)
	elif close<96.:dining.diners.animate(dining,dt,camera,false)

# The street camera draws the actual dining room, but the room's own
# viewport is suspended. Carry its bounce and fixture shadows into the
# active viewport. Outside surfaces have their own sun and sky shader.
func _room_light(p:Vector2,camera:Camera3D,dt:float) -> void:
	var bounds:Rect2=plan.restaurant_bounds
	var gap:=p.distance_to(p.clamp(bounds.position,bounds.end))
	# Keep one exposure throughout the deed, at windows and across the
	# street. Blend back to skylight well beyond the entrance.
	var sky:=smoothstep(32.,72.,gap)
	var env:=dining.lens.environment
	var energy:=lerpf(env.ambient_light_energy,1.,sky)
	var source:=Environment.AMBIENT_SOURCE_COLOR if sky<=0. else Environment.AMBIENT_SOURCE_SKY
	if exterior.ambient_light_source!=source:exterior.ambient_light_source=source
	if not exterior.ambient_light_color.is_equal_approx(env.ambient_light_color):
		exterior.ambient_light_color=env.ambient_light_color
	if exterior.ambient_light_energy!=energy and (sky<=0. or sky>=1. or not is_equal_approx(exterior.ambient_light_energy,energy)):
		exterior.ambient_light_energy=energy
	# Weight the two energy contributions linearly through the transition.
	var contribution:=sky/maxf(energy,.001)
	if not is_equal_approx(exterior.ambient_light_sky_contribution,contribution):
		exterior.ambient_light_sky_contribution=contribution
	if not camera or not dining.shadow_owner:return
	if gap>20.:
		if dining.fixture_shadows.active:dining.fixture_shadows.clear()
		return
	var stage:=camera.get_viewport() as SubViewport
	if stage and (stage.positional_shadow_atlas_size!=dining.viewport_3d.positional_shadow_atlas_size or not stage.positional_shadow_atlas_16_bits):
		dining.Raster.configure(stage,dining.viewport_3d.positional_shadow_atlas_size)
	dining.fixture_shadows.update(dining,camera,dt)

func cell(p:Vector2) -> Vector2:
	return flat(dining.room.transform.affine_inverse()*world(p,street_level))*2.

func can_enter(p:Vector2,previous:Vector2) -> bool:
	if not dining:return false
	if not shop:
		solver.elevation=maxf(0.,gallery-street_level-.045)
		solver.position=cell(previous)
		var to:=cell(p)
		if solver.elevation<.1 and dining.interiors.spaces.get(Vector2i(to.floor()))=="kitchen":return false
		return solver.allowed(to)
	var offset:=p-service_door
	if offset.dot(front)>=-.2:
		return absf(offset.cross(front))<.32 and shop.leaf.rotation.y<-.97
	if not plan.restaurant_bounds.has_point(p) or not plan.restaurant_bounds.has_point(previous):return false
	var target:=cell(p)
	if dining.interiors.spaces.get(Vector2i(target.floor()))=="kitchen":return false
	solver.position=cell(previous)
	return solver.allowed(target)

func clear_at(p:Vector2,previous:Vector2,radius:=WALK_RADIUS,on_foot:=true) -> bool:
	if ground.water_at(p) and (not on_foot or not ground.Pier.deck(ground.piers,p)):return false
	if traffic and traffic.blocks_walk(p,previous,radius):return false
	for block in buildings:
		if block.city_bounds.has_area() and not block.city_bounds.grow(radius).has_point(p):continue
		if block==cafe and not shop:
			if not plan.restaurant_bounds.grow(radius).has_point(p):continue
			if on_foot:
				if not can_enter(p,previous):return false
				continue
		var q:=flat(block.transform.affine_inverse()*world(p))
		for solid:Rect2 in block.solids:
			if not solid.grow(radius).has_point(q):continue
			if on_foot and block==cafe and solid==shop.bounds and can_enter(p,previous):continue
			return false
	return true

func floor_at(p:Vector2,previous:float) -> float:
	if dining and not shop and plan.restaurant_bounds.has_point(p):
		solver.elevation=maxf(0.,previous-street_level-.045)
		return street_level+.045+solver.height_at(cell(p))
	for block in active.values():
		for stair in block.apartments_by_id.values():
			var q_stair:=Vector2(-p.y,p.x) if block.basis.z.x>.5 else p
			var local:Vector2=stair.local(q_stair)
			if absf(local.x)<=stair.HALF and local.y>=0. and local.y<=stair.END:
				return block.position.y+stair.height_at(q_stair,previous-block.position.y)
	if not stairs:return ground.height_at(p)
	var q:=stairs.local(p)
	if absf(q.x)<=stairs.HALF and q.y>=0. and q.y<=stairs.END:
		return apartment.position.y+stairs.height_at(p,previous-apartment.position.y)
	return ground.height_at(p)

func walk(p:Vector2,step:Vector2) -> Vector2:
	var next:=p+step
	if car and car.blocks(next):return p
	for tour:Tour in tours.values():
		var moved=tour.walk(p,step,gallery)
		if moved!=null:
			gallery=tour.height
			turn_delta+=tour.turn_delta
			return moved
	if not clear_at(next,p):return p
	var h:=floor_at(next,gallery)
	if absf(h-gallery)>.24:return p
	gallery=h
	return next

func stream(at:Vector2,riding:=false,incremental:=false) -> void:
	if project.has("revision"):
		var rolling:bool=riding or (car and car.driver)
		var started:=Time.get_ticks_usec()
		ground.refresh(at,rolling or incremental)
		started=Room.Hitches.record(&"street_ground",started)
		parcels.stream(self,at,rolling,incremental)
		started=Room.Hitches.record(&"street_deeds",started)
		skyline.stream(self,at,rolling or incremental,parcels.shell_revision)
		started=Room.Hitches.record(&"street_skyline",started)
		low_roofs.stream(self,at,rolling or incremental,parcels.shell_revision)
		started=Room.Hitches.record(&"street_roofs",started)
		blocks.stream(self,at,rolling or incremental)
		started=Room.Hitches.record(&"street_blocks",started)
		copses.stream(self,at,rolling or incremental)
		Room.Hitches.record(&"street_trees",started)
		return
	ground.refresh(at)
	if at.distance_squared_to(focus)<100.:return
	focus=at
	for lot:Dictionary in project.lots:
		if lot.use!="manor":continue
		var distance:=at.distance_to(Vector2(lot.x+250.,lot.z+250.))
		if distance<460. and not planted.has(lot.id):plant(lot)
		elif distance>600. and planted.has(lot.id):retire(planted,lot.id)
	var nearby:={}
	var key:=Vector2i((at/160.).floor())
	for z in range(key.y-2,key.y+3):
		for x in range(key.x-2,key.x+3):
			for lot:Dictionary in origins.get(Vector2i(x,z),[]):
				var bounds:=Rect2(lot.x,lot.z,lot.width,lot.depth)
				var distance:=at.distance_to(at.clamp(bounds.position,bounds.end))
				if distance>190.:continue
				nearby[lot.id]=true
				if active.has(lot.id) or distance>155.:continue
				parcels.build(self,survey_home(lot),false)
	for id in active.keys():
		if not nearby.has(id):parcels.clear(self,id)

# A raw survey has no owner or listing records. Supply the same street
# orientation and anchor as the online deed so a tour sees its actual facade.
func survey_home(raw:Dictionary) -> Dictionary:
	var lot:=raw.duplicate()
	var lateral:bool=lot.get("lateral",false)
	var side:float=lot.facing
	var edge:float=(lot.x if side<0. else lot.x+lot.width) if lateral else (lot.z if side<0. else lot.z+lot.depth)
	var anchor:float=edge-side*lot.setback
	lot.centerX=anchor if lateral else lot.x+lot.width*.5
	lot.centerZ=lot.z+lot.depth*.5 if lateral else anchor
	lot.region=region
	lot.address=lot.id
	lot.lot=int(lot.id.get_slice("/",2))
	return lot

func retire(group:Dictionary,id:String) -> void:
	var block:Block=group[id]
	group.erase(id)
	tours.erase(id)
	buildings.erase(block)
	retire_visual(block)

func at_host(p:Vector2,aim:float,pitch:float) -> bool:
	if not plan.restaurant_bounds.has_point(p) or absf(gallery-street_level)>.2 or host==Transform2D.IDENTITY:return false
	return preload("res://scripts/restaurant_threshold.gd").stand_in_reach(p,Vector2.UP.rotated(-aim),pitch,host,dining.room.transform.affine_inverse(),trip.room.layout.walls)
