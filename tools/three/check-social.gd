extends SceneTree
## Two real shift presences. Right-click the world position of the other
## player, then drive the same buttons and LineEdit used during service.
class Fixture:
	extends "res://scripts/main.gd"
	func start_client() -> void:
		api.get_json("/v1/bootstrap",func(ok: bool,data: Dictionary,_code: int):
			if not ok:return
			bootstrap=data
			join_shift(OS.get_cmdline_user_args()[0],"employee","cook"))

var game=Fixture.new()
var peer: String
var progress: String

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	push_error("Social fixture failed during %s — %s"%[progress,reason])
	quit(1)

func expect(condition: Callable,step: String) -> bool:
	progress=step
	var until:=Time.get_ticks_msec()+8000
	while not condition.call() and Time.get_ticks_msec()<until:await process_frame
	if condition.call():return true
	fail("Timed out")
	return false

func shot(key: String) -> void:
	if DisplayServer.get_name()=="headless":return
	await create_timer(.3).timeout
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(folder.path_join("career-social-"+key+".png"))!=OK:
		fail("Could not save "+key)

func click(point: Vector2,right:=false) -> void:
	var hover:=InputEventMouseMotion.new()
	hover.position=point
	hover.global_position=point
	root.push_input(hover,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
		event.position=point
		event.global_position=point
		event.button_mask=(MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT) if down else 0
		event.pressed=down
		root.push_input(event,true)
		await process_frame

func menu() -> bool:
	progress="right-clicking Mika"
	var iso=game.current_floor.iso
	var actor: Node3D=iso.actors[peer].actor
	var p: Vector2=iso.project_to_floor(actor.global_position+Vector3.UP*.9)
	if not Rect2(Vector2.ZERO,iso.size).has_point(p):
		fail("Player outside the camera at "+str(p))
		return false
	await click(iso.get_global_transform_with_canvas()*p,true)
	return await expect(func():return game.social.mode=="menu","opening the player menu")

func press(key: String) -> bool:
	await process_frame
	progress="pressing "+key
	var button: Button=game.social.find_child(key,true,false)
	if key=="Unmute" and not is_instance_valid(button):button=game.social.find_child("Mute",true,false)
	if not is_instance_valid(button) or not button.is_visible_in_tree() or button.disabled:
		fail("Missing or disabled button")
		return false
	await click(button.get_global_rect().get_center())
	return true

func ready() -> bool:
	return game.realtime.authenticated and is_instance_valid(game.current_floor) and \
		is_instance_valid(game.current_floor.iso) and game.current_floor.iso.actors.has(peer) and \
		is_instance_valid(game.social) and game.latest_snapshot.get("social",{}).get("messages",[]).size()==1

func dismiss() -> void:
	game.social.close()
	await process_frame
	await process_frame

func run() -> void:
	progress="joining the kitchen"
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	peer=OS.get_cmdline_user_args()[1]
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.api.request_failed.connect(fail)
	game.realtime.realtime_error.connect(fail)
	game.realtime.command_rejected.connect(func(_id,message):fail(message))
	if not await expect(ready,"loading players and the first DM"):return
	var iso=game.current_floor.iso
	for i in 5:await process_frame
	var actor: Node3D=iso.actors[peer].actor
	# First-person selection always raycasts through the crosshair.
	var ray:Vector3=actor.global_position+Vector3.UP*.9-iso.lens.global_position
	game.current_floor.look_yaw=atan2(-ray.x,-ray.z)
	game.current_floor.look_pitch=asin(ray.normalized().y)
	await create_timer(.45).timeout
	if not await menu():return
	await shot("menu")
	if not await press("Examine"):return
	if not await expect(func():return game.social.mode=="examine","examining the On the Line outfit"):return
	await shot("examine")
	var viewer=game.social.viewer
	if not (viewer.actor.active.has("band_on_the_line_l") and viewer.actor.active.has("band_on_the_line_r") and viewer.actor.active.has("ed_shirt_on_the_line")):
		fail("Complete uniform including borrowed turner expected")
		return
	if not await press("Item_on-the-line-tool"):return
	if viewer.actor.visible or not viewer.isolated or not game.social.summary.text.contains("On loan"):
		fail("Missing loaned tool preview")
		return
	await shot("piece")
	var center2: Vector2=viewer.get_global_rect().get_center()
	var turn: float=viewer.turn
	var down:=InputEventMouseButton.new()
	down.button_index=MOUSE_BUTTON_LEFT
	down.pressed=true
	down.position=center2
	down.global_position=center2
	down.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(down,true)
	var drag:=InputEventMouseMotion.new()
	drag.button_mask=MOUSE_BUTTON_MASK_LEFT
	drag.position=center2+Vector2(48,10)
	drag.global_position=drag.position
	drag.relative=Vector2(48,10)
	root.push_input(drag,true)
	down=down.duplicate()
	down.pressed=false
	down.button_mask=0
	root.push_input(down,true)
	await process_frame
	if is_equal_approx(turn,viewer.turn):
		fail("Drag not honored")
		return
	if not await press("Item_cook-on-the-line-shoes"):return
	if not await press("Outfit"):return
	if not viewer.actor.visible:
		fail("Outfit failed to return")
		return
	await dismiss()
	if not await menu():return
	if not await press("Message"):return
	if not await expect(func():return game.social.mode=="chat" and is_instance_valid(game.social.input),"opening the chat"):return
	var field: LineEdit=game.social.input
	field.text="On it. I’ll prep the next tray."
	field.text_submitted.emit(field.text)
	if not await expect(func():return game.latest_snapshot.social.messages.size()==2,"receiving the reply"):return
	if game.latest_snapshot.social.messages.back().toId!=peer:
		fail("Wrong recipient")
		return
	await shot("chat")
	await dismiss()
	for target in [true,false]:
		if not await menu():return
		if not await press("Mute" if target else "Unmute"):return
		if not await expect(func():return game.latest_snapshot.social.mutedIds.has(peer)==target,"setting mute to "+str(target)):return
		await dismiss()
	# Release the camera before using the header, exactly as in service.
	var escape:=InputEventKey.new()
	escape.keycode=KEY_ESCAPE
	escape.pressed=true
	root.push_input(escape,true)
	await process_frame
	escape.pressed=false
	root.push_input(escape,true)
	await click(game.social.people.get_global_rect().get_center())
	if not await expect(func():return game.social.mode=="roster","opening the People panel"):return
	await shot("people")
	await dismiss()
	game.open_staff(false)
	if not await expect(func():return is_instance_valid(game.staff_hub) and not game.staff_hub.busy and game.staff_hub.stock.has("stock"),"opening closet"):return
	var hub=game.staff_hub
	var tool:="high-tide-tool"
	await click(hub.tabs.dishwasher.get_global_rect().get_center())
	if not hub.actions.has("buy-"+tool):
		fail("Owner cannot buy a house tool")
		return
	var progress_row:=func():
		for entry in hub.stock.stock:
			if entry.id==tool:return entry
		return {}
	if progress_row.call().setPieces!=1 or progress_row.call().setActive:
		fail("Missing shirt or premature set")
		return
	await click(hub.actions["buy-"+tool].get_global_rect().get_center())
	if not await expect(func():return not hub.busy and progress_row.call().available==1,"purchasing the sprayer"):return
	for borrowed in [true,false]:
		await process_frame
		await process_frame
		await click(hub.actions[tool].get_global_rect().get_center())
		if not await expect(func():return not hub.busy and progress_row.call().mine==borrowed and progress_row.call().setActive==borrowed,"checking in or out"):return
		if borrowed:await shot("closet")
	print("Verified player interaction, examine, direct message, mute, unmute and borrowing a tool to activate a set")
	game.free()
	await create_timer(.4).timeout
	quit()
