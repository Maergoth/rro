extends "check-diners.gd"
## Drive real screen coordinates through the held tablet, notebook and
## customer callout. Use a disposable wire and an isolated notepad.
class Game extends "res://../../tools/three/order-entry-fixture.gd":
	pass

var game:=Game.new()
var station
var pad

func _push(point:Vector2,button:=MOUSE_BUTTON_LEFT,draw_to:=Vector2.INF) -> void:
	var hover:=InputEventMouseMotion.new()
	hover.position=point
	hover.global_position=point
	root.push_input(hover,true)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=point
		e.global_position=point
		e.button_index=button
		e.pressed=down
		e.button_mask=(1<<(button-1)) if down else 0
		root.push_input(e,true)
		if down and draw_to.is_finite():
			var drag:=InputEventMouseMotion.new()
			drag.position=draw_to
			drag.global_position=draw_to
			drag.relative=draw_to-point
			drag.button_mask=e.button_mask
			root.push_input(drag,true)
			point=draw_to

func _settle() -> void:
	for i in 5:await process_frame

func _look(down:bool) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=station.size*Vector2(.5,.82 if down else .26)
	motion.global_position=motion.position
	motion.relative=Vector2(0,422 if down else -422)
	root.push_input(motion,true)
	assert(station.looking_down==down)
	await create_timer(.23).timeout
	assert(station.glance==(1. if down else 0.))

func _tap(button:Control) -> void:
	var device=station.tablet
	var local:=button.get_global_rect().get_center()
	var screen:Vector2=device.to_screen(local)
	assert(device._hit(screen).distance_to(local)<.1)
	_push(screen)
	await _settle()

func _next() -> void:
	assert(game.realtime.messages.back().deferOrder)
	var next:Dictionary=game.line.merged({"courseLine":1,"courseLast":true,"speaker":game.line.diners[1],
		"line":"I’ll take the butter-basted steak, medium rare, with fries."},true)
	var challenge:={"kind":"order","conversation":next}
	var activity=game.activity_window
	var incoming:Dictionary=activity.last_seen.duplicate(true)
	incoming.phaseIndex=1
	incoming.challenge=challenge
	game.latest_snapshot.tasks=[incoming]
	activity.snapshot([incoming])
	activity.acknowledge(str(game.realtime.messages.size()),{"noted":true,"nextPhaseIndex":1,"challenge":challenge})
	pad=station.conversation
	await create_timer(.4).timeout
	assert(station.focus.framed and pad.listening and station.seat==2)

func _open(tablets:bool) -> void:
	game.current_task_panel.set_meta("heard_orders",{})
	game.latest_snapshot.layout.pos.tablets=tablets
	pad=game.open()
	station=game.activity_window.workspace
	await create_timer(.45).timeout
	assert(station.focus.framed and pad.listening and not game.activity_window.panel.visible)
	assert(not game.activity_window.shade.visible and not pad.diner)
	assert(pad.speech.visible and pad.speech.position.y>view.size.y*.2)
	assert(station.focus.speaking)
	if DisplayServer.get_name()=="headless":
		_push(station.face_hit.get_global_rect().get_center())
		await _settle()
		assert(pad.eye_contact_ms>0 and pad.eye_looking)
		_push(pad.speech.get_global_rect().get_center())
		await _settle()
		assert(pad.eye_looking)

