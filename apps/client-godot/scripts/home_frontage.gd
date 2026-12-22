extends Node
## The saved block doubles as the view out of the house. Only the district
## geometry crosses the threshold. Simulation and input belong to one side.
const Street=preload("res://scripts/commute_street.gd")
var builder
var street:Street
var origin:Dictionary
var turn:=0.
var level:=-1
var first:=false
var exit_block:Street.Block
var exit_lots:Array
var pending_exterior:Dictionary
var committed:Dictionary={}

func setup(owner_builder,arrival) -> void:
	set_process(false)
	builder=owner_builder
	var home:Dictionary=builder.draft.state.home
	if is_instance_valid(arrival):
		for lot in arrival.places:
			if lot.id==home.siteId:
				street=arrival
				street.hide()
				street.reparent(self,false)
				street.position_2d=Street.door(lot)
				street.destination={}
				street.free_roam=true
				street.manual()
				street.replace_front(lot,lot.id)
				install(lot)
				# A traveller can reach the door before the last scenery request
				# returns. Its callback belongs to the now closed travel screen.
				if not street.map_blocks.has(street.last_block):
					builder.game.api.post_json("/v1/commute",{"action":"chunks","regionId":street.region,
						"x":street.position_2d.x,"z":street.position_2d.y},fill_front)
				return
		arrival.queue_free()
	builder.game.api.post_json("/v1/commute",{"action":"frontage","regionId":home.regionId,"originId":home.siteId},received)

func fill_front(ok:bool,data:Dictionary,_code:int) -> void:
	if ok and is_inside_tree() and is_instance_valid(street):
		street.update_chunks(data)
		trim_blocks()

func received(ok:bool,data:Dictionary,_code:int) -> void:
	if not is_inside_tree() or not ok or data.origin.id!=builder.draft.state.home.siteId:return
	data.character_look=builder.game.bootstrap.character.get("appearance",{})
	var preview:=Street.new()
	add_child(preview)
	if not await preview.load_download(data,true):return
	if not is_inside_tree() or data.origin.id!=builder.draft.state.home.siteId:
		preview.queue_free()
		return
	await preview.warm_frontage()
	if not is_inside_tree() or not is_instance_valid(preview):return
	street=preview
	install(data.origin)

func install(lot:Dictionary) -> void:
	origin=lot
	builder.interactions.district=street
	turn=PI if lot.facing<0 else 0.
	if street.entering_door.x>=0:
		# The visit supplies the unoccupied landing tile. Keep looking
		# in the same world direction after crossing the selected threshold.
		builder.view.yaw=wrapf(street.yaw-turn,-PI,PI)
		builder.view.pitch=street.pitch
		street.entering_door=Vector2i(-1,-1)
		builder.view.eye_camera()
		builder.aim()
	committed=builder.draft.state.get("snapshot",{})
	street.frozen=true
	street.process_mode=Node.PROCESS_MODE_DISABLED
	street.district.process_mode=Node.PROCESS_MODE_DISABLED
	street.hud.hide()
	street.veil.hide()
	street.update_camera()
	# A hidden preview can otherwise retain full-resolution MSAA targets and
	# resize them on every display settings change. Keep the live sky and car.
	var frame:=street.stage.get_parent() as Control
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	frame.size=Vector2.ZERO
	street.stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
	street.stage.size=Vector2i(2,2)
	street.district.reparent(builder.view.room,false)
	builder.view.outdoor_light(street.sky_conditions)
	# The builder invalidates its stage on movement, turns, edits and floor
	# changes. The static street needs no per-frame observer while idle.
	builder.stage.draw.connect(sync_view)
	builder.view.canopy.visibility_changed.connect(sync_view,CONNECT_DEFERRED)
	builder.view.resized.connect(sync_view,CONNECT_DEFERRED)
	if pending_exterior:
		update_exterior(pending_exterior)
		pending_exterior={}
	sync_view()
	trim_blocks()

