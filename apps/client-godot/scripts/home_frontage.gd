extends Node
## Bind the interior controls to the already streamed city block. Entering a
## home changes input and multiplayer presence, not the district instance.
const Room=preload("res://scripts/home_room.gd")
const Street=preload("res://scripts/commute_street.gd")
const StreetPlayers=preload("res://scripts/street_players.gd")
const Jobs=preload("res://scripts/frame_jobs.gd")
var builder
var street:Street
var origin:Dictionary
var turn:=0.
var level:=-1
var first:=false
var pending_exterior:Dictionary
var committed:Dictionary={}
var observers:StreetPlayers
var exit_path:Array[Vector3]=[]
var opening:=false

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
				if street.entering_door.x<0:street.position_2d=Street.door(lot)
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
	preview.listener_id=builder.game.bootstrap.character.get("id","")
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
	if is_instance_valid(builder.get("session")):
		observers=StreetPlayers.new()
		add_child(observers)
		observers.watch_frontage(street)
		builder.session.frontage=self
	builder.interactions.district=street
	turn=PI if lot.facing<0 else 0.
	if street.entering_door.x>=0:
		# The visit supplies the unoccupied landing tile. Keep looking
		# in the same world direction after crossing the selected threshold.
		builder.view.yaw=wrapf(street.yaw-turn,-PI,PI)
		builder.view.pitch=street.pitch
		if is_instance_valid(builder.view.front_leaf) and street.entering_door==Vector2i(2,builder.draft.entry.x):
			builder.view.front_leaf.swing(true,1.)
		street.entering_door=Vector2i(-1,-1)
		builder.view.eye_camera()
		builder.aim()
	committed=builder.draft.state.get("snapshot",{})
	street.frozen=true
	street.process_mode=Node.PROCESS_MODE_DISABLED
	street.district.process_mode=Node.PROCESS_MODE_PAUSABLE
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
	if "viewport_3d" in builder.view:
		street.bind_world(builder.view)
		builder.view.room.transform=Transform3D.IDENTITY
		builder.view.renderer.show()
	else:street.district.reparent(builder.view.room,false)
	builder.view.outdoor_light(street.sky_conditions)
	# Recheck sightlines on movement, turns, edits and floor changes.
	builder.stage.draw.connect(sync_view)
	# Camera-only changes (including photo mode) may skip UI redraws.
	# Check the final lens before rendering even when local traffic sleeps.
	RenderingServer.frame_pre_draw.connect(refresh_exterior)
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
	street.position_2d=Street.door(origin)
	street.deliver_paper()
	if street.car and street.parking.get("kind")=="garage" and street.parking.placeId==origin.id:
		street.parking=Street.garage_slot(origin)
		street.park_model(street.parking)
	street.replace_front(origin,origin.id,{},true)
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
	return first and (street.district.visible or not street.pending.is_empty() or (street.nearby_cabin() and level==0))

func looking_out() -> bool:
	if not first or not is_instance_valid(street) or not street.district.visible or not builder.view.is_visible_in_tree():return false
	return needs_exterior()

func needs_exterior() -> bool:
	var view=builder.view
	if exit_path or view.has_meta("loading_phase") or view.lens.projection!=Camera3D.PROJECTION_PERSPECTIVE:return true
	if view is Room:
		# The district shares a World3D, but the player's own floor, lights
		# and camera have a separate root. Never suppress a shared root or
		# a secondary capture, or look through a hole in an upper floor.
		if street.district.is_ancestor_of(view.room) or view.mirrors.active:return true
		if view.viewport_3d.get_camera_3d()!=view.lens or street.stage.render_target_update_mode!=SubViewport.UPDATE_DISABLED:return true
		if not view.canopy.visible or (level>0 and builder.draft.steps.has_area()):return true
	return view.get("open_site") or view.street_sight.can_see(view.lens,view.map_size,view.WALL_HEIGHT)

func refresh_exterior() -> void:
	if not is_instance_valid(street) or not is_inside_tree():return
	var show_street:=first and needs_exterior()
	if street.district.visible!=show_street:street.district.visible=show_street
	set_process(needs_work())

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
	outside.levels=snapshot.levels.map(func(storey):
		var elevation:={"windows":storey.windows}
		for key in ["gaps","shell","cover"]:
			if storey.has(key):elevation[key]=storey[key]
		return elevation)
	return outside

# Keep the room, player input owner and street camera in the same scene
# until the last stride is complete, including when E was used at reach.
func walk_out() -> bool:
	var view=builder.view
	if not street or not first or level or not view is Room or not exit_path.is_empty():return false
	var key:Vector2i=view.exit_door
	var gates:=street.house_entrances(origin,true)
	if not gates.has(key):return false
	var gate:Transform2D=gates[key]
	street.leave_house(origin,key,view.yaw,view.pitch)
	var landing:=street.position_2d
	if not street.walkable(landing) or landing.distance_to(gate.origin)>1.:
		builder.say("The doorway is blocked.")
		return true
	opening=key==Vector2i(2,builder.draft.entry.x) and is_instance_valid(view.front_leaf)
	view.walking_out=opening
	var height:=Room.Walking.EYE+street.ground_height()
	exit_path.assign([Vector3(gate.origin.x,height+Street.Block.Facade.FLOOR,gate.origin.y),
		Vector3(landing.x,height,landing.y)])
	street.district.show()
	builder.pending=true
	set_process(true)
	return true

