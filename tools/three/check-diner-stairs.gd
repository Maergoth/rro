extends SceneTree
## Guests, escorts and colleagues share the same ramps in either direction.
const Diners=preload("res://scripts/live_diners.gd")
const Colleagues=preload("res://scripts/live_coworkers.gd")
const Room=preload("res://scripts/iso_room.gd")
const HostFloor=preload("res://scripts/host_floor.gd")
const Escort=preload("res://scripts/host_escort.gd")
const W:=18
const H:=14
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		push_error(what)
		failed=true

func plan() -> Dictionary:
	var mask:=[]
	mask.resize(W*H)
	mask.fill(0)
	var cells:=[]
	var walls:=[]
	for y in H:
		for x in W:
			cells.append({"x":x,"y":y,"surfaceId":"pecan-parquet","roomTag":"dining","walkable":1})
	var site:={"upper":[],"stairs":[]}
	var map:={"width":W,"height":H,"cells":mask,"boxes":[],"upper":[],"stairs":site.stairs}
	var objects:=[]
	for i in 4:
		if i:
			site.upper.append({"cells":cells,"walls":walls,"objects":[]})
			site.stairs.append({"x":3 if i%2 else 8,"y":2,"level":i-1})
			map.upper.append({"cells":mask,"boxes":[[11.8,5.8,15.2,8.2]]})
		objects.append({"id":"desk"+str(i),"definitionId":"table-two","rotation":0,"x":12,"y":6,"width":3,"height":2,"level":i})
	return {"width":W,"height":H,"objects":objects,"cells":cells,"walls":walls,"site":site,
		"lot":{"width":W,"height":H,"obstacles":[]},"collision":map,"entrance":{"x":1.5,"y":13.5,"edge":"south"}}

func verify(path:Array,ascent:float) -> void:
	var climb:=0.
	for i in range(1,path.size()):
		var delta:Vector3=path[i]-path[i-1]
		if delta.y:
			check(delta.y==-delta.z and delta.x==0. and absf(delta.y)==.5,"Shortcut between decks "+str(delta))
		climb+=delta.y
	check(climb==ascent,"Wrong ascent "+str(climb))

# The server sends crew at half-tile centres. Clients may also redirect a guest
# a fraction of a step before either landing when the host turns a corner.
func landing(diners:Diners,layout:Dictionary) -> void:
	var crew:=Colleagues.new()
	for sign_y:float in [1.,-1.]:
		var bottom:bool=sign_y>0.
		var edge:=Vector3(2.25,0.,4.5) if bottom else Vector3(2.25,3.,1.5)
		var aisle:=edge+Vector3.BACK*.25*sign_y
		var step:=edge+Vector3(0,.25,-.25)*sign_y
		for pair in [[step,aisle],[aisle,step]]:
			var actor:={"actor":{"position":pair[0]},"goal":pair[0],"path":[]}
			crew._route({"diners":diners},actor,pair[1],1000)
			check(actor.path==[edge,pair[1]],"Crew skipped or doubled back at landing "+str(actor.path))
		for follow in [-1,0]:
			var guest:={"actor":{"position":edge.lerp(step,.5)}}
			diners._walk_to(guest,layout,aisle+Vector3.RIGHT*1.5,follow,"turn")
			check(guest.path.size()>0 and guest.path[0]==edge,"Host turn skipped guest landing "+str(guest.path))

