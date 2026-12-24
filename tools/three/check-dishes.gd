extends SceneTree
## No server/profile needed. Exercise all three heat gestures and plate art.
const Kitchen=preload("res://scripts/kitchen_games.gd")
const Pass=preload("res://scripts/pass_station.gd")
const Order=preload("res://scripts/floor_games.gd")

func _initialize() -> void:
	run.call_deferred()

func capture(name: String) -> void:
	await process_frame
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join("career-food-"+name+".png"))

func station(method: String) -> Dictionary:
	var n:=["grill","baste","onion"].find(method)
	var main:=["house","special","tasting"][n] as String
	return {"seed":1,"variant":1,"target":[1480,3500,3900][n],"kind":"sear","sequence":[],"tolerance":200,
		"recipe":{"id":main,"name":["House burger","Butter-basted steak","Onion steak duo"][n],"cut":"Burger" if n==0 else "Steak",
		"side":["Tomato","Herb butter","Caramelized onion"][n],"course":1,"steps":n+1,
		"action":method,"garnish":[[0],[0,1],[2,3,1]][n],"quantity":1,"drink":"Sunset cocktail"}}

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func slide(view,press: Vector2,points: Array) -> void:
	var mouse:=InputEventMouseButton.new()
	mouse.pressed=true
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.position=press
	view._input(mouse)
	for pos in points:
		var motion:=InputEventMouseMotion.new()
		motion.position=pos
		view._input(motion)
	mouse.pressed=false
	mouse.position=points.back()
	view._input(mouse)

func run() -> void:
	root.content_scale_size=Vector2i(960,460)
	root.size=Vector2i(1440,690)
	for method in ["grill","baste","onion"]:
		var sample:=station(method)
		var n:=int(sample.recipe.steps)-1
		var grill:=Kitchen.new()
		root.add_child(grill)
		grill.live_grill=true
		grill.setup(sample,n)
		grill.sync_grill({"capacity":6,"available":3,"burners":[
			{"taskId":"cut","workerId":"a","slot":1},{"taskId":"second","workerId":"a","slot":2},
			{"taskId":"friend","workerId":"b","slot":3,"workerName":"Maya"}]},[
			{"id":"cut","challengeKind":"sear","phaseIndex":n,"context":{"menuId":sample.recipe.id}},
			{"id":"second","claimedByCharacterId":"a","challengeKind":"sear","phaseIndex":0,"context":{"menuId":"special"}},
			{"id":"friend","claimedByCharacterId":"b","challengeKind":"sear","phaseIndex":0,"context":{"menuId":"tasting","course":2}},
			{"id":"standby","challengeKind":"sear","phaseIndex":0,"context":{"menuId":"house"}}
		],"a","cut",{})
		grill.show_pan(2.,0)
		grill.set_process(false)
		grill._elapsed=sample.target
		var p:=grill.grill_rect(0).get_center()
		var d:=Vector2(49,0)
		match method:
			"grill":slide(grill,p,[p+Vector2(90,0)])
			"baste":slide(grill,p-d,[p+d,p-d,p+d])
			"onion":slide(grill,p-d,[p+Vector2.UP*49,p+d])
		if roundi(absf(grill.turn_degrees))!=[90 if sample.get("crosshatch") else 0,3,180][n]:return fail(method+" input "+str(grill.turn_degrees))
		await capture(method)
		grill.free()
		var tray:=Pass.new()
		root.add_child(tray)
		sample.kind="tray"
		sample.parts=[{"label":sample.recipe.name,"kind":"plate","plate":1}]
		sample.sequence=[220*1024+650]
		tray.setup(sample,0)
		await capture(method+"-plate")
		tray.free()
		var prep:=Kitchen.new()
		root.add_child(prep)
		sample.kind="prep"
		sample.ingredients=sample.recipe.garnish
		sample.sequence=[]
		for i in n+1:
			var x:=480+320*i-160*n
			sample.sequence.append(120*1024+x)
			sample.sequence.append(320*1024+x)
		prep.setup(sample,0)
		for i in n+1:
			prep.stroke=PackedVector2Array([prep.unpack_point(sample.sequence[2*i]),prep.unpack_point(sample.sequence[2*i+1])])
			prep.finish_slice()
		if not prep._done or prep._picks.size()!=33*(n+1):return fail("Prep count")
		for i in n+1:
			if prep._picks[33*i]!=sample.sequence[2*i] or prep._picks[33*i+32]!=sample.sequence[2*i+1]:return fail("Prep slice endpoints")
		prep.free()
	var order:=Order.new()
	root.add_child(order)
	var sample:=station("onion")
	sample.kind="order"
	sample.recipe.orderPart="drink"
	sample.recipe.options=["Orange fizz","Berry cooler","Lime soda","Plain soda","Sunset cocktail"]
	sample.recipe.optionIds=["orange","berry","lime","soda","sunset"]
	sample.target=4
	order.setup(sample,0)
	await capture("drink-order")
	order.buttons[4].pressed.emit()
	if order.inputs!=[4]:return fail("Order options")
	print("Food station checks passed for burger, butter baste, onion stir, three prep counts, three plates and five drink choices.")
	quit()
