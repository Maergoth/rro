extends SceneTree
## Headless approach, cancellation, fresh authorization and dense handoff.
const Threshold=preload("res://scripts/home_threshold.gd")
const Room=Threshold.Room
const Jobs=Threshold.Jobs
const Video=preload("res://scripts/video_settings.gd")
var failed:=false

class Street extends Node3D:
	var lens:=Camera3D.new()
	var stage:=SubViewport.new()
	var street_sky:=Environment.new()
	var street_atlas:=0
	var light_states:={}
	var retained_room
	var ground_id:=""
	var position_2d:=Vector2(2.,.6)
	var entering_door:=Vector2i(2,28)
	var walk_scale:=1.
	var shown:=0
	var driving:=false
	var arrival:=false

	func ground_height() -> float:return 0.
	func point(_place) -> Vector2:return position_2d
	func room_frame(_place,_size) -> Transform3D:return Transform3D.IDENTITY
	func show_room(place,view) -> void:
		ground_id=place.id if view else ""
		if view:
			shown+=1
			view.room.transform=Transform3D(Basis.IDENTITY,Vector3(5.,0.,2.))
			view.outdoor_light({"localTime":"15:00"})

class Trip extends Node:
	var street:=Street.new()
	var game:={"bootstrap":{"character":{"id":"visitor"}}}
	var entered:=false
	var leaving:=false
	var loading:=false
	func cross_door(_session) -> void:entered=true

class Driveway extends Threshold:
	func nearest() -> Dictionary:return candidate

var trip:=Trip.new()
var threshold:=Threshold.new()

func check(ok:bool,message:String) -> void:
	if not ok:
		failed=true
		push_error(message)

func parking_report() -> void:
	var gate:=Driveway.new()
	gate.trip=trip
	trip.add_child(gate)
	gate.set_process(false)
	gate.candidate={"id":"house","ownerId":"host","mine":true}
	var walker:={"waiting":false,"last_report":Time.get_ticks_msec()*.001,"last_point":trip.street.position_2d,"last_on_foot":false}
	trip.street.driving=true
	check(gate.can_approach(walker),"Owner cannot prepare a home while driving")
	trip.street.arrival=true
	check(not gate.can_approach(walker),"A parking animation can race the last driving report")
	trip.street.arrival=false
	trip.street.driving=false
	check(not gate.can_approach(walker),"Parking invalidates the driver's old presence")
	gate.received(false,{},409,gate.candidate,walker.last_report)
	walker.last_on_foot=true
	check(not gate.can_approach(walker),"A stale report must not trigger repeat requests")
	walker.last_report+=.1
	check(gate.can_approach(walker),"Fresh walking presence must clear a parking conflict")
	gate.received(false,{},403,gate.candidate,walker.last_report)
	walker.last_report+=.1
	check(not gate.can_approach(walker),"An access denial should still back off")
	gate.free()

func wall_snapshot(view:Room) -> Array:
	var result:=[]
	for item in view.walls:result.append([item[0].transform,item[1],item[2]])
	return result

func return_visit(view:Room,place:Dictionary,session:Dictionary,draft:Room.Draft) -> void:
	# Reuse the dense floor, with the two family rigs and a visiting player.
	var prior:=view.motion.map
	var rev:=view.ray_layout
	var boxes:int=prior.boxes.size()
	var actions:={"shades":{}}
	view.stow(actions)
	check(view._same_ground(draft),"Exiting invalidated the unchanged downstairs plan")
	threshold.staged=view
	threshold.candidate=place
	threshold.cursor=-1
	draft.state.home.parents=[{"name":"Mom","x":5.5,"y":4.5,"yaw":0.},{"name":"Dad","x":8.5,"y":4.5,"yaw":0.}]
	session.people=[{"id":"host","displayName":"Parker","appearance":{"creator":view.appearance.visitor("host",0)},"x":10.,"y":3.,"yaw":0.},
		{"id":"visitor","x":2.,"y":6.},{"id":"upstairs","floor":1,"x":5.,"y":7.}]
	threshold.unlock(session)
	check(threshold.clothing!=null,"Admission did not begin preparing nearby outfits")
	var frames:=0
	while threshold.clothing:
		await process_frame
		var count:int=view.renderer.wardrobe_templates.size()
		threshold.step(0.)
		frames+=1
		check(view.renderer.wardrobe_templates.size()<=count+1 and not view.actors,"Wardrobe was not sliced or started an early visit")
	var warmed:Dictionary=view.renderer.wardrobe_templates.duplicate()
	check(frames>1 and warmed.size()>1,"No clothing installed before crossing")
	check(threshold.take(session)==view,"Lost retained room at doorway")
	view.setup(draft)
	view.occupants(session.people,"visitor")
	check(view.actors.size()==3 and view.renderer.wardrobe_templates==warmed,"Admission had to decode a parent or visitor outfit again")
	check(is_same(prior,view.motion.map) and view.ray_layout==rev and prior.boxes.size()==boxes+2,"Return rebuilt the room or dropped parent collision")
	view.stow(actions)
	check(not view.actors and prior.boxes.size()==boxes and view._same_ground(draft),"Repeated visits accumulate actors or collision")
	draft.state.home.erase("parents")
	session.people=[]

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(1)
		return
	create_timer(35.).timeout.connect(quit.bind(1))
	run.call_deferred()

