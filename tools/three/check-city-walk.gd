extends SceneTree
## Generate proposals with city-parcels.mjs first. No socket or saved profile.
## --headless --path apps/client-godot --script ../../tools/three/check-city-walk.gd
## Optional arguments after -- are --proposals=<absolute directory> and region IDs.
const Venue=preload("res://scripts/city_venue.gd")
const Street=preload("res://scripts/commute_street.gd")
const Threshold=preload("res://scripts/restaurant_threshold.gd")
var directory:=ProjectSettings.globalize_path("res://").path_join("../../run/city-elevation/proposals").simplify_path()
const LIMIT:=76.
var street:=Street.new()
var entry:=Threshold.new()
var ground:=preload("res://scripts/city_terrain.gd").new()
var pads:Array=[]
var longest:=0.
var failed:=false
var venue:=""

func _initialize() -> void:
	run.call_deferred()

func require(ok:bool,issue:String) -> bool:
	if not ok:
		push_error(venue+" "+issue)
		failed=true
	return ok

func run() -> void:
	if not require(DisplayServer.get_name()=="headless","Run the city walk checks headlessly."):
		quit(1)
		return
	# Avoid running the commute loop or creating any live connection.
	street.process_mode=Node.PROCESS_MODE_DISABLED
	street.roads=null
	street.extent=Vector2(240.,240.)
	street.stage.world_3d=World3D.new()
	street.stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
	street.street_sky=Environment.new()
	street.paint.shader=preload("res://scripts/commute_surface.gdshader")
	street.dining=entry
	entry.street=street
	street.car=Node3D.new()
	street.car_length=Venue.COURIER.x
	street.car_width=Venue.COURIER.y
	for node in [street.stage,street.hud,street.veil,street.activity,street.sound_drive,entry]:
		street.add_child(node)
	for node in [street.car,street.district,street.lens,ground]:street.stage.add_child(node)
	root.add_child(street)
	var cities:=0
	var routes:=0
	var bearings:={}
	var selected:=[]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proposals="):directory=arg.trim_prefix("--proposals=")
		else:selected.append(arg)
	for file in DirAccess.get_files_at(directory):
		if not file.ends_with(".walks"):continue
		venue=file.get_basename()
		if selected and venue not in selected:continue
		var rows=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(file)))
		if not require(rows is Array and not rows.is_empty(),"Missing generated restaurant walks"):break
		var atlas:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(venue+".json")))
		var tour:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(venue+".route")))
		var expected:Array=atlas.walks.filter(func(item):return item.has("access"))
		if not require(expected.size()==rows.size(),"Incomplete restaurant access data"):break
		ground.configure(atlas,tour,street.paint)
		pads=atlas.pads
		cities+=1
		var parks:={}
		var peak:=0.
		for i in rows.size():
			var row:Dictionary=rows[i]
			if not require(row.venue.merged({"access":row.access})==expected[i] and row.room.restaurant.regionId==atlas.region,"Stale restaurant walk"):break
			venue=row.room.restaurant.id
			if not require(not parks.has(row.venue.park),"Public parking assigned twice"):break
			parks[row.venue.park]=true
			var length:=walk(row)
			if not require(length>0. and length<=LIMIT,"Invalid full walk length %.2f m"%length):break
			peak=maxf(peak,length)
			routes+=1
			bearings[row.access.doorNormal[1]]=true
			await process_frame
		if failed:break
		print("%s | %d actual bays to hosts | longest %.2f m"%[file.get_basename(),parks.size(),peak])
		longest=maxf(longest,peak)
	if not failed:
		require(routes>0,"No routes found. Run node tools/three/city-parcels.mjs first.")
		if not selected:require(cities==13 and bearings.size()==2,"Missing city or entrance orientation")
		else:require(cities==selected.size(),"Missing selected city")
	street.free()
	await process_frame
	if not failed:print("PASS %d driveways and bay-to-host walks in %d cities, longest %.2f m"%[routes,cities,longest])
	quit(int(failed))