func passing(diners:Diners) -> void:
	var workers:=Colleagues.new()
	var room:={"diners":diners,"coworkers":workers}
	var center:=Vector3(2.25,1.5,3.)
	var passing_by:={"actor":Node3D.new(),"path":[center+Vector3(0.,.5,-.5)]}
	var loaded:={"actor":Node3D.new(),"path":[center+Vector3(0.,-.5,.5)]}
	workers.crew={"host":passing_by,"server":loaded}
	for side:float in [-1.,1.]:
		loaded.actor.position=diners.on_flight(center+Vector3.RIGHT*(.5*side))
		passing_by.actor.position=center
		workers._pass_on_flight(room,passing_by)
		for member in workers.crew.values():
			check(absf(member.actor.position.x-center.x)<=.281,"Shoulder outside stair rail")
		check(loaded.actor.position.distance_to(passing_by.actor.position)>.55,"Tray and busser intersect on passing")
		var edge:=Vector3(center.x,3.,1.44)
		passing_by.actor.position=edge
		loaded.actor.position=Vector3(center.x+side*diners.OUTER_LANE,2.89,1.61)
		workers._pass_on_flight(room,passing_by)
		check(absf(passing_by.actor.position.x-loaded.actor.position.x)>.55,"Passing lane closed before the landing")
		loaded.actor.position=diners.on_flight(center+Vector3.RIGHT*(.5*side))
	var foot:Vector3=loaded.actor.position+Vector3(0.,.51,-.51)
	var next:=foot+Vector3(0.,-.1,.1)
	var guest:={"actor":Node3D.new(),"identity":"guest"}
	check(diners._yield_step(room,guest,foot,next),"Diner caught the staff member ahead")
	workers.crew.clear()
	diners.guests={"party/0":loaded}
	check(diners._yield_step(room,guest,foot,next),"Diner caught the person ahead")
	# Three paths met at a right angle on the bottom approach. Waiting
	# for a neighbour moving toward the same landing stalled the group.
	var corner:=Vector3(2.75,0.,5.25)
	loaded.actor.position=corner+Vector3.RIGHT*.19
	loaded.path=[corner+Vector3.FORWARD*.5]
	check(not diners._yield_step(room,guest,corner,corner+Vector3.FORWARD*.15),"Perpendicular merge stalled the leading diner")
	loaded.actor.position=corner
	guest.identity="party/1"
	check(diners._yield_step(room,guest,corner,corner+Vector3.FORWARD*.15),"Two overlapping walkers moved together")
	guest.identity="party/-1"
	check(not diners._yield_step(room,guest,corner,corner+Vector3.FORWARD*.15),"Neither overlapping walker could move")
	diners.guests.clear()
	check(not diners._yield_step(room,guest,foot,next),"Empty flight is blocked")
	# The queue continues into the adjoining flat aisle. Reserve a
	# whole square on a perpendicular turn and leave parallel rows free.
	var merge:=Vector3(3.25,3.,1.25)
	check(diners.merge_stops.has(merge) and not diners.stair_stops.has(merge),"Unprotected turn after the landing")
	var leader:=merge+Vector3.BACK*.4
	var follower:=merge+Vector3.RIGHT*.6
	check(is_inf(diners.aisle_clearance(leader,merge,follower,Vector3.LEFT,false)),"Leader blocked at merge")
	check(is_equal_approx(diners.aisle_clearance(follower,merge,leader,Vector3.FORWARD,true),.1),"Crossing cuts into a reserved cell")
	check(is_inf(diners.aisle_clearance(follower,merge,merge+Vector3.BACK*.5,Vector3.LEFT,false)),"Adjacent aisle blocked")
	follower=merge+Vector3.RIGHT*.4
	check(diners.aisle_clearance(follower,merge,leader,Vector3.FORWARD,false)==0.,"No tie breaker on a simultaneous approach")
	check(is_inf(diners.aisle_clearance(follower,merge,leader,Vector3.FORWARD,true)),"Both walkers waiting for priority")
	# A coworker walks against the server clock and may catch the last
	# departing guest before both reach the bottom of the flight.
	var lane:=center+Vector3.RIGHT*diners.OUTER_LANE
	diners.guests={"departing":guest}
	for direction:float in [-1.,1.]:
		var stride:=Vector3(0.,-.5,.5)*direction
		guest.actor.position=lane+stride
		guest.path=[lane+2.*stride]
		loaded.actor.position=lane
		loaded.path=[lane+stride]
		check(workers._stair_delta(room,loaded,.1)==0.,"Faster coworker walked through the departing diner")
		guest.actor.position=lane+1.25*stride
		loaded.walk_speed=3.
		loaded.path=[lane+.03*stride,lane+stride]
		check(is_equal_approx(workers._stair_delta(room,loaded,.1),.025),"A sub-step in the queue let a faster coworker catch the diner")
		guest.actor.position.x-=2.*diners.OUTER_LANE
		check(workers._stair_delta(room,loaded,.1)==.1,"Diner in a separate lane blocked crew")
	diners.guests.clear()
	for walker in [passing_by,loaded,guest]:walker.actor.free()

func sole_clearance(diners:Diners,actor,rotation:float) -> void:
	var original:Transform3D=actor.transform
	var room:Node3D=actor.get_parent()
	var anchor:=room.transform
	room.rotate_y(rotation)
	room.position+=Vector3(83.,1.75,-54.)
	var below:=0.
	var above:=0.
	var count:=0
	const TREAD:=preload("res://scripts/commercial_structure.gd").STEP
	for yaw:float in [0.,PI]:
		actor.rotation.y=yaw
		for i in 384:
			var height:=i*TREAD/24.
			actor.position=Vector3(2.25,height,4.5-height)
			actor.pose(1,i*.27)
			diners.plant_feet(actor)
			var contact:=INF
			for joint in ["Foot_L","Foot_R"]:
				var bone:Transform3D=actor.rig.get_bone_global_pose(actor.bind[joint][0])
				var basis:Basis=bone.basis*actor.rests[joint].basis.inverse()
				for edge:float in [-.099,.181]:
					var p:Vector3=room.to_local(actor.to_global(bone.origin+basis*Vector3(0.,-.103,edge)))
					var floor_y:=clampf(ceilf((4.5-p.z+.0205)/TREAD)*TREAD,0.,3.)
					below=maxf(below,floor_y-p.y)
					contact=minf(contact,absf(p.y-floor_y))
					count+=1
			above=maxf(above,contact)
	print("Lot yaw ",rad_to_deg(rotation)," toe/heel samples ",count," penetration ",below," max contact gap ",above)
	check(below<.005 and above<.045,"Shoe misses a step")
	actor.transform=original
	room.transform=anchor

