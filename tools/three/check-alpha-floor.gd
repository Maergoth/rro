extends "check-tableside.gd"
## Drive two choices on a real seated rig, then interrupt, edit and retry the
## same multi-seat course on each POS. The fixture never contacts a live world.

func greet() -> void:
	var greeting:={"part":"tone","speaker":game.line.diners[0],"greeting":{"approaches":[
		{"id":"warm","preference":2},{"id":"playful","preference":1},
		{"id":"direct","preference":-2},{"id":"formal","preference":-1}]}}
	var attempt:={"id":"welcome","partyId":"party","activityId":"server-contextual-greeting",
		"context":{"conversation":true},"challengeKind":"order","claimedByCharacterId":game.bootstrap.character.id,
		"label":"Greet","ownerRoleId":"server","phaseIndex":0,"phaseCount":2,"phase":{"actions":["service"]},
		"challenge":{"kind":"order","conversation":greeting}}
	game._open_station(attempt)
	await create_timer(.56).timeout
	station=game.activity_window.workspace
	assert(station and station.focus.framed)
	var round_ui=station.conversation.greeting
	var face:ShaderMaterial=round_ui.face
	assert(face and not station.conversation.diner and not station.tablet)
	assert(station.focus.guest_key=="party/0")
	for b in round_ui.choices:
		assert(round_ui.pad.get_global_rect().encloses(b.get_global_rect()))
		for label in b.find_children("*","Label",true,false):
			assert(label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x<=(label.size.x+1.))
	for i in [2,0,1]:
		var at:Vector2=round_ui.choices[i].get_global_rect().get_center()
		var motion:=InputEventMouseMotion.new()
		motion.position=at
		motion.global_position=at
		root.push_input(motion,true)
		await create_timer(.24).timeout
		var expression:float=face.get_shader_parameter("displeasure")
		assert(expression>.5 if i==2 else expression<-.5)
		await game.shot(["welcome-first","welcome-second","welcome-frown"][i])
		if i==2:continue
		_push(at)
		await _settle()
		assert(game.realtime.messages.size()==i)
	assert(game.realtime.messages.front().inputs==["warm","playful"])
	# Simulate the next ticket arriving before the greeting acknowledgement.
	# There is no release or recapture of the first-person scene in between.
	var drink:Dictionary=game.line.merged({"part":"drink","reaction":"","line":"A plain soda, please.",
		"courseSeats":[1,2],"courseLine":0,"courseLast":false},true)
	var incoming:Dictionary=game.activity_window.last_seen.duplicate(true)
	incoming.phaseIndex=1
	incoming.challenge={"kind":"order","conversation":drink}
	game.latest_snapshot.tasks=[incoming]
	game.activity_window.snapshot([incoming])
	await game.activity_window.acknowledge("1",{"score":100,"completed":false,"rapport":74,"nextPhaseIndex":1})
	await create_timer(.4).timeout
	assert(game.activity_window.workspace==station and not station.conversation.greeting)
	assert(station.conversation.listening and station.tablet and station.focus.framed)
	game.activity_window.return_ticket()
	game.latest_snapshot.tasks=[]
	await _settle()
	assert(not game.activity_window and game.realtime.releases==["welcome"])
	assert(is_zero_approx(face.get_shader_parameter("displeasure")))

func press_control(control:Control,held:bool) -> void:
	if held:await _tap(control)
	else:
		game.click(control)
		await _settle()

func editor(held:bool) -> void:
	game.current_task_panel.set_meta("table_entries",{"party":{"tableNumber":3}})
	pad=game.open(not held)
	station=game.activity_window.workspace
	if held:
		await create_timer(.38).timeout
		await _look(true)
	else:await _settle()
	assert(pad.course and pad.deferred!=held)

func enter(held:bool,seat:int,main:int,modifier:int) -> void:
	await press_control(pad.course.list.get_child(seat-1),held)
	assert(pad.course.seat==seat)
	await press_control(pad.choices[main],held)
	await press_control(pad.modifiers[modifier],held)
	await press_control(pad.tabs.sides,held)
	await press_control(pad.choices.front(),held)
	assert(pad.course._complete(seat))
	game.key(KEY_ESCAPE)
	await _settle()
	assert(pad.course.cover.visible and pad.course.scroll.visible)

func order(held:bool) -> Dictionary:
	var wire:Array=game.realtime.messages
	var previous:=wire.size()
	await editor(held)
	if held:await press_control(pad.course.table_list.get_child(0).get_child(0),true)
	assert(not pad.course.draft.seats)
	await enter(held,2,0,0)
	assert(pad.send.disabled)
	# Even a reused ticket ID cannot carry edits to the next party at T3.
	var ticket:Dictionary=game.activity_window.last_seen
	pad.course.pause_entry(game,ticket)
	assert(not pad.course.resume(game,ticket.merged({"partyId":"replacement"},true),pad.order))
	for change in [{"courseSeats":[1]},{"menu":[]},{"part":"dessert"}]:
		pad.course.pause_entry(game,ticket)
		assert(not pad.course.resume(game,ticket,pad.order.merged(change,true)))
	game.activity_window.return_ticket()
	await _settle()
	assert(not game.activity_window and game.realtime.releases.back()=="ticket" and wire.size()==previous)
	await editor(held)
	assert(pad.table_info()=={"tableNumber":3} and pad.course._complete(2))
	assert(not pad.course._complete(1) and pad.send.disabled)
	await enter(held,1,0,0)
	await enter(held,2,1,1)
	await game.shot("resumed-tablet" if held else "resumed-terminal")
	assert(not pad.send.disabled)
	await press_control(pad.send,held)
	assert(wire.size()==previous+1 and pad.send.disabled)
	var payload:Dictionary=wire.back()
	assert(payload.courseLines[0].inputs==["house",1,-1,"fries",-1])
	assert(payload.courseLines[1].inputs==["special",2,-1,"fries",-1])
	assert(payload.tableNumber==3)
	game.activity_window.reject_input(str(wire.size()))
	await _settle()
	assert(not pad.send.disabled)
	await press_control(pad.send,held)
	assert(wire.size()==previous+2 and wire.back()==payload)
	game.activity_window.acknowledge(str(wire.size()),{"courseSent":true,"tableNumber":3,"completed":true,"score":100})
	await _settle()
	if not held:await press_control(game.activity_window.continue_button,false)
	assert(not game.activity_window)
	return payload

func run() -> void:
	root.unfocusable=true
	create_timer(29.).timeout.connect(fail.bind("Floor checks timed out"))
	await prepare_room()
	await greet()
	game.line.merge({"courseSeats":[1,2],"courseLine":1,"courseLast":true,"reaction":"",
		"line":"A burger and fries, please.","withSide":true,"readMs":5000},true)
	var tablet:=await order(true)
	var terminal:=await order(false)
	assert(tablet.courseLines==terminal.courseLines and tablet.tableNumber==terminal.tableNumber)
	game.free()
	await _settle()
	print("PASS live diner expression and release, two greeting choices, interrupted order, seat edits and retries on both POS devices")
	quit()
