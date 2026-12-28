extends SceneTree
const Props=preload("res://scripts/city_properties.gd")
const Residence=preload("res://scripts/city_residence.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Door=preload("res://scripts/home_door.gd")
var props=Props.new()
var failures:=PackedStringArray()
var peak:=0

class Ground:
	var survey=Props.Frontage.Survey.new()
	var height:=0.
	func height_at(_p:Vector2) -> float:
		return height

func _initialize() -> void:
	check_planting()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("RRO_RESIDENCE")))
	for row:Dictionary in data.checks:
		var reason:=inspect(row.lot,data.plans[row.lot.homePlan],row.expected)
		if reason:failures.append(row.lot.id+" "+reason)
		if failures.size()>=12:break
	if failures:
		for reason in failures:push_error(reason)
		quit(1)
	else:
		print("Regional homes passed ",data.checks.size()," cases, peak ",peak," instances")
		quit()

func check_planting() -> void:
	var ground:=Ground.new()
	var block:=Props.Block.new()
	var lot:={"id":"court","region":"fr-idf","x":48.,"z":54.,"width":24.,"depth":18.,"centerX":60.,"centerZ":63.,"facing":1}
	ground.survey.cover.set_pixel(1,1,Color.WHITE)
	if not ground.survey.hardscape(Vector2(24.,24.)) or ground.survey.hardscape(Vector2(32.,24.)):
		failures.append("paving mask doesn't follow the filtered ground texture")
	ground.survey.cover.fill(Color.WHITE)
	Props.Frontage.plant_vacant(block,lot.region,lot,ground)
	if block.branches or block._boxes or block.solids:failures.append("tree growing through pavement")
	# The same frontage must reject a floating bed and accept a level one.
	for y in [-1.2,0.]:
		ground.height=y
		block._rng.seed=5
		for attempt in 12:
			Props.Frontage.planter(block,ground,lot,60.,INF,72.,1.)
			if block.solids:break
		if y<0. and block.solids:failures.append("floating planter on an unlevel street edge")
	if block.solids.size()!=1 or not block.branches or not block._boxes:
		failures.append("missing planter or collision on a paved frontage")
	elif not Rect2(lot.x,lot.z,lot.width,lot.depth).encloses(block.solids[0]):
		failures.append("raised bed outside deed")
	block.free()
	ground.survey.cover.fill(Color.BLACK)
	block=Props.Block.new()
	block._rng.seed=5
	Props.Frontage.plant_vacant(block,lot.region,lot,ground)
	if not block.branches:failures.append("unpaved garden lost its trees")
	block.free()

func inspect(lot:Dictionary,unit:Dictionary,expected:Dictionary) -> String:
	var floor_id:=1 if lot.model=="studio" else 0
	var place:Dictionary=props.make_place(null,lot,unit,floor_id,false)
	if place.exterior!=expected:return "palette mismatch in vacant home"
	var owner:=unit.merged({"exterior":{"wallColorId":"berry","roof":{"styleId":"flat","colorId":"ocean"}}})
	var occupied:Dictionary=props.make_place(null,lot,owner,floor_id,true)
	if occupied.exterior!=owner.exterior:return "owner paint replaced"
	var block:=Props.Block.new()
	lot=Props.Frontage.local_lot(lot)
	# Use the real frontage entry point. Paved lots skip planting, but
	# must still receive all architectural detail on the same building.
	Props.Frontage.approach(block,null,lot.merged({"paved":true},true),place)
	var result:=check_parts(block,lot,place)
	block._boxes.clear()
	Residence.dress(block,lot.merged({"tower":true},true),place)
	place.snapshot=place.snapshot.merged({"buildSite":true})
	Residence.dress(block,lot,place)
	if block._boxes:result="trim on a player-built or tower property"
	block.free()
	return result

func check_parts(block,lot:Dictionary,place:Dictionary) -> String:
	if block._boxes.size()<8 or block.solids:return "unbuilt or changed collisions"
	peak=maxi(peak,block._boxes.size())
	var front:=Vector3(place.x+block.door_offset(place),Facade.FLOOR,place.z+Facade.FRONT*lot.facing)
	var span:=Facade.plot_size(place)
	var frame:=Facade.to_street(place,span,0,block.door_offset(place),place.exterior)
	var left:=frame*Vector3(0,0,span.y*.5)
	var right:=frame*Vector3(span.x*.5,0,span.y*.5)
	var bounds:=AABB(-Vector3.ONE*.5,Vector3.ONE)
	for row:Array in block._boxes:
		var part:AABB=row[0]*bounds
		if part.size.x<=0. or part.size.y<=0. or part.size.z<=0. or row[1].length()!=8:return "invalid material or extent"
		if part.position.x<minf(left.x,right.x)-.35 or part.end.x>maxf(left.x,right.x)+.35:return "overruns corner"
		if part.end.y>Facade.FLOOR+int(lot.stories)*Facade.STOREY+.31:return "cornice detached from roof"
		if absf(part.get_center().z-front.z)>.85:return "displaced frontage"
		for level in (int(lot.stories) if lot.model=="studio" else 1):
			var door:=AABB(front+Vector3(-Door.FRAME*.5,level*Facade.STOREY,-.9),Vector3(Door.FRAME,Door.HEIGHT,1.8))
			if part.intersects(door):return "trim blocks a threshold "+str(part.get_center()-front)
	return ""