func update_exterior(design:Dictionary) -> void:
	# A fast edit can beat the initial frontage download. Only apply committed
	# changes, including after saving a design then discarding a second draft.
	if not street:
		pending_exterior=design
		return
	if origin.get("exterior",{})==design:return
	origin.exterior=design
	for records in [street.places,street.map_blocks.get(Street.Preparation.cell(origin),[])]:
		for place in records:
			if place.id==origin.id:place.exterior=design
	if exit_block:
		exit_block.free()
		exit_block=null
		exit_lots=[]
	street.position_2d=Street.door(origin)
	street.deliver_paper()
	if street.car and street.parking.get("kind")=="garage" and street.parking.placeId==origin.id:
		street.parking=Street.garage_slot(origin)
		street.park_model(street.parking)
	street.replace_front(origin,origin.id)
	level=-1
	sync_view()
	trim_blocks()

func trim_blocks() -> void:
	# Keep the block and its eight neighbours. The saved chunk records remain
	# intact so replace_front() restores the full streaming queue on departure.
	for key:Vector2i in street.batches.keys():
		if (key-street.last_block).length_squared()>2:
			street.batches[key].free()
			street.batches.erase(key)
	for i in range(street.pending.size()-1,-1,-1):
		if (street.pending[i]-street.last_block).length_squared()>2:street.pending.remove_at(i)
	set_process(needs_work())

func needs_work() -> bool:
	# The vehicle is already part of the view out the window. Assemble its
	# hidden driver and dashboard once, only when parked by this entrance.
	# No actors advance and no traffic spawns while the district is asleep.
	return first and (not street.pending.is_empty() or (street.nearby_cabin() and level==0) or
		(not exit_block and street.map_blocks.has(Street.Preparation.cell(origin))))

func exit_snapshot(lots:Array) -> Dictionary:
	var latest:Dictionary=builder.newer if builder.newer else builder.draft.state
	var snapshot:Dictionary=latest.get("snapshot",{})
	if builder.get("admission")!="invite":return snapshot
	# A one-use invitation is spent on entry. Restore the public address
	# and opaque windows before either the cached or live block can show.
	for place in lots:
		if place.id!=origin.id:continue
		place.accessible=false
		place.ownerId=""
		place.name="Private home"
		if not snapshot:snapshot=place.get("snapshot",{})
	if not snapshot:return {}
	var outside:=snapshot.duplicate()
	outside.levels=snapshot.levels.map(func(storey):return {"windows":storey.windows})
	return outside

func prepare_exit() -> void:
	# Keep one extra static block under this bridge. It includes the shell
	# omitted from the window view, and dies with the bridge on cancellation.
	var key:=Street.Preparation.cell(origin)
	exit_lots=street.map_blocks[key].duplicate(true)
	Street.apply_front_snapshot(exit_lots,origin,exit_snapshot(exit_lots).duplicate(true))
	exit_block=Street.Block.new()
	exit_block.hide()
	add_child(exit_block)
	street.build_block(exit_block,key,exit_lots)

func _process(_delta:float) -> void:
	if not street:return
	if street.pending:street.build_more(1)
	elif not exit_block and street.map_blocks.has(Street.Preparation.cell(origin)):prepare_exit()
	elif street.focused and street.nearby_cabin() and level==0:
		street.prepare_driver()
		if not street.nearby_cabin():street.warm_cabin()
	if not needs_work():set_process(false)

