extends SceneTree
# Run the staged client with RRO_FIRST_CARS set to JSON.stringify(previewNewCars(...)).
var bootstrap: Dictionary
var character_draft
var chosen: Dictionary={}
func _initialize() -> void:
	character_draft=self
	run.call_deferred()

func choose_car(car: Dictionary) -> void:
	chosen=car

func run() -> void:
	var choices: Array=JSON.parse_string(OS.get_environment("RRO_FIRST_CARS"))
	for cash in [1000000,179999,2000000]:
		chosen={}
		bootstrap={"character":{"cashCents":cash,"startingCar":{"pending":true,"choices":choices}}}
		var ui:=preload("res://scripts/starting_car.gd").new()
		root.add_child(ui)
		ui.setup(self)
		if ui.models.size()!=6 or ui.models.has(null):quit(1);return
		for i in 5:await process_frame
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
			if root.get_texture().get_image().save_png(folder.path_join("career-garage-%d.png"%cash))!=OK:quit(1);return
		ui.buttons[5].pressed.emit()
		if ui.buy.disabled!=(cash<choices[5].priceCents):quit(1);return
		if cash==1000000:ui.buttons[1].pressed.emit()
		if cash==179999:
			ui.walk.pressed.emit()
			if not chosen.get("walk"):quit(1);return
		else:
			ui.buy.pressed.emit()
			if chosen!=choices[1 if cash==1000000 else 5]:quit(1);return
		ui.queue_free()
		await process_frame
	print("Six models, walking, affordable choice and aspirational balance passed")
	quit(0)
