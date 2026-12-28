extends "profile-shadow-reuse.gd"
## Headless regression for both building types. Uses the same housing
## fixtures as check-home-shadows and only the headless cache directory.
const Room=preload("res://scripts/home_room.gd")
const Store=Cache.Store
var owner:="local-"+str(OS.get_process_id())

class CountedRoom extends Room:
	var writes:=0
	func position_piece(model:Node3D,r:Rect2,turn:int) -> void:
		writes+=1
		super.position_piece(model,r,turn)

func drain() -> void:
	var end:=Time.get_ticks_msec()+3000
	while Store.queue and Time.get_ticks_msec()<end:
		await process_frame
	check(Store.queue.is_empty(),"Shadow file worker stalled")

func compare(view,label:String) -> void:
	var actual:Cache=view.fixed_shadows
	var control:=Full.new()
	control.ensure(view)
	check(actual.entries==control.entries,label+" changed draw records or strength")
	check(actual._last and control._last and image(actual)==image(control),label+" changed mask or mips")
	control.clear()

func check_eviction() -> void:
	var files:=Store.new()
	var folder:=ProjectSettings.globalize_path(Store.ROOT+"tests/"+owner)
	check(not DirAccess.dir_exists_absolute(folder),"Cache test folder already exists")
	if DirAccess.dir_exists_absolute(folder):return
	files.signature=Store.digest(owner.to_utf8_buffer())
	files.pixels.resize(Cache.TILE*Cache.TILE)
	files.hits=PackedByteArray([0])
	for i in Store.MAX_FILES+3:
		files.path=folder.path_join(str(i).sha256_text()+".r8")
		files._write()
	check(DirAccess.get_files_at(folder).size()==Store.MAX_FILES and FileAccess.file_exists(files.path),
		"Mask file budget failed to evict old entries or displaced the latest floor")
	for i in Store.MAX_FILES+3:
		var path:=folder.path_join(str(i).sha256_text()+".r8")
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)

func reference_lamps() -> PackedFloat32Array:
	var eye:=room.lens.global_position
	var nearby:=(room.overhead+room.weather.windows).filter(func(lamp):return lamp.visible and lamp.light_energy>0.)
	if nearby.size()>room.hardware.Effect.MAX_LIGHTS:
		nearby.sort_custom(func(a,b):return eye.distance_squared_to(a.global_position)<eye.distance_squared_to(b.global_position))
		nearby.resize(room.hardware.Effect.MAX_LIGHTS)
	var result:=PackedFloat32Array()
	for light:SpotLight3D in nearby:
		var p:=light.global_position
		var rgb:=light.light_color.srgb_to_linear()*light.light_energy
		var axis:=light.global_basis.z.normalized()
		result.append_array(PackedFloat32Array([p.x,p.y,p.z,light.spot_range,rgb.r,rgb.g,rgb.b,
			cos(deg_to_rad(light.spot_angle)),axis.x,axis.y,axis.z,light.spot_attenuation*.5]))
	return result

func ray_packets() -> void:
	for i in 160:
		room._downlight(Vector3(i%20+.5,2.5,floorf(i/20.)+.5),Color.WHITE,1.+.05*(i%4),3.,55.)
		if i%7==0:room.overhead.back().visible=false
	var sampler:=room.hardware
	var baseline:=[]
	var live:=[]
	var moves:=0
	for i in 80:
		var x:=i%20
		room.lens.position=Vector3(x if i%40<20 else 19-x,1.62,2.+floorf(i/20.))
		if i==25:room.preview_dimmer(.45)
		if i==30:
			var lamp:SpotLight3D=room.overhead[room.overhead.size()-160+49]
			lamp.position.z+=.25
			lamp.spot_angle-=5.
		if i==40:room.room.position.x+=.5
		if i==63:room.weather.update(room,{"localTime":"01:00"})
		var start:=Time.get_ticks_usec()
		var expected:=reference_lamps()
		baseline.append(Time.get_ticks_usec()-start)
		start=Time.get_ticks_usec()
		if sampler.collect_lights(room):moves+=1
		live.append(Time.get_ticks_usec()-start)
		check(sampler.lamps==expected,"RT moving lamp order or payload changed, step "+str(i))
		check(not sampler.collect_lights(room),"Stationary RT retransmitted lights, step "+str(i))
	check(moves>=76 and not sampler.packed_fixtures.is_empty(),"Failed to exercise crowded RT reselection")
	print("RT lamp movement ",moves," packets / 80 steps. Median us ",median(baseline)," -> ",median(live))

