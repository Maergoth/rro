extends SceneTree
# Run the staged client with RRO_FIRST_CARS set to JSON.stringify(previewNewCars(...)).
var bootstrap: Dictionary
var character_draft
var fee:=100_000
var chosen: Dictionary={}
func _initialize() -> void:
	character_draft=self
	run.call_deferred()

func choose_car(car: Dictionary) -> void:
	chosen=car

func run() -> void:
	var choices: Array=JSON.parse_string(OS.get_environment("RRO_FIRST_CARS"))
	if choices.size()!=6 or choices[0].priceCents!=400_000 or choices[1].priceCents!=500_000:quit(1);return
	for cash in [400_000,500_000,179_999,int(choices[5].priceCents)]:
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
		if cash==500_000:ui.buttons[1].pressed.emit()
		if cash==400_000:
			ui.buttons[1].pressed.emit()
			assert(ui.buy.disabled)
			ui.buttons[0].pressed.emit()
			assert(ui.balance.text.begins_with("$0 "))
		if cash==179_999:
			ui.bike.pressed.emit()
			if not chosen.get("bike"):quit(1);return
		else:
			if ui.buy.disabled:quit(1);return
			ui.buy.pressed.emit()
			if chosen!=choices[0 if cash==400_000 else 1 if cash==500_000 else 5]:quit(1);return
		ui.queue_free()
		await process_frame
	print("Six models, used bike, affordable choice and aspirational balance passed")
	quit(0)
