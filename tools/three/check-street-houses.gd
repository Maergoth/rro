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

func bench(plots:Array,label:String,near_relay:=false) -> void:
	var times:=[]
	for i in 33:
		var start:=Time.get_ticks_usec()
		var block:=Block.new()
		block.relay_near=near_relay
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
		var near_relay:=Block.new()
		near_relay.relay_near=true
		near_relay.build(ORIGIN,plots,paint,DISTRICT)
		ordinary.build(ORIGIN,plots,paint,DISTRICT)
		check(ordinary.solids==near_relay.solids,"House and bay collision unchanged")
		check(ordinary.cores==near_relay.cores,"House occlusion still inside same walls")
		for label in ["Sashes","RoofPans"]:
			var detail:=near_relay.get_node(label) as MultiMeshInstance3D
			var other:=ordinary.get_node(label) as MultiMeshInstance3D
			if not detail or not other:
				check(false,"Missing "+label)
				continue
			var batch:=detail.multimesh
			check(batch.mesh!=other.multimesh.mesh,"Relay profiles stay local")
			var side_lights:=8 if label=="Sashes" and floors<3 else 0
			check(batch.instance_count==other.multimesh.instance_count+side_lights,label+" anchors and side lights")
			check(batch.mesh.get_surface_count()==1,"Single "+label+" batch")
			var colors:PackedColorArray=batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var tag:=234 if label=="Sashes" else 237
			check(Array(colors).any(func(c:Color):return roundi(c.a*255.)==tag),"Surface keeps "+label+" finish")
			check(batch.use_colors,"Preserve per-instance finishes")
		# Headless rendering has no instance buffers to read back. Verify
		# both occupancy states at their input to the multimesh instead.
		var before:=Block.new()
		before.residences.relay_near=true
		for place in plots:before.facade(place,DISTRICT)
		var sashes:=before.residences.openings
		check(sashes.any(func(row):return row[1].a<.999),"Unlit windows at dusk")
		check(sashes.any(func(row):return row[1].a==1.),"Lit windows at dusk")
		before.free()
		near_relay.free()
		ordinary.free()

func check_playable_frontage() -> void:
	# A deeded property uses its normal door, floor and window geometry
	# even when the neighboring scenery upgrades to the Relay style.
	for lot in lots(2,false):
		lot.kind="home"
		lot.mine=true
		var ordinary:=Block.new()
		var near_relay:=Block.new()
		near_relay.relay_near=true
		near_relay.residences.relay_near=true
		ordinary.facade(lot,DISTRICT)
		near_relay.facade(lot,DISTRICT)
		check(near_relay.residences.openings.is_empty(),"No scenery sash over a player's windows")
		check(near_relay.residences.roofs.is_empty(),"No extra roof on owned house")
		check(near_relay._boxes==ordinary._boxes,"Original playable frontage and door")
		check(near_relay.solids==ordinary.solids,"Original open bay")
		ordinary.free()
		near_relay.free()

func _initialize() -> void:
	Engine.set_meta("rro_video",{"surfaces":0})
	paint.shader=preload("res://scripts/commute_surface.gdshader")
	paint.set_shader_parameter("district_sun",true)
	bench(lots(2,false),"Suburb")
	bench(lots(5,true),"City")
	bench([],"Grove")
	bench(lots(2,false),"Relay houses",true)
	bench(lots(5,true),"Relay apartments",true)
	check_profiles()
	check_playable_frontage()
	print("House profile checks ",errors)
	quit(int(not errors.is_empty()))
