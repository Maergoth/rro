extends SceneTree
## Launched by check-city-client.mjs. No system input, user data or saves.
class Client:
	extends "res://scripts/main.gd"
	# A scripted offscreen client remains locally controllable across desktop
	# focus changes. Leave the actual window unfocusable and the mouse alone.
	func simulate_focus() -> void:
		if is_instance_valid(city):city.focused=true

	func _ready() -> void:
		if OS.get_environment("RRO_TEST_CABIN"):
			get_tree().process_frame.connect(simulate_focus)
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		api=RroApiClient.new()
		api.server_url=OS.get_environment("RRO_TEST_URL")
		api.session_token=OS.get_environment("RRO_TEST_TOKEN")
		api.request_failed.connect(func(reason:String):print("City request failed: ",reason))
		add_child(api)
		phone_services=preload("res://scripts/phone_services.gd").new()
		api.add_child(phone_services)
		phone_services.setup(self)
		phone_comms=preload("res://scripts/phone_comms.gd").new()
		api.add_child(phone_comms)
		phone_comms.setup(self)
		if OS.get_environment("RRO_TEST_SHIFT"):
			var health:=preload("res://scripts/health_strip.gd").new()
			api.add_child(health)
			health.setup(self)
			realtime=RroRealtimeClient.new()
			add_child(realtime)
			realtime.snapshot_received.connect(on_realtime_snapshot)
		if not sound.get_parent():add_child(sound)
		theme=make_theme()

