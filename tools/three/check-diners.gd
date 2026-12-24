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
		{"id":"c","state":"dining","size":3,"kind":"npc","drinksServed":true,"servicePhase":"server-dessert-check-read","tableObjectId":"east"}]}
	view.update_snapshot(state)
	var diners=view.diners
	if diners.guests.size()!=10:return fail("Wrong party size")
	var initial: Vector3=diners.guests["a/0"].actor.position
	if initial.z>=0.:return fail("Guests should begin outside")
	if diners.guests["c/0"].sit!=1. or diners.guests["c/0"].path:return fail("Joining mid-meal replayed an entrance")
	var welcome:=state.duplicate(true)
	welcome.serverTime=2300
	welcome.presences=[{"roleId":"host-busser","x":3.,"y":1.}]
	welcome.shift={"hostVisits":[{"id":"a","flags":1,"servedAt":2200},{"id":"c","flags":8,"servedAt":2200}]}
	diners.sync(view,welcome)
	for key in ["a/0","c/0"]:assert(diners.guests[key].has("host_nod"))
	assert(not diners.guests["a/1"].has("host_nod"))
	for n in 16:diners.animate(view,.08)
	diners.sync(view,welcome)
	for key in ["a/0","c/0"]:assert(not diners.guests[key].has("host_nod"))
	for n in 204:diners.animate(view,.08)
	view.update_snapshot(state)
	for id in diners.guests:
		var g: Dictionary=diners.guests[id]
		if g.sit<1. or not g.actor.position.is_equal_approx(g.aim.origin):return fail("Failed to seat "+id)
		if g.plate.visible!=g.meal or g.cup.visible!=g.drinks:return fail("Service state mismatch for "+id)
	var lead:Dictionary=diners.guests["b/0"]
	var partner:Dictionary=diners.guests["b/1"]
	if lead.paper.lift!=1. or not lead.paper.book.visible or partner.paper.lift!=1.:return fail("Menus never reached the diners' hands")
	if lead.cup.visible or not diners.guests["a/0"].cup.mesh:return fail("Only served tables should have glasses")
	state.tasks=[{"id":"serve","partyId":"b","activityId":"server-delivery-seat-match","phaseIndex":1,
		"context":{"meals":[{"slot":"house","id":"smash"},{"slot":"special","id":"salmon"}],
		"drinks":[{"id":"lime"}],"handedOut":[0,2,1]}}]
	view.update_snapshot(state)
	if lead.meal or not lead.drinks or lead.cup.drink!="lime" or partner.drinks or not partner.meal:return fail("Partial handoffs crossed seats")
	if partner.plate.mesh!=view.serving_trays.serving(state.tasks[0].context.meals[1]):return fail("Partial handoff changed the meal")
	state.erase("tasks")
	view.update_snapshot(state)
	var away:Dictionary=diners.guests["a/0"]
	var actors:={}
	for id in diners.guests:actors[id]=diners.guests[id].actor
	# Dish cycles and repairs happen during service. Even an actual change
	# to the machine's model should leave every occupied table intact.
	var machine:={"id":"machine","definitionId":"dish-machine","x":10,"y":5,"rotation":0,"wear":0}
	state.layout.objects.append(machine)
	view.update_snapshot(state)
	var fixtures:=view.map_hash
	machine.wear=17.25
	view.update_snapshot(state)
	if view.map_hash!=fixtures:return fail("Routine wear rebuilt the room")
	machine.definitionId="dish-machine-high-temp"
	view.update_snapshot(state)
	if view.map_hash==fixtures:return fail("A changed fitting did not rebuild")
	state.layout.objects.pop_back()
	view.update_snapshot(state)
	diners.sync(view,{"layout":state.layout})
	diners.animate(view,.08)
	for id in actors:
		var guest:Dictionary=diners.guests[id]
		if guest.actor!=actors[id] or guest.sit!=1. or guest.leaving or guest.path:return fail("Replayed entrance for "+id)
	if lead.paper.lift!=1. or not away.plate.visible:return fail("Rebuild interrupted table service")
	state.parties[0].servedDrinks=[{"id":"coffee","servedAt":1000,"emptyAt":61000}]
	state.serverTime=9000
	diners.sync(view,state)
	for n in 24:diners.animate(view,.08)
	if not away.cup.lifted:return fail("Guest never lifted the coffee")
	state.parties[0].erase("servedDrinks")
	state.layout.restroom={"x":11,"y":0}
	state.layout.restroomTrip={"partyId":"a","seat":0,"startedAt":1000,"washAt":43000,"returnAt":51000}
	state.serverTime=1000
	diners.sync(view,state)
	for n in 180:diners.animate(view,.08)
	if away.sit>0. or away.actor.position.distance_to(Vector3(6.25,0,.75))>.01:return fail("Didn't walk to the restroom")
	if not away.plate.visible or not away.cup.visible:return fail("Dishes vanished on restroom visit")
	if away.cup.lifted or not away.cup.transform.is_equal_approx(away.cup.rest):return fail("Glass suspended during restroom visit")
	state.serverTime=43000
	diners.sync(view,state)
	for n in 50:diners.animate(view,.08)
	if away.actor.position.distance_to(Vector3(6.25,0,1.25))>.01:return fail("Didn't stop at the sink")
	state.serverTime=51000
	diners.sync(view,state)
	for n in 180:diners.animate(view,.08)
	if away.sit!=1. or away.has("trip") or not away.actor.position.is_equal_approx(away.aim.origin):return fail("Lost seat after restroom")
	state.layout.erase("restroom")
	state.layout.erase("restroomTrip")
	state.erase("serverTime")
	state.tasks=[{"id":"hello","partyId":"b","activityId":"server-contextual-greeting","phaseIndex":0,"context":{"drinkReady":false}}]
	view.update_snapshot(state)
	for n in 60:diners.animate(view,.08)
	if lead.paper.lift!=1. or partner.paper.lift!=1.:return fail("Greeting alone must leave menus up")
	view.chatter.turn.emit(["b/0","b/1"],0,1.9)
	if lead.has("turn") or partner.has("turn"):return fail("Conversation interrupted a menu")
	state.tasks[0].context.drinkReady=true
	view.update_snapshot(state)
	for n in 60:diners.animate(view,.08)
	if lead.paper.lift!=0. or partner.paper.lift!=0.:return fail("Diners ready before the greeting must set menus down")
	var hand:int=lead.actor.bind.Hand_R[0]
	var low:float=lead.actor.rig.get_bone_global_pose(hand).origin.y
	view.chatter.turn.emit(["b/0","b/1"],0,1.9)
	if not lead.get("turn",{}).get("speaking") or partner.get("turn",{}).get("speaking",true):
		return fail("Voice did not reach the matching speaker and listener")
	for n in 8:diners.animate(view,.08)
	if lead.actor.rig.get_bone_global_pose(hand).origin.y<low+.065:return fail("Seated speaker never gestured")
	if not lead.actor.position.is_equal_approx(lead.aim.origin):return fail("Chat moved a seated guest")
	for n in 28:diners.animate(view,.08)
	if lead.has("turn") or partner.has("turn"):return fail("Turn never relaxed")
	state.tasks[0].phaseIndex=1
	view.update_snapshot(state)
	if not lead.paper.ready_to_order:return fail("A resumed drink order must keep menus down")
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
	# The board station is shared but the actual ordered recipes, sides
	# and fill levels belong to seats. Refilling one leaves the other alone.
	state.parties[1].servedMeals=[{"id":"pancakes","slot":"house","side":"fruit","modifiers":["berries"]},{"id":"salmon","slot":"special","side":"asparagus"}]
	state.parties[1].servedDrinks=[{"id":"cola","servedAt":1000,"emptyAt":61000},{"id":"latte","servedAt":1000,"emptyAt":121000}]
	state.serverTime=61000
	view.update_snapshot(state)
	if lead.plate.mesh!=view.serving_trays.serving(state.parties[1].servedMeals[0]) or lead.plate.mesh==partner.plate.mesh:return fail("Lost individual orders")
	if lead.cup.level!=0 or partner.cup.level!=3:return fail("Drink progress must be per seat")
	# The first guest keeps their plate and both drinks stay at the table
	# while the second guest's remake moves from the pass to their seat.
	var kept=lead.plate.mesh
	var replacement:Dictionary=state.parties[1].servedMeals[1]
	diners.animate(view,.08)
	state.parties[1].servedMeals[1]=null
	var remake:={"recook":true,"reorderStage":"deliver","meals":[replacement],"handedOut":[0]}
	state.tasks.append({"id":"remake","partyId":"b","activityId":"server-delivery-seat-match","phaseIndex":1,"context":remake})
	view.update_snapshot(state)
	if partner.plate.visible or partner.meal or not lead.meal or lead.plate.mesh!=kept:return fail("Returned meal did not clear just its seat")
	if not lead.drinks or not partner.drinks:return fail("Dish return removed drinks")
	remake.handedOut[0]=2
	view.update_snapshot(state)
	diners.animate(view,.08)
	if not partner.plate.visible or partner.plate.mesh!=view.serving_trays.serving(replacement) or lead.plate.mesh!=kept:return fail("Recook went to the wrong seat")
	state.tasks.pop_back()
	state.parties[1].servedMeals[1]=replacement
	view.update_snapshot(state)
	if not partner.meal or partner.plate.mesh!=view.serving_trays.serving(replacement):return fail("Delivered remake vanished when the tray was cleared")
	var glass=lead.cup
	var other=partner.cup.mesh
	state.parties[1].servedDrinks[0]={"id":"cola","servedAt":61000,"emptyAt":121000}
	view.update_snapshot(state)
	if lead.cup!=glass or lead.cup.level!=6 or partner.cup.mesh!=other:return fail("Refill replaced another glass")
	var resting:Transform3D=glass.transform
	# At 71 s only the cola drops a level. Its owner should be at the straw
	# already. Taking a sip must survive the new snapshot and end precisely
	# at the original placement without replacing the glass.
	state.serverTime=69000
	view.update_snapshot(state)
	for n in 50:diners.animate(view,.04)
	state.serverTime=71000
	view.update_snapshot(state)
	if lead.cup!=glass or glass.level!=5 or glass.position.distance_to(resting.origin)<.12 or partner.cup.lifted:return fail("Didn't sip from the correct cup")
	if "--sip-preview" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		view.set_process(false)
		view.eye_level(true)
		view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
		view.lens.fov=48
		view.lens.position=lead.aim*Vector3(1.13,1.25,1.09)
		view.lens.look_at(lead.aim*Vector3(0,.96,.14))
		for i in 4:await process_frame
		await RenderingServer.frame_post_draw
		var output:=ProjectSettings.globalize_path("res://../../run/models/diner-sip.png")
		view.viewport_3d.get_texture().get_image().save_png(output)
		print(output)
		quit()
		return
	for n in 40:diners.animate(view,.04)
	if glass.lifted or not glass.transform.is_equal_approx(resting):return fail("Glass never settled back on the table")
	state.serverTime=79000
	view.update_snapshot(state)
	for n in 40:diners.animate(view,.04)
	if not glass.lifted:return fail("Missing second sip")
	state.parties[1].servedMeals[0]=null
	state.tasks.pop_front()
	view.update_snapshot(state)
	for n in 20:diners.animate(view,.04)
	if lead.paper.lift==0. or glass.lifted or not glass.transform.is_equal_approx(resting):return fail("Glass remained in hand while reading")
	state.parties[1].servedMeals[0]={"id":"pancakes","slot":"house","side":"fruit","modifiers":["berries"]}
	state.parties[1].servedMeals[1]=null
	state.parties[1].servedDrinks[1]=null
	view.update_snapshot(state)
	if partner.meal or partner.drinks or not lead.drinks or not lead.meal:return fail("Missing props crossed seats")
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
	grill.setup({"kind":"sear","target":1600,"variant":1,"seed":0,"tolerance":200,"recipe":{"id":"house","name":"House burger"}},0)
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
	if not is_zero_approx(grill.turn_degrees):return fail("Ordinary patties should not rotate")
	var flips:=[]
	grill.pan_pressed.connect(func():flips.append(true))
	press.pressed=false
	grill._input(press)
	grill.select_food(0)
	if flips:return fail("Rotating the meat also flipped it")
	await process_frame
	await process_frame
	print("Guest walk-in, mid-meal joins, dish wear, room rebuilds, dining, exit and training reservations passed.")
	quit()