func sync_view() -> void:
	if not is_instance_valid(street) or not is_inside_tree():return
	var view=builder.view
	var latest:Dictionary=builder.newer if builder.newer else builder.draft.state
	var snapshot:Dictionary=latest.get("snapshot",{})
	if snapshot and not is_same(committed,snapshot):
		# The occupied block has no shell. Rebuild the hidden exit copy
		# after any committed edit, including stairs, finishes and furniture.
		# Compare references only, never hash the whole layout on mouse look.
		committed=snapshot
		if exit_block:
			exit_block.free()
			exit_block=null
			exit_lots=[]
		set_process(needs_work())
	if level!=builder.draft.level or first!=view.eye_view:
		level=builder.draft.level
		first=view.eye_view
		# Only an oversize plan needs a horizontal fit. Ground, storeys,
		# neighbours and the vehicle always keep their true heights.
		var span:Vector2i=builder.draft.limit.size
		var ratio:=1.
		if origin.has("residential"):
			var garden:Dictionary=origin.get("exterior",{})
			for place in street.map_blocks.get(Street.Preparation.cell(origin),[]):
				if place.id==origin.id:garden=place.get("exterior",{})
			ratio=Street.Block.Facade.parcel_scale(span.x,span.y,garden.get("objects",[]))
		var basis:=Basis(Vector3.UP,turn).scaled(Vector3(1./ratio,1.,1./ratio))
		var front:float=Street.Block.Facade.FRONT if origin.has("residential") else 2.67 if origin.get("exterior") else 3.38
		var anchor:=Vector3(origin.x+Street.Block.door_offset(origin),0.,origin.z+front*origin.facing)
		# Every floor lines up with the ground-floor entrance. The upper
		# floor's spawn point is its stair landing, often several metres away.
		var local:=Vector3((floorf(span.x*.5)+.5)*.5,-Street.Block.Facade.FLOOR-view.WALL_HEIGHT*level,span.y*.5)
		street.align_district(Transform3D(basis,local-basis*anchor))
		# The parcel projection positions the bay, but an actual car must
		# retain its dimensions even when looking out of an oversize plan.
		if street.car:street.car.scale=Vector3(ratio,1.,ratio)
		set_process(needs_work())
		if first:
			view.lens.environment.sky=street.lens.environment.sky
			view.lens.environment.background_mode=Environment.BG_SKY
		else:view.lens.environment.background_mode=Environment.BG_COLOR
	street.district.visible=first and view.street_sight.can_see(view.lens,view.map_size,view.WALL_HEIGHT)

func depart() -> Street:
	if not street:return null
	set_process(false)
	var outside:=street
	street=null
	# This district may have been assembled before a visitor joined a crew.
	var group:Dictionary=builder.group_state
	if group:
		outside.in_crew=group.joined
		var profile:Dictionary=builder.game.bootstrap.character
		var destination:String=group.house.id if group.get("house") and profile.get("homeRegionId")==outside.region else ""
		for place in outside.places:
			if place.kind!="restaurant" or place.mine or place.roleId:continue
			var previous:bool=place.get("crew",false)
			place.crew=destination==place.id
			if place.crew or previous:
				place.accessible=place.crew or (builder.game.bootstrap.get("employment")!=null and (place.serving or place.isNpc))
	var start:=Time.get_ticks_usec()
	outside.district.reparent(outside.stage,false)
	if outside.cockpit and outside.cockpit.get_parent()==outside.stage:
		outside.cockpit.hide()
		outside.cockpit.reparent(outside.car,false)
	outside.district.process_mode=Node.PROCESS_MODE_INHERIT
	outside.align_district(Transform3D.IDENTITY)
	if outside.car:outside.car.scale=Vector3.ONE
	outside.district.show()
	var aligned:=Time.get_ticks_usec()
	var lots:Array=outside.map_blocks.get(Street.Preparation.cell(origin),[])
	if builder.get("admission")=="invite":lots=lots+outside.places
	outside.replace_front(origin,"",exit_snapshot(lots),exit_block,exit_lots)
	var rebuilt:=Time.get_ticks_usec()
	var key:Vector2i=builder.view.exit_door if "exit_door" in builder.view else Vector2i(-1,-1)
	outside.leave_house(origin,key,builder.view.yaw,builder.view.pitch)
	if not outside.walkable(outside.position_2d) and outside.car:
		outside.position_2d=outside.exit_point()
	outside.update_camera()
	outside.nearest()
	outside.hud.refresh(1.)
	outside.hud.show()
	outside.frozen=false
	outside.process_mode=Node.PROCESS_MODE_INHERIT
	outside.stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	var ready_at:=Time.get_ticks_usec()
	var frame:=outside.stage.get_parent() as Control
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var resized:=Time.get_ticks_usec()
	remove_child(outside)
	outside.load_times.exit_us={"align":aligned-start,"rebuild":rebuilt-aligned,"hud":ready_at-rebuilt,"resize":resized-ready_at,"detach":Time.get_ticks_usec()-resized}
	return outside