func check_builder(city,editor,view) -> void:
	var surroundings=editor.surroundings
	var plan:World3D=view.viewport_3d.find_world_3d()
	var street:World3D=city.district.get_world_3d()
	assert(plan!=street and view.viewport_3d.transparent_bg)
	assert(view.scenery.get_child_count()==0,"A second neighbourhood overlaps the street.")
	assert(surroundings.backdrop.show_behind_parent and surroundings.backdrop.get_parent()==view)
	assert(surroundings.backdrop.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	assert(surroundings.backdrop.texture==city.view.get_texture())
	var local:Vector3=surroundings.local_player
	var point:Vector3=view.room.to_global(local)
	assert(Vector2(point.x,point.z).distance_to(city.player)<.01)
	var angle:float=view.angle
	var pan:Vector3=view.pan
	var zoom:float=view.zoom
	var level:int=editor.draft.level
	var extent:Vector2=view.map_size.max(Vector2(view.site_width,view.site_depth))
	var peak:=0.
	for rotation in [0.,PI*.5,PI,PI*1.5]:
		view.angle=angle+rotation
		view.pan=pan+Vector3(1.5,0.,-1.)
		view.zoom=zoom*.87
		surroundings.set_level(level+1 if rotation>=PI else level)
		view.refresh_camera()
		surroundings.sync_plan()
		var camera:Camera3D=city.view.get_camera_3d()
		assert(camera==surroundings.overview and camera.projection==Camera3D.PROJECTION_ORTHOGONAL)
		var viewport:=Vector2(city.view.size)
		var background:TextureRect=surroundings.backdrop
		assert(background.get_rect().encloses(Rect2(Vector2.ZERO,view.size)))
		# Compare the actual cropped street with the editor's input mapping,
		# including the front corners behind the Harbor Light towers.
		for p in [local,Vector3.ZERO,Vector3(extent.x,0,0),Vector3(0,0,extent.y),Vector3(extent.x,0,extent.y)]:
			var screen:Vector2=view.project_to_floor(p)
			assert(view.on_floor(screen).distance_to(p)<.02)
			var uv:=camera.unproject_position(view.room.to_global(p))/viewport
			var error:float=screen.distance_to(background.position+uv*background.size)
			assert(error<.25,"Street and plan differ by %f px"%error)
			peak=maxf(peak,error)
		if editor==game.current_site:
			editor.rebuild_pins()
			for pin in editor.pins:
				if pin.slot!="space":continue
				var hit:Dictionary=editor.hit_at(pin.point)
				assert(hit.get("slot")=="space" and hit.ref==pin.ref)
	view.angle=angle
	view.pan=pan
	view.zoom=zoom
	surroundings.set_level(level)
	editor.toggle_view()
	assert(view.eye_view and not view.viewport_3d.transparent_bg and not surroundings.backdrop.visible)
	assert(city.view.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	assert(view.viewport_3d.find_world_3d()==street and city.view.get_camera_3d()==city.camera)
	assert(view.viewport_3d.get_camera_3d()==view.lens)
	editor.toggle_view()
	surroundings.sync_plan()
	assert(not view.eye_view and view.viewport_3d.find_world_3d()==plan and surroundings.backdrop.visible)
	assert(view.on_floor(view.project_to_floor(local)).distance_to(local)<.02)
	print("Builder projection maximum error ",peak," px")

# Guests can occupy the curb directly opposite the host. Choose a free
# crossing along that curb. Every step still uses player and moving-car collision.
func crossing_offset(city,door:Vector2) -> Vector2:
	var front:Vector2=city.district.front
	for d in 25:
		var offset:=front.orthogonal()*(ceili(d*.5)*.6*(1. if d%2 else -1.))
		var origin:=door+offset
		var free:=true
		# Our own curbside car is managed separately from guest parking.
		if city.district.car:
			for i in range(6,ceili(door.distance_to(city.player)*4.)):
				if city.district.car.blocks(origin+front*(i*.25)):
					free=false
					break
		if not free:continue
		for parked in city.parked.values():
			var local:Transform3D=parked.transform.affine_inverse()
			for i in range(3,ceili(door.distance_to(city.player)*2.)):
				var point:Vector2=city.district.flat(local*city.district.world(origin+front*(i*.5)))
				if parked.solids[0].grow(.55).has_point(point):
					free=false
					break
			if not free:break
		if free:return offset
	return Vector2.ZERO

var game:=Client.new()

var capture_path:=OS.get_environment("RRO_TEST_CABIN")

func _initialize() -> void:
	root.unfocusable=true
	if DisplayServer.get_name()!="headless":
		root.position=Vector2i(-25000,-25000)
		print("Cabin capture ",capture_path," ",root.unfocusable," ",root.position)
		if capture_path.is_empty() or not root.unfocusable or root.position.x>-10000 or not DirAccess.dir_exists_absolute(capture_path):
			quit(1)
			return
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	create_timer(75.).timeout.connect(quit.bind(1))
	run.call_deferred()

func key(code:int) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	root.push_input(event,true)
	event=event.duplicate()
	event.pressed=false
	root.push_input(event,true)

func inspect(city,expected:Dictionary={}):
	var sign:Dictionary=city.nearest_sign()
	assert(sign and sign.id==expected.get("id",city.district.trip.unit.id),"The spawn should face the nearest apartment sign.")
	key(KEY_E)
	while city.pending or not game.directory_view or game.directory_view.market.loading:await process_frame
	var market=game.directory_view.market
	assert(market.parcel.lot==sign.lot and market.selected==sign.model)
	return market

func walk(city,goal:Vector2) -> bool:
	var start:Vector2=city.player
	var n:=ceili(start.distance_to(goal)/.065)
	for step in range(1,n+1):
		var p:=start.lerp(goal,float(step)/n)
		var next:Vector2=city.district.walk(city.player,p-city.player)
		if next.distance_to(p)>.002:
			print("Walk blocked at ",p," toward ",goal," from ",start," height ",city.district.gallery)
			return false
		city.player=next
		# These simulated steps run between HUD updates.
		if city.destination.get("apartmentFloor"):city.route_guide()
	return true

func enter_apartment(city,lot:Dictionary) -> Array:
	var street=city.district
	var stair=street.active[lot.id].apartments_by_id[lot.id]
	assert(street.tours.has(lot.id),"First apartment absent at %s, ground %s, player %s, landing %s, tours %s"%[
		lot.address,lot.padCm,street.gallery,street.parcels.landings.get(lot.id),street.parcels.tours.get(lot.id)])
	var flat=street.tours[lot.id]
	var turn:float=stair.TURN+.62
	var porch:Vector2=stair.point(2.35,.85)
	var path:=[city.player,Vector2(porch.x,city.player.y),porch,stair.point(-.78,.85),
		stair.point(-.78,turn),stair.point(.78,turn),stair.point(.78,.85),stair.point(0.,.85)]
	for p in path:
		if not walk(city,p):return []
	for i in 18:street.tick(city.player,.02,city.camera)
	if not walk(city,flat.door-Vector2(0.,flat.side*.75)):return []
	if not flat.bounds.has_point(city.player) or absf(street.gallery-flat.base)>.05:return []
	path.reverse()
	return path

func walk_apartment(city,lot:Dictionary) -> bool:
	var path:=enter_apartment(city,lot)
	if not path:return false
	for p in path:
		if not walk(city,p):return false
	return true

# --first-view jp-kanto. RRO_TEST_LATERAL=1 picks the shorter tower
# with an east/west front door. Both routes start at the real listing.
func tower_step(city,target:Vector2) -> bool:
	if not walk(city,target):return false
	var street=city.district
	street.stream(city.player,false,true)
	city.update_camera()
	street.tick(city.player,.02,city.camera)
	return absf(city.camera.position.y-street.gallery-street.EYE)<.01

# The sign can be a long walk from the stair on wide parcels. Report
# intermediate positions at walking speed, including on the return trip.
func tower_approach(city,points:Array) -> bool:
	for target:Vector2 in points:
		var start:Vector2=city.player
		var segments:=ceili(start.distance_to(target)/.3)
		for i in range(1,segments+1):
			if not tower_step(city,start.lerp(target,float(i)/segments)):return false
			await create_timer(.075).timeout
			if not city.connected:return false
	return true

func tower_landing(city,id:String,landing:int) -> bool:
	var street=city.district
	var parcels=street.parcels
	for frame in 240:
		street.stream(city.player,false,true)
		street.tick(city.player,.02,city.camera)
		if parcels.landings.get(id)==landing:
			# Only this landing and the neighbouring units need furniture.
			var loaded:Array=parcels.tours[id]
			return loaded.size()<=3 and id+"/"+str(landing) in loaded
		await process_frame
	print("Landing failed to stream ",id," ",landing," active ",parcels.landings.get(id)," ",parcels.tours.get(id))
	return false

func check_tower(city,market,lateral:bool) -> void:
	var street=city.district
	var lot:Dictionary=city.nearest_sign()
	var floors:=int(lot.stories)
	assert(lot.get("tower") and lot.get("lateral",false)==lateral)
	assert(floors in [5,6,7] if lateral else floors==20)
	assert(market.selected=="studio" and market.parcel.availableUnits.size()==floors-1)
	assert(market.current_unit()==1)
	market.controls.previous_unit.pressed.emit()
	assert(market.current_unit()==floors-1)
	market.controls.unit.pressed.emit()
	assert(market.current_unit()==1)
	market.controls.previous_unit.pressed.emit()
	var label:="%d01"%floors
	assert(market.current_unit()==floors-1 and label in market.controls.unit.text)
	market.controls.tour.pressed.emit()
	while game.directory_view:await process_frame
	assert(city.toured.floor==floors-1 and city.toured.lot==lot.lot and street==city.district)
	assert(city.destination.apartmentFloor==floors-1 and city.destination.building==lot.id)
	var stair=street.active[lot.id].apartments_by_id[lot.id]
	assert(stair.levels==floors)
	var point:=func(x:float,z:float)->Vector2:
		var at:Vector2=stair.point(x,z)
		return Vector2(at.y,-at.x) if lateral else at
	var porch:Vector2=point.call(2.35,.85)
	var corner:=Vector2(city.player.x,porch.y) if lateral else Vector2(porch.x,city.player.y)
	var approach:=[city.player,corner,porch,point.call(0.,.85)]
	var turn:float=stair.TURN+.62
	var steps:=[point.call(0.,.85),point.call(-.78,.85),point.call(-.78,turn),
		point.call(.78,turn),point.call(.78,.85),point.call(0.,.85)]
	var start_level:float=street.active[lot.id].position.y
	assert(await tower_approach(city,approach))
	assert(city.route_guide().contains("Unit "+label))
	for up in [true,false]:
		for i in floors-1:
			for p in steps:assert(tower_step(city,p))
			var landing:=i+1 if up else floors-2-i
			assert(absf(street.gallery-start_level-landing*stair.RISE*2.)<.02,str(landing))
			if up:
				var cue:String=city.route_guide()
				if landing<floors-1:assert(cue.contains("Unit "+label) and cue.contains("Upstairs"),cue)
				else:
					assert(not cue and not city.destination)
					assert("Unit "+label in city.notice.text and "sale sign" in city.notice.text,city.notice.text)
			if landing==floori((floors-1)*.5) or landing==floors-1:assert(await tower_landing(city,lot.id,landing))
			await process_frame
		if not up:break
		# Let the actual door leaf swing, then cross the landing into the flat.
		var top=street.tours[lot.id+"/"+str(floors-1)]
		assert(top.door.distance_to(point.call(0.,0.))<1.)
		for i in 20:street.tick(city.player,.02,city.camera)
		assert(top.rooms[0].front_leaf.angle>.8)
		var inward:Vector2=(Vector2.LEFT if lateral else Vector2.UP)*top.side
		assert(tower_step(city,top.door+inward*.9))
		assert(top.contains(city.player,street.gallery) and absf(street.gallery-start_level-(floors-1)*stair.RISE*2.)<.2)
		if city.reporting:await city.received
		city.report()
		await city.received
		assert(city.connected and top.contains(city.player,street.gallery))
		assert(tower_step(city,steps[-1]))
		steps.reverse()
	approach.reverse()
	assert(await tower_approach(city,approach))
	assert(city.nearest_sign().id==lot.id and not city.owned)
	var back=await inspect(city,lot)
	assert(back.current_unit()==floors-1)
	back.back()
	while game.directory_view:await process_frame
	print("Tokyo tower complete: stairs up and down, unit ",label," and return to ",lot.address)

func check_games(city) -> void:
	var lot:Dictionary=city.district.trip.unit
	var tour=city.district.tours[lot.id]
	var room=tour.rooms[0]
	assert(enter_apartment(city,lot))
	assert(walk(city,tour.point(Vector2(5.5,4.5))))
	var use_piece=func(id:int):
		var target:Vector3=room.room.to_global(room.targets["play-"+str(id)].get_center())
		city.camera.look_at(target)
		assert(city.furniture.target().get("item",{}).get("id")=="play-"+str(id),"Aim "+str(id)+" "+str(city.furniture.target().get("kind")))
		key(KEY_E)
	await create_timer(.5).timeout
	for i in 3:
		var at:Vector2=[Vector2(5.5,4.5),Vector2(3.2,3.9),Vector2(4.8,3.5)][i]
		assert(walk(city,tour.point(at)))
		city.update_camera()
		use_piece.call(i)
		while city.pending:await process_frame
		var panel=city.furniture.parlor
		assert(panel and city.blocked(),city.notice.text)
		while panel.pending:await process_frame
		assert(panel.machine and not panel.ended and not panel.machine.watching,panel.status.text)
		var press:=InputEventKey.new()
		press.keycode=KEY_SPACE
		press.pressed=true
		root.push_input(press,true)
		assert(panel.machine.phase==panel.machine.WINDUP if i==2 else panel.machine.charging,"No input in "+panel.channel.sku)
		await create_timer(.26).timeout
		press=press.duplicate()
		press.pressed=false
		root.push_input(press,true)
		print("Played ",panel.channel.sku," in the city home")
		key(KEY_ESCAPE)
		await process_frame
		assert(not city.furniture.parlor and not city.blocked() and not game.game_menu)
	use_piece.call(7)
	while city.pending:await process_frame
	assert(walk(city,tour.point(Vector2(5.7,5.3))))
	city.update_camera()
	var kitchen=city.furniture.kitchen
	for i in [5,5,6,6,3]:
		use_piece.call(i)
		while city.pending or kitchen.ordering:await process_frame
	assert(city.furniture.seated and kitchen.meal=="Herb omelet",city.notice.text)
	await create_timer(.42).timeout
	use_piece.call(4)
	assert(city.furniture.seated and kitchen.plating and not kitchen.meal)
	assert(not city.notice.text.contains("to a table"),"Carry hint survived plating")
	await process_frame
	use_piece.call(4)
	while kitchen.ordering:await process_frame
	assert(not kitchen.cooked and city.furniture.seated and not kitchen.plating,city.notice.text)
	key(KEY_W)
	while city.furniture.rising:await process_frame
	print("Games and seated breakfast complete")
	await finish()

func check_furniture(city) -> void:
	var lot:Dictionary=city.district.trip.unit
	assert(city.homes.size()==1 and city.homes[0].mine)
	var room=city.district.tours[lot.id]
	var layer=room.rooms[0]
	var path:=enter_apartment(city,lot)
	assert(path and city.visiting()==city.homes[0].siteId)
	assert(walk(city,room.point(Vector2(5.5,4.5))))
	await create_timer(.45).timeout
	city.update_camera()
	var pick=func(kind:String):
		var item:Dictionary=layer.draft.plan.objects.filter(func(p):return p.definitionId==kind).front()
		var target:Vector3=layer.room.to_global(layer.targets[item.id].get_center())
		var v:Vector3=target-city.camera.global_position
		city.aim=-Vector2.UP.angle_to(Vector2(v.x,v.z))
		city.tilt=atan2(v.y,Vector2(v.x,v.z).length())
		city.update_camera()
		assert(city.furniture.target().get("kind")==kind,kind+" "+str(city.furniture.target()))
		key(KEY_E)
	# A second renderer consumes the presence payload without interfering
	# with actual peer updates on the live client.
	var viewers:=preload("res://scripts/street_players.gd").new()
	city.add_child(viewers)
	viewers.watch_frontage(city)
	var peer:={"id":"walker","x":city.player.x,"z":city.player.y,"y":city.district.gallery,"yaw":0.,"look":{}}
	pick.call("chair")
	while city.pending:await process_frame
	assert(city.furniture.seated,city.notice.text)
	peer.homePose=city.pose("foot").homePose
	assert(peer.homePose.kind=="sit" and peer.homePose.objectId==str(city.furniture.seat.name))
	viewers.sync([peer])
	while not viewers.others.walker.has("body"):
		viewers.animate(.016)
		await process_frame
	var sitter:Node3D=viewers.others.walker.node
	assert(sitter.global_position.distance_to(city.furniture.seat.global_position)<.35)
	await create_timer(.4).timeout
	assert(city.camera.global_position.distance_to(sitter.global_position)<1.48)
	var before:Vector3=city.camera.rotation
	var motion:=InputEventMouseMotion.new()
	motion.relative=Vector2(150,0)
	root.push_input(motion,true)
	assert(not before.is_equal_approx(city.camera.rotation))
	var eyes:Vector3=city.camera.global_position
	key(KEY_E)
	assert(city.furniture.rising and eyes.is_equal_approx(city.camera.global_position))
	key(KEY_E)
	await create_timer(.19).timeout
	assert(city.furniture.rising and city.camera.global_position.distance_to(eyes)>.025)
	while city.furniture.rising:await process_frame
	assert(not city.furniture.active() and not city.pose("foot").has("homePose"))
	pick.call("wardrobe")
	var rail=city.furniture.closet
	while city.pending or rail.pending:await process_frame
	assert(rail.active and rail.items==["top-1"],city.notice.text)
	key(KEY_R)
	assert(rail.pending)
	key(KEY_ESCAPE)
	while rail.pending:await process_frame
	assert(not rail.active and not game.directory_view)
	while city.furniture.rising:await process_frame
	pick.call("wardrobe")
	while city.pending or rail.pending:await process_frame
	assert(rail.active and rail.packed and rail.items==["top-1"])
	key(KEY_E)
	while rail.pending:await process_frame
	assert(not rail.packed)
	key(KEY_E)
	while rail.pending:await process_frame
	assert(rail.activity=="change")
	peer.homePose=city.pose("foot").homePose
	assert(peer.homePose.kind=="change")
	viewers.sync([peer])
	viewers.animate(.016)
	assert(viewers.others.walker.fitting_time>0 and sitter.global_position.distance_to(rail.cabinet.global_position)<.7)
	while rail.activity:await process_frame
	assert(game.bootstrap.character.appearance.creator.top==1)
	assert(not city.pose("foot").has("homePose"))
	peer.erase("homePose")
	var generation:int=viewers.others.walker.generation
	peer.look=game.bootstrap.character.appearance
	viewers.sync([peer])
	viewers.sync([peer])
	assert(viewers.others.walker.generation==generation+1 and viewers.others.walker.style.top==1)
	key(KEY_ESCAPE)
	assert(not rail.active and not game.directory_view)
	while city.furniture.rising:await process_frame
	print("Wardrobe hung, packed and wore a shirt")
	var original:Vector2=city.player
	pick.call("bed")
	while city.pending or city.furniture.saving:await process_frame
	assert(city.furniture.resting,city.notice.text)
	peer.homePose=city.pose("foot").homePose
	assert(peer.homePose.kind=="rest")
	viewers.sync([peer])
	while not viewers.others.walker.has("body"):
		viewers.animate(.016)
		await process_frame
	var sleeper:Node3D=viewers.others.walker.node
	assert(absf(sleeper.global_basis.y.y)<.01 and sleeper.global_position.distance_to(city.furniture.bed.global_position)<1.6)
	await create_timer(.4).timeout
	key(KEY_W)
	assert(not city.furniture.resting and original==city.player)
	peer.erase("homePose")
	viewers.sync([peer])
	viewers.animate(.03)
	assert(sleeper.global_basis.y.y<.99)
	for n in 18:viewers.animate(.03)
	while city.furniture.rising:await process_frame
	assert(sleeper.global_basis.y.y>.99 and not city.pose("foot").has("homePose"))
	viewers.free()
	print("Chair, fitting and rest poses reached the visiting avatar and cleared on standing")
	var site:String=city.visiting()
	while city.reporting:await city.received
	game.clear_screen()
	for i in 12:await process_frame
	game.entering_career=true
	game.load_bootstrap()
	while not is_instance_valid(game.city) or game.city.pending:await process_frame
	city=game.city
	assert(city.connected and game.bootstrap.returnLocation.bed)
	assert(city.visiting()==site and original.distance_to(city.player)>.1)
	assert(city.furniture.target().get("kind")=="bed" or city.player.distance_to(city.district.tours[lot.id].point(Vector2(1.5,2.)))<1.9)
	print("Bed and wardrobe complete")
	await finish()

func check_invite(city) -> void:
	var lot:Dictionary=city.district.trip.unit
	assert(city.homes.size()==1 and city.homes[0].accessible and not city.homes[0].mine)
	while city.reporting:await process_frame
	var before:String=city.homes_revision
	var path:=enter_apartment(city,lot)
	assert(path and city.visiting()==city.homes[0].siteId)
	while city.homes_revision==before:await city.received
	assert(city.homes[0].accessible and city.homes[0].layout.objects.size()>0)
	await create_timer(.15).timeout
	assert(walk(city,path.pop_front()))
	while city.homes[0].accessible:await city.received
	assert(not city.homes[0].has("layout"))
	for p in path:assert(walk(city,p))
	assert(not city.district.tours.has(lot.id))
	print("City invitation round trip complete")
	await finish()

func cross_street(city,goal:Vector2) -> bool:
	var deadline:=Time.get_ticks_msec()+16000
	var reported:=false
	while city.player.distance_to(goal)>.002:
		var step:Vector2=city.player.move_toward(goal,.13)
		var cars=city.district.traffic
		# Wait at the curb for passing traffic without disabling collisions.
		if cars and cars.blocks_walk(step,city.player,city.district.WALK_RADIUS+.12):
			if Time.get_ticks_msec()>=deadline:return false
			await create_timer(.04).timeout
			continue
		# A pedestrian can also be crossing the target pavement. Let the
		# simulation advance while blocked and still require the exact goal.
		var next:Vector2=city.player.move_toward(goal,.065)
		var reached:Vector2=city.district.walk(city.player,next-city.player)
		if reached.distance_to(next)<.002:city.player=reached
		elif not reported:
			reported=true
			var street=city.district
			print("Crossing obstacle ",next," clear ",street.clear_at(next,city.player)," car ",street.car and street.car.blocks(next)," height ",street.gallery," -> ",street.floor_at(next,street.gallery)," marked route ",street.plan.path)
		if Time.get_ticks_msec()>=deadline:
			print("Crossing blocked at ",city.player," toward ",goal)
			return false
		await create_timer(.012).timeout
	return true

func cabin_frame(city,label:String,settle:=6) -> void:
	if capture_path.is_empty():return
	for i in settle:await process_frame
	await RenderingServer.frame_post_draw
	var frame:Image=city.view.get_texture().get_image()
	assert(not frame.is_empty() and frame.save_png(capture_path.path_join(label+".png"))==OK)
	print("Cabin ",label," ",frame.get_size())

func aim_cabin(seat,at:Vector3,focus:String) -> void:
	var v:Vector3=seat.car.to_local(at)-seat.car.to_local(seat.lens.global_position)
	seat.orbit=atan2(-v.x,-v.z)
	seat.pitch=atan2(v.y,Vector2(v.x,v.z).length())
	seat.update(.05)
	assert(seat.cockpit.cabin_view.focus==focus,focus+" got "+seat.cockpit.cabin_view.focus)

func dashboard(city) -> void:
	var seat=city.current_seat()
	var cab=seat.cockpit.cabin_view
	var lights:=InputEventKey.new()
	lights.keycode=KEY_L
	lights.pressed=true
	for i in 3:
		var old:int=int(cab.lights)+int(cab.high_beams)
		city._unhandled_key_input(lights)
		seat.update(.016)
		assert((old+1)%3==int(cab.lights)+int(cab.high_beams))
		assert(seat.lamps.visible==cab.lights and (not cab.lights or seat.lamps.last_high==cab.high_beams))
	aim_cabin(seat,cab.navigation.to_global(cab.button_at(0)),"beams")
	var before:int=int(cab.lights)+int(cab.high_beams)
	city.interact(true)
	assert((before+1)%3==int(cab.lights)+int(cab.high_beams))
	if not cab.touch_display():
		aim_cabin(seat,cab.mount.global_position,"mount")
		city.interact(true)
	var nav=cab.navigation if cab.touch_display() else cab.phone
	aim_cabin(seat,nav.global_position,"map")
	var zoom:int=nav.regional.zoom
	var wheel:=InputEventMouseButton.new()
	wheel.pressed=true
	wheel.button_index=MOUSE_BUTTON_WHEEL_DOWN
	city._input(wheel)
	assert(nav.regional.zoom==zoom-1)
	await cabin_frame(city,"navigation")
	var hit:Vector2=(nav.PLUS/Vector2(nav.SIZE)-Vector2(.5,.5))*nav.PANEL*Vector2(1,-1)
	aim_cabin(seat,nav.to_global(Vector3(hit.x,hit.y,0.)),"map_in")
	city.interact(true)
	assert(nav.regional.zoom==zoom)
	aim_cabin(seat,cab.doors[0].to_global(Vector3(.08,.711,.449)),"door0")
	city.interact(true)
	assert(cab.open[0])
	city.interact(true)
	assert(not cab.open[0])
	seat.pitch=seat.ROAD_PITCH
	seat.orbit=0.
	seat.update(.016)

func check_ride(driver) -> void:
	# Both clients share one render thread in this review. Finish the
	# driver's first street and shadow draws (including cold Vulkan
	# pipelines) before starting the passenger's HTTP clock.
	await cabin_frame(driver,"approach")
	var guest:=Client.new()
	root.add_child(guest)
	guest.api.session_token=OS.get_environment("RRO_TEST_RIDE")
	guest.load_bootstrap()
	while not is_instance_valid(guest.city) or guest.city.pending:await process_frame
	var rider=guest.city
	assert(rider.connected,rider.notice.text)
	var own:Vector2=rider.car.center
	assert(driver.car.near_door(driver.player))
	if capture_path:
		assert(driver.view.size==Vector2i(1600,900) and rider.view.size==driver.view.size)
	assert(not driver.blocked())
	driver.interact()
	while driver.pending:await process_frame
	assert(driver.driving(),driver.notice.text)
	await cabin_frame(driver,"driver")
	await dashboard(driver)
	rider.tilt=-.36
	while not rider.ride.target(rider):await process_frame
	var who:String=rider.ride.target(rider)
	for i in 4:rider.ride.anticipate(rider,who,.06)
	assert(rider.ride.fitting and rider.ride.preview==who and not rider.ride.queued)
	rider.ride.anticipate(rider,"",.6)
	assert(not rider.ride.fitting and not rider.ride.preview)
	for i in 4:rider.ride.anticipate(rider,who,.06)
	var preview:WeakRef=weakref(rider.ride.fitting)
	rider.interact()
	assert(rider.ride.fitting!=null and rider.ride.fitting==preview.get_ref() and not rider.ride.preview)
	while not driver.ride.applicant:await process_frame
	assert(driver.ride.applicant=="AJones")
	var yes:=InputEventKey.new()
	yes.keycode=KEY_Y
	yes.pressed=true
	driver._unhandled_key_input(yes)
	while not rider.ride.driver_id:await process_frame
	assert(not rider.driving())
	var initial:Vector2=driver.car.center
	for i in 36:driver.car.drive(Vector2.UP,false,.016)
	for i in 24:driver.car.drive(Vector2.ZERO,true,.016)
	assert(initial.distance_to(driver.car.center)>.2)
	while rider.player.distance_to(driver.car.center)>.1:await process_frame
	while not rider.ride.seat:await process_frame
	var offset:Vector3=driver.car.to_local(rider.camera.position)-driver.car.to_local(driver.camera.position)
	assert(offset.x>.42 and offset.x<1.4 and absf(offset.y)<.25 and absf(offset.z)<.3,str(offset))
	assert(not rider.ride.seat.exterior_model.visible and rider.ride.seat.cockpit.from_right)
	await cabin_frame(rider,"passenger")
	driver.interact()
	while driver.pending:await process_frame
	assert(not driver.driving(),driver.notice.text)
	assert(driver.exit_motion and driver.blocked() and not driver.exit_seat.lamps.visible)
	while driver.exit_time<.48:await process_frame
	assert(driver.exit_motion.cab.swing[driver.exit_motion.door]>.85)
	await cabin_frame(driver,"door",0)
	while rider.ride.driver_id:await process_frame
	assert(rider.exit_motion)
	while driver.exit_motion or rider.exit_motion:await process_frame
	assert(driver.car.exterior.visible and driver.camera.position.y>driver.district.gallery+1.4)
	await cabin_frame(driver,"parked")
	assert(rider.ride.ack and rider.car.center==own)
	assert(rider.player.distance_to(driver.player)>.65)
	print("Regional crew ride complete")
	guest.clear_screen()
	for i in 12:await process_frame
	guest.free()
	await finish()

func check_studio(city,id:String) -> void:
	var tile:Dictionary=JSON.parse_string(OS.get_environment("RRO_TEST_TILE"))
	var address:=Vector2i(tile.x,tile.y)
	assert(city.service.owned_site()==id,city.notice.text)
	assert(city.district.trip.restaurantId==id)
	var position_before:Vector2=city.player
	var camera=city.camera
	var survey=city.district
	var old_room=survey.dining
	var journey:String=city.journey
	key(KEY_B)
	while city.pending:await process_frame
	assert(city.busy and city.studio_site==id and game.current_restaurant_id==id,city.notice.text)
	var editor=game.current_site
	while editor.pending:await process_frame
	assert(editor.plan and editor.tiles[address]==tile.surfaceId)
	check_builder(city,editor,editor.iso)
	assert(editor.plan.parking.size()>0)
	var before:Transform3D=editor.iso.room.transform
	editor.pick_tool("add-storey","")
	assert(editor.draft.level>0 and not editor.plan.parking)
	assert(is_equal_approx(editor.iso.room.position.y,before.origin.y+editor.draft.level*editor.surroundings.rise))
	editor.surroundings.sync_plan()
	assert(city.view.get_camera_3d().global_transform.is_equal_approx(editor.iso.lens.global_transform))
	editor.history(false)
	assert(not editor.draft.dirty() and editor.iso.room.transform.is_equal_approx(before))
	editor.apply_edit("floor",{"surfaceId":"ink-checker","area":{"x":address.x,"y":address.y,"width":1,"height":1}})
	assert(editor.draft.dirty() and editor.tiles[address]=="ink-checker")
	game.navigate_back()
	assert(game.current_site==editor and editor.draft.dirty())
	editor.save_plan()
	while editor.pending:await process_frame
	assert(not editor.draft.dirty() and editor.tiles[address]=="ink-checker")
	game.navigate_back()
	while city.studio_site or city.service.refresh_id:await process_frame
	assert(game.city==city and city.visible and city.district==survey and city.camera==camera)
	assert(city.view.get_camera_3d()==camera and city.view.render_target_update_mode==SubViewport.UPDATE_WHEN_VISIBLE)
	assert(city.player==position_before and city.journey==journey and not city.busy)
	assert(survey.dining!=old_room and survey.trip.restaurantId==id)
	assert(survey.trip.room.layout.cells.any(func(c):return Vector2i(c.x,c.y)==address and c.surfaceId=="ink-checker"))
	print("Restaurant studio round trip complete ",id," ",address)
	await finish()

func assert_cast(room,cast:Array) -> void:
	for index in 3:
		var now:Array=[room.diners.guests,room.actors,room.coworkers.crew][index].values()
		assert(cast[index].any(func(actor):return is_instance_valid(actor) and now.any(func(g):return g.actor==actor)),
			"Replaced the entire %s roster"%["diner","visitor","crew"][index])

func check_host(city) -> void:
	var street=city.district
	var restaurant:String=street.trip.restaurantId
	var door:Vector2=street.service_door
	var shift:=OS.get_environment("RRO_TEST_SHIFT")
	var apply:=OS.get_environment("RRO_TEST_APPLY")
	if apply:
		key(KEY_P)
		game.directory_view.launcher.open_app("jobs")
		while game.directory_view.busy:await process_frame
		var work_name:String=street.trip.room.restaurant.name
		var routes=game.directory_view.page.find_children("*","Button",true,false).filter(func(button):return button.tooltip_text=="Directions to "+work_name)
		assert(routes and not game.bootstrap.get("employment"))
		routes[0].pressed.emit()
		assert(not game.directory_view and city.service.visit.id==restaurant and city.destination.id==restaurant)
	elif OS.get_environment("RRO_TEST_WORK"):
		var job=game.bootstrap.employment
		assert(job.restaurantId==restaurant)
		var start:Vector2=city.player
		game.clock_in_to_job(job)
		assert(game.city==city and city.player==start and city.destination.id==restaurant)
		assert(Vector2(city.destination.x,city.destination.z)==city.district.point(street.trip.access.path[-1]))
		assert(not game.current_shift_id and not city.busy)
	print("Observing ",restaurant," at ",door," from ",city.player)
	var timeout:=Time.get_ticks_msec()+8000
	var room=street.dining
	while Time.get_ticks_msec()<timeout and (room.diners.guests.is_empty() or room.actors.is_empty()):await process_frame
	if room.diners.guests.is_empty() or room.actors.is_empty():
		print("Guest streaming failed ",city.notice.text," NPCs ",room.diners.guests.size()," visitors ",room.actors.keys()," public floor ",street.observer.occupants.get("frame",{}).get("presences",[]))
		quit(1)
		return
	assert(street.observer.place.shiftId==shift)
	assert(room.diners.guests.values().any(func(g):return g.actor.is_visible_in_tree() and g.actor.get_child_count()>0))
	var guest_ids:Array=street.observer.occupants.frame.presences.filter(func(p):return p.kind=="guest").map(func(p):return p.characterId)
	assert(guest_ids.any(func(id):return room.actors.has(id) and room.actors[id].actor.is_visible_in_tree() and room.actors[id].actor.get_child_count()>0))
	print("Live diners visible from the opposite sidewalk")
	var offset:=crossing_offset(city,door)
	assert(await cross_street(city,Vector2(door.x,city.player.y)+offset))
	if offset!=Vector2.ZERO:
		assert(await cross_street(city,door+street.front*2.+offset))
		assert(await cross_street(city,door+street.front*2.))
	assert(await cross_street(city,door+street.front*.86))
	await create_timer(.45).timeout
	var lights:Environment=room.lens.environment
	var sky:Sky=city.camera.environment.sky
	assert(sky and lights.sky==sky)
	assert(city.camera.environment.ambient_light_source==Environment.AMBIENT_SOURCE_COLOR)
	assert(city.camera.environment.ambient_light_color.is_equal_approx(lights.ambient_light_color))
	assert(is_equal_approx(city.camera.environment.ambient_light_energy,lights.ambient_light_energy))
	assert(await cross_street(city,door-street.front*.42))
	city.aim=-Vector2.UP.angle_to(street.host.origin-city.player)
	city.tilt=-.08
	city.update_camera()
	assert(sky==city.camera.environment.sky)
	assert(is_equal_approx(city.camera.environment.ambient_light_energy,lights.ambient_light_energy))
	assert(street.at_host(city.player,city.aim,city.tilt))
	if city.reporting:await city.received
	city.report()
	await city.received
	var journey:String=city.journey
	var cast:Array=[]
	for roster:Dictionary in [room.diners.guests,room.actors,room.coworkers.crew]:
		assert(roster.size()>0)
		cast.append(roster.values().map(func(g):return g.actor))
	var doorway:Transform3D=room.room.transform
	var changed:Dictionary=street.trip.room.duplicate(true)
	changed.layout.width+=1
	assert(city.service.accepts(street.trip.room) and not city.service.accepts(changed))
	var reply:={"revision":city.revision,"vehicle":city.vehicle,"trip":street.trip.duplicate()}
	assert(city.service.can_resume(reply))
	reply.trip.planRevision="edited"
	assert(not city.service.can_resume(reply))
	if not OS.get_environment("RRO_TEST_WORK"):
		# An expired public shift must leave the existing street intact and
		# allow a second attempt with the current shift at the same stand.
		street.observer.place.shiftId="expired-shift"
		key(KEY_E)
		assert(game.directory_view.channel=="host" and not game.joining_shift)
		game.directory_view.page.get_node("BeSeated").pressed.emit()
		assert(game.joining_shift)
		while game.joining_shift:await process_frame
		assert(not game.current_shift_id and not city.busy and city.connected)
		assert(not game.retained_city and game.city==city and city.journey==journey)
		assert_cast(room,cast)
		street.observer.place.shiftId=shift
	key(KEY_E)
	if not OS.get_environment("RRO_TEST_WORK") or apply:
		assert(game.directory_view.channel=="host" and not game.current_shift_id)
		var prompt=game.directory_view
		assert(prompt.page.get_node("BeSeated") and prompt.page.get_node("WorkHere"))
		prompt.close()
		await process_frame
		assert(city.connected and not city.busy and not game.directory_view)
		key(KEY_E)
		game.directory_view.page.get_node("WorkHere" if apply else "BeSeated").pressed.emit()
	if apply:
		assert(game.directory_view and game.directory_view.employer.id==restaurant and not game.current_shift_id)
		while game.directory_view.busy:await process_frame
		var offers=game.directory_view.page.find_children("*","Button",true,false).filter(func(button):return button.text.begins_with("Apply for "))
		assert(offers)
		offers[0].pressed.emit()
		while game.directory_view.busy:await process_frame
		assert(game.bootstrap.employment.restaurantId==restaurant)
		game.directory_view.close()
		await process_frame
		key(KEY_E)
	if OS.get_environment("RRO_TEST_WORK"):
		await process_frame
		var team=game.career_view.team_room
		assert(team.at_door and team.arrived==restaurant and not game.current_shift_id)
		assert(game.retained_city==city and not city.connected and not game.city)
		team.close()
		while not is_instance_valid(game.city) or game.city.pending:await process_frame
		assert(game.city.connected and game.city.district.trip.restaurantId==restaurant)
		assert(game.city.player.distance_to(door)<5. and not game.current_shift_id)
		assert(game.city==city and city.district.dining==room and city.journey!=journey and not game.retained_city)
		assert_cast(room,cast)
		print("Work trip and cancellation complete")
		if not apply:
			# Clock in at the same stand and leave an active shift. The
			# returning employee must get a report over the retained street.
			assert(await cross_street(city,door-street.front*.42))
			city.aim=-Vector2.UP.angle_to(street.host.origin-city.player)
			city.update_camera()
			if city.reporting:await city.received
			city.report()
			await city.received
			key(KEY_E)
			await process_frame
			team=game.career_view.team_room
			while team.wage_loading:await process_frame
			team.clock_in()
			while not game.current_shift_id and team.pending:await process_frame
			if not game.current_shift_id:print("Clock-in failed ",team.feedback.text)
			assert(not game.current_shift_id.is_empty())
			while not game.realtime.authenticated or game.realtime.awaiting_baseline:await process_frame
			assert(game.presence_kind=="employee" and game.current_floor.iso==room and not city.connected)
			assert_cast(room,cast)
			game.request_leave_shift()
			while game.leaving_shift:await process_frame
			while not is_instance_valid(game.city) or game.city.pending:await process_frame
			assert(game.city==city and city.connected and city.district.dining==room)
			assert(city.player.distance_to(door)<5. and city.busy and game.career_view)
			assert_cast(room,cast)
			print("Retained working room through clock-out")
		await finish()
		return
	while game.joining_shift:await process_frame
	if game.current_shift_id!=shift:
		print("Join failed ",city.notice.text)
		quit(1)
		return
	assert(game.presence_kind=="guest" and game.current_restaurant_id==restaurant)
	while not game.realtime.authenticated or game.realtime.awaiting_baseline:await process_frame
	assert(game.retained_city==city and not city.connected and not city.reporting)
	assert(game.current_floor.iso==room and room.room.transform==Transform3D.IDENTITY)
	assert(room.renderer.visible and (not city.vehicle_renderer or not city.vehicle_renderer.visible))
	assert(street.transform.is_equal_approx(doorway.affine_inverse()))
	assert(city.view.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	assert_cast(room,cast)
	print("Seated as a guest")
	var checkout=game.guest_controls
	assert(checkout.checkout.visible and checkout.checkout.is_visible_in_tree())
	checkout.checkout.pressed.emit()
	await process_frame
	assert(checkout.receipt.visible and game.current_floor.visits_blocked)
	checkout.stay.pressed.emit()
	assert(not checkout.card.visible and game.current_shift_id==shift)
	game.open_game_menu()
	game.directory_view.launcher.open_app("maps")
	var atlas=game.directory_view.launcher.body
	while not atlas.extent:await process_frame
	assert(not game.city and not game.travel and game.current_shift_id==shift)
	var shore=atlas.places.filter(func(p):return p.kind=="shore").front()
	atlas._select(shore)
	assert(not atlas.route.disabled)
	atlas.route.pressed.emit()
	assert(game.phone_services.pending.place.id=="shore" and game.current_shift_id==shift)
	game.directory_view.close()
	checkout.checkout.pressed.emit()
	checkout.settle.pressed.emit()
	while game.leaving_shift:await process_frame
	assert(not game.current_shift_id)
	while not is_instance_valid(game.city) or game.city.pending:await process_frame
	assert(game.city.connected and game.city.region=="us-gulf-coast")
	assert(game.city.district.trip.restaurantId==restaurant and game.city.player.distance_to(door)<5.)
	assert(game.city.destination.id=="shore" and not game.phone_services.pending)
	assert(game.city==city and city.district.dining==room and city.journey!=journey and not game.retained_city)
	assert(room.get_parent()==street and room.room.transform==doorway and street.transform==Transform3D.IDENTITY)
	assert(not room.renderer.visible and (not city.vehicle_renderer or city.vehicle_renderer.visible))
	assert(not room.guest_view and not game.realtime.look_received.is_connected(room.set_look))
	assert(room.viewport_3d.render_target_update_mode==SubViewport.UPDATE_DISABLED)
	assert_cast(room,cast)
	print("City host round trip complete")
	await finish()

# Use the actual compressed survey returned by city.start. The property,
# restaurant, GPS street-only result and directions must share one address book.
func check_addresses(city,atlas,parcel:Dictionary) -> void:
	var survey:Dictionary=city.district.project
	var street:String=parcel.address.split(" ",true,1)[1]
	assert(street in survey.network.names,parcel.address)
	atlas._results(street.to_lower())
	assert(atlas.rows.get_child_count()>0,street)
	var match_street:Button=atlas.rows.get_child(0)
	assert(match_street.text==street+"\nStreet",match_street.text)
	match_street.pressed.emit()
	assert(atlas.chosen.kind=="street" and atlas.preview and not atlas.route.disabled,street)
	var stop:=Vector2(atlas.chosen.x,atlas.chosen.z)
	var hit:Dictionary=city.district.ground.nearest_road(stop)
	assert(hit.distance>7. and city.directions.streets.name_at(hit.edge)==street)
	for target:Dictionary in [parcel,survey.walks[0]]+city.commercial.slice(0,1):
		assert(target.get("address"))
		atlas._results(target.address.to_lower())
		assert(atlas.rows.get_child_count()>0,target.address)
		var row:Button=atlas.rows.get_child(0)
		assert(target.address in row.text,row.text)
		row.pressed.emit()
		assert(atlas.chosen.address==target.address and target.address in atlas.host.notice.text)
		if target.has("restaurantId"):assert(atlas.chosen.id==target.restaurantId)
		else:assert(atlas.chosen.id==target.id or atlas.chosen.id==target.id+"/gate")
	print("Checked property, restaurant and street search for ",parcel.address)

class RaisedCurb:
	var start:Vector3
	var grade:=.42
	func height_at(p:Vector2) -> float:
		return start.y+grade*smoothstep(0.,1.8,p.x-start.x)

func check_passerby(city) -> void:
	var walkers=city.walkers
	var crowd=walkers.people
	var g:Dictionary=crowd.others.values().filter(func(p):return p.has("body") and p.pace>.45)[0]
	var root_pose:Transform3D=g.node.transform
	var curb:=RaisedCurb.new()
	curb.start=root_pose.origin
	check_recovery(g,city.district.ground,root_pose)
	for grade in [.42,-.42]:
		curb.grade=grade
		check_recovery(g,curb,root_pose)
	check_wave(walkers,g,crowd)

func check_recovery(g:Dictionary,terrain,root_pose:Transform3D) -> void:
	var t=preload("res://scripts/street_tumble.gd").new()
	t.launch(g,Vector2.RIGHT,13.,terrain)
	var high:=0.
	var low:=INF
	for frame in 169:
		g.node.transform=root_pose
		t.show_pose(g,frame/60.)
		high=maxf(high,t.joints[0].y-t.base.y)
		low=minf(low,t.joints[0].y-t.floor_y)
		assert(g.node.transform.is_finite() and t.joints[1].is_finite())
	var drift:float=g.node.position.distance_to(root_pose.origin)
	print("Street tumble peak ",high," clearance ",low," return error ",drift," change in grade ",t.floor_y-t.base.y)
	assert(high>1.12 and low<.58 and drift<.08)
	g.node.transform=root_pose
	t.show_pose(g,t.END)
	assert(g.node.position.distance_to(root_pose.origin)<.001)
	g.node.transform=root_pose
	g.body.pose(0,0.)

func check_wave(walkers,g:Dictionary,crowd) -> void:
	var wrist:int=g.body.bind.Hand_L[0]
	g.body.pose(0,0.)
	var down:Vector3=g.body.rig.get_bone_global_pose(wrist).origin
	walkers.react(g,{"speed":0.,"dx":1.,"dz":0.})
	crowd.advance(g,.75,Time.get_ticks_msec()*.001)
	assert(g.body.rig.get_bone_global_pose(wrist).origin.distance_to(down)>.22)
	crowd.advance(g,1.3,Time.get_ticks_msec()*.001)
	assert(not g.has("reaction"))
	print("Street wave, tumble and recovery passed")

func check_navigation(city,atlas) -> void:
	var nav=city.directions
	var ground=city.district.ground
	for site:Dictionary in city.district.project.lots:
		var sign:=Vector2(site.sign[0],site.sign[1])
		var item:Dictionary=atlas.places.filter(func(p):return p.id==site.id)[0]
		assert(Vector2(item.x,item.z)==sign,"Prospective buyers route to the roadside sale sign.")
		if site.model=="manor":
			var residence:Dictionary=atlas.places.filter(func(p):return p.id==site.id+"/gate")[0]
			var door:=Vector2(residence.x,residence.z)
			assert(door.distance_to(sign)>230. and door.distance_to(Vector2(site.centerX,site.centerZ))<16.)
			atlas._select(residence)
			assert(atlas.preview and atlas.preview[-1]==door and not atlas.route.disabled)
			assert(nav.path(sign,door)[-1]==door and nav.path(door,sign)[-1]==sign)
		else:
			var foundation:={"x":site.centerX+145.,"z":site.centerZ-75.}
			var building:Dictionary=nav.property_stop(city.district,site,{"mine":true,"foundation":foundation})
			var gate:=Vector2(building.x,building.z)
			assert(gate==Vector2(foundation.x,foundation.z) and nav.path(sign,gate)[-1]==gate)
			var saved:={"mine":true,"foundation":{"x":site.centerX,"z":site.centerZ},
				"snapshot":{"width":1000,"height":1000,"levels":[{"cover":[[992,0,8,10],[4,980,72,12]],
				"shell":[[995,10,1,0,"door"],[7,992,1,0,"door"],[500,999,1,0,"door"]]}]}}
			var front:Dictionary=nav.property_stop(city.district,site,saved)
			var actual:=Vector2(site.centerX,site.centerZ)+Vector2(-246.25,246.)*float(site.facing)
			assert(Vector2(front.x,front.z)==actual,"Route to the nearest house door, skipping yard gates.")
			assert(nav.path(sign,actual)[-1]==actual)
	var shore:Dictionary=atlas.places.filter(func(p):return p.kind=="shore")[0]
	atlas._select(shore)
	var path:PackedVector2Array=atlas.preview
	assert(path.size()>3 and path[-1]==ground.beach and path[0]==city.player)
	assert(path[-2].distance_to(ground.turn)<.02 and not atlas.route.disabled)
	for i in range(1,path.size()):
		var a:=path[i-1]
		var b:=path[i]
		var n:=ceili(a.distance_to(b)/8.)
		for j in n:
			var p:=a.lerp(b,float(j)/n)
			assert(not ground.water_at(p),"Navigation through open water")
			if i>1:assert(ground.road_distance(p)<.02,"Navigation left the surveyed street")
	var goal:Vector2=ground.beach
	assert(nav.guide(city.player,city.aim,shore).contains(shore.name))
	var corner:int=nav.offset
	assert(corner<path.size()-1)
	nav.advance(path[corner],goal)
	assert(nav.offset>corner,"Advance the directions at each corner.")
	nav.advance(city.player,goal)
	assert(nav.offset<=corner,"Replan after missing a turn.")
	var wet:=Vector2(-ground.belt-30.,0.)
	assert(nav.path(city.player,wet).is_empty())
	atlas._select({"kind":"pin","name":"Dropped pin","x":wet.x,"z":wet.y})
	assert(atlas.route.disabled)
	atlas._select(shore)
	atlas.route.pressed.emit()
	assert(city.destination.id=="shore" and not game.directory_view)
	key(KEY_M)
	atlas=game.directory_view.launcher.body
	assert(atlas.cancel_route and not atlas.route.disabled and atlas.chosen.id=="shore")
	atlas.route.pressed.emit()
	assert(not city.destination and not game.directory_view)
	print("Connected shore path ",path.size()," points, ",nav.distance(nav.length(path)))

func point_at(city,target:Vector3) -> void:
	var v:=target-Vector3(city.player.x,city.district.EYE,city.player.y)
	var along:=Vector2(v.x,v.z)
	city.aim=-Vector2.UP.angle_to(along)
	city.tilt=atan2(v.y,along.length())
	city.update_camera()
	city.stops.refresh()

func check_dealer(city) -> void:
	var dealer=city.stops.dealer
	var site:Dictionary=dealer.shop
	var door:Vector2=dealer.entrance
	if not OS.get_environment("RRO_TEST_PACKAGE"):
		var paint:ShaderMaterial=dealer.building._paint
		assert(paint!=city.district.paint and paint in city.district.ground.lighting.surfaces)
		assert(paint.get_shader_parameter("showroom")==Vector3(door.x,door.y,1.))
		assert(is_equal_approx(paint.get_shader_parameter("service_level"),site.level))
	key(KEY_M)
	var atlas=game.directory_view.launcher.body
	atlas._results("dealership")
	assert(atlas.rows.get_child_count()==5)
	atlas._select(site)
	assert(not atlas.route.disabled and atlas.preview)
	atlas.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==site.id)
	assert(walk(city,door+Vector2(3.55,5.6)))
	city.aim=PI
	assert(dealer.kiosk())
	await cabin_frame(city,"kiosk",20)
	key(KEY_E)
	while dealer.pending:await process_frame
	assert(dealer.menu_open() and dealer.ledger.offers.size()==12)
	dealer.sheet.buttons.garage.pressed.emit()
	assert(dealer.sheet.garage and dealer.parked_here())
	dealer.sheet.buttons.done.pressed.emit()
	dealer.sheet.buttons.bay0.pressed.emit()
	dealer.sheet.buttons.locate.pressed.emit()
	assert(not dealer.menu_open())
	assert(walk(city,door+Vector2(2.,5.6)))
	assert(walk(city,door+Vector2(2.,9.32)))
	assert(walk(city,door+Vector2(3.8,9.32)))
	city.aim=-PI*.5
	while not dealer.yard_view.built.has(0):await process_frame
	assert(dealer.near()==0)
	var cash:int=dealer.ledger.cash
	var sku:String=dealer.offer(0).key
	var price:int=dealer.offers[sku].priceCents
	key(KEY_E)
	assert(dealer.sheet.inspecting and city.camera.position.y>site.level)
	var owned_car=city.car
	var owned_energy=city.stops.energy
	assert(owned_energy.empty())
	var parked:Vector2=owned_car.center
	dealer.sheet.buttons.seat.pressed.emit()
	while dealer.pending:await process_frame
	assert(city.trial() and city.driving() and dealer.cabin and not dealer.testing,dealer.error)
	assert(not city.car.exterior.visible and city.camera.position.y>site.level)
	assert(not dealer.yard_view.bodies[0].visible and city.stops.energy!=owned_energy)
	await cabin_frame(city,"showroom")
	key(KEY_E)
	while dealer.pending:await process_frame
	assert(city.exit_motion and city.exit_trial)
	while city.exit_motion:await process_frame
	assert(not city.trial() and not city.driving() and city.car==owned_car and city.stops.energy==owned_energy)
	assert(dealer.yard_view.bodies[0].visible and dealer.near()==0)
	key(KEY_E)
	dealer.sheet.buttons.test.pressed.emit()
	while dealer.pending:await process_frame
	assert(city.trial() and dealer.testing and dealer.cabin and not city.car.exterior.visible,dealer.error)
	await cabin_frame(city,"trial")
	assert(not city.stops.energy.empty() and not city.stops.energy.owned)
	var start:Vector2=city.car.center
	for i in 30:city.car.drive(Vector2.UP,false,.016)
	city.player=city.car.center
	assert(city.car.center.distance_to(start)>.1)
	key(KEY_E)
	assert(city.trial() and not dealer.pending)
	city.car.speed=0.
	key(KEY_E)
	while dealer.pending:await process_frame
	while city.exit_motion:await process_frame
	assert(not city.trial() and city.car==owned_car and city.car.center==parked)
	assert(city.stops.energy==owned_energy and game.bootstrap.character.cashCents==cash)
	key(KEY_E)
	dealer.sheet.buttons.buy.pressed.emit()
	dealer.sheet.buttons.cancel.pressed.emit()
	assert(not dealer.sheet.confirming and game.bootstrap.character.cashCents==cash)
	dealer.sheet.buttons.buy.pressed.emit()
	dealer.sheet.buttons.confirm.pressed.emit()
	while dealer.pending:await process_frame
	assert(not dealer.menu_open(),dealer.error)
	assert(city.vehicle.vehicle==sku and city.stops.energy.sku==sku)
	assert(city.car.center.distance_to(Vector2(site.x-18.,site.z-3.))<.02)
	assert(game.bootstrap.character.cashCents==cash-price)
	print("Street service complete dealer ",site.name)
	await finish()

func check_pier(city) -> void:
	var box=city.stops.angling
	var site:Dictionary=city.district.ground.piers[0]
	var at:=Vector2(site.x,site.z)
	var sea:=Vector2(site.dx,site.dz)
	key(KEY_M)
	var atlas=game.directory_view.launcher.body
	atlas._results("fishing")
	assert(atlas.rows.get_child_count()==3)
	atlas._select(site)
	assert(not atlas.route.disabled and atlas.preview)
	atlas.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==site.id)
	assert(walk(city,at))
	assert(walk(city,at-Vector2(site.dz,-site.dx)*4.6))
	city.aim=-Vector2.UP.angle_to(sea)
	assert(box.shop())
	if not OS.get_environment("RRO_TEST_PACKAGE"):
		var paint:ShaderMaterial=box.structures[site.id]._paint
		assert(paint!=city.district.paint and paint in city.district.ground.lighting.surfaces)
		assert(paint.get_shader_parameter("pier_frame")==Vector4(at.x,at.y,sea.x,sea.y))
		assert(is_equal_approx(paint.get_shader_parameter("service_level"),site.level))
	await cabin_frame(city,"tackle",20)
	key(KEY_E)
	while box.busy:await process_frame
	assert(box.data.shop and box.visible)
	var rod:Dictionary=box.data.catalog[0]
	box.send("buy",{"item":rod.id,"cents":rod.cents})
	while box.busy:await process_frame
	assert(box.data.equipped.rod==rod.id)
	box.close()
	assert(walk(city,at))
	for i in range(0,31,5):
		assert(walk(city,at+sea*i))
		assert(not box.water())
		await create_timer(.68).timeout
	assert(walk(city,at+sea*31.42))
	assert(city.district.ground.water_at(city.player))
	city.aim+=PI
	assert(not box.water())
	await cabin_frame(city,"walkway",12)
	city.aim-=PI
	assert(box.prompt()=="Fish at the railing")
	await cabin_frame(city,"railing",20)
	key(KEY_E)
	while box.busy:await process_frame
	assert(is_instance_valid(box.round_view) and box.visible)
	box.cancel_cast()
	while box.busy:await process_frame
	assert(not box.data.has("cast"))
	box.close()
	print("Street service complete fishing at ",site.name)
	await finish()

func check_stop(city,kind:String) -> void:
	if OS.get_environment("RRO_TEST_NIGHT"):
		assert(city.district.clock.localTime.begins_with("21:"))
		print("Service clock ",city.district.clock.localTime)
	await cabin_frame(city,"approach",30)
	if kind=="flood":
		assert(city.car.near_door(city.player))
		key(KEY_E)
		while city.pending:await process_frame
		assert(city.driving() and city.driver_seat,city.notice.text)
		city.car.speed=12.
		for i in 120:
			city.car.drive(Vector2.UP,false,1./120.)
			if city.car.incident:break
		assert(city.car.incident.get("flood",false))
		city.report_impact()
		while city.pending:await process_frame
		assert(not city.driving() and city.vehicle.damage==100,city.notice.text)
		assert(city.player.distance_to(city.car.center)<15. and not city.district.ground.water_at(city.player))
		assert(city.notice.text.contains("Towed"))
		print("Street service complete flood at ",city.car.center)
		await finish()
		return
	if kind=="dealer":
		await check_dealer(city)
		return
	if kind=="fishing":
		await check_pier(city)
		return
	var stops=city.stops
	var stop:Dictionary=stops.places.filter(func(s):return s.kind==kind)[0]
	assert(not stops.counter)
	var block=stops.batches[stops.Preparation.cell(stop)]
	assert(block._paint.get_shader_parameter("service_level")==stop.level)
	var start:Vector2=city.player
	key(KEY_M)
	var atlas=game.directory_view.launcher.body
	atlas._results("doctor" if kind=="clinic" else "charging")
	assert(atlas.rows.get_child_count()==(3 if kind=="clinic" else 5))
	atlas._select(stop)
	assert(not atlas.route.disabled and atlas.preview)
	atlas.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==stop.id and start.is_equal_approx(city.player))
	var cash:int=game.bootstrap.character.cashCents
	var location:=Vector2(stop.x,stop.z)
	if kind=="clinic":
		assert(walk(city,location-Vector2(0,3.4)))
		assert(not stops.at_counter(stop))
		assert(walk(city,location))
		assert(stops.at_counter(stop))
		await cabin_frame(city,"reception",20)
		key(KEY_E)
		while city.pending:await process_frame
		assert(stops.quote.physical<stops.quote.physicalMax and game.bootstrap.character.cashCents==cash)
		city.aim=0.
		stops.refresh()
		assert(not stops.counter and not stops.quote)
		city.aim=PI
		key(KEY_E)
		while city.pending:await process_frame
		key(KEY_E)
		while city.pending:await process_frame
		assert(stops.quote.physical==stops.quote.physicalMax and cash-game.bootstrap.character.cashCents==stops.quote.doctorCents)
		assert(walk(city,start))
	else:
		var pump=stops.refuel
		assert(walk(city,location+Vector2(1.6,1.486)))
		point_at(city,Vector3(stop.x+.536,1.193,stop.z+1.486))
		assert(pump.target and pump.target==pump.available)
		city.interact(true)
		while pump.busy:await process_frame
		assert(pump.lease and pump.active)
		point_at(city,pump.active.socket.origin)
		assert(pump.port_hit)
		city.interact(true)
		assert(pump.connected)
		point_at(city,pump.active.socket*Vector3(0,-.07,.207))
		city.interact(true)
		while pump.busy:await process_frame
		assert(pump.started>=0)
		await create_timer(.24).timeout
		pump.release_trigger()
		while pump.busy:await process_frame
		assert(pump.paid>0 and stops.energy.meters<1900 and cash-game.bootstrap.character.cashCents==pump.paid)
		key(KEY_E)
		assert(not pump.connected)
		point_at(city,pump.active.holster*Vector3(0,-.09,.224))
		city.interact(true)
		assert(not pump.busy_hands())
		assert(walk(city,location+Vector2(1.6,6.)))
		assert(walk(city,location+Vector2(0.,12.7)))
		point_at(city,Vector3(stop.x,1.3,stop.z+13.5))
		key(KEY_E)
		while city.pending:await process_frame
		assert(stops.cycle(1))
		key(KEY_E)
		while city.pending:await process_frame
		assert(stops.quote.snack.id=="citrus-cup")
	while not block.station.actor or block.station.outfit:await process_frame
	assert(block.station.actor.visible)
	print("Street service complete ",kind," at level ",stop.level)
	await finish()

