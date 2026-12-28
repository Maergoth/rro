extends SceneTree
## Exercise real server-style unowned dwellings, all four street approaches,
## and the same foliage batch used in the Relay sign bed.
const Block=preload("res://scripts/commute_block.gd")
const DISTRICT:="us-gulf-coast"
const ORIGIN:=Vector2(160,160)
var paint:=ShaderMaterial.new()
var errors:=PackedStringArray()

func check(pass_test:bool,message:String) -> void:
	if not pass_test:
		errors.append(message)
		push_error(message)

func lots(levels:int,lit:bool) -> Array:
	var places:=[]
	for j in 4:
		var lot:={"kind":"scenery","dwelling":true,"id":"lot-"+str(j),"name":"","stories":levels,
			"style":[1,2,3,5][j],"lit":lit,"facing":-1 if j<2 else 1,
			"x":170+20*(j%2),"z":170+20*(j>>1),"hasGarage":levels<3}
		if levels>=3:lot.apartmentStories=levels
		places.append(lot)
	return places

func bench(plots:Array,label:String) -> void:
	var times:=[]
	for i in 33:
		var start:=Time.get_ticks_usec()
		var block:=Block.new()
		block.build(ORIGIN,plots,paint,DISTRICT)
		if i>=3:times.append(Time.get_ticks_usec()-start)
		if i==32:
			times.sort()
			var batches:=0
			var instances:=0
			var verts:=0
			var triangles:=0
			for child in block.get_children():
				if not child is MultiMeshInstance3D:continue
				var batch:MultiMesh=child.multimesh
				var mesh:Mesh=batch.mesh
				var data:=mesh.surface_get_arrays(0)
				var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var indices=data[Mesh.ARRAY_INDEX]
				var count:=batch.instance_count
				verts+=points.size()*count
				triangles+=floori(float(indices.size() if indices else points.size())/3.)*count
				batches+=mesh.get_surface_count()
				instances+=count
			print(label," median ",times[15]," us p95 ",times[28]," us ",batches," batches ",instances," instances ",verts," vertices ",triangles," near triangles")
		block.free()

func check_profiles() -> void:
	# Simultaneous adjacent blocks must not leak mesh overrides to each
	# other. The exterior collider and street address stay unchanged.
	for floors in [1,2,5]:
		var plots:=lots(floors,false)
		var ordinary:=Block.new()
		var neighbor:=Block.new()
		neighbor.build(ORIGIN,plots,paint,"jp-east")
		ordinary.build(ORIGIN,plots,paint,DISTRICT)
		check(ordinary.solids==neighbor.solids,"House and bay collision unchanged")
		check(ordinary.cores==neighbor.cores,"House occlusion still inside same walls")
		for label in ["Sashes","RoofPans"]:
			var detail:=neighbor.get_node(label) as MultiMeshInstance3D
			var other:=ordinary.get_node(label) as MultiMeshInstance3D
			if not detail or not other:
				check(false,"Missing "+label)
				continue
			var batch:=detail.multimesh
			check(batch.mesh==other.multimesh.mesh,"Same profiles in both districts")
			check(batch.instance_count==other.multimesh.instance_count,label+" anchors and side lights")
			check(batch.mesh.get_surface_count()==1,"Single "+label+" batch")
			var colors:PackedColorArray=batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var tag:=234 if label=="Sashes" else 237
			check(Array(colors).any(func(c:Color):return roundi(c.a*255.)==tag),"Surface keeps "+label+" finish")
			check(batch.use_colors,"Preserve per-instance finishes")
		# Headless rendering has no instance buffers to read back. Verify
		# both occupancy states at their input to the multimesh instead.
		var before:=Block.new()
		for place in plots:before.facade(place,DISTRICT)
		var sashes:=before.residences.openings
		check(sashes.any(func(row):return row[1].a<.999),"Unlit windows at dusk")
		check(sashes.any(func(row):return row[1].a==1.),"Lit windows at dusk")
		before.free()
		neighbor.free()
		ordinary.free()

func check_playable_frontage() -> void:
	# A deeded property uses its normal door, floor and window geometry
	# even when the neighboring scenery upgrades to the Relay style.
	for lot in lots(2,false):
		lot.kind="home"
		lot.mine=true
		var block:=Block.new()
		block.facade(lot,DISTRICT)
		check(block.residences.openings.is_empty(),"No scenery sash over a player's windows")
		check(block.residences.roofs.is_empty(),"No extra roof on owned house")
		check(not block._boxes.is_empty() and not block.solids.is_empty(),"Playable frontage retains collision")
		block.free()

func _initialize() -> void:
	var lot:=Block.new()
	lot._rng.seed=8172
	Block.Grove.green_space(lot,ORIGIN,DISTRICT)
	check(lot.solids.size()==2 and lot._foliage.size()>=8,"Missing grove")
	for row in lot._foliage:
		var span:Vector3=row[0].basis.get_scale().abs()
		check(span.y>.14 or maxf(span.x,span.z)<.55,"Flat leaf geometry under tree")
	lot.free()
	Engine.set_meta("rro_video",{"surfaces":0})
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	paint.set_shader_parameter("district_sun",true)
	bench(lots(2,false),"Suburb")
	bench(lots(5,true),"City")
	bench([],"Grove")
	check_profiles()
	check_playable_frontage()
	print("House profile checks ",errors)
	quit(int(not errors.is_empty()))
