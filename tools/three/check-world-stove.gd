extends SceneTree

class Replay:
	extends RroRealtimeClient
	var sent:=""
	var body:={}
	func send_command(command_type:String,_id:String,payload:Dictionary)->String:
		sent=command_type
		body=payload
		return command_type

class Kitchen:
	extends "res://scripts/main.gd"
	func _ready()->void:
		pass

var game:=Kitchen.new()
var room:=RestaurantFloor.new()
var hud:=preload("res://scripts/floor_hud.gd").new()
var link:=Replay.new()
var data:Dictionary

func _initialize() -> void:
	run.call_deferred()

func apply(s:Dictionary) -> void:
	game.latest_snapshot=s
	room.set_snapshot(s)
	hud.refresh(s)
	if is_instance_valid(game.activity_window):game.activity_window.snapshot(s.tasks)

func frame(label:String) -> void:
	for i in 7:await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../../run/models/"+label+".png"))==OK)

func settle() -> void:
	await process_frame
	game.activity_window._process(.5)
	await process_frame
	assert(game.activity_window.camera.settled)

func check_full_range(_station) -> void:
	pass

func run() -> void:
	create_timer(18.).timeout.connect(quit.bind(1))
	data=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.add_child(link)
	game.realtime=link
	game.current_shift_id=data.opening.shift.id
	game.current_role_id="cook"
	game.timed_shift=true
	game.presence_kind="employee"
	game.bootstrap={"character":{"id":data.id}}
	game.current_floor=room
	game.current_task_panel=TaskPanel.new()
	game.add_child(game.current_task_panel)
	game.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.local_id=data.id
	game.latest_snapshot=data.opening
	room.set_snapshot(data.opening)
	assert(room.enable_3d())
	room.enable_visits(data.id)
	room.floor_hud=hud
	room.add_child(hud)
	hud.setup(game,room,game.current_task_panel)
	await process_frame

	var stove:Dictionary=hud.events.filter(func(p):return p.get("applianceId")==data.applianceId).front()
	assert(hud._in_reach(stove))
	var lens:Camera3D=room.iso.lens
	var eye:=lens.global_transform
	assert(room.iso.grill.live.has(data.first))
	hud._select(stove)
	await settle()
	var a=game.activity_window
	assert(a.between_orders and not is_instance_valid(hud.picker))
	assert(a.grill_queue.buttons.has(data.taskId))
	a.grill_queue.buttons[data.taskId].pressed.emit()
	assert(link.sent=="task.claim" and link.body.taskId==data.taskId)
	a.acknowledge(link.sent,data.claim)
	apply(data.selected)
	await settle()
	var w=a.workspace
	assert(w.grill_focus==-1 and not w.preview_id and room.iso.grill.previews.is_empty())
	assert(a.drawer.visible and not a.drawer.picked and w.buttons[0].disabled)
	var portion:Button=a.drawer.bins[a.drawer.protein][0]
	assert(not portion.disabled)
	portion.pressed.emit()
	assert(a.drawer.picked and not a.drawer.hand_cut and room.iso.grill.previews.has(w.preview_id))
	assert(w.grill_focus==1)
	w.buttons[5].pressed.emit()
	assert(w.grill_focus==2)
	await frame("stove-select")
	w.buttons[0].pressed.emit()
	assert(link.sent=="kitchen.start" and link.body.applianceId==data.applianceId and link.body.position==3)
	assert(link.body.protein==a.drawer.protein and link.body.thicknessPct==0 and not link.body.handCut)
	a.acknowledge(link.sent,data.start)
	apply(data.hot)
	await frame("stove-cooking")
	assert(room.iso.grill.live.size()==2 and room.iso.grill.previews.is_empty())
	assert(w.temperature_target>0 and w.flip_button.visible and w.buttons[0].text=="Finish")
	assert(w.buttons[1].text.contains("Check Temp"))
	assert(a.grill_target.visible and a.grill_target.grill_marks()=="crosshatch")
	assert(a.grill_target.side_button.visible and not a.grill_target.side_button.disabled)
	a.grill_target.side_button.pressed.emit()
	assert(link.sent=="kitchen.side" and link.body.taskId==data.taskId)
	a.acknowledge(link.sent,data.side)
	assert(a.grill_target.side_button.disabled and a.grill_target.needs_side())
	w.buttons[1].pressed.emit()
	assert(link.sent=="kitchen.check" and link.body.taskId==data.taskId)
	a.acknowledge(link.sent,data.probe)
	assert(w.buttons[1].disabled and w._last_check.contains("°F") and w._last_check.contains("Not ready to flip"))
	link.sent=""
	w._check_sear()
	assert(link.sent=="")
	for receipt in data.flips:
		w.flip_button.pressed.emit()
		assert(link.sent=="kitchen.flip" and link.body.taskId==data.taskId)
		a.acknowledge(link.sent,receipt)
		assert(w.flips==receipt.flipCount and not a.finished and a.pan_active and not w.buttons[0].disabled)
	var rect:Rect2=w.grill_rect(2)
	var drag:=InputEventMouseButton.new()
	drag.button_index=MOUSE_BUTTON_LEFT
	drag.pressed=true
	drag.position=w.get_global_transform_with_canvas()*(rect.get_center()+Vector2.RIGHT*30.)
	w._input(drag)
	var motion:=InputEventMouseMotion.new()
	motion.position=w.get_global_transform_with_canvas()*(rect.get_center()+Vector2.DOWN*30.)
	w._input(motion)
	drag.pressed=false
	w._input(drag)
	var quarter:=90 if data.claim.challenge.get("crosshatch") else 0
	assert(absf(w.turn_degrees-quarter)<.01)
	a.return_ticket()
	assert(link.sent=="kitchen.leave" and link.body.rotation==quarter)
	assert(lens.global_transform.is_equal_approx(eye))
	apply(data.away)
	await process_frame
	await process_frame
	assert(room.iso.grill.live.has(data.taskId) and (hud.looking or not hud.app_active))
	room.look_pitch=-.48
	var delta:Vector3=stove.point-lens.global_position
	room.look_yaw=atan2(-delta.x,-delta.z)
	await frame("stove-away")
	hud._select(stove)
	await settle()
	a=game.activity_window
	# A teammate may start working this grill while our order list is open.
	var job:Dictionary=data.released.tasks.filter(func(t):return t.id==data.taskId).front()
	apply(data.other)
	assert(hud.stove_in_reach(data.applianceId)=="" and not hud.can_start(job))
	assert(a.workspace.buttons[5].disabled and a.workspace.buttons[3].disabled)
	assert(not a.grill_queue.buttons.has(data.taskId))
	assert(a.grill_queue.buttons[data.first].disabled)
	a.select_grill_food(job)
	assert(link.sent!="kitchen.focus")
	apply(data.released)
	assert(hud.can_start(job) and not a.workspace.buttons[5].disabled)
	assert(a.grill_queue.buttons[data.taskId].get_node("Action").text=="Take over pan")
	a.workspace.buttons[5].pressed.emit()
	assert(link.sent=="kitchen.focus" and link.body.taskId==data.taskId)
	a.acknowledge(link.sent,data.focus)
	apply(data.back)
	await settle()
	assert(a.pan_active and a.workspace.grill_focus==2)
	assert(a.workspace.flips==2 and a.workspace.buttons[1].disabled)
	await check_full_range(a)
	assert(a.grill_target.visible and a.grill_target.needs_side() and a.grill_target.side_button.disabled)
	# A final stage cannot leave until the side is done.
	a.last_seen.phaseCount=a.phase+1
	a._side_controls()
	assert(a.workspace.buttons[0].disabled)
	a.grill_target.start_side(100,2,2100)
	assert(not a.grill_target.needs_side() and not a.workspace.buttons[0].disabled)
	a.workspace.buttons[0].pressed.emit()
	assert(link.sent=="kitchen.turn" and link.body.finish)
	# This replay ends at the finish request. No completion receipt is
	# delivered here, so the leave control must stay locked during teardown.
	assert(a.waiting and a.release.disabled)
	a.close()
	print("Verified world stove, cut selection, shared burners, target, hot side, temperature, repeated flips, crosshatch and refocus")
	if data.has("idle"):await host_check()
	for player in game.sound.decks+game.sound.voices:
		player.stop()
		player.stream=null
	game.queue_free()
	await process_frame
	await create_timer(.25).timeout
	quit()

