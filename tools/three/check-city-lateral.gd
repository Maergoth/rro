extends SceneTree
## Exercise the actual district, facade and furniture solvers. Only the
## level terrain is synthetic, so both sides use identical lot dimensions.
const District=preload("res://scripts/city_neighborhood.gd")
const Survey=preload("res://scripts/city_survey.gd")
const Tour=District.Tour

class Pad:
	var h:=5.73
	func water_at(_point:Vector2) -> bool:return false
	func height_at(_point:Vector2) -> float:return h
	func register_block(_block) -> void:pass

var city:District
var label:String
var errors:=PackedStringArray()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,reason:String) -> void:
	if not ok and errors.size()<24:errors.append(label+" "+reason)

func leg(start:Vector2,goal:Vector2) -> Vector2:
	var p:=start
	var n:=ceili(start.distance_to(goal)/.05)
	for i in range(1,n+1):
		city.tick(p,.02,null)
		var next:=start.lerp(goal,float(i)/n)
		var before:=city.gallery
		var q:=city.walk(p,next-p)
		if q.distance_to(next)>.002:
			check(false,"Blocked at "+str(p)+" walking to "+str(goal))
			return p
		check(absf(before-city.gallery)<.025,"Vertical jump on foot")
		p=q
	return p

func climb(tour:Tour,p:Vector2,inward:Vector2,down:bool) -> Vector2:
	var shaft:=tour.rooms[0].stairs
	var direction:=inward
	var started:=false
	for i in 100:
		var h:=city.gallery
		var q:=p
		if i==30:
			check(city.walk(p,Vector2.ZERO)==p and is_equal_approx(city.gallery,h),"Stairs move while idle")
			q=city.walk(p,-direction*.05)
			check((city.gallery-h)*(1. if down else -1.)>0.,"Stair reversal failed")
		else:
			q=city.walk(p,Vector2(direction.x*.05,0.))
			q=city.walk(q,Vector2(0.,direction.y*.05))
		direction=direction.rotated(-city.turn_delta)
		city.turn_delta=0.
		check(absf(city.gallery-h)<.1 and p.distance_to(q)<.1,"Discontinuous stair motion")
		p=q
		if shaft.walking():started=true
		elif started:break
		elif i>6:break
	check(started and not shaft.walking() and absf(city.gallery-tour.base-(0. if down else Tour.HEIGHT))<.01,"Wrong stair landing")
	return p

func stairs_and_back(tour:Tour,inner:Vector2,inward:Vector2) -> Vector2:
	var p:=inner
	var steps:=Vector2(tour.rooms[0].draft.steps.get_center())
	p=leg(p,tour.point(steps+Vector2(.5,2.5)))
	p=leg(p,tour.point(steps+Vector2(.5,1.5)))
	p=climb(tour,p,inward,false)
	p=climb(tour,p,inward,true)
	p=leg(p,tour.point(steps+Vector2(.5,2.5)))
	p=leg(p,inner)
	return p

func journey(row:Dictionary,houses:Dictionary,custom:bool) -> void:
	var lot:Dictionary=row.site
	label=str([lot.id,lot.lateral,lot.facing,custom])
	city=District.new()
	root.add_child(city)
	city.region=lot.region
	city.houses=houses
	city.ground=Pad.new()
	city.ground.h=lot.padCm*.01
	city.add_child(city.sun)
	city.daylight_setup()
	city.parcels.parcels[int(lot.lot)]=lot
	if custom:city.parcels.tenants[int(lot.lot)]={0:row.custom}
	city.parcels.build(city,lot,true)
	var tour:Tour=city.tours[lot.id]
	var inward:=Vector2.LEFT*float(lot.facing) if lot.lateral else Vector2.UP*float(lot.facing)
	check(tour.lateral==lot.lateral,"Wrong building basis")
	for sample in (row.customPoints if custom else row.stockPoints):
		var cell:=Vector2(sample.bed.x,sample.bed.y)
		var world:=Vector2(sample.pose.x,sample.pose.z)
		check(tour.point(cell).distance_to(world)<.001 and tour.local(world).distance_to(cell)<.002,"Server and room disagree on wake point")
		check(absf(tour.base+Tour.HEIGHT*sample.bed.floor-sample.pose.y)<.001,"Wrong storey")
	if custom:
		var plot:=Rect2(lot.x,lot.z,lot.width,lot.depth)
		var grid:=(plot.size*2).floor()*.5
		check(tour.bounds.get_center().distance_to(plot.get_center())<.001 and tour.bounds.size.distance_to(grid)<.001,"Rotated build zone leaves the lot")
		var size:=Vector2(tour.room_span)
		for dir:Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var edge:=size*.5*(Vector2.ONE+dir)
			# Narrow terraces can sit a single tile off one side.
			# Test the crossing in the open yard, away from the wall.
			if dir.x!=0.:edge.y=3.
			var start:=tour.point(edge+dir*1.5)
			var finish:=tour.point(edge-dir*1.5)
			city.gallery=lot.padCm*.01
			leg(start,finish)
			leg(finish,start)
		var cell:=Vector2(row.custom.dx+9.5,row.custom.dy+16.)
		var gate:=tour.point(cell)
		check(gate.distance_to(Survey.home_threshold(lot,Survey.home_walk(lot)))<.35,"Expanded door missed the paved path")
		var start:=gate-inward*1.
		var inner:=gate+inward*.75
		city.gallery=tour.base
		check(tour.contains(inner,tour.base) and not tour.contains(start,tour.base),"Wrong floor patch")
		var wall:=tour.point(cell+Vector2(2.,.67))
		check(city.walk(wall,inward*.15)==wall,"Expanded exterior wall did not block entry")
		var p:=leg(start,inner)
		if p.distance_to(inner)<.002:
			p=stairs_and_back(tour,inner,inward)
			leg(p,start)
	else:
		var entry:=Survey.home_walk(lot)
		city.parcels.sign_at(city,lot,entry)
		var board:Node3D=city.parcels.boards[lot.id]
		check(board.global_position.distance_to(District.world(District.point(lot.sign),lot.padCm*.01))<.002,"For-sale board misses purchase point")
		check(absf(board.global_basis.z.dot(District.world(inward)))>.99,"For-sale board faces the wrong street")
		var threshold:=Survey.home_threshold(lot,entry)
		check(tour.door.distance_to(threshold)<.002,"Paved path misses front door")
		var leaf:=tour.rooms[0].front_leaf
		check(leaf.global_position.distance_to(District.world(tour.door,tour.base))<.002,"Hinge not on sill")
		var outside:=tour.door-inward*.32
		city.gallery=lot.padCm*.01
		check(city.walk(outside,inward*.06)==outside,"Closed door did not block entry")
		var inner:=tour.door+inward*.75
		var p:=leg(entry,inner)
		check(leaf.angle>.8,"Door did not open from sidewalk")
		if p.distance_to(inner)<.002:
			p=stairs_and_back(tour,inner,inward)
			leg(p,entry)
			check(leaf.angle<.01 and absf(city.gallery-lot.padCm*.01)<.002,"Door failed to close or lost street height")
	city.free()

func run() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_LATERAL")))
	for row in data.cases:
		for custom in [false,true]:
			journey(row,data.houses,custom)
			await process_frame
	for reason in errors:printerr(reason)
	if not errors:print("Lateral walk passed, 4 street orientations, short setbacks, doors, reversible stairs and whole-deed foundations")
	quit(int(not errors.is_empty()))
