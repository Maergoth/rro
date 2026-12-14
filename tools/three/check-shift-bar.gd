extends SceneTree
## Replay both snapshots through the real employee screen without a live account.
class Fixture:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		realtime=RroRealtimeClient.new()
		add_child(realtime)
		theme=make_theme()
		presence_kind="employee"
		current_role_id="manager"
		timed_shift=true

var game:=Fixture.new()

func _initialize() -> void:
	run.call_deferred()

func frame(label:String) -> void:
	for i in 5:await process_frame
	assert(game.current_floor.get_global_rect()==game.get_global_rect())
	assert(game.shift_bar.row.get_global_rect().end.x<=game.size.x)
	assert(game.shift_bar.row.size.y<=42)
	assert(not game.current_task_panel.is_visible_in_tree())
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://../../run/models")
	assert(root.get_texture().get_image().save_png(folder.path_join("shift-"+label+".png"))==OK)

func run() -> void:
	create_timer(14.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.current_shift_id=data.prep.shift.id
	game.current_restaurant_id=data.prep.restaurant.id
	game.bootstrap={"character":{"id":data.prep.presences[0].characterId,"training":{"roles":[]},"web":[]},
		"content":{"roleEquipment":{"items":[]}}}
	game.latest_snapshot=data.prep
	game.show_shift()
	var bar=game.shift_bar
	var hud=game.current_floor.floor_hud
	await frame("prep")
	assert(hud.looking and not bar.actions.visible)
	assert(bar.phase.text=="Doors in 1:00")
	assert(bar.clock.text.contains("00:04:00"))
	assert(not hud._orb_hovered(hud.get_local_mouse_position()))
	for button in bar.find_children("*","Button",true,false):assert(not button.text.contains("Tickets"))
	var escape:=InputEventKey.new()
	escape.pressed=true
	escape.keycode=KEY_ESCAPE
	hud._input(escape)
	await frame("tools")
	assert(bar.actions.is_visible_in_tree() and not hud.looking)
	assert(game.training_button.is_visible_in_tree() and game.prep_strip.is_visible_in_tree())
	assert(hud._orb_hovered(hud.get_local_mouse_position()))
	assert(not hud._orb_hovered(hud.get_local_mouse_position()+Vector2(80,80)))
	hud._input(escape)
	game.on_realtime_snapshot(data.active)
	await frame("open")
	assert(bar.phase.text=="Open" and not bar.actions.is_visible_in_tree())
	data.active.shift.doorLocked=true
	game.on_realtime_snapshot(data.active)
	assert(bar.phase.text=="Door locked")
	game.show_status("Door locked")
	await frame("notice")
	print("Verified shift bar, full viewport, prep, hover, menu, service and door states.")
	game.queue_free()
	# The audio mixer releases the last door and menu cues on its own thread.
	await create_timer(.15).timeout
	quit()
