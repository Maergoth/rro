extends "check-floor-events.gd"

const RECIPES:=[
	{"artId":"house","family":"Burger","action":"grill","heat":2},
	{"artId":"special","family":"Steak","action":"baste","heat":2},
	{"artId":"salmon","family":"Fish","action":"grill","heat":1},
	{"artId":"chicken-kebab","family":"Skewer","action":"grill","heat":2},
	{"artId":"tomato","tomato":true,"heat":1},
	{"artId":"tasting","family":"Steak","action":"onion","heat":2},
	{"artId":"ribeye","family":"Steak","action":"grill","heat":4}]

func occupied(size:int) -> void:
	frame.kitchen={"burners":[]}
	frame.tasks=[]
	for i in size:
		var id:="pan"+str(i)
		frame.kitchen.burners.append({"slot":10+i,"position":i+1,"taskId":id,"applianceId":"range"})
		frame.tasks.append({"id":id,"challengeKind":"sear","context":{"panActive":true,"panArt":RECIPES[i]}})
	view.update_snapshot(frame)

func surface(tag:String) -> void:
	var focus:Vector3=view.grill.center(view.placed.range)
	view.lens.position=focus+Vector3(.025,1.27,.54)
	view.lens.look_at(focus)
	await display(tag)

func verify_target() -> bool:
	var card:=preload("res://scripts/grill_target.gd").new()
	root.add_child(card)
	# Compare actual meshes from independently built live and reference views.
	# Check both sides of a browning boundary, a flip, cut changes and new phases.
	for i in RECIPES.size():
		var recipe:Dictionary=RECIPES[i].duplicate()
		var marks:String=["parallel","none","parallel","parallel","none","none","crosshatch"][i]
		var rotation:=90. if marks=="crosshatch" else 0.
		var heat:int=[1499,3500,1500,1732,970,3900,2275][i]
		var challenge:={"recipe":recipe,"target":heat,"grillMarks":marks,"crosshatch":rotation!=0.}
		card.present(challenge)
		var reference:Mesh=card.sample.mesh
		card.present(challenge)
		assert(reference==card.sample.mesh)
		var ctx:Dictionary=frame.tasks[0].context
		ctx.panArt=recipe.merged({"grillMarks":marks,"flipped":marks!="none"})
		ctx.panRotation=rotation
		ctx.browning=floori(float(heat)/250.)
		view.update_snapshot(frame)
		var food:MeshInstance3D=view.grill.live.pan0.food
		assert(is_equal_approx(food.rotation.y,card.sample.rotation.y))
		assert(hash(food.mesh.surface_get_arrays(0))==hash(reference.surface_get_arrays(0)))
		assert(reference.surface_get_material(0)==preload("res://scripts/meal_finish.gd").served())
		assert(card.finish_key[0][3]==ctx.browning)
	# Fresh butter changes the topping, never the core or crust of the cut.
	var chicken:={"artId":"chicken-quarters","family":"Chicken","action":"grill"}
	var seared:Mesh=view.grill.finished_mesh(view.grill.describe(chicken,7./12.),"parallel")
	var butter:=chicken.merged({"action":"baste","searedLevel":7,"searedMarks":"parallel"},true)
	var first:Mesh=view.grill.finished_mesh(view.grill.describe(butter,0.),"none")
	var before:PackedColorArray=seared.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var after:PackedColorArray=first.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	if before.is_empty() or after.size()<=before.size() or before!=after.slice(0,before.size()):return false
	card.present({"recipe":butter,"target":3500,"targetTempF":165,"startTempF":162,"tempRiseF":2})
	if card.practice_temperature(0.)!=162 or card.practice_temperature(1.)!=164:return false
	if card.action_caption(true).contains("steak"):return false
	frame.tasks[0].context={"panActive":true,"panArt":butter,"browning":14}
	view.update_snapshot(frame)
	if hash(view.grill.live.pan0.food.mesh.surface_get_arrays(0))!=hash(card.sample.mesh.surface_get_arrays(0)):return false
	# The server's tomato flag describes the base slot, not the food.
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../packages/game-data/menu/catalog.json"))
	var names:={}
	for item in catalog.items:
		if item.get("base")!="tomato":continue
		var recipe:={"menuId":"tasting","tomato":true,"artId":item.id,"family":item.family,"action":"grill"}
		card.present({"recipe":recipe,"target":2000,"grillMarks":"none"})
		assert(card.finish_key[0][0]==item.id)
		var signature:=hash(card.sample.mesh.surface_get_arrays(0))
		assert(not names.has(signature),str(item.id)+" looks like "+str(names.get(signature,"")))
		names[signature]=item.id
		frame.tasks[0].context={"panActive":true,"panArt":recipe,"browning":8}
		view.update_snapshot(frame)
		assert(hash(view.grill.live.pan0.food.mesh.surface_get_arrays(0))==signature)
		frame.tasks[0].context.browning=0
		view.update_snapshot(frame)
		assert(hash(view.grill.live.pan0.food.mesh.surface_get_arrays(0))!=signature)
	assert(names.size()>=18)
	print("Matched ",names.size()," starter targets to distinct recipes in the actual pan")
	card.free()
	occupied(6)
	return true

