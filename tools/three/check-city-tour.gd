extends SceneTree
const Tour=preload("res://scripts/city_tour.gd")
const District=preload("res://scripts/city_neighborhood.gd")
const Terrain=preload("res://scripts/city_terrain.gd")
const Venue=preload("res://scripts/city_venue.gd")
var failures:=PackedStringArray()
var city:District
var camera:Camera3D

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,label:String) -> void:
	if not ok and failures.size()<12:failures.append(label)

func leg(tour:Tour,start:Vector2,goal:Vector2) -> Vector2:
	var count:=ceili(start.distance_to(goal)/.05)
	var p:=start
	for i in range(1,count+1):
		var next:=start.lerp(goal,float(i)/count)
		city.tick(p,.02,camera)
		var before:=city.gallery
		var q:=city.walk(p,next-p)
		if q.distance_to(next)>.002:
			check(false,"Blocked between "+str(tour.local(p))+" and "+str(tour.local(goal)))
			break
		check(absf(city.gallery-before)<.025,"Sudden step across the threshold")
		p=q
	return p

func flight(tour:Tour,p:Vector2,down:bool) -> Vector2:
	var shaft:=tour.rooms[0].stairs
	var aim:=0. if tour.side>0. else PI
	city.turn_delta=0.
	for i in 6:
		p=city.walk(p,Vector2.UP*.05*tour.side)
		aim+=city.turn_delta
		city.turn_delta=0.
		if shaft.walking():break
	check(shaft.walking(),"Stair did not engage")
	for i in 90:
		if not shaft.walking():break
		var prev:=city.gallery
		var dir:=Vector2.UP.rotated(-aim)
		if i==30:
			var paused:=city.walk(p,Vector2.ZERO)
			check(p==paused and is_equal_approx(city.gallery,prev),"Stopping moved the visitor")
			var retreat:=city.walk(p,-dir*.05)
			check((city.gallery-prev)*(1. if down else -1.)>0.,"Cannot back down stairs")
			p=retreat
			aim+=city.turn_delta
			city.turn_delta=0.
			dir=Vector2.UP.rotated(-aim)
		var q:=city.walk(p,Vector2(dir.x*.05,0.))
		q=city.walk(q,Vector2(0.,dir.y*.05))
		aim+=city.turn_delta
		city.turn_delta=0.
		check(p.distance_to(q)<.1 and absf(city.gallery-prev)<.1,"Step discontinuity")
		p=q
	check(not shaft.walking() and is_equal_approx(city.gallery,tour.base+(0. if down else Tour.HEIGHT)),"Wrong landing")
	return p

func visit(place:Dictionary,index:int) -> void:
	var block:Tour.Block=city.apartment if index<0 else city.planted[place.id]
	var tour:Tour=city.tours[place.id]
	var side:=tour.side
	var view:=tour.rooms[0]
	var art=block.properties[place.id]
	check(not art.get_node("GroundProxy").visible and not art.get_node("FrontDoor").visible,"Duplicate street walls or door")
	check(art.get_node("Shell").visible,"Roof missing")
	var leaf:=view.front_leaf
	check(leaf.visible and leaf.global_position.distance_to(Vector3(tour.door.x,tour.base,tour.door.y))<.01,"Hinge detached from entry")
	for room in tour.rooms:
		check(room.viewport_3d.world_3d==city.get_world_3d(),"Different world")
		check(room.room.is_visible_in_tree() and room.furnishings.is_visible_in_tree(),"Room hidden from the street")
		check(room.viewport_3d.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Second view running")
		check(room.placements.size()==room.draft.plan.objects.size() and room.placements,"Missing furniture")
		check(room.canopy.visible and not is_instance_valid(room._landing),"Missing ceiling or doubled landing")
		check(room.overhead.size()>0 and not room.sunlight.visible,"Missing lights or duplicate sun")
	var p:=tour.door+Vector2(0.,side*.32)
	var inward:=Vector2.UP*side
	city.gallery=tour.base-Tour.Facade.FLOOR
	check(city.walk(p,inward*.06)==p,"Walked through closed door")
	if index<0:
		var stair=block.apartments_by_id[place.id]
		check(stair.origin.distance_to(tour.door)<.002 and absf(tour.base-block.position.y-Tour.HEIGHT-Tour.Facade.FLOOR)<.001,"Mismatched apartment landing")
		city.gallery=block.position.y
		check(city.walk(p,inward*.06)==p,"Entrance from wrong floor")
		city.gallery=tour.base-Tour.Facade.FLOOR
	for i in 18:city.tick(p,.02,camera)
	check(is_equal_approx(leaf.angle,1.),"Door did not open")
	var inner:=tour.door+inward*.75
	p=leg(tour,p,inner)
	if index>=0:
		p=leg(tour,p,tour.point(Vector2(19.5,26.5)))
		p=leg(tour,p,tour.point(Vector2(19.5,25.5)))
		p=flight(tour,p,false)
		p=flight(tour,p,true)
		p=leg(tour,p,tour.point(Vector2(20.5,26.5)))
		p=leg(tour,p,inner)
	else:
		var desk:=view.draft.footprint(view.draft.plan.objects[5])
		var chair:=tour.point(Vector2(desk.end.x+.5,desk.get_center().y))
		check(city.walk(chair,-Vector2(.16*side,0.))==chair,"Walked through desk")
	p=leg(tour,p,tour.door-inward*.84)
	check(absf(city.gallery-block.position.y-(0. if index>=0 else Tour.HEIGHT))<.01,"Did not hand back to street")
	for i in 30:city.tick(p-inward*2.,.02,camera)
	check(leaf.angle==0.,"Door failed to close")

func run() -> void:
	var path:=ProjectSettings.globalize_path("res://../../run/city-elevation/proposals/")
	var houses:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path+"houses.catalog"))
	var checked:={}
	# Surveyed approaches can move with the geography. Continue through
	# the actual addresses until both facings of every plan are covered.
	for file in DirAccess.get_files_at(path):
		if checked.size()==8:break
		if not file.ends_with(".route"):continue
		var id:=file.get_basename()
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path+id+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path+id+".route"))
		city=District.new()
		root.add_child(city)
		camera=Camera3D.new()
		city.add_child(camera)
		city.configure(project,trip,houses,Terrain.new(),Venue.plan(trip))
		city.stream(city.stairs.origin)
		visit(trip.unit,-1)
		checked[Vector2i(-1,trip.unit.facing)]=true
		for lot in project.lots:
			if lot.use!="manor":continue
			var center:=Terrain.lot_rect(lot).get_center()
			var key:=Vector2i(lot.variant,signf(lot.entrance[1]-center.y))
			if checked.has(key):continue
			city.stream(center)
			visit(lot,lot.variant)
			checked[key]=true
		city.free()
		await process_frame
	check(checked.size()==8,"Missing address or orientation")
	for why in failures:printerr(why)
	if failures.is_empty():print("Both orientations of the furnished city studio and three manors, thresholds and reversible stair flights passed")
	quit(int(not failures.is_empty()))