func walk(row:Dictionary) -> float:
	var v:=Venue.plan(row)
	var level:=ground.height_at(v.door+Venue.point(row.access.doorNormal)*Venue.DOOR_INSET)
	ground.add_pad(v.restaurant_bounds,level)
	ground.add_pad(v.parking_bounds,ground.height_at(v.bay))
	var block:=Street.Block.new()
	street.district.add_child(block)
	block._paint=street.paint
	block.facade(v.restaurant,row.room.restaurant.regionId)
	var frontage=block.shops[v.restaurant.id]
	require(block.solids[0]==frontage.bounds,"Missing dining floor")
	# Only shallow planters are allowed outside the original service room.
	# The public court and entrance strip must never overlap those beds.
	var strip:=Rect2(frontage.bounds.position-Vector2(0.,1.),Vector2(frontage.bounds.size.x,1.))
	for bed:Rect2 in block.solids.slice(1):
		require(strip.encloses(bed) and not bed.intersects(frontage.bounds),"Legacy parking overlaps dining floor")
		require(absf(bed.get_center().x-frontage.entrance.x)-bed.size.x*.5>=1.3,"Planter at door")
	var court:=Street.Block.new()
	block.add_child(court)
	court._paint=street.paint
	# The live doorway solver uses Z for the entrance normal. Transform the
	# entire street walk, car, posts and court into that frame without scaling.
	var local:Transform3D=v.restaurant_frame.affine_inverse()
	court.transform=local*v.parking_frame
	court.facade(v.parking,row.room.restaurant.regionId)
	for i in Venue.Parking.count(v.parking):
		if i==v.slot.bay:continue
		var other:=Venue.Parking.slot(v.parking,i)
		var car:=Node3D.new()
		court.add_child(car)
		street.activity.customers.cars.append({"node":car,"point":Venue.project(court.transform,Vector2(other.x,other.z)),
			"dir":Street.forward(other.yaw+court.rotation.y),"length":street.car_length,"width":street.car_width,"speed":0.})
	for obstacle in court.solids:block.solids.append(Venue.rectangle(court.transform,obstacle))
	for i in 6:
		for j in 6:street.batches[Vector2i(i,j)]=block
	var slot:Dictionary=v.slot
	var bay:=Venue.project(local,v.bay)
	var yaw:float=slot.yaw+court.rotation.y
	street.parking=slot.merged({"x":bay.x,"z":bay.y,"yaw":yaw},true)
	var layout:Dictionary=row.room.layout
	entry.place=v.restaurant
	entry.prepare_room(layout,row.room.restaurant,row.room.lightLevel)
	var room:=entry.staged
	# All walls and the server collision map are loaded. Only the host stand
	# needs visible furniture here, so skip the remaining asynchronous art.
	room._stop_imports()
	for obj in layout.objects:
		if obj.definitionId in ["host-stand","host-stand-pro"]:room._fixture(obj)
	for cell in layout.cells:room.interiors.spaces[Vector2i(cell.x,cell.y)]=cell.roomTag
	entry.reveal()
	var length:=traverse(v,row,local,bay,slot)
	entry.discard()
	street.activity.customers.cars.clear()
	street.batches.clear()
	block.free()
	return length

func driveway(v:Dictionary,row:Dictionary,local:Transform3D) -> bool:
	var direction:=Venue.point(row.access.parkingNormal)
	var route:Array=v.departure
	var end:Vector2=route[-1]
	var road:=Venue.point(row.access.driveway)
	if not require(route[0]==v.bay and end.distance_to(road)<.002 and (road-route[1]).dot(direction)>9. and ground.road_distance(end)<.002,"Driveway misses road"):return false
	var yaw:float=street.parking.yaw
	for i in range(1,route.size()):
		var a:=Venue.project(local,route[i-1])
		var b:=Venue.project(local,route[i])
		if i==1 and not require(Street.forward(yaw).dot(a.direction_to(b))>.999,"Car exits sideways"):return false
		yaw=-Vector2.UP.angle_to(b-a)
		var steps:=ceili(a.distance_to(b)/.05)
		for n in steps+1:
			var next:=a.lerp(b,float(n)/steps)
			if not require(not ground.water_at(Venue.project(v.restaurant_frame,next)),"Driveway crosses water"):return false
			var obstruction:=street.contacts.contact(street,next,yaw,true)
			if not require(not obstruction,"Driveway blocked at %s by %s"%[next,obstruction]):return false
	return true

