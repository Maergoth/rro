extends "profile-relay.gd"
const Parking=preload("res://scripts/public_parking.gd")
var visits:Array=[]

func run() -> void:
	Street.Bindings.apply(Street.Bindings.defaults())
	var data:=fixture(14.)
	data.places.append(relay)
	var b:=make(data)
	b.activity.set_process(false)
	b.fuel_requested.connect(func(place):visits.append(place.id))
	b.board()
	var key:=Street.Preparation.cell(relay)
	var block:=b.batches[key] as Street.Block
	check(block.station!=null and b.map_blocks[key].size()==1,"Only the station occupies its block")
	check(block.station.windows.panes.size()==2,"Front glass flanks the usable entrance")
	var assembly=block.station.Kit.meshes
	check(assembly.size()==3 and block.station.Kit.relief!=null,"Staged station and relief map load")
	for part in assembly:
		check(part.get_surface_count()==1 and part.surface_get_array_index_len(0)>0,"Single indexed batch per finish group")
	var center:=Street.point(relay)
	check(b.relay_blocks.size()==9 and b.relay_canopies.size()==21,"Bound Relay art to the neighboring intersection and tree line")
	var grid:=Vector2(key)+Vector2(.5,.5)
	var solar=b.sunlight
	solar.update_banks(b)
	for offset in [Vector2.ZERO,Vector2.ONE,Vector2.LEFT,Vector2.DOWN]:
		check(solar.cloud_weight(b.relay_blocks,grid+offset)==1.,"Relay and adjacent street share the same sky")
	for axis in [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
		check(is_equal_approx(solar.cloud_weight(b.relay_blocks,grid+axis*1.5),.5),"Cloud relief fades at the block boundary")
		check(solar.cloud_weight(b.relay_blocks,grid+axis*2.)==0.,"Outside sky unchanged")
	check(solar.cloud_weight({},grid)==0.,"No pilot outside the Relay district")
	solar.prepare_banks()
	check(solar.banks and solar.banks.get_size()==Vector2(2048,256) and solar.banks.get_image().has_mipmaps(),"Staged cloud relief")
	check(b.near_relay(center) and block.relay_near and block.relay_trees,"Station uses the neighborhood finishes")
	var outer:=key+Vector2i(2,0)
	check(b.relay_canopies.has(outer) and not b.near_relay(center+Vector2(80.,0.)),"Only trees extend past adjacent blocks")
	for cell:Vector2i in [key,outer]:
		var tag:int=b.roads.zones[4*(cell.x+cell.y*b.roads.cells.x)]
		check(bool(tag&128)==b.relay_blocks.has(cell),"Street shader agrees with the block finish")
	var relief:Image=block.station.Kit.relief.get_image()
	check(relief.get_format()==Image.FORMAT_RGBA8 and relief.has_mipmaps(),"Filtered two-panel relief atlas")
	var coverage:=[0,0,0,0]
	for y in range(0,512,8):
		for x in range(0,512,8):
			var tap:=relief.get_pixel(x,y)
			for channel in 4:
				if tap[channel]>.04:coverage[channel]+=1
	for count in coverage:check(count>40,"Missing letter relief or occlusion channel "+str(coverage))
	for handle in block.station.handles:
		if handle.electric:check(handle.holster.origin.z<center.y,"Charge cable faces the approach")
	var left:=center-Vector2(3.7,0.)
	var right:=center+Vector2(3.7,0.)
	b.car_length=5.19
	b.car_width=2.38
	for at in [left,right]:
		for dz in range(-10,7):
			check(b.contacts.contact(b,at+Vector2(0.,dz),0.,true)=="","Pump lane obstructed at "+str([at,dz]))
		check(b.legal_pose(at,0.),"Restore a driver at the pump")
	for n in Parking.count(relay):
		var bay:=Parking.slot(relay,n)
		var road:=Parking.entrance(bay)
		check(b.roads.contains(road,.1),"No approach to station parking")
		for i in 10:
			check(b.contacts.contact(b,road.lerp(Street.point(bay),i*.1),bay.yaw,true)=="","Bay blocked "+str(n))
	var parked:=b.parking.duplicate()
	b.set_destination(relay)
	b.start_auto()
	check(b.route.slot.kind=="pump" and Street.point(b.route.slot).is_equal_approx(left),"GPS approach to lane one")
	b.update_pumps([left,right])
	check(b.route.slot.kind=="lot","Both pumps busy, use a shop space")
	b.update_pumps([left])
	check(Street.point(b.route.slot).is_equal_approx(right) and b.hud.route(b.position_2d,relay)[-1].is_equal_approx(right),"Open second pump")
	play_route(b)
	check(b.driving and b.speed==0. and not b.automatic and b.parking==parked and not b.destination,"Pump stop stays seated without a new reservation")
	check(b.position_2d.is_equal_approx(right) and b.hud.action.text.contains("Step out to refuel"),"Stopped gasoline prompt "+b.hud.action.text)
	b.energy.kind="electric"
	b.hud.refresh(.2)
	check(b.hud.action.text.contains("Step out to charge"),"Electric prompt")
	press(b,KEY_E)
	check(visits.is_empty() and b.doors_open(),"Driver opens the door instead of opening a service menu")
	b.cockpit.cabin_view.operate(b)
	b.speed=.4
	b.nearest()
	press(b,KEY_E)
	check(visits.is_empty() and not b.fuel_station,"No service while moving")
	b.speed=0.
	b.position_2d=center+Vector2(0.,-7.05)
	b.nearest()
	check(not b.fuel_station,"No service outside pump range")
	stop_in_space(b,Parking.slot(relay,4))
	exit_driver_door(b)
	if b.exit_motion:b.arrival.custom_step(2.)
	check(not b.driving and b.parking.placeId==relay.id and b.can_board(),"Shop parking exits within boarding reach")
	var saved:=b.parking
	for angle in [0.,PI*.5,-PI*.5,PI]:
		b.parking={"x":right.x,"z":right.y,"kind":"street","yaw":angle}
		b.park_model(b.parking)
		b.position_2d=right+Vector2(1.98,0.)
		b.nearest()
		check(b.refuel.available and b.refuel.available.electric,"A turned EV has an accessible charge port")
		if b.refuel.available:
			var h=b.refuel.available
			check(h.socket.basis.z.dot(h.holster.origin-b.car.position)>=0.,"Port faces its pump")
	b.parking=saved
	b.park_model(saved)
	var walk:=Street.door(relay)
	check(walk.distance_to(center)<17. and b.walkable(walk),"Walkable counter in service range")
	check(not b.walkable(center+Vector2(0.,14.)) and not b.walkable(center),"Counter and dispenser solid")
	for i in 53:check(b.walkable(walk-Vector2(0.,i*.1)),"Shop entrance open")
	b.position_2d=walk
	b.nearest()
	b.hud.timer=0.
	b.hud.refresh(1.)
	check(b.hud.action.text.contains("snacks"),"Counter prompt "+b.hud.action.text)
	press(b,KEY_E)
	check(visits==["fuel-0"],"On-foot interaction")
	for i in 600:
		if block.station.actor and block.station.actor.visible:break
		await process_frame
	check(block.station.actor and block.station.actor.visible and block.station.actor.rig,"Clerk and outfit loaded")
	var clerk:WeakRef=weakref(block.station.actor)
	b.position_2d=Vector2(415.,415.)
	b.stream()
	check(not clerk.get_ref(),"Station actor unloaded")
	b.free()
	data.vehicle=""
	b=make(data)
	b.position_2d=left+Vector2(-5.,-10.)
	b.set_destination(relay)
	b.start_auto()
	for i in range(ceili(b.route.length/.1)):
		var p:=b.route.line.sample_baked(i*.1)
		check(b.walkable(p),"Blocked pedestrian route at "+str(p))
	play_route(b)
	check(not b.driving and b.position_2d.distance_to(walk)<.1 and b.fuel_station==relay,"On-foot GPS terminates at counter")
	b.free()
	await process_frame
	print("Relay station checks ",errors)
	quit(int(not errors.is_empty()))