func run() -> void:
	root.size=Vector2i(1600,900)
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.layout.objects=[{"id":"range","definitionId":"range","x":4,"y":3,"rotation":0}]
	frame.incidents=[]
	frame["pass"]=[]
	occupied(6)
	view.eye_level(true)
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.fov=79.
	var grill=view.grill
	var model:Node3D=view.placed.range
	if grill.capacity(model)!=6 or grill.live.size()!=6:return fail("Missing active burners")
	if not verify_target():return fail("Finish card mismatch")
	await surface("world-grill")
	var first=grill.live.pan0
	var origin:Vector3=first.food.global_position
	if not origin.is_equal_approx(grill.center(model,1)+Vector3.UP*.019):return fail("Wrong position")
	grill.turn("pan0",90.)
	if not is_equal_approx(first.food.rotation.y,-PI*.5):return fail("Turn")
	var previous:Mesh=first.food.mesh
	view.update_snapshot(frame)
	if previous!=grill.live.pan0.food.mesh:return fail("Rebuilt the same food")
	frame.tasks[0].context.browning=18
	view.update_snapshot(frame)
	if previous==grill.live.pan0.food.mesh:return fail("Missing heat")
	grill.preview(model,1,"A",RECIPES[1])
	grill.preview(model,3,"B",RECIPES[2],.72)
	if not first.root.visible or not grill.live.pan2.root.visible or grill.previews.A.root.visible or grill.previews.B.root.visible:return fail("Preview hid a customer order")
	grill.turn("B",-90.)
	grill.preview(model,3,"B",RECIPES[2],.82)
	if not is_equal_approx(grill.previews.B.food.rotation.y,PI*.5):return fail("Lost grip")
	grill.clear_preview("B")
	if not first.root.visible or not grill.live.pan2.root.visible:return fail("Restoring occupied burners")
	grill.clear_preview()
	if not first.root.visible:return fail("Leftover overlay")
	occupied(0)
	if grill.live or model.has_node("Cookware"):return fail("Ghost pans")
	var checked:=0
	for item in view.library.data.models:
		if not grill.SIZES.has(str(item.key).trim_suffix("-alt")):continue
		frame.layout.objects[0].definitionId=item.id
		frame.layout.objects[0].variant="alternate" if item.key.ends_with("-alt") else ""
		frame.layout.objects[0].rotation=0 if item.key in ["F111","F120"] else (checked%4)*90
		var n:int=grill.SIZES[str(item.key).trim_suffix("-alt")]
		occupied(n)
		model=view.placed.range
		if model.get_meta("model_key")!=item.key or grill.capacity(model)!=n or grill.live.size()!=n:return fail("Wrong equipment "+item.key)
		for i in n:
			var p:Vector3=grill.center(model,i+1)
			if not grill.live["pan"+str(i)].root.global_position.is_equal_approx(p):return fail("Rotation "+item.key)
			for j in i:
				if p.distance_to(grill.center(model,j+1))<.32:return fail("Overlapping pans "+item.key)
		frame.kitchen.sidePans=[]
		for i in 8:
			frame.kitchen.sidePans.append({"applianceId":"range","state":"holding","sideId":"fries","remaining":2,"quality":96,"hot":true})
		view.update_snapshot(frame)
		var props:Dictionary=view.events.props
		if not props.has("rail/range/0") or props.has("prep_shelf/range/0"):return fail("Shelf still across grill")
		for key in props:
			if not str(key).begins_with("rail/") and not str(key).begins_with("holding/"):continue
			var local:AABB=(model.transform.affine_inverse()*props[key].transform)*props[key].get_aabb()
			if local.end.z>grill._offset(grill._key(model),1).z-.16 or local.position.z<-.25*item.footprint[1]:return fail("Rail outside rear strip "+item.key+str(local))
		frame.kitchen.sidePans=[]
		view.update_snapshot(frame)
		if props.has("holding/range/0"):return fail("Orphaned side")
		if item.key in ["F111","F120"]:await surface("grill-"+item.key)
		checked+=1
	if checked!=30:return fail("Finish count "+str(checked))
	print("PASS grill: ",checked," finishes, physical slots, rotation, browning, live priority, rear rail clearance, removal")
	quit()
