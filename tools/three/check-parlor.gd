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

func select(wrapper,caption:String) -> void:
	wrapper.host.move_to_front()
	await process_frame
	for button in wrapper.choices:
		if button.visible and button.text==caption:
			assert(not button.disabled)
			assert(button.get_minimum_size().x<=178 and button.get_minimum_size().y<=46)
			var point:Vector2=button.get_global_rect().get_center()
			var motion:=InputEventMouseMotion.new()
			motion.position=point
			motion.global_position=point
			root.push_input(motion,true)
			for down in [true,false]:
				var e:=InputEventMouseButton.new()
				e.position=point
				e.global_position=point
				e.pressed=down
				e.button_index=MOUSE_BUTTON_LEFT
				e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
				root.push_input(e,true)
				if down:await create_timer(.2).timeout
			if button.get_meta("action").action in ["stake","rules"]:return
			assert(wrapper.queued,caption+" was lost during a network update")
			while wrapper.queued or wrapper.pending:await process_frame
			assert(not wrapper.ended,wrapper.status.text)
			return
	assert(false,"Missing "+caption+" · "+wrapper.status.text)

func join(live,screen) -> void:
	await select(screen,"Ask to play")
	while not live.status.text.contains("wants"):await process_frame
	assert(live.status.text.contains("Cameron"))
	await select(live,"Start match")
	while not screen.contest or screen.channel.epoch!=live.channel.epoch:await process_frame
	assert(live.fans==0 and live.contest.seat==0 and screen.contest.seat==1)
	assert(live.status.text.contains("Your turn") and screen.status.text.contains("Morgan"))
	assert(not live.machine.watching and screen.machine.watching)

func pool_turn(shooter,other,shot:int) -> void:
	var game=shooter.machine
	if shot>1:
		assert(game.table.phase==game.Rack.Phase.HAND)
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		click.position=game.Rack.HEAD
		game._gui_input(click)
		assert(game.table.phase==game.Rack.Phase.AIM)
	press(other.machine,true)
	assert(not other.machine.charging)
	# Short shot, no object contact. The other player gets ball in hand.
	press(game,true)
	await create_timer(.063).timeout
	assert(game.charging and game.power>.035)
	press(game,false)
	assert(game.table.shots==shot)
	while game.table.phase==game.Rack.Phase.ROLL:await process_frame
	press(game,true)
	assert(not game.charging)
	while not game.watching or other.contest.serial<shot:await process_frame
	assert(other.machine.table.shots==shot and other.machine.table.turn==other.contest.seat)
	assert(other.machine.table.fouls==game.table.fouls)
	if shot==5:
		assert(other.contest.finished and other.machine.watching and other.status.text.contains("You won"))
	else:assert(not other.machine.watching)

func darts_turn(shooter,other) -> void:
	var game=shooter.machine
	press(other.machine,true)
	assert(other.machine.phase==game.AIM)
	for i in 3:
		press(game,true)
		await create_timer(.19).timeout
		assert(game.phase==game.WINDUP)
		press(game,false)
		while game.phase==game.FLIGHT:await process_frame
		assert(game.darts[game.seat]==i+1)
	assert(game.phase==game.TURN)
	press(game,true)
	press(game,true)
	assert(game.phase==game.AIM,"Shooter retained control after handing off")
	while not game.watching or other.machine.watching:await process_frame
	assert(game.darts==other.machine.darts and game.scores==other.machine.scores)
	assert(game.turn==other.machine.seat and other.machine.hits.is_empty())

func online_match(owner,friend,sku:String) -> void:
	print("Network ",sku)
	look(owner,sku,-.42)
	look(friend,sku,.42)
	await create_timer(.65).timeout
	var live=await open(owner,false)
	var screen=await open(friend,true)
	if sku=="pinball":
		var balance:int=owner.game.bootstrap.character.cashCents
		await select(screen,"No wager   ↻")
		await select(screen,"Offer $5 each")
		while not live.status.text.contains("wants"):await process_frame
		assert(live.status.text.contains("$5 each"))
		await select(live,"Stake $5")
		while not screen.contest:await process_frame
		assert(owner.game.bootstrap.character.cashCents==balance-500 and screen.contest.stakeCents==500)
		await select(live,"Forfeit")
		while screen.contest:await process_frame
		assert(owner.game.bootstrap.character.cashCents==balance)
		live.close()
		while not screen.ended:await process_frame
		screen.close()
		await process_frame
		return
	await join(live,screen)
	if sku=="pool-table":
		for shot in range(1,6):
			if shot%2:await pool_turn(live,screen,shot)
			else:await pool_turn(screen,live,shot)
		await select(screen,"Rematch")
		while live.contest.get("again")!="received":await process_frame
		await select(live,"Accept rematch")
		while screen.contest.finished:await process_frame
		assert(not live.machine.watching and live.machine.table.shots==0)
		await select(live,"End match")
		while screen.contest:await process_frame
		assert(not live.machine.table.duo and screen.machine.watching)
	else:
		await darts_turn(live,screen)
		await darts_turn(screen,live)
		assert(live.machine.darts==[3,3] and live.machine.round_no==2)
		escape(screen)
		while live.contest:await process_frame
		assert(not live.machine.duo and live.machine.darts==[0,0])
		look(friend,sku,.42)
		screen=await open(friend,true)
		await join(live,screen)
		assert(live.machine.darts==[0,0] and live.machine.duo)
	live.close()
	while not screen.ended:await process_frame
	screen.close()
	await process_frame

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var owner=await enter("RRO_TEST_OWNER")
	var friend=await enter("RRO_TEST_FRIEND",owner.game.bootstrap.character.id)
	assert(friend.guest and not friend.can_move)
	if OS.get_environment("RRO_TEST_ONLINE")=="1":
		for sku in ["pool-table","dart-board","pinball"]:await online_match(owner,friend,sku)
		print("Two-client network matches verified")
		await finish(owner,friend)
		return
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
		assert(live.fans==1 and screen.status.text.begins_with("Watching live"))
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
	await finish(owner,friend)

func finish(owner,friend) -> void:
	owner.session.leave()
	friend.session.leave()
	await create_timer(.35).timeout
	owner.game.queue_free()
	friend.game.queue_free()
	await process_frame
	print("Two-client home games verified")
	quit()
