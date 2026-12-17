extends SceneTree
## Exercise the pass without an account or a live order.
const Board=preload("res://scripts/pass_station.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(960,460)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var tray:=Board.new()
	root.add_child(tray)
	tray.load_table="Table 8"
	tray.load_seats=[3,1,2]
	tray.load_action="Carry to table"
	var name:="Honey glazed salmon"
	var meal:={"name":name,"id":"special","artId":"salmon-honey","family":"Fish","modifiers":["lemon-wedge"],
		"temperature":"medium","side":"Fries","secondSide":"Salad","quantity":2,"drink":"Cola",
		"sideArt":{"id":"fries","modifiers":[]},"secondSideArt":{"id":"salad","modifiers":["ranch"]},
		"drinkArt":{"id":"cola","modifiers":[],"temperature":"cold"},
		"layout":{"main":[16,-24],"side":[-45,55],"garnish":[16,-24],"finish":"Lemon wedge"},
		"action":"baste","cut":"Salmon","course":1,"garnish":[0,1]}
	tray.setup({"kind":"tray","recipe":meal,"parts":[{"kind":"plate","label":name,"side":"Fries","plate":1},
		{"kind":"plate","label":name,"side":"Salad","plate":2},{"kind":"drink","label":"Cola","plate":1}],
		"balance":{"center":[540,252],"radius":176,"safe":18,"dirty":0,"radii":[70,70,36],"weights":[4,3,1]}},0)
	await process_frame
	await process_frame
	assert(tray.carry.disabled and tray.carry.text=="Carry to table")
	assert(not tray._show_weight())
	assert(tray.loose.regions.has("main") and tray.loose.regions.has("secondSideArt"))
	assert(tray.carry.tooltip_text.contains("Table 8"))
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args().size():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	tray.drops={0:Vector2(478,267),1:Vector2(622,267),2:Vector2(540,151)}
	assert(tray._show_weight())
	var drag:=InputEventMouseButton.new()
	drag.button_index=MOUSE_BUTTON_LEFT
	drag.pressed=true
	drag.position=tray.drops[0]
	tray._move_load(drag)
	assert(not tray._show_weight() and tray.carry.disabled)
	drag.pressed=false
	drag.position=Vector2(458,267)
	tray._move_load(drag)
	assert(tray._show_weight() and tray.drops[0]==drag.position)
	tray._update_carry()
	tray.queue_redraw()
	await capture("tray-after-drop")
	assert(not tray.carry.disabled and tray._level(tray.drops)>=90)
	tray._serve()
	assert(tray._picks.size()==3 and tray._done and tray.carry.disabled)
	tray.setup({"kind":"inspect","recipe":meal,"parts":[{"kind":"garnish","label":"Lemon wedge","plate":1},
		{"kind":"garnish","label":"Lemon wedge","plate":2}]},2)
	assert(tray._on_plate(Vector2(505,220)) and tray._on_plate(Vector2(795,220)))
	assert(not tray._on_plate(Vector2(650,220)))
	await capture("working-plates")
	await process_frame
	await process_frame
	tray.queue_free()
	var grill:=preload("res://scripts/kitchen_games.gd").new()
	root.add_child(grill)
	for pair in [["salmon","Fish"],["lamb-kebab","Skewer"],["pancakes","Breakfast"],["chicken-skillet","Chicken"],["reuben","Sandwich"]]:
		var recipe:=meal.merged({"name":pair[0],"action":"grill","artId":pair[0],"family":pair[1]},true)
		grill.setup({"kind":"sear","seed":1,"variant":1,"recipe":recipe,"target":1490,"tolerance":350},0)
		grill.grill.append({"focus":true})
		grill.arrange_grill()
		await process_frame
	await process_frame
	print("Three positions and the table remain on the loading ticket through pickup.")
	quit()

func capture(label:String) -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().is_empty():return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	var path:=OS.get_cmdline_user_args()[0].get_base_dir().path_join(label+".png")
	assert(root.get_texture().get_image().save_png(path)==OK)
