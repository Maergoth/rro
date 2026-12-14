extends SceneTree
## Local fixture. Generated character IDs ensure a user's notes are never read.
const Pad=preload("res://scripts/server_notepad.gd")
const Round=preload("res://scripts/activity_round.gd")

class Board extends Node:
	var table_names:={"party":"Table 3"}

class Game extends Control:
	var bootstrap:={"character":{"id":"fixture-"+str(Time.get_ticks_usec())}}
	var current_floor:=Node.new()
	var current_task_panel:=Board.new()
	var latest_snapshot:={}
	func _ready() -> void:
		add_child(current_floor)
		add_child(current_task_panel)
	func send_movement(_direction: Vector2) -> void:pass

var game:=Game.new()

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func key(code: int,letter:=0) -> void:
	for pressed in [true,false]:
		var event:=InputEventKey.new()
		event.keycode=code
		event.unicode=letter
		event.pressed=pressed
		root.push_input(event)

func click(at: Vector2) -> void:
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=at
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=pressed
		root.push_input(event)

func type_at(pad: Control,at: Vector2,words: String) -> void:
	click(pad.paper.global_position+at)
	if not root.gui_get_focus_owner() is TextEdit:return fail("No typing focus on sheet at "+str(at))
	for character in words:
		key(character.to_upper().unicode_at(0),character.unicode_at(0))

func show_pad() -> Control:
	var pad:=Pad.new()
	game.add_child(pad)
	pad.setup(game)
	return pad

func screenshot() -> void:
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(dir.path_join("career-order-notes.png"))!=OK:fail("Screenshot failed")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pad:=show_pad()
	await process_frame
	type_at(pad,Vector2(31,15),"T3")
	type_at(pad,Vector2(31,73),"1   Burger")
	type_at(pad,Vector2(192,73),"Fries")
	type_at(pad,Vector2(31,108),"2   Onion steak")
	type_at(pad,Vector2(192,108),"Salad")
	type_at(pad,Vector2(64,133),"Medium rare")
	type_at(pad,Vector2(30,220),"Refill")
	await process_frame
	if pad.pages[0].size()!=7 or pad.pages[0][4].text!="Salad":return fail("Notes missing or merged "+str(pad.pages[0]))
	if pad.pages[0][1].x==pad.pages[0][2].x or pad.pages[0][1].y!=pad.pages[0][2].y:return fail("Lost columns")
	click(pad.paper.global_position+Vector2(55,220))
	key(KEY_END)
	key(KEY_S,115)
	await process_frame
	if pad.pages[0][6].text!="Refills":return fail("Failed to edit a note "+str(pad.pages[0]))
	click(pad.add.get_global_rect().get_center())
	type_at(pad,Vector2(23,55),"Table 6")
	key(KEY_ENTER)
	key(KEY_N,110)
	key(KEY_SPACE,32)
	key(KEY_D,100)
	await process_frame
	if not pad.pages[1][0].text.contains("\nn d"):return fail("N and Space should type. Got "+str(pad.pages[1]))
	click(pad.previous.get_global_rect().get_center())
	if pad.page!=0:return fail("Previous")
	click(pad.following.get_global_rect().get_center())
	if pad.page!=1:return fail("Next")
	click(pad.tear.get_global_rect().get_center())
	if pad.pages.size()!=1 or pad.page!=0:return fail("Tear")
	click(pad.undo.get_global_rect().get_center())
	if pad.pages.size()!=2 or pad.page!=1 or pad.pages[1][0].text!="Table 6\nn d":return fail("Undo")
	pad.queue_free()
	await process_frame
	pad=show_pad()
	if pad.pages.size()!=2 or pad.page!=1 or pad.pages[1][0].text!="Table 6\nn d":return fail("Not persisted")
	click(pad.previous.get_global_rect().get_center())
	if pad.pages[0][2].x!=192 or pad.pages[0][2].text!="Fries":return fail("Placement lost")
	var path: String=pad.path
	key(KEY_N)
	await process_frame
	if is_instance_valid(pad):return fail("N did not close")
	var id: String=game.bootstrap.character.id
	game.bootstrap.character.id=id+"-other"
	pad=show_pad()
	if pad.pages!=[[]]:return fail("Other character saw notes")
	key(KEY_ESCAPE)
	await process_frame
	if is_instance_valid(pad):return fail("Escape did not close")
	game.bootstrap.character.id=id
	var seats:=[{"seat":1,"label":"Seat 1","color":"#c47132"},{"seat":2,"label":"Seat 2","color":"#437cc4"},{"seat":3,"label":"Seat 3","color":"#3c9861"}]
	var convo:={"part":"main","table":"Table 3","clue":"","reaction":"They light up.","tone":"Playful",
		"speaker":seats[2],"diners":seats,"readMs":3200,"laughAtMs":150,"laughWindowMs":2800,"seen":false,
		"modifiers":["Rare","Medium rare","Medium","Medium well","Well done"],"line":"Butter-basted steak, medium rare, please.",
		"choices":["House burger","Butter-basted steak","Onion steak"],"ids":["house","special","tasting"]}
	var task:={"id":"fixture","partyId":"party","context":{"conversation":true},"challengeKind":"order","claimedByCharacterId":id,
		"label":"Order","ownerRoleId":"server","phaseIndex":0,"phaseCount":2,"phase":{"actions":[]},
		"challenge":{"kind":"order","conversation":convo}}
	var activity:=Round.new()
	game.add_child(activity)
	activity.setup(game,task)
	await process_frame
	key(KEY_N)
	pad=activity.notebook
	if not is_instance_valid(pad) or activity.panel.get_global_rect().intersects(pad.get_global_rect()):return fail("Order overlaps notes")
	await create_timer(.48).timeout
	var speech=activity.workspace.conversation
	if not speech.laugh.visible:return fail("Laugh window missing")
	type_at(pad,Vector2(44,252),"3  ")
	if speech.laugh_ms>=0:return fail("Typing space spent the laugh")
	await screenshot()
	key(KEY_ESCAPE)
	key(KEY_SPACE,32)
	if speech.laugh_ms<0:return fail("Could not laugh on releasing notes input")
	key(KEY_ESCAPE)
	await process_frame
	if is_instance_valid(pad) or activity.panel.position.x!=278:return fail("Order did not recenter")
	pad=show_pad()
	if pad.pages[0][-1].text!="3  ":return fail("Lost last edit on immediate exit")
	pad.free()
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	activity.free()
	await create_timer(.15).timeout
	print("PASS notepad: real pointer/keys, layout, multiline, page flip, tear + undo, isolation, save, order and laugh")
	quit()