func run() -> void:
	var folder:=OS.get_environment("RRO_HOUSING_TEST_ROOT")
	if not folder:folder="run/housing-test"
	if not folder.is_absolute_path():folder="res://../../"+folder
	var path:=folder.path_join("furnished-tower.json")
	if not FileAccess.file_exists(path):
		push_error("Run node tools/three/home-fixtures.mjs before checking home staging.")
		quit(1)
		return
	var full=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not full is Dictionary or not full or not preload("res://scripts/api_client.gd").unpack_home(full):
		push_error("Generate the home fixtures first")
		quit(1)
		return
	var layout:Dictionary=full.home.layout
	for floor_data in layout.upperFloors:floor_data.objects=[]
	# The tower fixture is an open building site. Enclose this floor to
	# exercise actual interior fixtures, a door, windows and tiled shadows.
	for tile in layout.cells:
		tile.erase("unfinished")
		for side in ["west","east","north","south"]:
			if side=="west" and tile.x!=0 or side=="east" and tile.x!=layout.width-1:continue
			if side=="north" and tile.y!=0 or side=="south" and tile.y!=layout.height-1:continue
			var kind:="door" if tile.x==28 and side=="south" else "window" if side=="north" and int(tile.x)%8==4 else "solid"
			layout.walls.append({"x":tile.x,"y":tile.y,"edge":side,"wallStyleId":"painted-plaster","openingType":kind})
	layout.objects=[{"id":"bath","definitionId":"brook-bath","x":2,"y":2,"rotation":0}]
	for i in 999:
		layout.objects.append({"id":"p"+str(i),"definitionId":"corded-pouf","x":18+i%28,"y":floori(i/28.),"rotation":0})
	var ground:=layout.duplicate()
	ground.erase("upperFloors")
	var place:={"id":full.home.siteId,"ownerId":"host"}
	var preview:={"version":full.version,"inventory":[],"home":{"siteId":place.id,"layout":ground},
		"furniture":full.furniture.filter(func(def):return def.id in ["brook-bath","corded-pouf"])}
	var session:={"version":full.version,"ownerId":"host","people":[],"data":full}
	Video.read_preferences(ConfigFile.new(),root)
	Video.preset("Ultra")
	root.add_child(trip)
	trip.add_child(trip.street)
	trip.street.add_child(trip.street.lens)
	trip.street.add_child(trip.street.stage)
	parking_report()
	threshold.trip=trip
	trip.add_child(threshold)
	threshold.set_process(false)
	threshold.prepare(place,preview)
	check(not threshold._furnish_until(1) and not trip.street.shown,"Partially prepared floor became visible")
	var interrupted:WeakRef=weakref(threshold.staged)
	threshold.discard()
	await process_frame
	check(not interrupted.get_ref() and not threshold.staged,"Discarded shell retained nodes")
	# An admission reply supersedes the stale partial room.
	threshold.prepare(place,preview.merged({"version":full.version-1},true))
	while not threshold.staged._wall_pieces and threshold.staged.approach==Room.Approach.SHELL:
		await process_frame
		threshold._furnish_until(1)
	var wall:WeakRef=weakref(threshold.staged._wall_pieces.values().front().front())
	threshold.doorway=place
	threshold.handle=Transform2D(0.,Vector2(2.,0.))
	var old:=threshold.staged
	threshold.step(.016)
	check(not trip.entered and not threshold.unlocked,"A pending room admitted a visitor")
	session.people=[{"id":"host","appearance":{"creator":old.appearance.visitor("host",0)}}]
	threshold.unlock(session)
	check(threshold.staged!=old and threshold.matches(session) and old.is_queued_for_deletion(),"Stale request won on version race")
	check(threshold.clothing!=null,"Missing wardrobe request for the replacement room")
	await process_frame
	check(not wall.get_ref(),"Superseded wall survived cancellation")
	threshold.discard()
	check(not threshold.clothing,"Cancelled wardrobe retained the departed room")
	session.people=[]
	threshold.unlocked={}
	var prepare_start:=Time.get_ticks_usec()
	threshold.prepare(place,preview)
	var prepare_time:=Time.get_ticks_usec()-prepare_start
	threshold.unlock(session)
	var samples:=[]
	var max_items:=0
	var shell:=0
	var masks:=0
	var peaks:={}
	var begin:=Time.get_ticks_usec()
	while threshold.cursor>=0:
		await process_frame
		var cursor:=threshold.cursor
		var phase:String=Room.Approach.keys()[threshold.staged.approach]
		if threshold.staged.prepared_room:phase="shell-"+str(threshold.staged.prepared_room.phase)
		elif phase=="COLLISION" and threshold.cursor<layout.objects.size():phase="pieces"
		if threshold.staged.prepared_room:shell+=1
		if threshold.staged.fixed_shadows.atlas:masks+=1
		var start:=Time.get_ticks_usec()
		if samples.size()<5:threshold.build_more()
		else:threshold.step(0.)
		samples.append(Time.get_ticks_usec()-start)
		peaks[phase]=maxi(peaks.get(phase,0),samples.back())
		check(Jobs.frame==Engine.get_process_frames() and Jobs.spent>0,"Home work bypassed the frame budget")
		if threshold.cursor>=0:
			max_items=maxi(max_items,threshold.cursor-cursor)
			check(not trip.street.shown and not trip.entered,"Building leaked through the door")
	var elapsed:=Time.get_ticks_usec()-begin
	var view:=threshold.staged
	var walls:=wall_snapshot(view)
	check(shell>=2 and masks>0 and max_items>0 and max_items<1000,"Missing shell, furnishing or mask slicing")
	if not view.fixed_shadows._last:
		push_error("Missing mask for "+str(view.overhead.size())+" lamps")
		quit(1)
		return
	check(trip.street.shown==1 and view.furnishings.get_child_count()==1000 and view.basins.size()==1 and view.targets.size()==1000,"Missing dense furniture or bath markers")
	var request:={}
	check(threshold.cached_entry(place,request)==preview and request.stagedVersion==full.version,"Cached wrong doorway data")
	var draft:=Room.Draft.new()
	draft.setup(full)
	var collision:=view.motion.map
	var prior:=view.fixed_shadows._last.pixels
	check(collision==draft.collision(),"Staged collision differed from authoritative plan")
	var rev:=view.ray_layout
	var prior_bath:Node=view.furnishings.get_node("bath")
	var stale:=Room.Draft.new()
	stale.setup(full.duplicate(true))
	stale.plan.objects[1].x+=.5
	check(not view._same_ground(stale),"Mismatched object layout accepted")
	stale.setup(full.duplicate(true))
	stale.state.version+=1
	check(not view._same_ground(stale),"Different revision accepted")
	check(threshold.take(session)==view,"Did not adopt completed floor")
	view.walk_scale=1.1
	var start:=Time.get_ticks_usec()
	view.setup(draft)
	var adoption:=Time.get_ticks_usec()-start
	check(is_same(collision,view.motion.map) and is_equal_approx(view.motion.map.speed,4.8*1.1) and view.ray_layout==rev,
		"Unnecessary rebuilding or missing player movement bonus")
	check(view.draft.floors.size()==20 and view.basins.values()==[prior_bath] and view.fixed_shadows._last.pixels==prior,"Admission dropped upstairs data, basin or floor shadows")
	start=Time.get_ticks_usec()
	view.refresh()
	var rebuild:=Time.get_ticks_usec()-start
	check(view.motion.map==collision and view.fixed_shadows._last.pixels==prior,"Full refresh changed collision or projected shadows")
	samples.sort()
	print("Home 1000 pieces, us ",JSON.stringify({"prepare":prepare_time,"frames":samples.size(),"shell":shell,"masks":masks,"p50":samples[samples.size()>>1],
		"p95":samples[floori(samples.size()*.95)],"peak":samples.back(),"peaks":peaks,"wall":elapsed,"handoff":adoption,"refresh":rebuild}))
	await return_visit(view,place,session,draft)
	view.free()
	threshold.unlocked={}
	threshold.prepare(place,preview)
	var early:=threshold.take(session)
	early.setup(draft)
	early.perspective(true)
	check(not early.prepared_room and early.placements.size()==1000 and early.motion.map==draft.collision(),"Direct early admission lost a partial room")
	check(wall_snapshot(early)==walls,"Staging changed wall poses")
	check(early.fixed_shadows._last.pixels==prior,"Staging changed floor mask pixels")
	early.free()
	trip.free()
	await process_frame
	if not failed:print("PASS cancelled, stale, admitted and interrupted home staging, wardrobe and repeat visits")
	quit(1 if failed else 0)
