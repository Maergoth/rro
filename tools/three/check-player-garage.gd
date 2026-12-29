extends "check-home-facade.gd"

func custom_bay(side:int,owner:bool,deep:bool,compressed:=false) -> void:
	var columns:=44 if compressed else 56 if deep else 22
	var rows:=34 if compressed else 44 if deep else 18
	var left:=8 if compressed else 24 if deep else 1
	var width:=13 if compressed else 8
	var depth:=22 if compressed else 14
	var opening:={"x":left,"y":depth}
	if compressed:opening.merge({"width":width,"depth":depth})
	home.merge({"residential":true,"mine":owner,"planWidth":columns,"planHeight":rows,"buildSite":true,"garage":opening,
		"hasGarage":true,"exterior":{},"parcelShape":"corner" if compressed else "block" if deep else "single","x":170,"z":180+10*side,"facing":side},true)
	var level:={"windows":[[],[],[],[]],"gaps":[[0,0,columns],[1,0,rows],[2,left,width],[3,0,rows]],
		"shell":[[left,0,width,0,"solid"],[left,0,0,depth,"solid"],[left+width,0,0,depth,"solid"]]}
	var plan:={"width":columns,"height":rows,"buildSite":true,"garage":opening,"levels":[level]}
	var data:=fixture(12.)
	# Conversion can leave a saved shrub on what is now the apron. It must
	# stay stored but never obstruct a player's driveway.
	home.exterior.objects=[{"definitionId":"maple","x":0,"y":3,"rotation":0,"colorId":"gold"}]
	data.frontages={home.id:plan}
	var marker:=Street.garage_slot(home,true)
	if owner:data.parking=marker
	var b:=make(data)
	await process_frame
	b.activity.set_process(false)
	for actor in b.activity.cars+b.activity.walkers:actor.node.hide()
	var bay:=Street.garage_slot(home)
	var p:=Street.point(bay)
	var forward:=Vector2.DOWN*side
	var frame:=Street.Block.Facade.plan_frame(locate(b).address,Vector2i(columns,rows))
	var model:=locate(b) as Street.Block.Exterior
	var saved_cell:=model.saved_cell(Vector2i(floori(model.driveway_x),3))
	check(not model.visible_prop({"x":saved_cell.x,"y":saved_cell.y}),"Keep old landscaping out of the drive")
	var apron:=model.transform*Vector3(model.yard_origin.x+model.driveway_x,0.,model.yard_origin.y+5.)
	check(Vector2(apron.x,apron.z).is_equal_approx(Vector2(p.x,home.z+side*4.)),"Apron ends at the sidewalk on all plot depths")
	var center:Vector3=locate(b).transform*frame*Vector3(left*.5+width*.25,0.,depth*.25)
	check(p.is_equal_approx(Vector2(center.x,center.z)),"The GPS marker agrees with the street shell")
	check(not b.walkable(p+Vector2.RIGHT*2.),"Solid bay wall")
	check(not b.walkable(p-forward*3.5),"Solid rear wall")
	check(b.walkable(p+forward*3.5)==owner,"Only owners have an open garage door")
	check(not b.walkable(p),"Respect the owner's parked car and prevent access to a private bay")
	if owner:
		check(b.parking==bay and b.garage_position(b.parking,true)==marker,"Stable garage address")
		check(b.parking_space(p)==bay and b.legal_pose(p,bay.yaw),"Restored garage position")
		check(b.walkable(b.boarding_point()),"Walkable apron")
		b.car_length=5.27
		b.car_width=2.38
		var distance:=Street.garage_to_road(p,bay.yaw)
		check(is_equal_approx(p.y+side*distance,home.z+10.*side),"Exit through the street in front of a deep lot")
		for i in range(floori(distance*2.)-3):
			var hit:=b.contacts.contact(b,p+forward*i*.5,bay.yaw,true)
			if hit:
				check(false,"Blocked driveway at %s on %s side %d"%[p+forward*i*.5,home.parcelShape,side])
				break
		b.position_2d=b.boarding_point()
		b.board(true)
		await finish_boarding(b)
		check(b.driving and b.in_garage,"Board in a custom bay")
		b.leave_garage()
		if b.arrival:b.arrival.custom_step(5.)
		stop_in_space(b,bay)
		exit_driver_door(b)
		if b.exit_motion:b.arrival.custom_step(2.)
		check(not b.driving and events.has("garage") and b.parking==bay,"Park by stepping out")
		home.garage=opening.merged({"x":left+1},true)
		b.refresh_garage()
		check(is_equal_approx(b.parking.x,p.x+.5*side*frame.basis.x.length()),"Moved door repositions the car")
		home.erase("garage")
		b.refresh_garage()
		check(b.parking.kind=="street","Removed door restores curb parking")
	else:check(b.parking_space(p).is_empty(),"No parking in another player's garage")
	b.free()
	await process_frame

func run() -> void:
	var areas:=[Vector2i(800,450),Vector2i(3840,2160)] if DisplayServer.get_name()=="headless" else [root.size]
	for area:Vector2i in areas:
		root.content_scale_size=area
		root.size=area
		await process_frame
		for side in [-1,1]:
			await custom_bay(side,true,false)
			await custom_bay(side,true,true)
			await custom_bay(side,false,true)
			await custom_bay(side,true,true,true)
			await custom_bay(side,false,true,true)
		print("Garage access at ",area)
	print("Player garage checks ",errors)
	quit(0 if not errors else 1)
