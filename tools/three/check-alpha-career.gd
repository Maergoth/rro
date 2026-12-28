extends SceneTree
## Consume actual snapshots from tests/alpha-career.test.mjs and tests/alpha-economy.test.mjs.
const HUD=preload("res://scripts/floor_hud.gd")

class ReportHost:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		theme=make_theme()

func _initialize() -> void:
	root.unfocusable=true
	create_timer(25.).timeout.connect(quit.bind(1))
	check.call_deferred()

func check() -> void:
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_CAREER_CAPTURE")))
	var report:bool=data is Dictionary and data.has("statements")
	assert(DisplayServer.get_name()=="headless" or report)
	if data is Dictionary and data.has("feedback"):
		var practice=preload("res://scripts/practice.gd").new()
		assert(practice.assessment(data.feedback).contains(data.feedback.outcome))
		assert(practice.assessment(data.feedback).contains("seat "))
		practice.free()
		var activity=preload("res://scripts/activity_round.gd").new()
		activity.last_seen={"context":{}}
		activity.result=Label.new()
		activity.add_child(activity.result)
		activity.result.text="Old feedback"
		assert(data.error.has("score") and data.error.has("servingCorrection"))
		activity.show_assessment(data.error)
		assert(activity.result.text.is_empty())
		activity.free()
		print("Verified practice and live receipts")
		quit(0)
		return
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var game=ReportHost.new() if report else load("res://scripts/main.gd").new()
	root.add_child(game)
	if report:
		await statements(game,data.statements)
		print("Verified both owner reports")
		game.queue_free()
		await process_frame
		quit()
		return
	var rows:Array=data
	assert(rows.size()==2)
	for worker in rows:
		var room=preload("res://scripts/restaurant_floor.gd").new()
		room.local_id=worker.id
		room.set_snapshot(worker.snapshot)
		var health:Dictionary=worker.snapshot.vitals
		var active:bool=worker.name=="Active"
		assert(HUD.health_text(room.motion.energy,room.motion.energy_max)==("113/113" if active else "103/103"))
		assert(HUD.health_text(health.mental,health.mentalMax)==("103/103" if active else "113/113"))
		assert(is_equal_approx(room.motion.pace,health.speed))
		var start:Vector2=room.motion.position
		for direction in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			room.motion.step(direction)
			if room.motion.position!=start:break
		var distance:float=health.speed*worker.snapshot.layout.collision.speed/60.
		assert(absf(room.motion.position.distance_to(start)-distance)<.00001)
		room.free()
		game.bootstrap=worker.bootstrap
		game.character_draft=preload("res://scripts/character_draft.gd").new(game)
		game.show_inventory()
		var store=game.current_editor.guide.loadout
		store.open_gear("")
		store.buttons[worker.pen.id].pressed.emit()
		assert(store.active_item.priceCents==worker.pen.priceCents)
		assert(store.controls.buy.text==("Buy   ·   $8.91" if active else "Buy   ·   $8.37"))
		assert(not store.controls.buy.disabled)
		await process_frame
	print("Verified crew stats and both checkout prices")
	await finish(game)

func finish(game) -> void:
	game.realtime.close()
	for stream in game.sound.decks+game.sound.voices:
		stream.stop()
		stream.stream=null
	game.queue_free()
	await process_frame
	await create_timer(.5).timeout
	quit(0)

func statements(game,rows:Array) -> void:
	assert(rows.size()==2)
	var office=preload("res://scripts/company_computer.gd").new()
	office.game=game
	game.add_child(office)
	office.set_process(false)
	for row in rows:
		office.state=row
		office._go("Ledger")
		var report:Dictionary=row.reports[0]
		assert(office.body.get_node("LedgerView").text=="Shift reports")
		office.body.get_node("LedgerView").pressed.emit()
		await process_frame
		var labels:Array=office.body.find_children("*","Label",true,false)
		for key in ["closingCents","serviceCents","staffCents","npcCents","otherCents","reliefCents"]:
			assert(labels.any(func(l):return l.text.contains(office._money(report[key]))))
		assert(labels.any(func(l):return l.text.contains("%d covers"%report.covers)))
		assert(labels.any(func(l):return l.text.contains(office._money(report.wasteCents))))
		for label in labels:
			assert(label.get_combined_minimum_size().x<=label.size.x)
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var folder:=OS.get_environment("RRO_CAREER_CAPTURE").get_base_dir()
			var path:=folder.path_join("owner-%d.png"%report.covers)
			assert(root.get_texture().get_image().save_png(path)==OK)
		office.close()
		assert(not office.reviewing_shifts)
		assert(office.body.get_node("LedgerView").text=="Shift reports")
	office.queue_free()
	await process_frame
