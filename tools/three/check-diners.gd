extends SceneTree
## Exercise room presentation with real rigs and furniture, without a save.
const Room=preload("res://scripts/iso_room.gd")
const Kitchen=preload("res://scripts/kitchen_games.gd")
const WIDTH:=14
const HEIGHT:=11
var view:=Room.new()

func _initialize() -> void:
	run.call_deferred()

func layout() -> Dictionary:
	var cells:=[]
	var walls:=[]
	var flags:=[]
	var tables:=[
		{"id":"north","definitionId":"banquette","x":6,"y":2,"rotation":0},
		{"id":"west","definitionId":"table-two","x":2,"y":6,"rotation":90},
		{"id":"east","definitionId":"table-four","x":8,"y":7,"rotation":0}]
	for y in HEIGHT:
		for x in WIDTH:
			cells.append({"x":x,"y":y,"surfaceId":"oak-plank"})
			flags.append(0)
			if x==0 or y==0:
				var kind:="door" if y==0 and x==2 else ("window" if (x+y)%4==1 or (x+y)%4==2 else "solid")
				walls.append({"x":x,"y":y,"wallStyleId":"painted-plaster","edge":"west" if x==0 else "north","openingType":kind})
	var collision:={"width":WIDTH,"height":HEIGHT,"cells":flags,
		"boxes":[[5.8,1.8,11.2,4.2],[1.8,5.8,4.2,9.2],[7.8,6.8,12.2,9.2]]}
	return {"width":WIDTH,"height":HEIGHT,"cells":cells,"walls":walls,"objects":tables,"collision":collision,
		"entrance":{"x":2.5,"y":.5,"edge":"north"},"lot":{"area":"City","width":WIDTH,"height":HEIGHT}}

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	var state:={"layout":layout(),"parties":[
		{"id":"a","size":5,"kind":"npc","drinksServed":true,"servicePhase":"server-two-bite-check","tableObjectId":"north"},
		{"id":"b","size":2,"kind":"npc","drinksServed":false,"servicePhase":"server-contextual-greeting","tableObjectId":"west"},
		{"id":"c","size":3,"kind":"npc","drinksServed":true,"servicePhase":"server-dessert-check-read","tableObjectId":"east"}]}
	view.update_snapshot(state)
	var diners=view.diners
	if diners.guests.size()!=10:return fail("Wrong party size")
	var initial: Vector3=diners.guests["a/0"].actor.position
	if initial.z>=0.:return fail("Guests should begin outside")
	for n in 220:diners.animate(view,.08)
	view.update_snapshot(state)
	for id in diners.guests:
		var g: Dictionary=diners.guests[id]
		if g.sit<1. or not g.actor.position.is_equal_approx(g.aim.origin):return fail("Failed to seat "+id)
		if g.plate.visible!=g.meal or g.cup.visible!=g.drinks:return fail("Service state mismatch for "+id)
	var lead:Dictionary=diners.guests["b/0"]
	var partner:Dictionary=diners.guests["b/1"]
	if lead.paper.lift!=1. or not lead.paper.book.visible or partner.paper.lift!=1.:return fail("Menus never reached the diners' hands")
	if lead.cup.visible or not diners.guests["a/0"].cup.mesh:return fail("Only served tables should have glasses")
	state.parties[1].servicePhase="server-seat-order"
	state.parties[1].drinksServed=true
	state.parties[1].servedDrinkId="lime"
	state.tasks=[]
	view.update_snapshot(state)
	for n in 10:diners.animate(view,.08)
	if lead.paper.lift!=1. or lead.cup.drink!="lime" or not lead.cup.visible:return fail("Lost reading time or wrong glass")
	state.tasks=[{"id":"main","partyId":"b","activityId":"server-seat-order","context":{"part":"main"}}]
	view.update_snapshot(state)
	for n in 60:diners.animate(view,.08)
	if lead.paper.lift!=0. or partner.paper.lift!=0. or not lead.paper.book.visible:return fail("Ready diners must set down menus")
	state.parties[2].servicePhase="server-split-payment"
	state.tasks.append({"id":"payment","partyId":"c","activityId":"server-split-payment","createdAt":0})
	view.update_snapshot(state)
	var folder_node=diners.guests["c/0"].paper
	diners.animate(view,.08)
	if not folder_node.presenter.visible or folder_node.card.visible or diners.guests["c/1"].paper.visible:return fail("Present one upright check")
	for n in 100:diners.animate(view,.08)
	if not folder_node.card.visible:return fail("No card when ready to pay")
	if folder_node.lays_flat and not is_zero_approx(folder_node.presenter.rotation.x):return fail("Paid check remained upright")
	view.zoom=.70
	view.pan.y=-.36
	view.refresh_camera()
	if DisplayServer.get_name()!="headless":
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
		DirAccess.make_dir_recursive_absolute(folder)
		root.get_texture().get_image().save_png(folder.path_join("career-diners.png"))
	state.parties=[]
	state.tasks=[]
	view.update_snapshot(state)
	for n in 220:diners.animate(view,.08)
	if not diners.guests.is_empty():return fail("A party failed to exit")
	await process_frame
	state.trainingTables=[{"characterId":"a","displayName":"Reese","tableLabel":"T4","tableObjectId":"west"}]
	view.update_snapshot(state)
	var coach: Dictionary=diners.training.west
	view.update_snapshot(state)
	if not diners.guests.is_empty() or diners.training.size()!=1 or diners.training.west.actor!=coach.actor:
		return fail("Practice must have its own stable instructor, independent of party count")
	if not coach.plate.visible or not coach.cup.visible or not coach.sign.visible or coach.name_tag.text!="Reese":
		return fail("Missing practice setting")
	if view.events.targets or not coach.actor.position.is_equal_approx(coach.aim.origin):
		return fail("Training must sit at its actual table without a service target")
	if DisplayServer.get_name()!="headless":
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var folder:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
		root.get_texture().get_image().save_png(folder.path_join("career-training-table.png"))
	var anchor: Vector2=coach.stem.points[1]
	view.key_input(KEY_E)
	diners.animate(view,.08)
	if anchor.is_equal_approx(coach.stem.points[1]):return fail("Training label failed to follow table")
	state.layout.objects[1].rotation=270
	view.update_snapshot(state)
	if diners.training.west.actor==coach.actor:return fail("Training did not follow a table rebuild")
	state.trainingTables=[]
	view.update_snapshot(state)
	await process_frame
	if diners.training or is_instance_valid(coach.actor) or is_instance_valid(coach.sign):
		return fail("Instructor still present after leaving practice")
	var grill:=Kitchen.new()
	root.add_child(grill)
	grill.live_grill=true
	grill.setup({"kind":"sear","target":1600,"variant":1,"seed":0,"tolerance":200},0)
	grill.sync_grill({"capacity":6,"available":4,"burners":[
		{"taskId":"cut","workerId":"cook","slot":1},
		{"taskId":"other","workerId":"friend","workerName":"Other cook","slot":2}
	]},[],"cook","cut",{})
	grill.show_pan(8.,4000)
	var press:=InputEventMouseButton.new()
	press.button_index=MOUSE_BUTTON_LEFT
	press.pressed=true
	var pivot:=grill.grill_rect(0).get_center()
	press.position=pivot+Vector2.UP*34
	grill._input(press)
	var drag:=InputEventMouseMotion.new()
	drag.position=pivot+Vector2.RIGHT*34
	grill._input(drag)
	if not is_equal_approx(grill.turn_degrees,90.):return fail("Quarter turn missed")
	var flips:=[]
	grill.pan_pressed.connect(func():flips.append(true))
	press.pressed=false
	grill._input(press)
	grill.select_food(0)
	if flips:return fail("Rotating the meat also flipped it")
	await process_frame
	await process_frame
	print("Guest walk-in, seating, dining, exit, training reservations and shared grill rotation passed.")
	quit()
