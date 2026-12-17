extends SceneTree
# A local subclass lets Godot 4.4 release the fixture's static caches at shutdown.
class Game extends "res://../../tools/three/order-entry-fixture.gd":
	pass

var game:=Game.new()
var menu:=game.menu
var line:=game.line

func _initialize() -> void:
	run.call_deferred()

## Use the real order window and outbound messages, with a deterministic
## speech clock so frame rate cannot affect the sample times.

func hover(control:Control) -> void:
	var motion:=InputEventMouseMotion.new()
	motion.position=control.get_global_rect().get_center()
	root.push_input(motion,true)

func run() -> void:
	create_timer(10.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sent:Array=game.realtime.messages
	line.readMs=4000
	line.line="I’d like the butter-basted steak, medium rare, please."
	var mains:={"ribeye":"Garlic ribeye","tuna":"Sesame tuna steak","chicken-skillet":"Lemon chicken skillet",
		"shrimp":"Garlic shrimp skewers","portobello":"Portobello burger","salmon":"Cedar salmon"}
	for id in mains:menu.append({"category":"entrees","id":id,"label":mains[id],"modifiers":[]})
	var pad=game.open()
	pad.set_process(false)
	pad.browse("entrees")
	await process_frame
	await process_frame
	hover(pad.speech)
	pad._update_line(0)
	assert(pad.eye_tracking and pad.eye_looking and pad.speech.mouse_default_cursor_shape==Control.CURSOR_HELP)
	hover(pad.speech)
	if DisplayServer.get_name()!="headless":assert(Input.get_current_cursor_shape()==Input.CURSOR_HELP)
	pad._update_line(2000)
	assert(pad.eye_contact_ms==2000 and pad.eye_label.text=="Eye contact  +5%")
	await game.shot("eye-contact")
	hover(pad.tabs.entrees)
	pad._update_line(2000)
	assert(not pad.eye_looking)
	if DisplayServer.get_name()!="headless":assert(Input.get_current_cursor_shape()==Input.CURSOR_POINTING_HAND)
	pad.table_number.grab_focus()
	hover(pad.speech)
	pad._update_line(3000)
	assert(not pad.eye_looking and pad.speech.mouse_default_cursor_shape==Control.CURSOR_ARROW)
	pad._update_line(4000)
	assert(pad.eye_contact_ms==2000 and not pad.eye_tracking and not pad.eye_owner)
	game.click(pad.repeat_button)
	assert(sent[0]=={"taskId":"ticket","phase":0,"repeatOrder":true})
	game.activity_window.acknowledge("1",{"repeatedOrder":true,"phase":0,"conversation":line})
	hover(pad.speech)
	await process_frame
	assert(pad.listening and not pad.eye_tracking)
	pad.table_number.text="9"
	pad.browse("entrees")
	pad.choose(3,false)
	pad.submit()
	assert(sent[1].eyeContactMs==2000 and sent[1].tableNumber==9)
	game.activity_window.close()
	await process_frame
	game.latest_snapshot.layout.pos.tablets=false
	game.current_task_panel.set_meta("heard_orders",{})
	pad=game.open()
	pad.set_process(false)
	await process_frame
	hover(pad.speech)
	pad._update_line(0)
	pad._update_line(6000)
	assert(pad.notes_only and pad.eye_contact_ms==4000 and pad.eye_label.text=="Eye contact  +10%")
	game.click(pad.later)
	assert(sent[2].deferOrder and sent[2].eyeContactMs==4000)
	game.activity_window.acknowledge("3",{"deferredOrder":true})
	await process_frame
	pad=game.open(true)
	await process_frame
	assert(not pad.eye_tracking and not pad.eye_badge and not pad.eye_owner)
	pad.table_number.text="9"
	pad.browse("entrees")
	pad.choose(3,false)
	pad.submit()
	assert(not sent[3].has("eyeContactMs"))
	game.activity_window.close()
	await process_frame
	game.free()
	await create_timer(.15).timeout
	print("PASS eye contact, cursor, typing, replay, handheld, deferral and POS")
	quit()
