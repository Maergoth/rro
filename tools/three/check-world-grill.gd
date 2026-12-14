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
	if first.root.visible or grill.live.pan2.root.visible or grill.previews.A.smoke.visible:return fail("Practice overlay")
	grill.turn("B",-90.)
	grill.preview(model,3,"B",RECIPES[2],.82)
	if not is_equal_approx(grill.previews.B.food.rotation.y,PI*.5):return fail("Lost grip")
	grill.clear_preview("B")
	if first.root.visible or not grill.live.pan2.root.visible:return fail("Restoring practice burners")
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
		if item.key in ["F111","F120"]:await surface("grill-"+item.key)
		checked+=1
	if checked!=30:return fail("Finish count "+str(checked))
	print("PASS grill: ",checked," finishes, physical slots, rotation, browning, dual practice overlay, removal")
	quit()
