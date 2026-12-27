extends RefCounted
## Immutable street trim and tree profiles. Lower levels reuse the same
## vertices, pigments and finish tags. Only the small relief drops away.
const Radiance=preload("res://scripts/street_radiance.gd")
var vertices:=PackedVector3Array()
var normals:=PackedVector3Array()
var colors:=PackedColorArray()
var faces:=PackedInt32Array()
var distant:=PackedInt32Array()

func point(p:Vector3,n:Vector3,tint:Color) -> int:
	var i:=vertices.size()
	vertices.append(p)
	normals.append(n)
	colors.append(tint)
	return i

func triangle(i:int,j:int,k:int,detail:=false) -> void:
	faces.append(i)
	faces.append(j)
	faces.append(k)
	if not detail:
		distant.append(i)
		distant.append(j)
		distant.append(k)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,normal:Vector3,color:Color,detail:=false) -> void:
	var start:=point(a,normal,color)
	point(b,normal,color)
	point(c,normal,color)
	point(d,normal,color)
	if (c-a).cross(b-a).dot(normal)>0.:
		triangle(start,start+1,start+2,detail)
		triangle(start,start+2,start+3,detail)
	else:
		triangle(start,start+2,start+1,detail)
		triangle(start,start+3,start+2,detail)

func finish(error:float) -> ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=faces
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{error:distant})
	return mesh

static func draw(parent:Node3D,paint:ShaderMaterial,title:String,mesh:Mesh,rows:Array) -> void:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=mesh
	batch.use_colors=true
	batch.instance_count=rows.size()
	for i in rows.size():
		batch.set_instance_transform(i,rows[i][0])
		batch.set_instance_color(i,rows[i][1])
	var display:=MultiMeshInstance3D.new()
	display.name=title
	display.multimesh=batch
	display.material_override=paint
	# The surrounding wall, fascia and tree crowns are already in the
	# ambient field. Only the actual sun needs these smaller silhouettes.
	if paint.get_shader_parameter("district_sun"):display.layers|=Radiance.LAYER
	else:display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(display)
	rows.clear()
