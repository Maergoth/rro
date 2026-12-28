extends SceneTree

class Client:
	extends "res://scripts/main.gd"
	var token:String
	func _ready() -> void:
		api=RroApiClient.new()
		api.server_url=OS.get_environment("RRO_TEST_URL")
		api.session_token=token
		add_child(api)
		sound.library.clear()
		theme=make_theme()
		api.get_json("/v1/bootstrap",func(ok:bool,response:Dictionary,_code:int):
			assert(ok)
			bootstrap=response)
	func exit_home_to_street(owner_id:String,region_id:String,site_id:="",outside=null,_exit_door:={}) -> void:
		if outside:outside.queue_free()
		set_meta("address",[owner_id,region_id,site_id])
	func choose_trip(destination:Dictionary,direct:Callable) -> void:
		assert(destination.kind=="home" and destination.ownerId and destination.id)
		direct.call()

func _initialize() -> void:
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	run.call_deferred()

func connect_client(token:String):
	var client:=Client.new()
	client.token=OS.get_environment(token)
	root.add_child(client)
	while client.bootstrap.is_empty():await process_frame
	client.show_market_screen()
	client.career_view.controls.Homes.pressed.emit()
	var market=client.career_view.housing_window
	while market.loading:await process_frame
	return market

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("res://../../run/visits-client/"+label+".png")==OK)

func press_wheel(room,button:MouseButton) -> void:
	var event:=InputEventMouseButton.new()
	event.pressed=true
	event.button_index=button
	room._input(event)

func point_at(room,point:Vector2) -> void:
	if room.view.eye_view:
		room.view.motion.position=point+Vector2(0,2)
		room.view.pitch=-atan2(preload("res://scripts/local_walk.gd").EYE,1.)
		room.view.yaw=0.
		room.view.eye_camera()
	else:room.pointer=room.pixel(point)
	room.aim()
	assert(room.inside() and not room.issue,room.issue)

func build_and_retry(room,level:int) -> void:
	var cash:int=room.draft.state.cashCents
	room.start_build()
	room.switch_view(level==0)
	room.change_level(level)
	await process_frame
	room.select("piece","floor-lamp","")
	point_at(room,Vector2(2.5,4.5))
	if room.view.eye_view:press_wheel(room,MOUSE_BUTTON_WHEEL_UP)
	else:room.rotate_piece()
	assert(room.piece.rotation==90)
	room.click(true)
	room.click(false)
	var lamp:Dictionary=room.draft.plan.objects.back()
	assert(lamp.definitionId=="floor-lamp" and lamp.x==2 and lamp.y==4)
	room.pick(lamp)
	point_at(room,Vector2(5.5,4.5))
	room.click(true)
	room.click(false)
	assert(room.draft.plan.objects.back().x==5 and room.draft.costs==7500)
	if level:
		room.open_yard()
		room.garden.cards.roses.pressed.emit()
		room.garden.aim(Vector2i(1,2))
		room.garden.drop()
		room.open_yard()
	# A stale quote must leave the purchase and the garden editable together.
	room.draft.costs+=1
	room.save()
	while room.pending:await process_frame
	assert(room.building and room.draft.dirty() and room.notice.contains("price changed"),room.notice)
	assert(room.draft.state.cashCents==cash)
	if level:assert(room.draft.yard_dirty() and room.draft.yard.objects.size()==1 and not room.draft.state.outside.exterior.objects)
	room.draft.costs-=1
	room.save()
	while room.pending:await process_frame
	assert(not room.building and not room.draft.dirty() and room.view.eye_view,room.notice)
	assert(room.draft.state.cashCents==cash-7500)
	if level:assert(room.draft.state.outside.exterior.objects.size()==1)

