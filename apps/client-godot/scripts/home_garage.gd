extends Node3D
## One garage assembly for the editor, the street and the walkable room.
## Keep a four metre opening even on lots with compressed tiles.
static var rails:ArrayMesh
static var panel:ArrayMesh
var leaf:=MeshInstance3D.new()

func _init(bay:Dictionary,raised:bool) -> void:
	name="GarageDoor"
	if not rails:rails=assembly(false)
	if not panel:panel=assembly(true)
	var surround:=MeshInstance3D.new()
	surround.mesh=rails
	add_child(surround)
	leaf.mesh=panel
	add_child(leaf)
	var span:=float(bay.get("width",8))
	position=Vector3(bay.x+span*.5,0.,bay.y)*.5
	scale=Vector3(span/8.,1.,float(bay.get("depth",14))/14.)
	lift(raised)

func lift(raised:bool) -> void:
	leaf.rotation.x=PI*.5 if raised else 0.
	leaf.position=Vector3(0.,2.34,-1.12) if raised else Vector3(0.,1.12,0.)

static func assembly(moving:bool) -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube:=BoxMesh.new().get_mesh_arrays()
	var block:=func(cx:float,cy:float,cz:float,w:float,h:float,d:float,color:String):
		tool.set_color(Color(color).srgb_to_linear())
		for i in cube[Mesh.ARRAY_INDEX]:
			tool.set_normal(cube[Mesh.ARRAY_NORMAL][i])
			tool.add_vertex(Vector3(cx,cy,cz)+Vector3(w,h,d)*cube[Mesh.ARRAY_VERTEX][i])
	var cladding:="587279"
	if moving:
		for j in 5:
			var y:float=(j-2)*.448
			block.call(0.,y,0.,3.77,.443,.052,cladding)
			for i in 4:
				var x:float=(i-1.5)*.932
				block.call(x,y,.031,.892,.391,.024,"bfd0c8")
				block.call(x,y,.045,.819,.32,.016,"254451" if j==4 else "8da7a3")
				block.call(x,y+.119,.057,.782,.032,.012,"6e9ca6" if j==4 else "728d8a")
			block.call(0.,y-.213,0.,3.78,.022,.068,"29424a")
		block.call(0.,-.886,.073,.31,.042,.035,"192e37")
	else:
		for side in [-1.,1.]:
			block.call(1.949*side,1.19,0.,.102,2.38,.203,"2c4148")
			block.call(1.947*side,1.19,.104,.082,2.38,.029,"d2ded5")
			block.call(1.91*side,2.31,-1.19,.056,.061,2.48,"657982")
			block.call(1.944*side,.22,.025,.129,.44,.218,"596f75")
		block.call(0.,2.395,0.,4.,.284,.205,"334a51")
		block.call(0.,2.385,.106,4.01,.194,.034,"b8cec9")
		block.call(0.,2.5,.13,4.04,.041,.183,"dfebe0")
		block.call(0.,.012,0.,3.86,.024,.202,"506168")
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.47
	mat.metallic=.22
	tool.set_material(mat)
	return tool.commit()