func host_check() -> void:
	apply(data.idle)
	await process_frame
	var arrival:Dictionary=data.idle.tasks.filter(func(job):return job.id==data.arrival.taskId).front()
	game.begin_activity(arrival)
	assert(link.sent=="task.claim")
	var a=game.activity_window
	a.acknowledge(link.sent,data.arrival)
	assert(a.workspace.choices.size()>0)
	await frame("host-choices")
	a.workspace.choices[0].pressed.emit()
	assert(link.body.escort=="lead")
	a.acknowledge(link.sent,data.lead)
	apply(data.depart)
	assert(not is_instance_valid(game.activity_window))
	for i in 160:room.iso.diners.animate(room.iso,.05)
	var id:String=data.party+"/0"
	var before:Vector3=room.iso.diners.guests[id].actor.position
	apply(data.there)
	await process_frame
	for i in 50:room.iso.diners.animate(room.iso,.05)
	assert(before.distance_to(room.iso.diners.guests[id].actor.position)>.2)
	var table:Dictionary=hud.events.filter(func(p):return p.party==data.party and p.jobs).front()
	assert(hud._in_reach(table))
	hud._select(table)
	a=game.activity_window
	assert(link.body.escort=="seat")
	a.acknowledge(link.sent,data.sit)
	apply(data.seating)
	await process_frame
	var board=a.workspace
	board._process(.55)
	assert(board.targets.size()==data.drops.size())
	for i in 200:room.iso.diners.animate(room.iso,.05)
	await frame("host-ready")
	for i in data.drops.size():
		var guest:Dictionary=board.targets[i]
		var pixel:Vector2=room.iso.lens.unproject_position(guest.plate.global_position)
		var to_ui:Transform2D=board.get_global_transform_with_canvas().affine_inverse()*room.iso.get_global_transform_with_canvas()
		var button:=InputEventMouseButton.new()
		button.button_index=MOUSE_BUTTON_LEFT
		button.pressed=true
		button.position=board.get_global_transform_with_canvas()*board.HANDLE.get_center()
		board._input(button)
		assert(board.drag)
		button.pressed=false
		button.position=board.get_global_transform_with_canvas()*(to_ui*(pixel/Vector2(room.iso.viewport_3d.size)*room.iso.size))
		board._input(button)
		assert(not board.drag and board.served.size()==i+1)
		assert(link.body.escort=="menu" and link.body.inputs[0]==i)
		assert(link.body.inputs[3] and abs(link.body.inputs[1])<=12 and abs(link.body.inputs[2])<=12)
		var entry:Dictionary=data.drops[i]
		a.acknowledge(link.sent,entry.response)
		apply(entry.snapshot)
		if i==1:
			await frame("host-menus")
			for tick in 50:room.iso.diners.animate(room.iso,.05)
			assert(board.targets[0].paper.lift>.95 and not board.targets[2].paper.visible)
	assert(a.finished and a.continue_button.visible and not room.get_meta("placing_menus",false))
	a.continue_button.pressed.emit()
	assert(not is_instance_valid(game.activity_window))
	print("Verified party escort, seat timing, individual projected menus and return to the floor")
