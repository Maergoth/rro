extends "check-floor-events.gd"

func camera(at:Vector3,target:Vector3) -> void:
	view.lens.position=at
	view.lens.look_at(target)

func run() -> void:
	root.size=Vector2i(1600,900)
	view.playable=true
	root.add_child(view)
	view.size=root.get_visible_rect().size
	frame=snapshot()
	frame.layout.objects=[]
	frame.layout.walls.append({"x":0,"y":0,"edge":"north","wallStyleId":"painted-plaster","openingType":"solid"})
	frame.layout.walkIn={"x":3,"y":0,"width":3,"height":3,"door":{"x":4.5,"y":2.5,"edge":"south"}}
	frame.layout.dumpster={"x":3,"y":10,"width":4,"height":4,"door":{"x":4.5,"y":9.5,"edge":"south"}}
	frame.layout.walls.append({"x":4,"y":2,"edge":"south","wallStyleId":"painted-plaster","openingType":"door","walkIn":true})
	frame.incidents=[]
	frame.tasks=[]
	frame["pass"]=[]
	view.update_snapshot(frame)
	view.eye_level(true)
	view.lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	view.lens.fov=66.
	var area=view.breaks
	var door:Node3D=area.door
	if not is_instance_valid(door) or not door.global_position.is_equal_approx(Vector3(2.25,0,1.5)):return fail("Door should align with the opening")
	if view.passages:return fail("Double-rendered walk-in doorway")
	camera(Vector3(3.32,1.61,4.93),Vector3(2.27,1.25,1.25))
	await display("cooler")
	camera(Vector3(2.26,1.56,2.443),Vector3(2.25,1.11,.24))
	area.animate(view,.4)
	if area.opening<1. or door.get_child(0).visible:return fail("Door did not fully open on approach")
	await display("cooler-open")
	view.update_snapshot(frame)
	if area.door!=door:return fail("Static mesh changed on an identical snapshot")
	camera(Vector3(1.65,1.47,3.52),Vector3(2.49,.92,6.49))
	area.animate(view,.9)
	if area.opening>0. or not door.get_child(0).visible:return fail("Door did not return")
	await display("dumpster")
	for edge in ["north","east","south","west"]:
		var normal:Vector3=area.FACES[edge]
		var center:=Vector3(3.,0.,1.75)
		var span:=1.5 if normal.z else 2.
		var point:=center+normal*(span*.5-.25)
		frame.layout.walkIn={"x":4,"y":2,"width":4,"height":3,"door":{"x":point.x*2,"y":point.z*2,"edge":edge}}
		frame.layout.dumpster.door.edge=edge
		view.update_snapshot(frame)
		if not area.door.global_position.is_equal_approx(center+normal*(span*.5)):return fail("Wrong door for "+edge)
		var bin:=view.dressing.get_node("DumpsterPad") as Node3D
		if not bin.global_basis.z.is_equal_approx(-normal):return fail("Wrong dumpster face for "+edge)
	frame.layout.walkIn={"x":1,"y":0,"width":12,"height":9,"door":{"x":7.5,"y":8.5,"edge":"south"}}
	frame.drawers=[{"kind":"protein","items":[{"reserve":838,"space":2}]},{"kind":"produce","items":[{"id":"tomato","reserve":323,"space":2}]}]
	frame.pantry=[{"ingredient":"basil","whole":100}]
	frame.wholeStock=[{"units":35}]
	view.update_snapshot(frame)
	var cases:MultiMesh=area.racks.bins["case"]
	if cases.visible_instance_count!=27:return fail("Incorrect shelf stock")
	camera(Vector3(3.7,1.55,4.2),Vector3(3.3,1.15,.3))
	await display("flagship-walk-in")
	frame.drawers[0].items[0].reserve=0
	view.update_snapshot(frame)
	if area.racks.bins["case"]!=cases or cases.visible_instance_count!=0:return fail("Pickup should change cases in place")
	frame.layout.walkIn=null
	frame.layout.dumpster=null
	view.update_snapshot(frame)
	if area.door or view.dressing.has_node("DumpsterPad"):return fail("Phantom break area")
	print("PASS walk-in shell, automatic sliding door, dumpster, snapshot reuse, four orientations and custom fallback")
	quit()