func _deferred_tablet() -> void:
	var room:=game.current_floor
	var hud=room.floor_hud
	var snap:Dictionary=game.latest_snapshot
	snap.layout.pos.tablets=true
	snap.serverTime=Time.get_ticks_msec()
	snap.posChecks=[]
	snap.hostStand.tables=[{"partyId":"party","tableLabel":"T3"}]
	pad=game.open(true)
	assert(game.activity_window.panel.visible and pad.deferred)
	snap.tasks=[game.activity_window.last_seen.duplicate(true)]
	game.activity_window.close()
	await _settle()
	room.local_id=game.bootstrap.character.id
	hud.data=snap
	game.current_role_id="server"
	room.visits_blocked=false
	room.set_process(true)
	hud.open_tablet()
	await _settle()
	assert(hud.handheld and hud.picker)
	var map=hud.picker.get_node("HostFloor")
	_push(hud.handheld.to_screen(map._px(map.tables.east.grid).get_center()+map.global_position))
	await _settle()
	assert(map.selected=="east")
	await game.shot("held-pos")
	var enter=hud.picker.find_children("*","Button",true,false).filter(func(b):return b.text=="Enter order").front()
	_push(hud.handheld.to_screen(enter.get_global_rect().get_center()))
	await _settle()
	assert(not hud.handheld and game.activity_window)
	station=game.activity_window.workspace
	pad=station.conversation
	assert(station.tablet.raised and pad.deferred and pad.table_info()=={"tableNumber":3})
	assert(not pad.speech.visible and not pad.listening)
	game.key(KEY_N)
	await _settle()
	assert(station.paper)
	game.key(KEY_N)
	await _settle()
	assert(station.tablet.visible and not station.paper)
	game.activity_window.close()
	await _settle()

func _present_check() -> void:
	var pos:Vector3=view.lens.position
	var gaze:Vector3=view.lens.rotation
	var request:={"stage":"payment","guests":2,"seats":[1],"checkCents":2450}
	var ticket:={"id":"bill","partyId":"party","label":"Payment","activityId":"server-split-payment",
		"challengeKind":"payment","rivalry":null,"claimedByCharacterId":null,"ownerRoleId":"server",
		"phaseIndex":0,"phaseCount":1,"phase":{"actions":["service"]},"context":{"checkCents":2450}}
	var challenge:={"kind":"payment","assist":"Check the split before you send the receipt.","timeLimitMs":0,"sequence":[2,1],"recipe":{"name":"House burger"},"service":request}
	var wire=game.realtime.messages
	var before:int=wire.size()
	game._open_station(ticket)
	var window=game.activity_window
	assert(not window.workspace and not window.panel.visible)
	window.acknowledge("claim-bill",{"claimed":true,"phaseIndex":0,"claimVersion":23,"challenge":challenge})
	window.snapshot([ticket]) # An older open snapshot is still in flight.
	var bill=window.workspace
	assert(bill.get_script()==preload("res://scripts/tableside_payment.gd") and not window.shade.visible)
	game.latest_snapshot.version=23
	ticket.claimedByCharacterId=game.bootstrap.character.id
	ticket.challenge=challenge
	window.snapshot([ticket])
	await create_timer(.71).timeout
	assert(window.workspace==bill and bill.bubble.visible and bill.tail.visible and not window.countdown.visible)
	assert(window.release.visible and bill.table_label=="T3 + T5")
	assert(wire.size()==before)
	_push(bill.get_global_transform()*bill.sources[1].get_center())
	assert(bill._payment_preview()=="2 × $12.25")
	_push(bill.get_global_transform()*bill.targets[1].get_center())
	assert(wire.size()==before+1 and wire.back().inputs==[2,1])
	window.acknowledge(str(wire.size()),{"completed":true,"score":100,"outcome":"Check settled"})
	await _settle()
	assert(not game.activity_window and view.lens.rotation.is_equal_approx(gaze) and view.lens.position.is_equal_approx(pos))