func check_dresser(tour) -> void:
	var view=tour.rooms[0]
	assert(view.placements.size()==view.draft.plan.objects.size())
	var drawer
	for piece in view.placements.values():
		if piece.definition=="dresser":drawer=piece.model
	assert(drawer and drawer.has_node("Drawer"))
	# A synchronous room and the streamed room must have identical geometry,
	# normals, finish IDs and moving drawer. Keep this outside measured slices.
	var reference=preload("res://scripts/home_furniture.gd").new()
	reference.refresh_surfaces(view.library.relief)
	var holder:=Node3D.new()
	var standard=reference.place(view,holder,view.draft.catalog.dresser)
	for path in [".","Drawer"]:
		var mesh:Mesh=drawer.get_node(path).mesh
		assert(mesh.surface_get_material(0)==view.art.paint)
		assert(mesh.surface_get_arrays(0)==standard.get_node(path).mesh.surface_get_arrays(0))
	holder.free()

func check_return(city) -> void:
	var district=city.district
	# Mid-Atlantic stream fixture. Walk the same side of Coral Road, clear
	# the furnished range, and walk back into the house without a teleport.
	var lot:Dictionary=city.parcels[1212569] # 12 Coral Road, the cottage with a dresser
	var id:String=lot.id
	var before=district.tours[id]
	check_dresser(before)
	var survey=district.ground.survey
	var porch:Vector2=before.door+Vector2.UP*.9
	var edge:Vector2=survey.sidewalk(porch,8.8)
	assert(edge.is_finite())
	var direction:Vector2=survey.nearest_road(edge).direction
	if direction.x<0.:direction=-direction
	var far:Vector2=survey.nearest_road(edge+direction*64.).pos+Vector2.DOWN*8.8
	far=edge+edge.direction_to(far)*64.
	# Round the parked wagon before joining the surveyed pavement.
	assert(walk(city,city.car.center+Vector2(5.,2.9)))
	assert(walk(city,edge))
	var samples:=PackedInt64Array()
	for goal in [far,edge]:
		var origin:Vector2=city.player
		for step in range(1,1025):
			assert(walk(city,origin.lerp(goal,float(step)/1024.)))
			var began:=Time.get_ticks_usec()
			district.stream(city.player,false,true)
			samples.append(Time.get_ticks_usec()-began)
			if step%8==0:await process_frame
		if goal==far:
			assert(not district.tours.has(id))
			samples.clear()
	var after=district.tours[id]
	assert(after!=before)
	check_dresser(after)
	assert(walk(city,porch))
	for i in 18:district.tick(city.player,.02,city.camera)
	assert(walk(city,after.door+Vector2.DOWN*.75))
	assert(after.bounds.has_point(city.player))
	assert(walk(city,porch))
	samples.sort()
	print("On-foot return 64 m ",lot.address," us p95 ",samples[floori(samples.size()*.95)]," max ",samples[-1])