func use_bed(room,temporary:=false) -> void:
	room.change_level(1)
	while room.interactions.level!=1:await process_frame
	room.view.motion.position=Vector2(7.5 if room.guest else 6.5,5.5)
	room.view.yaw=0.
	room.view.pitch=-.76
	room.view.eye_camera()
	room.capture()
	room.aim()
	assert(room.interactions.current.get("definitionId")=="bed",room.action_hint)
	assert(room.action_hint.contains("House key" if temporary else "Set spawn"),room.action_hint)
	room.click(true)
	assert(room.interactions.seated)
	assert(room.session.setting_spawn!=temporary)
	while room.session.setting_spawn:await process_frame
	assert(room.closet.can_use()==(not temporary),"The wardrobe follows bed residency rather than a visitor invitation")
	if not temporary:
		assert(room.notice.contains("Spawn set on floor 2"),room.notice)
		# One linen bed and a chair contribute 0.5 total Stamina.
		assert(room.draft.state.residents==2 and is_equal_approx(room.draft.state.bonuses.stamina,.25),str(room.draft.state.bonuses))
	assert(room.interactions.seated,"Bed rest ended before the player stood up")
	room.click(true)
	assert(not room.interactions.seated)

func reconnect_at_bed(owner_id:String) -> void:
	var reconnect:=Client.new()
	reconnect.token=OS.get_environment("RRO_TEST_FRIEND")
	root.add_child(reconnect)
	while not reconnect.bootstrap:await process_frame
	var location:Dictionary=reconnect.bootstrap.get("returnLocation",{})
	assert(location.get("bed",false) and location.ownerId==owner_id)
	reconnect.open_address(location.regionId,location.ownerId)
	var market=reconnect.career_view.housing_window
	while market.loading or market.busy:await process_frame
	var room=market.builder
	assert(room.guest and room.admission=="key" and room.draft.level==1)
	assert(room.session.is_resident and room.closet.can_use(),"Resident wardrobe access survives reconnect")
	assert(not reconnect.bootstrap.has("returnLocation"))
	var bed:Rect2=room.draft.footprint(room.draft.plan.objects.filter(func(obj):return obj.definitionId=="bed")[0])
	var wake:Vector2=room.view.motion.position
	assert(not bed.has_point(wake) and bed.grow(1.).has_point(wake),str(wake))
	room.exit_to_street()
	await create_timer(.35).timeout
	reconnect.queue_free()
	await process_frame

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var host=await connect_client("RRO_TEST_OWNER")
	var friend=await connect_client("RRO_TEST_FRIEND")
	var guest_id:String=friend.game.bootstrap.character.id
	var owner_id:String=host.game.bootstrap.character.id
	friend.controls.visits.pressed.emit()
	while friend.visits.busy:await process_frame
	host.controls.visits.pressed.emit()
	while host.visits.busy:await process_frame
	host.visits.code_input.text=friend.visits.contacts.code
	host.visits.controls.invite.pressed.emit()
	while host.visits.busy:await process_frame
	assert(host.visits.contacts.friends[0].access=="invite")
	friend.visits.controls.refresh.pressed.emit()
	while friend.visits.busy:await process_frame
	assert(friend.visits.controls.homes.has(owner_id))
	await shot("invitations")
	host.visits.controls.back.pressed.emit()
	host.controls.visit.pressed.emit()
	while host.busy:await process_frame
	var resident=host.builder
	resident.view.motion.position=Vector2(4.5,3.5)
	resident.view.yaw=PI
	resident.view.eye_camera()
	await create_timer(.32).timeout
	friend.visits.controls.homes[owner_id].visit.pressed.emit()
	while friend.busy:await process_frame
	var room=friend.builder
	assert(room.guest and not room.can_move and not room.catalog.visible)
	assert(room.view.actors.has(owner_id))
	while not resident.view.actors.has(guest_id):await process_frame
	assert(not room.nav.save.visible and not room.controls.store.visible)
	room.pick(room.draft.plan.objects[0])
	assert(not room.piece)
	room.view.pitch=-.07
	room.view.eye_camera()
	await shot("visiting")
	# The same x/y and floor packets place the visitor on the spiral in
	# the owner's room, including when eyes cross the upper slab first.
	room.view.motion.position=Vector2(room.draft.landing)+Vector2(1.5,.5)
	room.view.motion.snap()
	room.view.yaw=0.
	for step in 82:room.view.advance(1./60.,Vector2.UP)
	assert(room.draft.level==1 and room.view.stairs.walking())
	var expected:float=room.view.lens.position.y+room.view.WALL_HEIGHT-room.view.Walking.EYE
	var until:=Time.get_ticks_msec()+2500
	while Time.get_ticks_msec()<until:
		if resident.view.actors.has(guest_id) and absf(resident.view.actors[guest_id].goal.y-expected)<.02:break
		await process_frame
	assert(resident.view.actors.has(guest_id) and absf(resident.view.actors[guest_id].goal.y-expected)<.02)
	for step in 86:
		room.view.advance(1./60.,Vector2.UP)
		if not room.view.stairs.walking():break
	assert(room.draft.level==1 and not room.view.stairs.walking() and room.view.motion.allowed(room.view.motion.position))
	await use_bed(room,true)
	room.change_level(0)
	resident.unlock()
	resident.nav.group.pressed.emit()
	while resident.dialog.pending:await process_frame
	resident.dialog.actions.open.pressed.emit()
	while resident.dialog.pending:await process_frame
	assert(resident.dialog.crew.meeting.open)
	room.unlock()
	room.nav.group.pressed.emit()
	while room.dialog.pending:await process_frame
	assert(room.dialog.actions.has(owner_id))
	await shot("crew-invitation")
	room.dialog.actions[owner_id].pressed.emit()
	while room.dialog.pending:await process_frame
	assert(room.group_state.joined and not room.group_state.leader)
	assert(room.group_state.people.size()==2 and not room.can_move)
	await shot("crew-members")
	room.back()
	resident.back()
	resident.nav.visitors.pressed.emit()
	while host.visits.busy:await process_frame
	assert(host.visits.contacts.friends[0].here)
	host.visits.controls.friends[guest_id].move.pressed.emit()
	while host.visits.busy or not room.can_move:await process_frame
	host.visits.controls.friends[guest_id].key.pressed.emit()
	while host.visits.busy or room.admission!="key":await process_frame
	assert(not room.closet.can_use(),"Keys and edit permissions alone do not grant a personal wardrobe")
	host.game.move_to_front()
	await shot("visitors")
	host.visits.controls.back.pressed.emit()
	assert(not room.building)
	room.start_build()
	room.capture()
	room.pick(room.draft.plan.objects[0])
	if room.looking:
		press_wheel(room,MOUSE_BUTTON_WHEEL_UP)
		assert(room.piece.rotation==90)
		press_wheel(room,MOUSE_BUTTON_WHEEL_DOWN)
		assert(room.piece.rotation==0)
	room.cancel()
	room.switch_view(false)
	await process_frame
	assert(room.view.room.transform.is_equal_approx(Transform3D.IDENTITY),"The floor plan must use room coordinates")
	room.pointer=room.pixel(Vector2(.5,.5))
	room.pick(room.draft.plan.objects[0])
	room.pointer=room.pixel(resident.view.motion.position)
	room.aim()
	assert(room.inside(),"A visiting builder should see the room after changing camera modes")
	assert(room.issue=="Someone is standing there.","Occupied tile check failed for %s at %s near %s. %s"%[room.piece,resident.view.motion.position,room.view.nearby,room.issue])
	room.floor_buttons[1].pressed.emit()
	assert(room.draft.level==1 and not room.view.actors.has(owner_id))
	await create_timer(.62).timeout
	assert(not resident.view.actors.has(guest_id))
	room.pointer=room.pixel(resident.view.motion.position)
	room.aim()
	assert(not room.issue,room.issue)
	room.pointer=room.pixel(Vector2(3.5,1.5))
	room.aim()
	assert(not room.issue,room.issue)
	room.click(true)
	assert(room.draft.dirty())
	# The resident works on a private yard draft while the visitor saves
	# an upstairs chair move. Undo must retain the visitor's committed move.
	resident.start_build()
	resident.open_yard()
	resident.garden.cards.roses.pressed.emit()
	resident.garden.aim(Vector2i(1,2))
	resident.garden.drop()
	assert(resident.draft.yard_dirty())
	room.save()
	while room.pending:await process_frame
	assert(not room.draft.dirty(),room.notice)
	while resident.draft.state.version!=room.draft.state.version and not resident.newer:await process_frame
	assert(not resident.newer,"An unrelated chair move blocked yard editing")
	assert(resident.editing_yard and resident.draft.yard_dirty() and resident.draft.yard.objects.size()==1)
	resident.nav.undo.pressed.emit()
	assert(not resident.draft.dirty())
	resident.nav.save.pressed.emit()
	assert(resident.draft.plan.objects.is_empty())
	assert(resident.draft.floors[1].objects.any(func(obj):return obj.definitionId=="chair" and obj.x==3))
	assert(not room.catalog.tabs.has("Garden") and not room.garden)
	await use_bed(room)
	await use_bed(resident)
	resident.change_level(0)
	resident.unlock()
	room.unlock()
	room.back()
	while not friend.visits or friend.visits.busy:await process_frame
	assert(friend.visits.controls.homes[owner_id].has("move_out"))
	resident.nav.visitors.pressed.emit()
	while host.visits.busy:await process_frame
	assert(host.visits.contacts.friends[0].resident)
	assert(host.visits.body.find_children("*","Label",true,false).any(func(label):return label.text.begins_with("Roommate")))
	host.visits.controls.back.pressed.emit()
	await reconnect_at_bed(owner_id)
	friend.visits.controls.homes[owner_id].move_out.pressed.emit()
	while friend.visits.busy:await process_frame
	assert(not friend.visits.controls.homes[owner_id].has("move_out") and friend.visits.contacts.homes[0].access=="key")
	print("Shared bed, respawn and move-out verified")
	friend.visits.controls.homes[owner_id].visit.pressed.emit()
	while friend.busy:await process_frame
	room=friend.builder
	assert(room.can_move and room.draft.level==0 and room.draft.floors[1].objects.any(func(obj):return obj.definitionId=="chair" and obj.x==3))
	room.start_build()
	resident.nav.visitors.pressed.emit()
	while host.visits.busy:await process_frame
	host.visits.controls.friends[guest_id].move.pressed.emit()
	while host.visits.busy or room.can_move:await process_frame
	assert(not room.nav.save.visible)
	host.visits.controls.friends[guest_id].revoke.pressed.emit()
	while host.visits.busy or friend.builder!=null:await process_frame
	while friend.loading:await process_frame
	assert(friend.status.text!="")
	host.visits.controls.back.pressed.emit()
	await build_and_retry(resident,0)
	await build_and_retry(resident,1)
	resident.change_level(0)
	resident.view.return_to_door()
	resident.view.yaw=PI
	resident.view.eye_camera()
	assert(resident.view.aiming_at_exit())
	resident.exit_to_street()
	assert(host.game.get_meta("address")[0]==owner_id)
	await create_timer(.35).timeout
	host.game.queue_free()
	friend.game.queue_free()
	await process_frame
	var reopened=await connect_client("RRO_TEST_OWNER")
	reopened.controls.visit.pressed.emit()
	while reopened.busy:await process_frame
	assert(reopened.builder.draft.yard.objects[0].definitionId=="roses")
	for level in 2:
		reopened.builder.change_level(level)
		var objects:Array=reopened.builder.draft.plan.objects
		assert(objects.size()==(3 if level else 1))
		var saved:Dictionary=objects.back()
		assert(saved.definitionId=="floor-lamp" and saved.rotation==90 and saved.x==5 and saved.y==4)
	reopened.builder.change_level(0)
	reopened.builder.exit_to_street()
	await create_timer(.35).timeout
	reopened.game.queue_free()
	await process_frame
	print("Verified rejected and retried purchases in first person and overhead, both floors reloaded")
	print("Two-client visits verified")
	quit()
