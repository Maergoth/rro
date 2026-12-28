extends SceneTree

const Street=preload("res://scripts/commute_street.gd")
const Block=preload("res://scripts/commute_block.gd")
const Preparation=preload("res://scripts/street_preparation.gd")
const ORIGIN:=Vector2(80.,120.)
const CELL:=Vector2i(2,3)
var errors:=0
var street:=Street.new()
var paint:=ShaderMaterial.new()

func check(ok:bool,what:String) -> void:
	if not ok:
		push_error(what)
		errors+=1

func _initialize() -> void:
	run.call_deferred()

func build(pier:int) -> Block:
	var places:=[]
	if pier>=0:
		var site:={"kind":"fishing","id":"pier-"+str(pier),"x":90.,"z":130.,"facing":-1,"pier":float(pier)}
		var chunk:={"x":0,"z":0,"buildings":[{"kind":"scenery","x":110,"z":150}]}
		places=Preparation.partition({"chunks":[chunk]},[site])[CELL]
		check(places==[site],"Suppress stale homes and shops on a dedicated pier")
	var node:=Block.new()
	root.add_child(node)
	street.batches[CELL]=node
	node.build(ORIGIN,places,paint,"us-mid-atlantic","","." if pier==1 else "W")
	return node

func run() -> void:
	# This isolated collision check does not download a live street. Adopt
	# the normal setup nodes here so closing the fixture frees them too.
	for child in [street.activity,street.sound_drive,street.stage,street.lens,street.district,street.hud,street.veil]:
		street.add_child(child)
	street.extent=Vector2(320.,320.)
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	var ordinary:=build(-1)
	var solids:=ordinary.solids.duplicate()
	var basin:=Rect2(ORIGIN+Vector2(12.83,6.71),Vector2(14.34,26.58))
	check(solids[0].is_equal_approx(basin),"The standard canal width and depth are unchanged")
	ordinary.free()
	for pier in 3:
		var node:=build(pier)
		var batches:=0
		var groups:={}
		var signs:=0
		var boxes:=0
		for child in node.get_children():
			if child is MultiMeshInstance3D:
				batches+=1
				groups[child.multimesh.mesh]=true
				if child.multimesh.mesh is BoxMesh:boxes=child.multimesh.instance_count
			if child is Label3D and child.text==["Tide & Timber","Heron Quay","Lantern Basin"][pier]:
				signs+=1
				check(child.visibility_range_end<=58.,"Cull letters beyond the waterfront")
		check(not node.is_processing() and batches==3 and groups.has(Block.Grove.canopy()) and groups.has(Block.Grove.timber) and boxes>0,"Use the shared solid, leaf and bark batches")
		check(signs==(3 if pier==0 else 2),"Branch signs face both streets")
		check(node.solids.has(basin),"Water keeps the same swept boundary")
		# The two eastern trees give way to two rows of three parking
		# spots. Only their signposts add collision to these walkways.
		var expected:=solids.duplicate()
		for end in [-1.,1.]:
			var tree:=ORIGIN+Vector2(31.5,20.+end*8.)
			expected.erase(Rect2(tree-Vector2(.21,.21),Vector2(.42,.42)))
		for z in [7.22,23.42]:
			var sign:=ORIGIN+Vector2(31.2-2.65,z)
			expected.append(Rect2(sign-Vector2(.09,.09),Vector2(.18,.18)))
		if pier==0:
			check(not street.walkable(ORIGIN+Vector2(9.,10.)),"Solid shop")
			check(street.walkable(ORIGIN+Vector2(10.,6.5)),"Counter is reachable")
			check(not street.walkable(ORIGIN+Vector2(10.,7.6)),"Solid counter")
		else:
			check(node.solids.size()==expected.size(),"Pier decor added unexpected collision")
			for obstacle:Rect2 in expected:
				check(node.solids.any(func(r):return r.is_equal_approx(obstacle)),"Pier decor changed the walkway near "+str(obstacle))
		for side:float in [-1.,1.]:
			for i in 108:
				var z:=6.5+i*.25
				check(street.walkable(ORIGIN+Vector2(20.+side*8.,z)),"Clear casting path along the quay")
				check(street.walkable(ORIGIN+Vector2(20.+side*14.2,z)),"Clear pedestrian lane")
			for z:float in [8.5,14.4,16.9,23.1,25.6,31.5]:
				if pier==0 and side<0 and z<22.:continue
				check(street.walkable(ORIGIN+Vector2(20.+side*12.55,z)),"Chest is reachable")
		print("Pier ",pier," boxes ",boxes," signs ",signs)
		node.free()
		var facing:=Block.new()
		facing.facade({"kind":"fishing","x":90,"z":130,"pier":float(pier)},"us-mid-atlantic")
		check(facing.solids[0].is_equal_approx(basin),"The facing restaurant sees the same canal")
		facing.free()
	street.batches.clear()
	street.free()
	print("Waterfront geometry errors ",errors)
	quit(int(errors>0))