func restaurant() -> void:
	var layout:=kitchen()
	for x in range(1,41,5):
		for y in range(5,15,5):
			layout.objects.append({"id":"table%d-%d"%[x,y],"definitionId":"table-four","x":x,"y":y,"rotation":0})
	var venue:={"id":owner}
	var cache:=room.fixed_shadows
	room.stage(layout,venue,true)
	var path:=cache._reader.path
	await drain()
	while room.prepared_room:room.furnish_slice(600)
	await drain()
	check(FileAccess.file_exists(path),"Restaurant did not publish a reusable mask")
	var before:=image(cache)
	cache.stage(room,{})
	cache.stage(room,venue)
	await drain()
	cache.ensure(room)
	check(cache.restored and cache.rebuilt==0 and image(cache)==before,"Saved restaurant did not reload")
	compare(room,"Restaurant reload")
	var old_layer:=cache.layer
	var model:Node3D=room.placed["table16-10"]
	var base:=model.position
	model.position+=Vector3(2.,0.,1.)
	room.diners.positions_key+=1
	while cache.rebuilt==0:
		if cache.ensure(room,1):break
	check(cache.rebuilt>0 and cache.atlas!=null,"Expected an incomplete bake")
	model.position=base
	room.diners.positions_key+=1
	cache.ensure(room)
	check(cache.rebuilt==0 and cache.layer==old_layer and image(cache)==before,"Partial rebuild leaked after cancellation")
	compare(room,"Cancelled move")
	model.position+=Vector3(.5,0.,0.)
	room.diners.positions_key+=1
	cache.ensure(room)
	check(cache.rebuilt>0 and cache.rebuilt<cache.lamps.size() and image(cache)!=before,"Small move did not reuse tiles")
	compare(room,"One moved table")
	room.street_sight.dividers.append(Vector4(1.,3.,17.,3.))
	room.diners.positions_key+=1
	cache.ensure(room)
	compare(room,"Added divider across cells")
	room.street_sight.dividers.pop_back()
	room.diners.positions_key+=1
	cache.ensure(room)
	compare(room,"Removed divider")
	var lamp:SpotLight3D=room.overhead[0]
	var radius:=lamp.spot_range
	lamp.spot_range=.25
	room.diners.positions_key+=1
	cache.ensure(room)
	check(cache.rebuilt==1 and not cache.entries.has(lamp),"Extinguished tile remained in draw list")
	compare(room,"Invalidated lamp")
	lamp.spot_range=radius
	lamp.spot_angle-=5.
	lamp.position.x+=1.
	room.diners.positions_key+=1
	cache.ensure(room)
	check(cache.rebuilt==1,"Moving a single source rebuilt neighbours")
	compare(room,"Moved source and changed cone")
	room.overhead.reverse()
	room.diners.positions_key+=1
	cache.ensure(room)
	compare(room,"Reordered fixtures")
	cache.stage(room,{})
	cache.stage(room,venue)
	await drain()
	room.diners.positions_key=-1
	cache.ensure(room)
	check(not cache.restored,"Reused stale geometry on the same site")
	await drain()
	var bad:=FileAccess.get_file_as_bytes(path)
	if bad:
		bad[-1]=bad[-1]^1
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_buffer(bad)
		file.close()
	cache.stage(room,{})
	cache.stage(room,venue)
	await drain()
	cache.ensure(room)
	check(not cache.restored and cache.rebuilt==cache.lamps.size(),"Corrupt mask did not fall back")
	compare(room,"Corruption recovery")
	await drain()
	cache.stage(room,{})
	cache.stage(room,venue)
	await drain()
	cache.ensure(room)
	check(cache.restored,"A corrupt cache file was not replaced")
	# Reuse a single mesh across 1,000 distinct placements. Move one
	# casing over a cell boundary and compare with an exhaustive pass.
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(.26,.63,.26)
	for i in 1000:
		var part:=MeshInstance3D.new()
		part.mesh=mesh
		room.room.add_child(part)
		part.position=Vector3(.2+.4*(i%50),.315,.2+.4*floori(i/50.))
		room.placed[i]=part
	room.diners.positions_key=24
	cache.ensure(room)
	compare(room,"1,000 placements")
	room.placed[209].position.x+=.4
	room.diners.positions_key+=1
	cache.ensure(room)
	check(cache.rebuilt>0 and cache.rebuilt<cache.lamps.size(),"Dense room lost incremental coverage")
	compare(room,"1,000 placements after move")
	print("Shadow reuse on dense floor, ",cache.rebuilt," / ",cache.lamps.size()," tiles")
	cache.clear()
	check(not cache._last and not cache._next and not cache.layer,"Released room retained CPU or GPU layer")

