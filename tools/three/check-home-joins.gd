extends "check-home-builder.gd"
## Use the real pointer projection, rendered wall spans and home prefabs.
## Fixtures come from node tools/three/home-fixtures.mjs.

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var b:=Offline.new()
	root.add_child(b)
	b.setup(self,fixture("constructed"),true)
	await process_frame
	b.catalog.switch("Build")
	b.select("solid","painted-plaster","")
	for line in [[Vector2(2,7),Vector2(13,7)],[Vector2(2,7),Vector2(2,11)],[Vector2(10,7),Vector2(10,4)]]:
		mouse(b,line[0],true)
		mouse(b,line[1],false)
	var walls:int=b.draft.plan.walls.size()
	check(walls==98,"L and T joints left an unfinished segment")
	b.select("door","painted-plaster","")
	for turn in 4:
		for pair in [[Vector2(7.06,7.21),Vector2(7,7)],[Vector2(2.17,9.04),Vector2(2,9)]]:
			point_at(b,pair[0])
			check(not b.issue and b.stroke.get("a")==pair[1],"Missed existing wall near grid vertex at camera angle %d on %s"%[turn,pair])
		b.camera(KEY_Q)
	mouse(b,Vector2(7.06,7.21),true)
	mouse(b,Vector2(7.06,7.21),false)
	verify_partition(b,walls)
	var saved:=b.draft.plan.duplicate(true)
	press(b,KEY_Z,true)
	check(b.draft.plan.walls.size()==walls and b.draft.nearest_panel(Vector2(7.5,7),.1).wall.openingType=="solid","Undo left an opening")
	b.free()
	var data:=fixture("constructed")
	data.home.layout=saved
	b=Offline.new()
	root.add_child(b)
	b.setup(self,data,true)
	await process_frame
	verify_partition(b,walls)
	check_desks(b)
	# A single panel immediately beside a T cannot widen through it.
	b.select("door","painted-plaster","")
	mouse(b,Vector2(10.5,7),true)
	mouse(b,Vector2(10.5,7),false)
	for portal in b.view.passages:
		if portal.at.x>5. and is_equal_approx(portal.at.z,3.5):
			check(is_equal_approx(portal.at.x-portal.half,5.),"Door crossed a T joint")
	check(b.draft.nearest_panel(Vector2(10.5,7),.1).wall.openingType=="door","T joint door was not installed")
	b.free()
	await process_frame
	print("Home openings, joins and workstation checks ",errors)
	quit(int(not errors.is_empty()))

func verify_partition(b:Builder,count:int) -> void:
	var d:=b.draft
	check(d.plan.walls.size()==count,"Door added an extra partition")
	var hit:=d.nearest_panel(Vector2(7.5,7),.1)
	check(hit and hit.wall.openingType=="door","Door did not replace intended segment")
	var motion:=b.view.motion
	# A shoulder 20 cm off centre still clears this frame. Thirty-five
	# centimetres off centre touches the jamb. Check both walking directions.
	for side in [-1.,1.]:
		for delta in [.4,.7]:
			var at:=Vector2(7.5+delta,7.)
			# Approach in real movement increments. The solver deliberately
			# permits an actor already inside a collider to move back out.
			motion.position=at+Vector2.DOWN*side*.6
			for i in 30:
				var target:Vector2=motion.position-Vector2.DOWN*side*.04
				if not motion.allowed(target):break
				motion.position=target
			check(((motion.position.y-at.y)*side<0.)==(delta<.5),"Shoulder width at the jamb "+str(at))
			var start:=Vector3(at.x*.5,1.3,at.y*.5+side*.5)
			var gap:=b.view._obstruction(start,Vector3.FORWARD*side)
			check(gap>.9,"Uncut panel blocked a sightline through the opening")
	var row:Array[Vector2]=[]
	for span in b.view.walls:
		var panel:Node3D=span[0]
		if not is_equal_approx(panel.position.z,3.5) or absf(span[1].z)<.5:continue
		var x:=panel.position.x
		var radius:=absf(panel.scale.x)*.25
		row.append(Vector2(x-radius,x+radius))
	row.sort()
	var cursor:=1.
	for piece in row:
		check(absf(piece.x-cursor)<.001 and piece.y>piece.x,"Wall seam at %s"%piece)
		cursor=piece.y
	check(absf(cursor-6.5)<.001,"Door failed to meet the partition ends")

func check_desks(b:Builder) -> void:
	var view:=b.view
	for still in [false,true]:
		var desk:Node3D=view.art.place(view,view.furnishings,b.draft.catalog.desk,still)
		var top:=desk.find_child("*_Mesh",true,false) as MeshInstance3D
		check(top!=null and not desk.find_child("*_Chair01",true,false),"Embedded duplicate desk chair")
		var bounds:=top.transform*top.get_aabb()
		check(absf(bounds.get_center().z)<.001 and bounds.size.z<=1.,"Desk centred outside its tile")
		for angle in [0,90,180,270]:
			view.position_piece(desk,Rect2(4,3,3,2),angle)
			var front:=Vector3.BACK.rotated(Vector3.UP,-deg_to_rad(angle))
			var screen:=desk.transform*top.transform*Vector3(0.,1.,-.22)
			check((screen-desk.position).dot(front)<-.04,"Monitor facing away from seat")
		desk.free()