func stride(delta:float) -> void:
	var view=builder.view
	if opening and is_instance_valid(view.front_leaf) and view.front_leaf.angle<.7:
		view.front_leaf.swing(true,delta)
		return
	var lens:Camera3D=view.lens
	var stride_length:float=delta*3.55*street.walk_scale
	while exit_path and stride_length>0.:
		var remaining:=lens.global_position.distance_to(exit_path[0])
		lens.global_position=lens.global_position.move_toward(exit_path[0],stride_length)
		if remaining>stride_length:return
		stride_length-=remaining
		exit_path.pop_front()
	if not exit_path:
		builder.pending=false
		builder.complete_exit()

func _process(delta:float) -> void:
	if not street:return
	if exit_path:
		stride(delta)
		return
	if street.pending:
		var started:=Jobs.start(&"home_block",true)
		street.build_more(1)
		Jobs.finish(&"home_block",started)
	elif street.focused and street.nearby_cabin() and level==0:
		street.prepare_driver()
		if not street.nearby_cabin():street.warm_cabin()
	if first and street.district.visible:
		var elapsed:=street.activity.advance(delta,true)
		if elapsed>0. and observers:observers.animate(elapsed)
	if not needs_work():set_process(false)

func sync_view() -> void:
	if not is_instance_valid(street) or not is_inside_tree():return
	var view=builder.view
	var latest:Dictionary=builder.newer if builder.newer else builder.draft.state
	var snapshot:Dictionary=latest.get("snapshot",{})
	if snapshot and not is_same(committed,snapshot):
		# A saved edit, unlike crossing a door, may actually change mesh data.
		committed=snapshot
		if snapshot.get("buildSite",false):
			for list in [[origin],street.places,street.map_blocks.get(Street.Preparation.cell(origin),[])]:
				for site in list:
					if site.id!=origin.id:continue
					site.snapshot=snapshot
					site.buildSite=true
					site.planWidth=snapshot.width
					site.planHeight=snapshot.height
					site.hasGarage=snapshot.has("garage")
					if site.hasGarage:site.garage=snapshot.garage
					else:site.erase("garage")
			level=-1
			street.refresh_garage()
		street.replace_front(origin,origin.id,snapshot)
		trim_blocks()
	if level!=builder.draft.level or first!=view.eye_view:
		level=builder.draft.level
		first=view.eye_view
		# Only an oversize plan needs a horizontal fit. Ground, storeys,
		# neighbours and the vehicle always keep their true heights.
		var span:Vector2i=builder.draft.limit.size
		var frame:=street.room_frame(origin,span,level)
		if view is Room:
			# The player and block share world coordinates through both doors.
			# Only the orthographic building workspace needs local coordinates.
			view.room.transform=frame if first else Transform3D.IDENTITY
			view.match_site(frame.basis.x.length())
			street.align_district(Transform3D.IDENTITY)
			if first and not exit_path:view.eye_camera()
		else:
			# Standalone viewers may parent the district to their own model.
			street.align_district(frame.affine_inverse())
			if street.car:street.car.scale=Vector3(frame.basis.x.length(),1.,frame.basis.x.length())
		street.activity.fit_window(1.,true)
		if first:
			view.lens.environment.sky=street.lens.environment.sky
			view.lens.environment.background_mode=Environment.BG_SKY
		else:view.lens.environment.background_mode=Environment.BG_COLOR
	refresh_exterior()

func depart() -> Street:
	if not street:return null
	if RenderingServer.frame_pre_draw.is_connected(refresh_exterior):RenderingServer.frame_pre_draw.disconnect(refresh_exterior)
	set_process(false)
	if observers:
		observers.depart()
		observers.queue_free()
		observers=null
	if is_instance_valid(builder.get("session")):builder.session.frontage=null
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
	if outside.district.get_parent()!=outside.stage:outside.district.reparent(outside.stage,false)
	if outside.cockpit and outside.cockpit.get_parent()==outside.stage:
		outside.cockpit.hide()
		outside.cockpit.reparent(outside.car,false)
	outside.district.process_mode=Node.PROCESS_MODE_INHERIT
	outside.align_district(Transform3D.IDENTITY)
	outside.activity.fit_window(1.,false)
	if outside.car:outside.car.scale=Vector3.ONE
	outside.district.show()
	var aligned:=Time.get_ticks_usec()
	var lots:Array=outside.map_blocks.get(Street.Preparation.cell(origin),[])
	if builder.get("admission")=="invite":lots=lots+outside.places
	outside.replace_front(origin,"",exit_snapshot(lots))
	var active=builder.view
	if active is Room and builder.get("admission") in ["owner","key"] and not builder.newer and not active.draft.level and active.eye_view:
		# The owner or a permanent keyholder can turn straight back around.
		# End the visit, release actors and retain only the room in the block.
		builder.hide()
		active.stow(builder.interactions)
		active.reparent(outside,false)
		outside.retained_room=active
		outside.light_states[origin.id]=active.dark_floors.duplicate(true)
		outside.show_room(origin,active)
	elif "room" in builder.view:
		active.room.hide()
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