# Measure synchronous geometry work separately from network timing and FPS.
# Move a vehicle along the frontage, cross multiple streaming boundaries,
# reverse and walk up to the original front door.
func check_stream(city) -> void:
	city.set_process(false)
	var district=city.district
	var start:Vector2=city.car.center
	var samples:=PackedInt64Array()
	var spikes:=[]
	var count:=0
	var peak:=0
	city.car.driver=true
	for step in 1441:
		var at:=start+Vector2.RIGHT*(360.-absf(720.-step)*.5)
		var before:int=district.active.size()
		var began:=Time.get_ticks_usec()
		district.stream(at)
		var cost:=Time.get_ticks_usec()-began
		samples.append(cost)
		peak=maxi(peak,district.active.size())
		count+=maxi(0,district.active.size()-before)
		if cost>16000:spikes.append([step,cost,district.tours.size()])
		if step%16==0:await process_frame
	samples.sort()
	print("Frontage stream us  p95 ",samples[1368]," p99 ",samples[1426]," max ",samples[-1]," >16ms ",spikes.size()," new ",count," peak ",peak," worst ",spikes.slice(0,3))
	city.car.driver=false
	var props=district.parcels
	# Get back in during a partially furnished floor. An abandoned room
	# cannot replace its working street shell on a later tick.
	for step in 96:
		district.stream(start,false,true)
		if props.staging and props.staging.rooms and props.staging.rooms.values().front().batch:break
		if step%8==0:await process_frame
	assert(not props.staging.is_empty() and not props.staging.rooms.is_empty())
	var interrupted:String=props.staging.id
	var shell=district.active[interrupted]
	# Observe the queues without keeping the tour or batch alive. Both must
	# retire before queue_free releases the room at the end of the frame.
	var abandoned=props.staging.rooms.values().front().batch.models
	var queued_sources:Array=abandoned.pending.values()
	assert(queued_sources and queued_sources.all(func(source):return source.task>=0))
	city.car.driver=true
	district.stream(start,false,true)
	assert(not abandoned.pending and not abandoned.paths and queued_sources.all(func(source):return source.task<0))
	assert(props.staging.get("id")!=interrupted and district.active[interrupted]==shell and not props.built.get(interrupted,false))
	city.car.driver=false
	samples.clear()
	var ready:=false
	for step in 1600:
		var began:=Time.get_ticks_usec()
		district.stream(start,false,true)
		samples.append(Time.get_ticks_usec()-began)
		if not props.staging and not props.queued and not props.retired and not props.pending_boards:
			ready=true
			break
		if step%8==0:await process_frame
	samples.sort()
	print("Walk-up loading us  slices ",samples.size()," p95 ",samples[floori(samples.size()*.95)]," max ",samples[-1]," rooms ",district.tours.size())
	assert(ready and district.tours.size()>0 and props.built.get(interrupted,false))
	var retained:Dictionary=district.tours.duplicate()
	for rolling in [true,false]:
		city.car.driver=rolling
		for offset in [5.,10.,5.,0.]:
			district.stream(start+Vector2.RIGHT*offset,false,true)
			for id in retained:assert(district.tours.get(id)==retained[id])
	assert(peak>0 and count>0)
	if city.region=="us-mid-atlantic":await check_return(city)
	print("Regional streaming complete")
	await finish()