func prepare_room() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS if "--small" in OS.get_cmdline_user_args() else Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var room:=game.current_floor
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.playable=true
	room.iso=view
	room.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var floor_plan:=layout()
	for x in WIDTH:
		floor_plan.walls.append({"x":x,"y":HEIGHT-1,"wallStyleId":"painted-plaster","edge":"south","openingType":"solid"})
	for y in HEIGHT:
		floor_plan.walls.append({"x":WIDTH-1,"y":y,"wallStyleId":"painted-plaster","edge":"east","openingType":"window" if y%4==1 else "solid"})
	for cell in floor_plan.cells:
		cell.roomTag="dining"
		cell.walkable=true
	floor_plan.walkToWork=true
	floor_plan.pos={"tablets":true}
	var snap:={"layout":floor_plan,"tasks":[],"parties":[{"id":"party","state":"ordering","kind":"npc","size":2,
		"tableLabel":"T3","tableObjectId":"east"}],"hostStand":{"tables":[],"floorTables":[]}}
	for i in floor_plan.objects.size():
		var table:Dictionary=floor_plan.objects[i]
		table.width=4
		table.height=2
		snap.hostStand.floorTables.append({"tableObjectId":table.id,"label":"T%d"%(i+1),"seats":4,
			"partyId":"party" if i==2 else null,"sectionIndex":i,"sat":i==2})
	game.latest_snapshot=snap
	room.set_snapshot(snap)
	room.first_person=true
	room.motion.position=Vector2(11.9,5.25)
	room.floor_hud=preload("res://scripts/floor_hud.gd").new()
	room.add_child(room.floor_hud)
	room.floor_hud.add_child(room.floor_hud.face_name)
	room.floor_hud.add_child(room.floor_hud.crew_caption)
	room.floor_hud.set_process(false)
	room.floor_hud.room=room
	room.floor_hud.equipment=view.equipment
	room.floor_hud.game=game
	room.floor_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.floor_hud._eye()
	view.eye_level(true)
	await _settle()

