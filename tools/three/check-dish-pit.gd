extends "check-floor-events.gd"

func point_camera(focus:Vector3) -> void:
	view.eye_level(true)
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.fov=60.
	view.lens.position=focus+Vector3(.26,1.21,1.93)
	view.lens.look_at(focus)

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.layout.objects=[{"id":"window","definitionId":"pass","x":2,"y":2,"rotation":0},
		{"id":"machine","definitionId":"dish-machine","x":6,"y":1,"rotation":0}]
	frame.incidents=[]
	frame["pass"]=[]
	frame.tasks=[{"id":"wash","context":{"cleanup":"dishes"}},
		{"id":"clean","state":"open","context":{"cleanup":"storage","cleanLoad":[0,1,2]}},
		{"id":"waste","state":"open","context":{"trashBag":true,"canId":"sink"}}]
	var pit:={"machineId":"machine","dirty":9,"clean":3,"waiting":0,"dirtyCapacity":18,"cleanCapacity":6,"stored":9}
	frame.cleanup={"pit":pit,"dishes":9,"cans":[
		{"id":"sink","x":4.5,"y":4.5,"bagX":5.5,"bagY":4.5,"count":0,"capacity":8},
		{"id":"prep","x":7.5,"y":4.5,"count":5,"capacity":8},
		{"id":"pass","x":9.5,"y":4.5,"count":8,"capacity":8}]}
	view.update_snapshot(frame)
	var events=view.events
	if not view.placed.machine.has_meta("live_baskets"):return fail("Original static dishes still present")
	var racks=events.props
	var deck:float=view.placed.machine.position.y+.753
	if absf(deck-.957)>.001 or absf(racks.wash0.position.y-deck)>.001 or racks.clean0.position.y!=racks.wash0.position.y:return fail("Dishes floating")
	if racks.wash0.position.x>=racks.clean0.position.x or events.targets.clean0!="clean":return fail("Wrong station side")
	if racks["trash/sink"].mesh!=racks["trash/pass"].mesh or racks["trash/pass"].find_children("*","Label3D",true,false):return fail("Cans should share an unlabelled shell")
	if racks.has("waste/trash/sink") or racks["waste/trash/prep"].position.y>=racks["waste/trash/pass"].position.y:return fail("Empty, partial and full waste levels")
	if not racks.has("stored") or racks["bag/sink"].position!=Vector3(2.75,0,2.25):return fail("Lost shelf or tied bag")
	point_camera(Vector3(3.75,.88,1.))
	await display("dish-machine")
	var before:Mesh=racks.wash0.mesh
	var clean:Mesh=racks.clean0.mesh
	frame.cleanup.pans=3
	view.update_snapshot(frame)
	if before==racks.wash0.mesh or clean!=racks.clean0.mesh:return fail("A dirty pan must replace one dirty plate, leaving clean storage alone")
	var load:Vector3=racks.wash0.position+Vector3.UP*.17
	view.lens.position=load+Vector3(-.85,.65,.72)
	view.lens.look_at(load)
	await display("dish-pans")
	frame.cleanup.erase("pans")
	view.update_snapshot(frame)
	if before!=racks.wash0.mesh:return fail("Pans remained after a new plate load")
	var old_stock:Mesh=racks.stored.mesh
	frame.tasks[1].context.cleanLoad=[3,0,0]
	pit.storedPans=1
	view.update_snapshot(frame)
	if racks.clean0.mesh.get_aabb().end.y<.26:return fail("Washed pan lost its handle")
	if racks.stored.mesh==old_stock or racks.stored.mesh.get_aabb().end.z<.18:return fail("No pan on the shelf")
	var sort:=preload("res://scripts/kitchen_games.gd").new()
	root.add_child(sort)
	sort.setup({"kind":"rack","washLoad":[3,0,0],"sequence":[2,0,0],"panRack":2,"seed":1,"variant":0},0)
	if sort._rack_type(sort.sorting.items[0])!=3 or sort._rack_type(sort.sorting.items[1])!=0:return fail("Wrong cookware rack")
	await process_frame
	sort.setup({"kind":"rack","washLoad":[0,1,2],"sequence":[0,1,2],"seed":1,"variant":0},0)
	if sort._rack_type(2)!=2:return fail("Cutlery rack missing after a pan load")
	sort.free()
	pit.dirty=2
	view.update_snapshot(frame)
	if before==racks.wash0.mesh:return fail("Count changed without a rack change")
	frame.layout.objects[1].definitionId="dish-machine-high-temp"
	frame.layout.objects[1].y=0
	pit.merge({"dirty":32,"clean":11,"dirtyCapacity":36,"cleanCapacity":12},true)
	view.update_snapshot(frame)
	if racks.wash0.mesh.get_aabb().end.y<.5:return fail("Missing premium upper rack")
	point_camera(Vector3(4.,.98,.75))
	await display("dish-machine-upgraded")
	point_camera(Vector3(3.52,.34,2.22))
	view.lens.position=Vector3(3.52,2.33,4.45)
	view.lens.look_at(Vector3(3.52,.29,2.22))
	await display("bins")
	frame.presences=[{"characterId":"p","name":"Kim","kind":"employee","roleId":"dishwasher","x":5.6,"y":7.2,"directionX":0,"directionY":1,
		"outfit":"casual","primaryColor":"#487a78","secondaryColor":"#f7c586"}]
	frame.restaurant={"id":"test"}
	frame.layout.crewPositions=[{"id":"dish","x":8.4,"y":7.2}]
	frame.layout.exits=[{"x":8.4,"y":9.5}]
	frame.dutySlots=[{"id":"dish","staffing":"npc","slotIndex":0,"roleId":"dishwasher","npc":{"name":"Jo","level":4,
		"trashBag":true,"trashTaskId":"waste","returnTo":"trash-exit","activityId":"dishwasher-scrape-waste"}}]
	frame.tasks[1].state="claimed"
	frame.tasks[1].claimedByCharacterId="p"
	frame.tasks[1].context.cleanCarried=true
	pit.clean=3
	view.update_snapshot(frame)
	view._process(.1)
	if not view.actors.p.has("serving") or view.actors.p.serving.name!="CleanRack" or events.targets.has("clean0"):return fail("Player lost rack")
	if view.actors.p.serving.mesh.get_aabb().end.y<.26:return fail("Carried pan turned into a plate")
	if racks.has("bag/sink") or view.coworkers.crew.dish.serving.name!="RefuseBag":return fail("NPC pickup")
	view.actors.p.actor.hide()
	view.lens.rotation=Vector3(-1.2,.79,0.)
	view._process(.1)
	if view.actors.p.serving.get_parent()!=view.lens:return fail("First-person rack")
	if not view.actors.p.serving.global_basis.y.normalized().is_equal_approx(Vector3.UP):return fail("Clean dishes tipped with the camera")
	frame.dutySlots=[]
	frame.tasks.remove_at(1)
	frame.tasks[1].state="claimed"
	frame.tasks[1].claimedByCharacterId="p"
	frame.tasks[1].context.bagCarried=true
	view.update_snapshot(frame)
	view._process(.1)
	if view.actors.p.serving.name!="RefuseBag":return fail("First-person trash")
	if not view.actors.p.serving.global_basis.y.normalized().is_equal_approx(Vector3.UP):return fail("Trash bag tipped with the camera")
	frame.tasks=[]
	frame.stockCarry={"workerId":"p","kind":"protein","item":"patty","count":4}
	frame.layout.crewPositions=[{"id":"prep","x":8.4,"y":7.2}]
	frame.dutySlots=[{"id":"prep","staffing":"npc","slotIndex":0,"roleId":"cook","npc":{"name":"Jo","level":4,
		"stockCarry":{"kind":"produce","item":"tomato","count":3},"returnTo":"prep","activityId":"kitchen.stock"}}]
	view.update_snapshot(frame)
	view._process(.1)
	var tote:MeshInstance3D=view.actors.p.serving
	var cold:MeshInstance3D=view.coworkers.crew.prep.serving
	if tote.name!="StockTote" or tote.get_parent()!=view.lens or "GRILL" not in tote.get_child(0).text:return fail("First-person grill stock")
	if not tote.global_basis.y.normalized().is_equal_approx(Vector3.UP):return fail("Stock tote tipped with the camera")
	if cold.name!="StockTote" or cold.mesh==tote.mesh or "PREP" not in cold.get_child(0).text:return fail("NPC prep stock")
	frame.erase("stockCarry")
	frame.dutySlots=[]
	view.update_snapshot(frame)
	if view.actors.p.has("serving") or view.lens.get_node_or_null("StockTote"):return fail("Leftover stock")
	frame.presences=[]
	view.update_snapshot(frame)
	if view.lens.get_node_or_null("RefuseBag"):return fail("Leftover bag")
	for entry in view.library.data.models:
		if not events.Racks.machine(entry.id):continue
		var model:Node3D=view.library.instantiate(entry.key)
		model.set_meta("model_key",entry.key)
		events.racks.empty_baskets(model)
		var shell:ArrayMesh=events.racks.shells[entry.key]
		var triangles:=0
		for i in shell.get_surface_count():
			triangles+=shell.surface_get_array_index_len(i)/3
		if int(entry.triangles)-triangles!=(3760 if events.Racks.wide(model) else 1984):return fail("Wrong showroom plate count on "+entry.key)
		model.free()
	print("PASS dish rack heights, filled cans, counts, storage, active NPC and FP cleanup")
	quit()
