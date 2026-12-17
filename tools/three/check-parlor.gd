extends SceneTree
## Exercise the normal home camera hit test, in-room interaction, leases,
## spectator frames and exit paths on two authenticated clients.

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
	func choose_trip(destination:Dictionary,direct:Callable) -> void:
		assert(destination.kind=="home")
		direct.call()

func _initialize() -> void:
	if not OS.get_environment("RRO_TEST_URL").begins_with("http://127.0.0.1:"):
		quit(1)
		return
	run.call_deferred()
	create_timer(35.).timeout.connect(func():quit(2))

func enter(token:String,owner:=""):
	var client:=Client.new()
	client.token=OS.get_environment(token)
	root.add_child(client)
	while not client.bootstrap:await process_frame
	client.show_market_screen()
	client.career_view.controls.Homes.pressed.emit()
	var market=client.career_view.housing_window
	while market.loading:await process_frame
	if owner:
		market.controls.visits.pressed.emit()
		while market.visits.busy:await process_frame
		market.visits.controls.homes[owner].visit.pressed.emit()
	else:market.controls.visit.pressed.emit()
	while market.busy:await process_frame
	return market.builder

func shot(name:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var dest:=OS.get_environment("RRO_TEST_OUT").path_join(name+".png")
	assert(root.get_texture().get_image().save_png(dest)==OK)

func look(room,sku:String,offset:float) -> void:
	var eye:Vector2={"dart-board":Vector2(6.,3.45),"pool-table":Vector2(2.5,5.5),"pinball":Vector2(8.,5.45)}[sku]
	room.view.motion.position=eye+Vector2(offset,0.)
	room.view.pitch=-.43 if sku=="pool-table" else -.1
	room.view.yaw=0.
	room.view.eye_camera()
	# An off-screen window deliberately cannot capture the real cursor.
	room.looking=true
	room.hud.hide()
	room.pointer=room.stage.size*.5
	room.aim()
	assert(room.interactions.current.get("definitionId")==sku,str([sku,room.action_hint]))
	assert(room.action_hint.contains("Play or watch"))
	room.session.until_sync=0.

func open(room,watch:bool):
	room.click(true)
	assert(is_instance_valid(room.dialog))
	var wrapper=room.dialog
	while wrapper.pending:await process_frame
	assert(not wrapper.ended and is_instance_valid(wrapper.machine),wrapper.status.text)
	assert(wrapper.machine.watching==watch)
	assert(wrapper.machine.size==Vector2(1280,720))
	return wrapper

func press(game,down:bool) -> void:
	var key:=InputEventKey.new()
	key.keycode=KEY_SPACE
	key.pressed=down
	game._gui_input(key)

func escape(wrapper) -> void:
	var key:=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	wrapper._input(key)

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var owner=await enter("RRO_TEST_OWNER")
	var friend=await enter("RRO_TEST_FRIEND",owner.game.bootstrap.character.id)
	assert(friend.guest and not friend.can_move)
	for sku in ["pool-table","dart-board","pinball"]:
		print("Testing ",sku)
		look(owner,sku,-.42)
		await create_timer(.65).timeout
		owner.game.move_to_front()
		await shot(sku+"-room")
		look(friend,sku,.42)
		await create_timer(.44).timeout
		var live=await open(owner,false)
		var screen=await open(friend,true)
		while not live.fans or not screen.channel.seq:await process_frame
		assert(live.fans==1 and screen.status.text=="Watching live")
		var viewer=screen.machine
		press(viewer,true)
		assert(not viewer.get("charging") and not viewer.get("held"))
		press(viewer,false)
		var game=live.machine
		press(game,true)
		await create_timer(.6).timeout
		await shot(sku+"-player")
		press(game,false)
		var now:int=screen.channel.seq
		while screen.channel.seq<=now:await process_frame
		if sku=="dart-board":
			while not viewer.hits:await process_frame
			assert(viewer.hits==game.hits and viewer.scores==game.scores and viewer.darts==[1,0])
		elif sku=="pool-table":
			while viewer.table.shots!=1 or viewer.table.p[0]==viewer.table.HEAD:await process_frame
			assert(viewer.ready_state)
		else:
			while viewer.phase==viewer.READY or viewer.position_ball==viewer.REST:await process_frame
			assert(viewer.sampled)
		var state:Array=game.pack_state()
		for field in state:assert(field is int)
		assert(JSON.stringify(state).length()<2048)
		print(sku,"  ",state.size()," integers  ",JSON.stringify(state).length()," bytes")
		friend.game.move_to_front()
		await shot(sku+"-watching")
		escape(screen)
		assert(friend.dialog==null and is_instance_valid(owner.dialog))
		while live.fans:await process_frame
		assert(live.last_pose.is_empty())
		look(friend,sku,.42)
		var again=await open(friend,true)
		# Leaving the cabinet ends all linked observers, but not the home visit.
		live.close()
		while not again.ended:await process_frame
		assert(again.status.text=="Game ended")
		again.close()
		assert(owner.dialog==null and friend.dialog==null)
		look(friend,sku,.42)
		var takeover=await open(friend,false)
		assert(takeover.fans==0)
		takeover.close()
		await process_frame
	look(owner,"pinball",-.42)
	owner.click(true)
	assert(owner.dialog.pending)
	escape(owner.dialog)
	await create_timer(.27).timeout
	look(friend,"pinball",.42)
	var freed=await open(friend,false)
	assert(not freed.machine.watching)
	for allowed in [true,false]:
		owner.game.api.post_json("/v1/housing/visits",{"action":"grant","access":"key","friendId":friend.session.local_id,"canMove":allowed},Callable())
		while friend.can_move!=allowed:await process_frame
		assert(friend.dialog==freed and not friend.hud.visible)
	friend.back()
	assert(friend.dialog==null and (friend.hud.visible or friend.looking))
	owner.session.leave()
	friend.session.leave()
	await create_timer(.35).timeout
	owner.game.queue_free()
	friend.game.queue_free()
	await process_frame
	print("Two-client home games verified")
	quit()
