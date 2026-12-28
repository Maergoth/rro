extends SceneTree
## Headless. Use the real kitchen grid, range hoods, camera and settings.
const Video=preload("res://scripts/video_settings.gd")
const Threshold=preload("res://scripts/restaurant_threshold.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failed:=false

class Street extends Node3D:
	var ground_id:=""
	var stage:=SubViewport.new()
	var lens:=Camera3D.new()

class Trip extends Node:
	var leaving:=false
	var street:=Street.new()

func _initialize() -> void:
	create_timer(20.).timeout.connect(quit.bind(1))
	run.call_deferred()

func check(ok:bool,message:String) -> void:
	if not ok:
		push_error(message)
		failed=true

func maps() -> Array:
	return (room.overhead+room.weather.windows).filter(func(spot):return spot.shadow_enabled)

func weights() -> Dictionary:
	var state:={}
	for spot in room.overhead+room.weather.windows:state[spot]=spot.shadow_opacity if spot.shadow_enabled else 0.
	return state

func steady(prev:Dictionary,dt:float) -> Dictionary:
	var now:=weights()
	for spot in now:
		check(absf(prev.get(spot,0.)-now[spot])<=dt*3.6+.001,"A competing lamp popped instead of fading")
	check(maps().size()<=16,"Restaurant exceeded two overlap tiles")
	return now

func panel(x:float) -> SpotLight3D:
	for lamp in room.shadow_candidates:
		if lamp.position.x==x and lamp.position.z==1.5:return lamp
	return null

func kitchen() -> Dictionary:
	var layout:={"width":44,"height":18,"walls":[],"cells":[],"objects":[]}
	for x in layout.width:
		for y in layout.height:
			layout.cells.append({"x":x,"y":y,"roomTag":"kitchen","surfaceId":"quarry-tile"})
	for x in range(12,34,3):
		layout.objects.append({"id":"hood"+str(x),"definitionId":"range","x":x,"y":0,"rotation":0})
	return layout

func fixed_pools() -> void:
	var cache:=room.fixed_shadows
	var layout:=kitchen()
	for x in range(1,41,5):
		for y in range(5,15,5):
			layout.objects.append({"id":"table%d-%d"%[x,y],"definitionId":"table-four","x":x,"y":y,"rotation":0})
	room.stage(layout,{},true)
	var slices:=0
	var micros:=0
	while room.prepared_room:
		var bake:bool=room.prepared_room.phase==3
		var start:=Time.get_ticks_usec()
		room.furnish_slice(600)
		if bake:
			slices+=1
			micros+=Time.get_ticks_usec()-start
	check(cache.lamps.size()==room.overhead.size()+room.weather.windows.size(),"The cache skipped fixed sources")
	check(cache.entries.size()>16 and cache.layer.multimesh.instance_count==cache.entries.size(),"Distant furniture was limited to the moving atlas")
	check(cache.atlas==null and not cache.blockers,"The bake kept its CPU image or geometry alive")
	var version:=cache.revisions
	var faded:=0
	var frame_time:=0
	for i in 300:
		room.lens.look_at_from_position(Vector3(11.,1.6,4.5),Vector3(11.+8.*cos(i*.025),.75,4.5+4.*sin(i*.025)))
		var tick:=Time.get_ticks_usec()
		room._check_frontage(1./60.)
		frame_time+=Time.get_ticks_usec()-tick
		var fixed:=0
		var replaced:=0
		for light:Light3D in cache.entries:
			var strength:float=cache.entries[light].data.b
			if not light.shadow_enabled:
				if light.visible and light.light_energy>0.:check(strength>0.,"An unselected light lost its furniture shadow")
				fixed+=1
			elif light.shadow_opacity>.81999:
				check(strength<.0001,"Fully shadowed geometry was darkened twice")
				replaced+=1
			else:
				faded+=1
				var expected:=minf(.36,light.light_energy*.14)*(1.-light.shadow_opacity/.82)
				check(absf(strength-expected)<.0001,"Cached and real shadows did not crossfade together")
		check(fixed>0 and replaced>0,"No nearby/distant shadow split")
	check(faded>0 and version==cache.revisions,"Camera motion rebuilt the cache or skipped the blend")
	for i in 50:room._check_frontage(.016)
	var writes:=cache.writes
	for i in 90:room._check_frontage(.016)
	check(cache.writes==writes,"Stationary frames wrote new shadow data")
	var count:=cache.entries.size()
	room.diners.positions_key+=1
	room._check_frontage(.016)
	check(cache.revisions==version+1,"A changed table arrangement retained stale silhouettes")
	Video.values.shadows=2
	room.refresh_lighting()
	check(not cache.layer and not cache.entries,"Lower settings retained the cached layer")
	print("Fixed pools ",count,", bake slices ",slices,", sliced work us ",micros,", 300 camera samples us ",frame_time)

func run() -> void:
	Video.values={"fps":60,"vsync":false,"lighting":3,"shadows":3,"reflections":0}
	room.playable=true
	root.add_child(room)
	room.set_process(false)
	room.eye_level(true)
	var layout:=kitchen()
	room.stage(layout)
	room.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	var anchor:=room.shadow_owner
	var left:=panel(2.)
	var right:=panel(20.)
	check(anchor and left and right and room.shadow_candidates.size()>25,"Expected a full kitchen lighting grid")
	check(not Video.rt_mask() and not room.hardware.effect,"Fixture shadows should work without RT")
	room.lens.look_at_from_position(Vector3(6.5,1.5,1.5),Vector3(2.,.88,1.5))
	room._process(.016)
	await process_frame
	check(left.shadow_enabled and maps().size()>8 and maps().size()<=14,"The frame update missed the visible worktop")
	for i in 4:check(room.viewport_3d.get_positional_shadow_atlas_quadrant_subdiv(i)==Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4,"Uneven fixture map resolution")
	# More than three other lamps are closer, including several behind us.
	for i in 25:
		var distance:=4.5+.25*i
		room.lens.look_at_from_position(Vector3(2.+distance,1.5,1.5),Vector3(2.,.88,1.5))
		room._check_frontage(.08)
		check(left.shadow_enabled and left.shadow_opacity>.81,"Lost the worktop while backing away at %s m"%distance)
		check(anchor==room.shadow_owner and anchor.shadow_enabled and maps().size()<=16,"Walk broke the map budget")
	var previous_maps:=weights()
	room.lens.look_at(Vector3(20.,.88,1.5))
	room._check_frontage(.02)
	previous_maps=steady(previous_maps,.02)
	check(left.shadow_enabled and left.shadow_opacity<.82 and left.shadow_opacity>0.,"Turn snapped the old map off")
	for i in 38:
		room._check_frontage(.016)
		previous_maps=steady(previous_maps,.016)
	check(not left.shadow_enabled and right.shadow_enabled and right.shadow_opacity>.81,"Turning in place did not follow the visible aisle")
	check(maps().size()==14,"Ultra should light fourteen real pools once the turn settles")
	var held:=maps()
	for i in 90:
		room.lens.position.x=12.5+.12*sin(i*.13)
		room._check_frontage(.016)
		check(maps()==held,"A small sway reshuffled same-priority maps")
	room.preview_dimmer(.15)
	room._check_frontage()
	check(maps()==held and room.shadow_owner==anchor,"Dimmer switched shadows")
	for quality in [2,1,0]:
		Video.values.shadows=quality
		room.refresh_lighting()
		room._check_frontage()
		check(not maps() and room.viewport_3d.positional_shadow_atlas_size==0,"Lower shadow tier retained restaurant maps")
	Video.values.shadows=3
	for mode in [0,1,2,3]:
		Video.values.lighting=mode
		room.refresh_lighting()
		room._check_frontage()
		check(maps().size()==(14 if mode else 0) and right.shadow_enabled==(mode>0),"Wrong coverage at lighting tier %s"%mode)
		check(room.viewport_3d.positional_shadow_atlas_size==(2048 if mode else 0),"Wrong restaurant atlas size")
	room.eye_level(false)
	check(maps()==[anchor] and not room.fixture_shadows.active,"The overhead view kept first-person maps")
	room.eye_level(true)
	# A different camera sees the kitchen through the street-facing window.
	# Isolate one pool to measure its fade independently of other panels.
	for lamp in room.overhead:lamp.visible=lamp in [anchor,right]
	var trip:=Trip.new()
	root.add_child(trip)
	trip.add_child(trip.street)
	trip.street.add_child(trip.street.stage)
	trip.street.add_child(trip.street.lens)
	var entry:=Threshold.new()
	entry.setup(trip)
	entry.waiting_at_door=true
	entry.staged=room
	entry.ready_room=true
	entry.visible_shop=Threshold.Front.new()
	entry.visible_shop.leaf=Node3D.new()
	entry.visible_shop.add_child(entry.visible_shop.leaf)
	entry.add_child(entry.visible_shop)
	# A narrow legacy parcel scales the venue horizontally. Measure the
	# fade in street metres even though the floor plan uses larger spans.
	room.room.transform=Transform3D(Basis(Vector3.UP,PI*.5).scaled(Vector3(.65,1.,.65)),Vector3(-80.,0.,47.))
	var previous:=1.
	for distance in [10.,11.,12.,13.,14.5]:
		var target:=room.room.to_global(Vector3(20.,.88,1.5))
		trip.street.lens.look_at_from_position(target+Vector3(0.,.62,-distance),target)
		for i in 22:entry._process(.016)
		check(trip.street.stage.positional_shadow_atlas_size==2048,"Street lost the restaurant atlas")
		if distance<14.:
			check(right.shadow_enabled and right.shadow_opacity>0. and right.shadow_opacity<=previous,"Incorrect translated street range")
			check((right.shadow_opacity>.81)==(distance<=11.),"Incorrect edge fade")
			previous=right.shadow_opacity
		else:check(maps()==[anchor],"Distant street camera retained nearby maps")
	Video.values.shadows=0
	room.refresh_lighting()
	entry._process(1.)
	check(not maps() and trip.street.stage.positional_shadow_atlas_size==0,"Street ignored a shadow setting change")
	trip.free()
	Video.values.shadows=3
	room.room.transform=Transform3D.IDENTITY
	# A layout change must release the old lights. A sealed partition
	# blocks the sightline, but opening a service door restores it.
	for opening in ["solid","service-door"]:
		layout.walls=[]
		for y in layout.height:
			layout.walls.append({"x":30,"y":y,"edge":"west","openingType":opening if y==3 else "solid","wallStyleId":"painted-plaster"})
		room.stage(layout)
		check(not room.fixture_shadows.active,"Rebuilt room retained old lights")
		right=panel(20.)
		room._check_frontage()
		check(right.shadow_enabled==(opening=="service-door"),"Unexpected shadow selection through "+opening)
	layout.walls=[]
	for x in range(7,13):
		layout.walls.append({"x":x,"y":0,"edge":"north","openingType":"window" if x<12 else "door","wallStyleId":"painted-plaster"})
	room.stage(layout)
	room.weather.update(room,{"localTime":"12:00"})
	room.lens.look_at_from_position(Vector3(5.5,1.62,3.),Vector3(5.5,.9,1.2))
	room._check_frontage(.016)
	check(room.weather.windows.size()>=2 and room.weather.windows.any(func(l):return l.shadow_enabled),"Daylight at a window lost its own raster shadow")
	room.weather.update(room,{"localTime":"01:00"})
	for i in 32:room._check_frontage(.016)
	check(room.weather.windows.all(func(l):return not l.shadow_enabled),"Night retained daylight shadow maps")
	fixed_pools()
	room.queue_free()
	await process_frame
	if not failed:print("PASS Ultra raster shadows, fourteen sources, two overlap tiles, smooth turns, street camera, dividers and lower tiers")
	quit(1 if failed else 0)
