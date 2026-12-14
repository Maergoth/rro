extends SceneTree
## Exercise the pass without an account or a live order.
const Board=preload("res://scripts/pass_station.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.content_scale_size=Vector2i(960,460)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var tray:=Board.new()
	root.add_child(tray)
	tray.load_table="Table 8"
	tray.load_seats=[3,1,2]
	tray.load_action="Carry to table"
	var name:="Butter-basted sirloin steak"
	var meal:={"name":name,"id":"special","side":"Fries","secondSide":"Salad","quantity":2,"drink":"Cola",
		"action":"baste","cut":"Steak","course":1,"garnish":[0,1]}
	tray.setup({"kind":"tray","recipe":meal,"parts":[{"kind":"plate","label":name,"side":"Fries","plate":1},
		{"kind":"plate","label":name,"side":"Salad","plate":2},{"kind":"drink","label":"Cola","plate":1}],
		"balance":{"center":[540,252],"radius":176,"safe":18,"dirty":0,"radii":[70,70,36],"weights":[4,3,1]}},0)
	await process_frame
	await process_frame
	assert(tray.carry.disabled and tray.carry.text=="Carry to table")
	assert(tray.carry.tooltip_text.contains("Table 8"))
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args().size():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	tray.drops={0:Vector2(478,267),1:Vector2(622,267),2:Vector2(540,151)}
	tray._update_carry()
	assert(not tray.carry.disabled and tray._level(tray.drops)>=90)
	tray._serve()
	assert(tray._picks.size()==3 and tray._done and tray.carry.disabled)
	print("Three positions and the table remain on the loading ticket through pickup.")
	quit()