func run() -> void:
	create_timer(25.).timeout.connect(fail.bind("Tableside timeout"))
	await prepare_room()
	var room:=game.current_floor
	var initial:Vector3=view.lens.rotation
	game.line.merge({"courseSeats":[1,2],"courseLine":0,"courseLast":false,"reaction":"",
		"line":"May I get a house burger with bacon and fries, please?","withSide":true,"readMs":5800},true)
	var wire:Array=game.realtime.messages
	await _open(true)
	assert(station.tablet.binding.visible and not station.paper)
	var glass=station.tablet.surface
	assert(station.tablet.lift==0. and station.attending())
	_push(station.tablet.to_screen(pad.course.table_list.get_child(0).get_child(0).get_global_rect().get_center()))
	assert(pad.table_info().is_empty())
	_push(pad.speech.get_global_rect().get_center())
	await _settle()
	await game.shot("held-listening")
	var pitch:float=room.look_pitch
	var credit:int=pad.eye_contact_ms
	await _look(true)
	assert(room.look_pitch<pitch and station.tablet.lift==1.)
	assert(pad.eye_contact_ms==credit and not pad.eye_looking and not station.attending() and not pad.eye_badge.visible)
	await _look(false)
	assert(is_equal_approx(pitch,room.look_pitch) and station.attending() and pad.eye_badge.visible)
	_push(pad.speech.get_global_rect().get_center())
	await _settle()
	if DisplayServer.get_name()=="headless":assert(pad.eye_contact_ms>credit)
	await _look(true)
	await game.shot("held-map")
	await _tap(pad.course.table_list.get_child(0).get_child(0))
	assert(pad.table_info()=={"tableNumber":3})
	await _tap(pad.course.list.get_child(0))
	await _tap(pad.choices[0])
	await _tap(pad.modifiers[0])
	assert(pad.change==1)
	if DisplayServer.get_name()!="headless":
		while pad.listening and not pad.spoken[5].visible:await process_frame
		await create_timer(.09).timeout
	await game.shot("held-tablet")
	await _tap(pad.tabs.sides)
	await _tap(pad.choices[0])
	assert(pad.course._complete(1))
	game.key(KEY_N)
	await _settle()
	assert(station.paper.binding.visible and not station.tablet.binding.visible)
	var paper=station.paper
	var book=station.notebook
	assert(book.pages==[[]])
	_push(paper.to_screen(Vector2(48,145)))
	await process_frame
	assert(paper.is_editing())
	for key in [KEY_1,KEY_SPACE,KEY_B,KEY_U,KEY_R,KEY_G,KEY_E,KEY_R,KEY_SPACE,KEY_B,KEY_A,KEY_C,KEY_O,KEY_N]:game.key(key)
	await _settle()
	assert(book.pages[0][0].text=="1 BURGER BACON")
	_push(paper.to_screen(Vector2(65,195)),MOUSE_BUTTON_RIGHT,paper.to_screen(Vector2(183,203)))
	assert(book.pages[0].back().ink.size()==4)
	await _settle()
	await game.shot("held-notes")
	_push(paper.to_screen(Vector2(135,280)),MOUSE_BUTTON_RIGHT,station.size*Vector2(.5,.21))
	assert(station.looking_down and not paper.held)
	game.key(KEY_N)
	await _settle()
	assert(not station.paper and station.tablet.visible and pad.course._complete(1))
	await _tap(pad.later)
	await _next()
	assert(is_instance_valid(glass) and glass==station.tablet.surface)
	await _tap(pad.course.list.get_child(1))
	await _tap(pad.choices[1])
	await _tap(pad.modifiers[1])
	await _tap(pad.tabs.sides)
	await _tap(pad.choices.front())
	game.key(KEY_ESCAPE)
	await _settle()
	assert(pad.course.cover.visible and pad.course.scroll.visible and wire.size()==1)
	await game.shot("held-review")
	await _tap(pad.send)
	assert(wire.size()==2 and wire[1].tableNumber==3)
	assert(wire[1].courseLines[0].inputs==["house",1,-1,"fries",-1])
	assert(wire[1].courseLines[1].inputs==["special",2,-1,"fries",-1])
	game.activity_window.acknowledge("2",{"courseSent":true,"tableNumber":3,"completed":true,"score":100})
	await _settle()
	assert(not game.activity_window and view.lens.rotation.is_equal_approx(initial))
	game.line.verifyIds=true
	await _open(false)
	assert(not station.tablet and not station.paper and pad.notes_only and not pad.send and not pad.table_number)
	_push(station.advance.get_global_rect().get_center())
	assert(wire.back().checkIds)
	game.activity_window.acknowledge("3",{"idsChecked":true})
	game.line.verifyIds=false
	pad._update_line(6000)
	await _settle()
	assert(station.face_hit.visible and pad.repeat_button.visible)
	_push(station.face_hit.get_global_rect().get_center())
	assert(wire.back().repeatOrder)
	game.activity_window.acknowledge("4",{"repeatedOrder":true,"phase":0,"conversation":game.line})
	assert(pad.listening and not pad.eye_tracking)
	game.key(KEY_N)
	await _settle()
	assert(station.notebook.pages[0][0].text=="1 BURGER BACON")
	assert(not station.looking_down and station.paper.lift==0.)
	await _look(true)
	_push(station.paper.to_screen(Vector2(140,145)))
	await _settle()
	assert(station.editing())
	await _look(false)
	assert(not station.editing() and station.attending())
	_push(station.advance.get_global_rect().get_center())
	await _next()
	assert(station.notebook.pages[0].size()==3 and not station.tablet)
	_push(station.advance.get_global_rect().get_center())
	assert(wire.size()==6 and wire.back().deferOrder and not wire.back().has("courseLines"))
	game.activity_window.acknowledge("6",{"deferredOrder":true})
	await _settle()
	assert(not game.activity_window and not view.lens.has_node("OrderNotebook") and not view.lens.has_node("OrderTablet"))
	await _deferred_tablet()
	await _present_check()
	game.free()
	await _settle()
	print("PASS 3D tableside speech, mouse gaze, tablet course, paper, IDs, repeat, deferral, guest payment and camera restore")
	quit()
