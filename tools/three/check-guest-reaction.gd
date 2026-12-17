extends SceneTree
## Exercise the receipt and camera path without logging in or touching a save.
class Client:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		bootstrap={"character":{"id":"server"}}
		current_task_panel=TaskPanel.new()
		add_child(current_task_panel)
		current_task_panel.hide()
		current_task_panel.table_names={"party":"Table 4"}
		current_floor=RestaurantFloor.new()
		add_child(current_floor)
		current_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		current_floor.iso=preload("res://scripts/iso_room.gd").new()
		current_floor.add_child(current_floor.iso)
		current_floor.iso.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
var game:=Client.new()

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func capture(label: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../../run/models/career-guest-"+label+".png").simplify_path()
	if root.get_texture().get_image().save_png(path)!=OK:fail("Screenshot failed")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var iso:=game.current_floor.iso
	var layout:={"width":14,"height":10,"cells":[],"walls":[],"objects":[{"id":"prep","definitionId":"prep","x":3,"y":1,"rotation":0}],"entrance":{"x":4.5,"y":.5,"edge":"north"}}
	for y in 10:
		for x in 14:
			layout.cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
	game.latest_snapshot={"layout":layout,"parties":[{"id":"party","state":"waiting","size":2}]}
	iso.update_snapshot(game.latest_snapshot)
	iso.focus=Vector3(2,.75,.5)
	iso.zoom=.52
	iso.refresh_camera()
	var lens_before:=iso.lens.transform
	var seats:=[{"seat":1,"label":"Seat 1","color":"#3d85ce"},{"seat":2,"label":"Seat 2","color":"#c95a42"}]
	var talk:={"part":"main","table":"Table 4","reaction":"They nod politely.","tone":"Warm","speaker":seats[1],"diners":seats,
		"readMs":2800,"laughAtMs":0,"laughWindowMs":0,"seen":true,"modifiers":[],"line":"",
		"choices":["House burger","Butter-basted steak","Onion steak"],"ids":["house","special","tasting"]}
	var task:={"id":"ticket","partyId":"party","context":{"conversation":true},"challengeKind":"order","claimedByCharacterId":"server",
		"label":"Order","ownerRoleId":"server","phaseIndex":0,"phaseCount":2,"phase":{"actions":["serve"]},
		"challenge":{"kind":"order","conversation":talk}}
	var activity:=preload("res://scripts/activity_round.gd").new()
	game.activity_window=activity
	game.add_child(activity)
	activity.setup(game,task)
	for f in 8:await process_frame
	await capture("before")
	var voice_before:int=game.sound.voice
	activity.waiting=true
	activity.workspace.hide()
	activity.command="mock"
	activity.pending_inputs["mock"]=0
	game.on_command_ack("mock",{"taskId":"ticket","score":66,"outcome":"Guest corrected the order","success":false,"completed":false,
		"nextPhaseIndex":1,"guestMistake":{"partyId":"party","seat":2,"kind":"order"}})
	var cut=activity.reaction
	if not is_instance_valid(cut) or cut.identity!="party/1" or not cut.face:return fail("Wrong diner or face")
	if not game.sound.last_fx.has("miss") or game.sound.voice!=(voice_before+1)%game.sound.voices.size():return fail("Expected exactly one error cue")
	var next:=task.duplicate(true)
	next.phaseIndex=1
	next.challenge.conversation.merge({"part":"side","line":"A side salad, please.","seen":false,"choices":["Fries","Side salad"],"ids":["fries","salad"]},true)
	activity.snapshot([next])
	await create_timer(.42).timeout
	if not activity.waiting or activity.phase!=0 or cut.face.get_shader_parameter("displeasure")<.9:return fail("No frown or speech played early")
	await capture("reaction")
	await cut.tree_exited
	await process_frame
	if not activity.visible or activity.waiting or activity.phase!=1 or not activity.workspace.visible:return fail("Did not return to next speech")
	if not iso.lens.transform.is_equal_approx(lens_before):return fail("Changed gameplay camera")
	await create_timer(.4).timeout
	await capture("restored")
	game.on_command_ack("other",{"taskId":"other","score":88,"success":true,"completed":false})
	if is_instance_valid(activity.reaction):return fail("Repeated a reaction for a success")
	activity.waiting=true
	activity.workspace.hide()
	activity.command="seat"
	activity.pending_inputs["seat"]=1
	game.on_command_ack("seat",{"taskId":"ticket","score":72,"outcome":"Wrong seat","success":false,"completed":true,"guestMistake":{"partyId":"party","seat":1,"kind":"seat"}})
	cut=game.get_node("GuestReaction")
	if cut.identity!="party/0":return fail("Seat mismatch")
	await create_timer(.43).timeout
	if not activity.finished or is_instance_valid(activity.continue_button):return fail("Result available before the guest reaction ended")
	await capture("seat")
	await cut.tree_exited
	for frame in 10:
		if is_instance_valid(activity.continue_button):break
		await process_frame
	if not is_instance_valid(activity.continue_button):return fail("Final result has no Continue button")
	activity.snapshot([])
	await create_timer(2.5).timeout
	if not is_instance_valid(activity) or not activity.continue_button.visible or activity.release.visible:return fail("Result disappeared or exposed an early exit")
	activity.dismiss_result()
	if is_instance_valid(game.activity_window):return fail("Still in the conversation after Continue")
	# Guests who are still reading release the ticket at the end of the
	# greeting. The receipt must stay on screen even after it leaves the queue.
	task.activityId="server-contextual-greeting"
	task.challenge.conversation={"part":"tone","speaker":seats[0],"diners":seats,"voice":"m2",
		"greeting":{"approaches":[
			{"id":"warm","label":"Warm","preference":2},{"id":"playful","label":"Playful","preference":1},
			{"id":"direct","label":"Direct","preference":-2},{"id":"formal","label":"Formal","preference":-1}]}}
	activity=preload("res://scripts/activity_round.gd").new()
	game.activity_window=activity
	game.add_child(activity)
	activity.setup(game,task)
	activity.waiting=true
	activity.command="welcome"
	activity.pending_inputs["welcome"]=0
	for i in [0,1]:activity.workspace.conversation.choices[i].pressed.emit()
	activity.acknowledge("welcome",{"score":88,"completed":false,"waitingForDrinks":true,
		"outcome":"They light up.","rapport":74,"greetingSatisfaction":4})
	activity.snapshot([])
	await create_timer(.5).timeout
	if not activity.finished or not activity.workspace.visible or not activity.continue_button.visible:return fail("Greeting ended too early")
	if activity.result.text or not activity.effect.text.contains("need a minute") or activity.workspace.conversation.greeting.face.get_shader_parameter("displeasure")>-.5:
		return fail("Missing greeting result or menu reading guidance")
	await capture("welcome")
	activity.dismiss_result()
	print("PASS guest reaction: correct seat, order, sound once, visible frown, no early speech, unchanged camera, persistent result and clean return")
	quit()
