extends SceneTree
## Headless. Use the real kitchen grid, range hoods, camera and settings.
const Video=preload("res://scripts/video_settings.gd")
const Threshold=preload("res://scripts/restaurant_threshold.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var failed:=false

class Street extends Node3D:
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
	return room.overhead.filter(func(spot):return spot.shadow_enabled)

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
	check(left.shadow_enabled and maps().size()==4,"The frame update missed the visible worktop")
	# More than three other lamps are closer, including several behind us.
	for i in 25:
		var distance:=4.5+.25*i
		room.lens.look_at_from_position(Vector3(2.+distance,1.5,1.5),Vector3(2.,.88,1.5))
		room._check_frontage(.08)
		check(left.shadow_enabled and left.shadow_opacity>.81,"Lost the worktop while backing away at %s m"%distance)
		check(anchor==room.shadow_owner and anchor.shadow_enabled and maps().size()<=4,"Walk broke the map budget")
	room.lens.look_at(Vector3(20.,.88,1.5))
	room._check_frontage(.02)
	check(left.shadow_enabled and left.shadow_opacity<.82 and left.shadow_opacity>0.,"Turn snapped the old map off")
	for i in 32:
		room._check_frontage(.016)
		check(maps().size()<=4,"Exceeded four maps mid-turn")
	check(not left.shadow_enabled and right.shadow_enabled and right.shadow_opacity>.81,"Turning in place did not follow the visible aisle")
	var steady:=maps()
	room.preview_dimmer(.15)
	room._check_frontage()
	check(maps()==steady and room.shadow_owner==anchor,"Dimmer switched shadows")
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
		check(maps().size()==(4 if mode else 0) and right.shadow_enabled==(mode>0),"Wrong coverage at lighting tier %s"%mode)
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
		entry._process(1.)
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
	room.queue_free()
	await process_frame
	if not failed:print("PASS Restaurant worktop shadows, turns, range fade, settings, street camera, dividers and four-map cap")
	quit(1 if failed else 0)
