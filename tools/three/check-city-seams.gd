extends SceneTree
## Standalone, headless regression of the lawn in fr-provence-suburban-house.
const Terrain=preload("res://scripts/city_terrain.gd")
const KEY:=Vector2i(50,23)
const LOW:=Rect2(8058.71,3793.89,22.,24.)
const HIGH:=Rect2(8081.76,3798.5,18.,21.)
var failures:=PackedStringArray()

func check(condition:bool,message:String) -> void:
	if not condition and not failures.has(message):failures.append(message)

func lawn(reverse:bool,remote:bool) -> Terrain:
	var ground:=Terrain.new()
	ground.elevation.resize(Terrain.STRIDE*(Terrain.CELLS.y+1))
	var i:=KEY.x+KEY.y*Terrain.STRIDE
	ground.elevation[i]=4347
	ground.elevation[i+1]=4643
	ground.elevation[i+Terrain.STRIDE]=4107
	ground.elevation[i+Terrain.STRIDE+1]=4269
	# fr-provence/home/4544/0 and /34850/0, separated by 1.05 m.
	if reverse:ground.add_pad(HIGH,42.45)
	ground.add_pad(LOW,42.15)
	if not reverse:ground.add_pad(HIGH,42.45)
	# /17528/0 and /7931/1 create the next X cut on either side of the
	# gap, respectively 2.01 m past HIGH and just 16 cm before LOW ends.
	ground.add_pad(Rect2(8083.77,3674.74,16.,12.5),45.22)
	if remote:ground.add_pad(Rect2(8080.55,3716.35,12.5,16.),44.55)
	return ground

func edge_normals(ground:Terrain) -> Array[Vector3]:
	var patch:=Terrain.Patch.new()
	patch.generate(ground.cuts(KEY),ground.pads,ground.elevation)
	var points:PackedVector3Array=patch.arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=patch.arrays[Mesh.ARRAY_NORMAL]
	var result:Array[Vector3]=[]
	for i in points.size():
		var p:=points[i]
		if p.z!=3800. or (p.x!=LOW.end.x and p.x!=HIGH.position.x):continue
		check(absf(p.y-ground.height_at(Vector2(p.x,p.z)))<.0001,"Mesh and walk height diverged")
		result.append(normals[i])
	return result

func _initialize() -> void:
	var front:=lawn(false,true)
	var back:=lawn(true,true)
	var sparse:=lawn(false,false)
	var a:=Vector2(LOW.end.x,3800.)
	var b:=Vector2(HIGH.position.x,3800.)
	var edge_error:=absf(front.sample_at(a+Vector2(.001,0.))-42.15)
	check(edge_error<.001,"Height jumps next to lower pad")
	check(absf(back.sample_at(b-Vector2(.001,0.))-42.45)<.001,"Height jumps next to upper pad")
	check(absf(front.height_at(a)-42.15)<.0001 and absf(front.height_at(b)-42.45)<.0001,"Deeds moved")
	# An isolated pad should still blend halfway to natural terrain at 4 m.
	var p0:=Vector2(LOW.position.x-4.,a.y)
	var natural:=Terrain.Patch.sample_at(p0,{},front.elevation)
	check(absf(front.sample_at(p0)-.5*(42.15+natural))<.00001,"Single-pad shoulder changed")
	var previous:=42.15
	for i in 101:
		var p:=a.lerp(b,.01*i)
		var h:=front.sample_at(p)
		check(h>=previous-.00001 and h<=42.45001,"Non-monotonic grade")
		check(absf(h-back.sample_at(p))<.00001,"Pad order changed the grade")
		previous=h
	var dense_normals:=edge_normals(front)
	var sparse_normals:=edge_normals(sparse)
	check(dense_normals.size()==2 and sparse_normals.size()==2,"Missing edges")
	if dense_normals.size()==2 and sparse_normals.size()==2:
		var change:=rad_to_deg(dense_normals[0].angle_to(sparse_normals[0]))
		var crease:=rad_to_deg(dense_normals[0].angle_to(dense_normals[1]))
		print("Provence lawn: lower edge jump %.3f cm, normal change %.3f deg, across slope %.3f deg"%[100.*edge_error,change,crease])
		check(change<.05,"Remote deed changed the lawn normal")
		check(crease<.05,"Unequal lighting across straight slope")
		check(dense_normals[0].x<-.05,"Lost slope lighting")
	# A new deed further up the tile can add a vertex inside this gap.
	# The walking surface should still follow the same slope in either order.
	var middle:=a.lerp(b,.5)
	for g:Terrain in [front,back]:
		g.add_pad(Rect2(middle.x,3750.,14.,12.),43.6)
		check(absf(g.height_at(middle)-42.3)<.002,"Extra terrain cut bent the slope")
	for g:Terrain in [front,back,sparse]:g.free()
	for f in failures:printerr(f)
	quit(0 if failures.is_empty() else 1)
