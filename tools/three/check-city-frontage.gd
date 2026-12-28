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

func visit(ground:Terrain,region:String,lot:Dictionary,studio:Dictionary) -> void:
	var block:=Block.new()
	root.add_child(block)
	block._rng.seed=hash([region,lot.id])
	block._paint=paint
	block.position.y=lot.padCm*.01
	Frontage.build(block,region,lot,studio,ground)
	var plot:=Terrain.lot_rect(lot)
	var side:float=lot.facing
	var edge:float=lot.z if side<0. else lot.z+lot.depth
	var vacant:bool=lot.model=="plot"
	if vacant:
		check(block.residences.roofs.is_empty() and block.residences.openings.is_empty(),"House on vacant lot "+lot.id)
		clearings+=1
	else:
		check(block.residences.roofs.size()==1 and block.residences.openings.size()>=8,"House missing "+lot.id)
	check(not block.branches.is_empty() and not block._foliage.is_empty(),"Unplanted "+lot.id)
	for solid:Rect2 in block.solids:
		check(plot.grow(-2.).encloses(solid),"Solid past setback "+lot.id)
		check(not ground.water_at(solid.get_center()),"Wet parcel "+lot.id)
		check(absf(ground.height_at(solid.get_center())-block.position.y)<.001,"Floating "+lot.id)
	var approach:=Vector2(plot.get_center().x,edge)
	var stair=block.apartments_by_id.get(lot.id)
	check((stair!=null)==(lot.model=="studio"),"Unexpected stairs "+lot.id)
	if stair:
		stacks+=1
		check(stair.facing==side,"Reversed apartment "+lot.id)
		climb(stair)
		approach=stair.point(-signf(stair.origin.x-plot.get_center().x)*side*2.44,.81)
		for i in 11:
			var p:=approach.lerp(stair.point(0.,.81),i*.1)
			for solid:Rect2 in block.solids:check(not solid.grow(.31).has_point(p),"Blocked gallery "+lot.id)
	var joins:=false
	for group in [block._boxes,block._foliage,block.branches]:
		for row in group:
			var t:Transform3D=row[0]
			var box:=t*AABB(-Vector3.ONE*.5,Vector3.ONE)
			var span:=Rect2(Vector2(box.position.x,box.position.z),Vector2(box.size.x,box.size.z))
			check(plot.grow(.004).encloses(span),"Mesh past lot "+lot.id+" "+str(span))
			if box.end.y<.35 and absf(span.get_center().y-edge)<1.501 and is_equal_approx(span.size.y,3.):
				var end:=t*Vector3(0.,.5,side*.5)
				var foot:=Vector2(end.x,end.z)
				check(absf(end.z-edge)<.002 and absf(ground.height_at(foot)-block.position.y-end.y+.028)<.002,"Disconnected sidewalk "+lot.id)
				if absf(end.x-approach.x)<.7:joins=true
	check(vacant or joins,"No front path "+lot.id)
	if count<8:
		block._bake(block)
		check(block.has_node("Branches") and (vacant or block.has_node("Sashes") and block.has_node("RoofPans")),"Missing baked frontage "+lot.id)
	count+=1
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
		var local:={}
		for lot in project.ordinary:
			var key:=Vector2i(lot.width,int(lot.facing))
			var kind:=Vector3i(key.x,key.y,int(lot.model=="plot"))
			if local.get(kind,0)>=2 or lot.id==trip.unit.id:continue
			visit(terrain,project.region,lot,homes.studio)
			local[kind]=local.get(kind,0)+1
			seen[key]=true
			if local.size()==16 and not local.values().has(1):break
		terrain.free()
		await process_frame
	check(seen.size()==8 and clearings>0 and stacks>0 and stacks<count-clearings,"Missing plot widths, orientations or house types")
	for err in errors:printerr(err)
	if not errors:print("Checked ",count," ordinary lots including ",clearings," vacant groves and ",stacks," walk-ups across four densities")
	quit(int(not errors.is_empty()))