func run() -> void:
	var layout:=plan()
	var diners:=Diners.new()
	diners.door=Vector2i(1,13)
	diners._arrange(layout)
	landing(diners,layout)
	passing(diners)
	var door:=diners._center(diners.door)
	var target:=door+Vector3.UP*9.
	var route:=diners.aisle_path(door,target)
	verify(route,9.)
	verify(diners.aisle_path(target,door),-9.)
	verify(diners._path(target),9.)
	var midway:=Vector3(4.75,4.5,3.)
	verify(diners.aisle_path(midway,target),4.5)
	var guest:={"actor":{"position":midway},"sit":0.}
	diners._walk_to(guest,layout,door,-1,"a")
	verify([midway]+guest.path,-4.5)
	guest.actor.position=door
	diners._walk_to(guest,layout,target,0,"a")
	verify([door]+guest.path,9.)
	guest.merge({"aim":Transform3D(Basis.IDENTITY,target),"pull":Vector3.ZERO,"history":route},true)
	guest.path=[]
	guest.sit=1.
	layout.restroom={"x":0,"y":0}
	diners._restroom(guest,layout,{"startedAt":5,"washAt":9000,"returnAt":10000},100)
	verify(guest.path,-9.)
	guest.history.append_array(guest.path)
	diners._restroom(guest,layout,null,10001)
	verify(guest.path,9.)
	layout.erase("restroom")
	var broken:=plan()
	broken.site.stairs.pop_back()
	diners._flood(broken,diners.door)
	check(not diners.aisles.has_point(diners._id(Vector2i(1,13+H*3))),"Missing stair left a reachable disconnected deck")

	# Identical XY on all decks must be separately clickable in host and POS plans.
	var chart:=HostFloor.new()
	root.add_child(chart)
	chart.size=Vector2(660,520)
	var floor_tables:=[]
	for i in 4:floor_tables.append({"tableObjectId":"desk"+str(i),"seats":2,"label":"T"+str(i+1)})
	chart.setup(null,{"layout":layout,"hostStand":{"floorTables":floor_tables}},true)
	chart.floors.get_child(3).pressed.emit()
	await process_frame
	await process_frame
	check(chart.level==3 and chart._hitboxes.keys()==["desk3"],"Stacked host tables overlap")
	chart.select("desk1")
	check(chart.level==1,"Selecting a booking did not switch to its floor")
	chart.free()

	# Exercise a real guest actor walking in from the street, seating and leaving.
	var view:=Room.new()
	root.add_child(view)
	view.size=Vector2(1280,720)
	var party:={"id":"a","kind":"npc","size":1,"tableObjectId":"desk3","drinksServed":true,"platesOnTable":1}
	var data:={"layout":layout,"parties":[party]}
	view.update_snapshot(data)
	var g:Dictionary=view.diners.guests["a/0"]
	for yaw:float in [0.,deg_to_rad(37.),-PI*.5]:sole_clearance(view.diners,g.actor,yaw)
	var flights:={}
	for i in 1050:
		view.diners.animate(view,.08)
		flights[floori(g.actor.position.y)]=true
		if g.sit==1.:break
	check(g.sit==1. and g.actor.position.y>=9. and flights.has(1) and flights.has(4) and flights.has(7),"Guest skipped a flight on entry")
	check(g.plate.position.y>9. and g.cup.position.y>9.,"Service props stayed downstairs")
	var body=g.actor
	data.layout=layout.duplicate(true)
	data.layout.site.stairs[0].x=0
	data.layout.collision.stairs=data.layout.site.stairs
	view.update_snapshot(data)
	check(view.diners.guests["a/0"].actor==body and g.sit==1.,"Moving a stair replaced a seated guest")
	check(g.history.any(func(p):return p.y==1.5 and p.x<1.5),"Guest retained a route over the old stair")
	data.parties=[]
	view.update_snapshot(data)
	flights.clear()
	for i in 1050:
		if not view.diners.guests.has("a/0"):break
		flights[floori(g.actor.position.y)]=true
		view.diners.animate(view,.08)
	check(not view.diners.guests.has("a/0") and flights.has(1) and flights.has(4) and flights.has(7),"Guest skipped a flight on exit")
	view.free()
	if not failed:print("Four floors passed. Arrival, escort, mid-flight redirection, seat, props, restroom, exit and floor selection.")
	quit(int(failed))
