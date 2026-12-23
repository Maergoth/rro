extends SceneTree
## Exercise real glass meshes and projection without a server or GPU.

func _initialize() -> void:
	create_timer(6.).timeout.connect(func():quit(1))
	run.call_deferred()

func run() -> void:
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(960,540)
	root.add_child(viewport)
	var lens:=Camera3D.new()
	var setting:=Node3D.new()
	viewport.add_child(lens)
	viewport.add_child(setting)
	lens.near=.035
	setting.transform=Transform3D(Basis(Vector3.UP,.8),Vector3(3.,0.,5.))
	lens.position=setting.to_global(Vector3(0.,preload("res://scripts/local_walk.gd").DINING_EYE,-.045))
	var art:=preload("res://scripts/service_props.gd").new()
	var cup:=preload("res://scripts/table_glass.gd").new()
	setting.add_child(cup)
	var sip:=preload("res://scripts/guest_sip.gd").new()
	root.add_child(sip)
	var info:={"partyId":"my-seat","drinkIndex":0,"sips":0,"freezeUntil":0}
	var frame:={"visit":{"sip":info},"serverTime":100000}
	var guest:={"view":{"lens":lens,"viewport_3d":viewport,"size":Vector2(1440,810),"serving_trays":art,
		"appearance":load("res://runtime3d/appearance.gd")},"glass":cup,"seated":true,"handoff":{},
		"room":{"local_actor":{},"snapshot":frame},"setting":setting}
	sip.setup(guest)
	for i in 3:
		var id:String=["soda","coffee","red-wine"][i]
		info={"partyId":"my-seat","drinkIndex":i,"sips":0,"freezeUntil":0}
		frame.visit.sip=info
		sip.refresh(frame)
		cup.fill_with(id,{"servedAt":10,"emptyAt":100,"sips":0},100000,art)
		assert(cup.level==6 and cup.next_sip==0)
		cup.position=Vector3(-.2 if i==0 else .2,.755,.55)
		var home:=cup.transform
		var center:=cup.to_global(cup.get_aabb().get_center())
		lens.look_at(center)
		var pixel:=lens.unproject_position(center)*1.5
		assert(sip.click(Vector2.ZERO).is_empty())
		guest.handoff={"item":cup}
		assert(not sip.hover(pixel))
		guest.handoff.clear()
		assert(sip.click(pixel)=={"partyId":"my-seat","drinkIndex":i,"sips":0})
		assert(sip.click(pixel).is_empty() and not cup.lifted)
		frame.visit.sip=info.merged({"sips":1},true)
		cup.fill_with(id,{"sips":1,"modifiers":["side-cream"] if id=="coffee" else []},100000,art)
		var sides:=cup.condiments.global_transform if id=="coffee" else Transform3D.IDENTITY
		sip.refresh(frame)
		sip._process(.73)
		assert(cup.lifted and cup.level==5 and sip.hand.visible and sip.sleeve.visible)
		if id=="coffee":assert(cup.condiments.global_transform.is_equal_approx(sides))
		assert(sip.hand.position.distance_to(cup.position)<.16)
		assert(cup.global_position.distance_to(lens.global_position)<.38)
		assert(not cup.basis.is_equal_approx(home.basis))
		var lifted:=cup.transform
		cup.position=home.origin
		sip.refresh(frame)
		assert(lifted.is_equal_approx(cup.transform))
		sip._process(.82)
		assert(cup.transform.is_equal_approx(home) and not cup.lifted and not sip.hand.visible)
		frame.visit.sip=info.merged({"sips":1,"freezeUntil":110000},true)
		sip.refresh(frame)
		sip._process(.25)
		assert(sip.frost>0. and not sip.hover(pixel))
		await process_frame
		frame.serverTime=110001
		sip.refresh(frame)
		sip._process(.25)
		assert(sip.frost==0. and sip.hover(pixel))
		frame.visit.sip=info.merged({"sips":6},true)
		cup.fill_with(id,{"sips":6},100000,art)
		sip.refresh(frame)
		sip._process(2.)
		assert(cup.level==0 and not sip.hover(pixel))
		frame.serverTime=100000
	frame.erase("visit")
	sip.refresh(frame)
	assert(sip.state.is_empty())
	print("Guest glass verified across three vessels, both hands, handoff, cooldown and empty state.")
	quit()