func traverse(v:Dictionary,row:Dictionary,local:Transform3D,bay:Vector2,slot:Dictionary) -> float:
	if not require(entry.ready_room and entry.host_stands.size()==1,"Missing actual host placement"):return -1.
	if not require(entry.staged.room.transform.basis.get_scale().is_equal_approx(Vector3.ONE),"Restaurant compressed"):return -1.
	if not require(entry.opening.distance_to(Venue.project(local,v.door))<.002,"Door moved"):return -1.
	var stand:Vector2=entry.host_stands[0].origin
	if not require(stand.distance_to(Venue.project(local,v.host))<.002,"Host moved"):return -1.
	if not require(not v.parking_bounds.intersects(v.restaurant_bounds),"Court overlaps room"):return -1.
	for bounds:Rect2 in [v.restaurant_bounds,v.parking_bounds]:
		var pad:Dictionary=pads[row.venue.cell]
		if not require(Rect2(pad.x,pad.z,pad.width,pad.depth).grow(.002).encloses(bounds),"Footprint beyond its reservation "+str(bounds)):return -1.
	var actual:=Venue.project(v.parking_frame.affine_inverse(),v.bay)
	if not require(Venue.Parking.aligned(slot,actual,slot.yaw) and not street.walkable(bay),"Parked car footprint missing"):return -1.
	if not driveway(v,row,local):return -1.
	street.position_2d=street.exit_point()
	if not require(street.position_2d.distance_to(Venue.project(local,v.exit))<.002 and v.path[0]==v.exit,"Wrong driver exit"):return -1.
	if not require(street.walkable(street.position_2d),"Cannot exit car"):return -1.
	if not require(not entry.can_interact(v.restaurant),"Host interaction through street"):return -1.
	if not require(not street.walkable(entry.opening),"Closed leaf failed to block crossing"):return -1.
	var length:=bay.distance_to(street.position_2d)
	var path:Array=v.path
	var previous:=ground.height_at(v.exit)
	for i in range(1,path.size()):
		var end:=Venue.project(local,path[i])
		var start:=street.position_2d
		var distance:=start.distance_to(end)
		var steps:=ceili(distance/.05)
		for n in steps:
			if entry.door_opening():entry.staged.lobby.hold=.15
			entry.staged.lobby.tick(entry.staged,1./60.)
			var next:=start.lerp(end,float(n+1)/steps)
			var at:=Venue.project(v.restaurant_frame,next)
			var height:=ground.height_at(at)
			if not require(not ground.water_at(at) and absf(height-previous)<=.24,"Water or ledge at "+str(at)):return -1.
			length+=Vector2(distance/steps,height-previous).length()
			previous=height
			street.walk_axis(next-street.position_2d)
			if not require(street.position_2d.distance_to(next)<.001,"Blocked from %s to %s at %s"%[start,end,next]):return -1.
	if not require(entry.inside() and not street.walkable(entry.opening+Vector2.RIGHT*.75),"Walk did not cross through the real opening"):return -1.
	street.yaw=-Vector2.UP.angle_to(stand-street.position_2d)+PI
	if not require(not entry.can_interact(v.restaurant),"Host allowed a backwards interaction"):return -1.
	street.yaw-=PI
	if not require(entry.can_interact(v.restaurant) and entry.prompt(v.restaurant).contains("Ask for a table"),"Host not reachable"):return -1.
	entry.place.roleId="server"
	if not require(entry.can_interact(v.restaurant) and entry.prompt(v.restaurant).contains("Clock in"),"Cannot clock in"):return -1.
	if not require(length>=float(row.access.walkM)+Venue.DOOR_INSET+Venue.BAY_INSET-.01,"Shortened public sidewalk"):return -1.
	return length
