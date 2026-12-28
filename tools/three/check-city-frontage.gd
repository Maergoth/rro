extends SceneTree
## Use generated ordinary deeds, catalog and terrain from city-parcels.mjs.
const Terrain=preload("res://scripts/city_terrain.gd")
const Frontage=preload("res://scripts/city_frontage.gd")
const Block=preload("res://scripts/commute_block.gd")
var paint:=ShaderMaterial.new()
var errors:=PackedStringArray()
var count:=0
var stacks:=0
var clearings:=0

func _initialize() -> void:
	run.call_deferred()

func check(condition:bool,label:String) -> void:
	if not condition and errors.size()<10:errors.append(label)

func climb(stair:Block.Apartment) -> void:
	# Start on the ground landing. Alternate runs and turns, then
	# reverse, carrying the previous height just like the walking rig.
	var course:=PackedVector2Array([stair.point(0.,.8)])
	for storey in stair.levels-1:
		for s:float in [-1.,1.]:
			for i in 17:
				var f:float=(i if s<0. else 16-i)/16.
				course.append(stair.point(s*.775,stair.LAND+f*stair.RUN))
			if s<0.:course.append(stair.point(.12,stair.TURN+.6))
		course.append(stair.point(0.,.8))
	var height:=0.
	for pass_index in 2:
		for p in course:
			var next:=stair.height_at(p,height)
			check(absf(next-height)<.2,"Broken stair "+stair.site)
			height=next
		var target:=Block.Facade.STOREY*(stair.levels-1) if not pass_index else 0.
		check(is_equal_approx(height,target),"Wrong landing "+stair.site)
		course.reverse()

const District=preload("res://scripts/city_neighborhood.gd")

func visit(city:District,raw:Dictionary) -> void:
	var lot:=raw.duplicate()
	var lateral:bool=lot.get("lateral",false)
	var side:float=lot.facing
	var edge:float=(lot.x if side<0. else lot.x+lot.width) if lateral else (lot.z if side<0. else lot.z+lot.depth)
	var anchor:float=edge-side*lot.setback
	lot.centerX=anchor if lateral else lot.x+lot.width*.5
	lot.centerZ=lot.z+lot.depth*.5 if lateral else anchor
	lot.address=lot.id
	lot.lot=count
	lot.region=city.region
	city.parcels.build(city,lot,false)
	var block:Block=city.active[lot.id]
	var plot:=Terrain.lot_rect(lot)
	var vacant:bool=lot.model=="plot"
	check(vacant==block.properties.is_empty(),"Incorrect occupancy "+lot.id)
	if vacant:clearings+=1
	for local:Rect2 in block.solids:
		var a:=District.flat(block.transform*District.world(local.position))
		var b:=District.flat(block.transform*District.world(local.end))
		var solid:=Rect2(a,b-a).abs()
		check(plot.grow(.005).encloses(solid),"Solid outside lot "+lot.id+" "+str([solid,plot]))
		check(not city.ground.water_at(solid.get_center()),"Wet parcel "+lot.id)
		check(absf(city.ground.height_at(solid.get_center())-block.position.y)<.001,"Floating "+lot.id)
	var stair=block.apartments_by_id.get(lot.id)
	check((stair!=null)==(lot.model=="studio"),"Unexpected stairs "+lot.id)
	if stair:
		stacks+=1
		check(stair.facing==side,"Reversed apartment "+lot.id)
		check(stair.levels==int(lot.stories),"Wrong number of landings "+lot.id)
		climb(stair)
		var approach:Vector2=Terrain.Survey.home_porch(lot)
		for i in 11:
			var p:=approach.lerp(stair.point(0.,.85),i*.1)
			for solid:Rect2 in block.solids:check(not solid.grow(.31).has_point(p),"Blocked gallery "+lot.id)
	if not vacant:
		var walk:=Terrain.Survey.home_walk(lot)
		var porch:=Terrain.Survey.home_porch(lot)
		check(plot.grow(.005).has_point(walk) and plot.has_point(porch),"Walk misses property "+lot.id)
		check(absf(city.ground.height_at(walk)-block.position.y)<.002,"Disconnected sidewalk "+lot.id)
		for i in 10:
			var sample:=walk.lerp(porch,i*.1)
			var q:=District.flat(block.transform.affine_inverse()*District.world(sample))
			for solid:Rect2 in block.solids:check(not solid.grow(.31).has_point(q),"Blocked entrance "+lot.id)
		check(block.properties[lot.id].get_child_count()>0,"Missing baked frontage "+lot.id)
	count+=1
	city.active.erase(lot.id)
	city.buildings.erase(block)
	block.free()

func run() -> void:
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	var dir:=ProjectSettings.globalize_path("res://../../run/city-elevation/proposals/")
	var homes=JSON.parse_string(FileAccess.get_file_as_string(dir+"houses.catalog"))
	var seen:={}
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".route"):continue
		var project:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file.get_basename()+".json"))
		var trip:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(dir+file))
		var terrain:=Terrain.new()
		root.add_child(terrain)
		terrain.configure(project,trip,paint)
		var city:=District.new()
		root.add_child(city)
		city.add_child(city.sun)
		city.ground=terrain
		city.region=project.region
		city.houses=homes
		city.paint=paint
		var local:={}
		for lot in project.ordinary:
			var key:=Vector2i(lot.width,int(lot.facing))
			var kind:=Vector4i(key.x,key.y,int(lot.get("stories",0))+10*int(lot.model=="studio")+20*int(lot.get("lateral",false)),lot.depth)
			if local.get(kind,0)>=2 or lot.id==trip.unit.id:continue
			visit(city,lot)
			local[kind]=local.get(kind,0)+1
			seen[key]=true
		city.free()
		terrain.free()
		await process_frame
	check(seen.size()>=12 and clearings>0 and stacks>0 and stacks<count-clearings,"Missing plot widths, orientations or house types")
	for err in errors:printerr(err)
	if not errors:print("Checked ",count," ordinary lots including ",clearings," vacant groves and ",stacks," walk-ups on all four frontages")
	quit(int(not errors.is_empty()))
