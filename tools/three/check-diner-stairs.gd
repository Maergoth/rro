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

func run() -> void:
	var layout:=plan()
	var diners:=Diners.new()
	diners.door=Vector2i(1,13)
	diners._arrange(layout)
	landing(diners,layout)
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