func home() -> void:
	var path:=OS.get_environment("RRO_HOUSING_TEST_ROOT")
	if path.is_empty():path="run/housing-test"
	if not path.is_absolute_path():path="res://../../"+path
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path.path_join("constructed.json")))
	var layout:Dictionary=data.home.layout
	layout.objects.append({"id":"desk","definitionId":"desk","x":3,"y":5,"rotation":0})
	layout.objects.append({"id":"bath","definitionId":"brook-bath","x":12,"y":3,"rotation":0})
	layout.upperFloors[0].objects.append({"id":"desk","definitionId":"chair","x":7,"y":4,"rotation":0})
	var draft:=Room.Draft.new()
	draft.setup(data)
	var view:=CountedRoom.new()
	var cache:=view.fixed_shadows
	var site:=str(data.home.siteId)
	view.live_address=true
	cache.bind_home(owner,owner,site,0)
	var floor_path:=cache._reader.path
	root.add_child(view)
	view.set_process(false)
	view.setup(draft,true)
	for obj in draft.plan.objects:view.furnish(obj)
	var desk:=view.furnishings.get_node("desk")
	var bath:=view.furnishings.get_node("bath")
	check(view.writes==2,"Staging deferred the furniture transforms to handoff")
	view.writes=0
	view.setup(draft)
	check(not view.writes and view.furnishings.get_node("desk")==desk,"Street handoff placed unchanged furniture twice")
	check(view.basins.values()==[bath] and view.motion.map==draft.collision(),"Missing initial tub target or collision")
	view.perspective(true)
	await drain()
	check(FileAccess.file_exists(floor_path),"Owner home mask was not saved")
	compare(view,"Ground floor")
	var original:=image(cache)
	var saved:=FileAccess.get_file_as_bytes(floor_path)
	cache.bind_home(owner,"visitor",site,0)
	check(cache._scope.is_empty() and not cache._reader and not cache._last,"Visitor inherited an owner's cache")
	cache.ensure(view)
	check(not cache.restored and not Store.queue,"A visitor attempted persistence")
	cache.bind_home(owner,owner,site,0)
	await drain()
	cache.ensure(view)
	check(cache.restored and cache.rebuilt==0 and image(cache)==original,"Home mask did not reload")
	# Looking up the stair legitimately places the chair above. Once
	# visible, it must survive edits to this floor without a rebuild.
	var landing:Node=view.landing_views.get(1)
	check(is_instance_valid(landing),"Missing upstairs preview at the stair")
	view.writes=0
	var plan:=draft.plan.duplicate(true)
	plan.objects[0].x+=3
	draft.floors[0]=plan
	var old_target:AABB=view.targets.desk
	view.refresh()
	check(view.writes==1 and is_instance_valid(desk) and view.targets.desk!=old_target and view.motion.map==draft.collision(),
		"Local move misplaced unchanged pieces or left stale collision or picking targets")
	check(cache.rebuilt>0 and cache.rebuilt<cache.lamps.size() and not Store.queue,"Unsaved edit escaped or rebuilt the whole house")
	compare(view,"Unsaved move")
	check(saved==FileAccess.get_file_as_bytes(floor_path),"Unsaved edit replaced a committed mask")
	view.hold(plan.objects[0])
	view._update_shadows()
	view.writes=0
	view.refresh()
	check(not desk.visible and not view.writes,"Refreshing restored a held item or overwrote unchanged pieces")
	check(is_instance_valid(landing) and view.landing_views.get(1)==landing,"Ground floor edit rebuilt the next landing")
	compare(view,"Holding a piece")
	view.clear_ghost()
	view._update_shadows()
	check(desk.visible,"Dropping failed to restore the held item")
	compare(view,"Dropped a piece")
	view.writes=0
	plan.objects[1].rotation=90
	plan.objects[1].y+=2
	var old_center:Vector2=view.basins.keys().front()
	view.refresh()
	check(view.writes==1 and not view.basins.has(old_center) and view.basins.values()==[bath] and view.motion.map==draft.collision(),
		"Rotating in place reused stale bath markers or collisions")
	plan.objects[1].definitionId="chair"
	view.refresh()
	check(not is_instance_valid(bath) and not view.basins and view.furnishings.get_node("bath").has_meta("seat_height"),
		"Reusing an ID retained the wrong furniture definition")
	plan.objects.pop_back()
	view.refresh()
	check(not view.targets.has("bath") and not view.furnishings.has_node("bath") and view.motion.map==draft.collision(),"Removed item retained collision or a marker")
	draft.floors[0]=draft.old_floors[0]
	view.refresh()
	check(image(cache)==original,"Reverted home still has moved geometry")
	draft.select_level(1)
	view.refresh()
	check(not is_instance_valid(desk) and not view.basins and view.targets.size()==1 and view.furnishings.get_node("desk").has_meta("seat_height"),
		"Floor change preserved stale targets or a reused ID")
	compare(view,"Upper stair cutout")
	check(cache._floor==1 and cache.excluded.has_area(),"Upper floor lost its stair cutout")
	await drain()
	draft.select_level(0)
	view.refresh()
	await drain()
	check(cache._floor==0 and image(cache)==original,"Other floor leaked into ground floor")
	compare(view,"Returning downstairs")
	view.free()
	Store.authorize({"character":{"id":owner},"housing":{"siteId":"different-site"}})
	await drain()
	check(not FileAccess.file_exists(floor_path),"Previous home survived an address change")
	Store.authorize({"character":null,"housing":null})
	await drain()

func run() -> void:
	if DisplayServer.get_name()!="headless":
		room.free()
		quit(1)
		return
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	check_eviction()
	await restaurant()
	ray_packets()
	room.free()
	await home()
	await drain()
	if not failed:print("PASS shadow reuse, cancellation, persistent reload, isolation, stairs, edits, lights, corruption and dense rooms")
	quit(1 if failed else 0)