func run() -> void:
	if capture_path:
		var graphics=preload("res://scripts/video_settings.gd")
		graphics.read_preferences(ConfigFile.new(),root)
		graphics.reset_appearance()
		graphics.preset("High")
		graphics.apply_quality(root)
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	# Exercise the same entry as Play, with no phone detour.
	game.load_bootstrap()
	var first:=OS.get_environment("RRO_TEST_FIRST")
	var first_region:=""
	var tower:=false
	var lateral:=OS.get_environment("RRO_TEST_LATERAL")=="1"
	var selected:Dictionary={}
	if first:
		while not is_instance_valid(game.car_picker) or not game.car_picker.street:await process_frame
		first_region=game.car_picker.region
		tower=first_region=="jp-kanto" and first=="rent"
		game.car_picker.board()
		var chooser=game.home_picker
		chooser.controls[first].pressed.emit()
		if chooser.region.id!=first_region:
			chooser.flags[first_region.get_slice("-",0)].pressed.emit()
			if chooser.region.id!=first_region:chooser.controls.regions[first_region].pressed.emit()
		while not chooser.rows and chooser.controls.confirm.disabled:await process_frame
		assert(chooser.rows and not chooser.selected and chooser.controls.confirm.disabled,chooser.controls.status.text)
		# Choosing a non-default address must survive checkout and reconnect.
		var choices:Array=chooser.rows.keys()
		var address:String=choices[-1]
		if tower:
			address=""
			for listing:Dictionary in chooser.listings:
				if listing.id!="studio" or not listing.parcel.get("tower"):continue
				# This region's lateral towers have the shorter boundary along Z.
				if lateral:
					if int(listing.stories) not in [5,6,7] or listing.parcel.widthM<=listing.parcel.depthM:continue
				elif listing.stories!=20:continue
				address=listing.parcel.id
				chooser.controls.search.text=listing.address
				chooser.controls.search.text_changed.emit(listing.address)
				assert(chooser.rows.has(address) and chooser.controls.confirm.disabled)
				break
			assert(address,"No Tokyo tower in first homes")
		chooser.rows[address].pressed.emit()
		assert(chooser.selected and not chooser.controls.confirm.disabled,chooser.controls.status.text)
		selected=chooser.selected.parcel
		assert(selected.id==address and selected.address in chooser.controls.status.text)
		assert(selected.get("revision") and selected.get("sign"))
		chooser.controls.confirm.pressed.emit()
		while is_instance_valid(chooser) and chooser.busy:await process_frame
		if is_instance_valid(chooser):
			push_error(chooser.controls.status.text)
			quit(1)
			return
	while not is_instance_valid(game.city):await process_frame
	assert(not game.directory_view and not game.travel)
	var atlas
	while game.city.pending:await process_frame
	var city=game.city
	assert(city.connected,city.notice.text)
	if OS.get_environment("RRO_TEST_STREAM"):
		await check_stream(city)
		return
	if OS.get_environment("RRO_TEST_RIDE"):
		await check_ride(city)
		return
	if OS.get_environment("RRO_TEST_STUDIO"):
		await check_studio(city,OS.get_environment("RRO_TEST_STUDIO"))
		return
	if first:
		assert(city.region==first_region)
		var sign:=Vector2(selected.sign[0],selected.sign[1])
		assert(city.player.distance_to(sign)<3.)
		key(KEY_M)
		check_addresses(city,game.directory_view.launcher.body,selected)
		game.directory_view.close()
		if first=="family":
			assert(city.owned.id==selected.id and game.bootstrap.housing.tenure=="family")
			assert(city.homes.any(func(h):return h.mine and h.layout.objects and not h.canBuild))
		else:
			assert(not city.owned and not game.bootstrap.housing and city.nearest_sign().id==selected.id)
			var market=await inspect(city,selected)
			assert(market.parcel.id==selected.id)
			if tower:await check_tower(city,market,lateral)
			else:
				market.back()
				while game.directory_view:await process_frame
		while city.reporting:await city.received
		game.clear_screen()
		for i in 12:await process_frame
		game.entering_career=true
		game.load_bootstrap()
		while not is_instance_valid(game.city) or game.city.pending:await process_frame
		assert(game.city.connected and game.city.player.distance_to(sign)<3.)
		print("First address complete ",first," ",selected.address)
		await finish()
		return
	if OS.get_environment("RRO_TEST_STOP"):
		await check_stop(city,OS.get_environment("RRO_TEST_STOP"))
		return
	if OS.get_environment("RRO_TEST_FURNISH")=="games":
		await check_games(city)
		return
	if OS.get_environment("RRO_TEST_FURNISH"):
		await check_furniture(city)
		return
	if OS.get_environment("RRO_TEST_INVITE"):
		await check_invite(city)
		return
	if OS.get_environment("RRO_TEST_SHIFT"):
		await check_host(city)
		return
	assert(city.car and city.peers.others.size()>=1)
	var street=city.district
	var lot:Dictionary=street.trip.unit
	print("City loaded ",city.region," ",lot.address)
	var walkers=city.walkers
	while not walkers.people.others.values().any(func(p):return p.has("body") and p.pace>.45):
		await process_frame
	assert(walkers.paths.has("court") and walkers.paths.has(lot.id))
	assert(walkers.obstacles().size()==walkers.people.others.size())
	print("Walking pedestrians ",walkers.obstacles().size())
	check_passerby(city)
	key(KEY_M)
	atlas=game.directory_view.launcher.body
	assert(atlas.city==city and atlas.places.size()>=city.parcels.size())
	check_navigation(city,atlas)
	key(KEY_M)
	atlas=game.directory_view.launcher.body
	atlas._results(lot.address)
	assert(atlas.rows.get_child_count()>=1)
	atlas.rows.get_child(0).pressed.emit()
	atlas.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==lot.id)
	# The phone compares nearby survey lots and can only set a route.
	# A compressed-map parcel picker would silently choose a different address.
	city.destination={}
	key(KEY_P)
	game.directory_view.launcher.open_app("homes")
	var homes=game.directory_view.market
	while homes.loading:await process_frame
	assert(homes.state.has("cityListings") and not homes.controls.has("parcel"))
	assert(homes.comparisons().any(func(c):return c.id=="plot") and homes.comparisons().any(func(c):return c.id=="house"))
	homes.controls.types.plot.pressed.emit()
	assert(homes.comparisons().all(func(c):return c.id=="plot"))
	homes.controls.types.studio.pressed.emit()
	assert(homes.comparisons().all(func(c):return c.id=="studio"))
	assert(homes.controls.has("route") and not homes.controls.has("buy"))
	homes.controls.route.pressed.emit()
	assert(not game.directory_view and city.destination.id==lot.id)
	assert(city.destination.x==lot.sign[0] and city.destination.z==lot.sign[1])
	var market=await inspect(city)
	market.controls.tour.pressed.emit()
	while game.directory_view:await process_frame
	assert(city.district==street and street.tours.has(lot.id))
	assert(walk_apartment(city,lot),"Walk up to the unit, cross the front door and return without changing scenes.")
	assert(not city.destination,"Tour directions persisted after visiting the flat")
	assert("sale sign" in city.notice.text,city.notice.text)
	print("Surveyed ",lot.address)
	market=await inspect(city)
	market.controls.buy.pressed.emit()
	market.controls.confirm.pressed.emit()
	while game.directory_view or not city.owned:await process_frame
	assert(game.bootstrap.housing.parcel.lot==lot.lot and city.owned.id==lot.id)
	key(KEY_M)
	atlas=game.directory_view.launcher.body
	atlas._results("My home")
	assert(atlas.rows.get_child_count()>=1)
	atlas.rows.get_child(0).pressed.emit()
	assert(atlas.chosen.get("apartmentFloor")==city.toured.floor)
	assert(atlas.chosen.address==lot.address and atlas.chosen.kind=="home")
	atlas.route.pressed.emit()
	assert(city.destination and city.destination.building==lot.id)
	assert(Vector2(city.destination.x,city.destination.z).is_equal_approx(city.directions.Terrain.Survey.home_porch(lot)))
	# A saved pin must not send someone to a flat they can no longer enter.
	var home_pin:Dictionary=city.destination
	city.route_to(home_pin.merged({"siteId":"no-longer-mine"},true))
	assert(not city.destination and "no longer available" in city.notice.text)
	city.route_to(home_pin)
	assert(city.destination.get("siteId")==city.homes[0].siteId)
	assert(not city.on_property(),"An account must walk onto the deed before editing.")
	for i in 35:
		city.player=street.walk(city.player,Vector2(0.,-lot.facing*.07))
	assert(city.on_property())
	key(KEY_B)
	while city.pending:await process_frame
	var editor=city.builder
	assert(editor and editor.building and editor.draft.state.home.parcel.lot==lot.lot)
	check_builder(city,editor,editor.view)
	editor.draft.repaint(Rect2i(0,0,1,1),"ink-checker")
	editor.refresh()
	editor.save()
	while is_instance_valid(city.builder) and city.builder.pending:await process_frame
	assert(not is_instance_valid(city.builder),"Save should return to the same street.")
	assert(city.district==street and city.canvas.visible)
	assert(city.view.get_camera_3d()==city.camera and city.view.render_target_update_mode==SubViewport.UPDATE_WHEN_VISIBLE)
	while city.reporting:await process_frame
	print("Bought and edited ",lot.address)
	key(KEY_ESCAPE)
	await process_frame
	assert(game.city==city and game.directory_view and city.connected)
	game.directory_view.close()
	assert(game.city==city and not game.directory_view)
	game.clear_screen()
	for i in 12:await process_frame
	game.enter_residence()
	while game.city.pending:await process_frame
	city=game.city
	assert(city.connected and city.owned.id==lot.id)
	assert(city.homes.any(func(home):return home.mine and home.layout.cells[0].surfaceId=="ink-checker"))
	key(KEY_M)
	atlas=game.directory_view.launcher.body
	atlas._results("My car")
	atlas.rows.get_child(0).pressed.emit()
	assert(atlas.preview[-1]==city.car.center and not atlas.route.disabled)
	atlas.route.pressed.emit()
	assert(city.destination.kind=="car")
	assert(walk_apartment(city,lot),"Walk into the saved home from the street.")
	assert(walk(city,Vector2(city.car.center.x,city.player.y)))
	assert(city.car.near_door(city.player))
	key(KEY_E)
	while city.pending:await process_frame
	assert(city.driving(),city.notice.text)
	assert(city.driver_seat and not city.car.exterior.visible)
	var motor=city.driver_seat.sound_drive
	city.driver_seat.update(.05)
	motor._process(.05)
	assert(motor.running and motor.layers[motor.MOTOR].playing,"City motor silent")
	var stopped_at:Vector2=city.car.center
	city.car.speed=1.6
	city.focused=false
	city._process(.05)
	assert(city.car.speed>0. and city.car.speed<1.6 and stopped_at.distance_to(city.car.center)>.04,"Alt-Tab should coast")
	city.focused=true
	assert(city.camera.global_position.distance_to(city.driver_seat.cockpit.global_transform*city.driver_seat.cockpit.eye)<.01)
	for i in 60:city.car.drive(Vector2.UP,false,1./120.)
	for i in 48:city.car.drive(Vector2.ZERO,true,1./120.)
	assert(is_zero_approx(city.car.speed))
	key(KEY_E)
	while city.pending:await process_frame
	assert(not city.driving(),city.notice.text)
	while city.exit_motion:await process_frame
	assert(not is_instance_valid(motor) or not motor.running)
	print("City client round trip complete")
	await finish()

func finish() -> void:
	game.clear_screen()
	for i in 12:await process_frame
	game.free()
	await process_frame
	quit()
