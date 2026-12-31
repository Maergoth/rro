extends RefCounted
## Barware uses one opaque material for a whole bottle, including the paper
## sleeve, poured glass and metal spout. A separate, shared glass material
## lets light and the actual counter show through empty vessels and ice.
const GLASS:=Vector2(.12,0.)
const METAL:=Vector2(.23,.79)
const PAPER:=Vector2(.79,0.)
const RUBBER:=Vector2(.67,0.)
const ENAMEL:=Vector2(.31,.1)
const WOOD:=Vector2(.47,0.)
const Look=preload("res://runtime3d/look_render.gd")
static var _coat:ShaderMaterial
static var _clear:StandardMaterial3D
static var _chip:ArrayMesh
static var _ice:ShaderMaterial

static func coat() -> ShaderMaterial:
	if _coat:return _coat
	_coat=ShaderMaterial.new()
	_coat.resource_name="Barware"
	_coat.shader=preload("res://scripts/barware.gdshader")
	refresh(int(Engine.get_meta("rro_video",{}).get("surfaces",2)))
	return _coat

static func refresh(level:int) -> void:
	if not _coat:return
	_coat.set_shader_parameter("detail",level)
	_coat.set_shader_parameter("steel_page",Look.surface_map("steel") if level>0 else null)
	_coat.set_shader_parameter("oak_page",Look.surface_map("timber") if level>0 else null)
	_coat.set_shader_parameter("chilled_page",Look.surface_map("beads") if level>=2 else null)

static func glass() -> StandardMaterial3D:
	if _clear:return _clear
	_clear=StandardMaterial3D.new()
	_clear.resource_name="Pressed glass"
	_clear.vertex_color_use_as_albedo=true
	_clear.vertex_color_is_srgb=true
	_clear.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_clear.roughness=.1
	_clear.metallic_specular=.63
	return _clear

## Revolve a profile of height and radius in millimetres, plus the tint
## (or optical density for clear material) at each thickness change. Each
## ring shares vertices and normals so the lamp reflection follows the
## curve of the shoulders when the player turns the bottle in their hand.
static func turn(tool:SurfaceTool,origin:Vector3,profile:Array,paint:Color,finish:Vector2,steps:=20,flutes:=0.) -> void:
	var radial:=PackedVector3Array()
	for i in steps:
		var a:=TAU*i/steps
		radial.append(Vector3(sin(a),0.,cos(a)))
	tool.set_uv(finish)
	var vertices:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	for j in profile.size():
		var ring:Vector3=profile[j]
		var slope:Vector3=profile[mini(profile.size()-1,j+1)]-profile[maxi(0,j-1)]
		var shade:=paint
		if paint.a<1.:shade.a=clampf(ring.z,0.,1.)
		else:shade=paint.lightened((ring.z-1.)*.75) if ring.z>1. else paint.darkened(1.-ring.z)
		for i in steps:
			var normal:=Vector3.UP if ring.y==0. and j>0 else Vector3.DOWN if ring.y==0. else (radial[i]*slope.x-Vector3.UP*slope.y).normalized()
			var flute:=flutes if i%2 else 0.
			vertices.append(origin+(radial[i]*ring.y*(1.-flute)+Vector3.UP*ring.x)*.001)
			normals.append(normal)
			colors.append(shade)
	for j in profile.size()-1:
		for i in steps:
			var a:=j*steps+i
			var b:=j*steps+(i+1)%steps
			var indices:=[a,a+steps,b+steps,a,b+steps,b]
			if vertices[a+steps]==vertices[b+steps]:indices=[a,b+steps,b]
			elif vertices[a]==vertices[b]:indices=[a,a+steps,b+steps]
			for index in indices:
				tool.set_color(colors[index])
				tool.set_normal(normals[index])
				tool.add_vertex(vertices[index])

static func ice() -> ShaderMaterial:
	if not _ice:
		_ice=ShaderMaterial.new()
		_ice.resource_name="Cut ice"
		_ice.shader=preload("res://scripts/bar_ice.gdshader")
	return _ice

## A softened octagonal cut. The thick cloudy centre, cool glassy walls
## and clear upper bevel are built once and shared by bin and blender.
static func ice_chip() -> ArrayMesh:
	if _chip:return _chip
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim:=[Vector2(-.69,1),Vector2(.65,1),Vector2(1,.72),Vector2(1,-.64),
		Vector2(.72,-1),Vector2(-.66,-1),Vector2(-1,-.7),Vector2(-1,.62)]
	var ring:=[Vector2(.77,-.97),Vector2(1.,-.66),Vector2(.98,.67),Vector2(.76,.98)]
	var shades:=[Color("3e89bda3"),Color("4eb2e475"),Color("8fdafe4a"),Color("c8f4ff82")]
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	for j in ring.size():
		var layer:Vector2=ring[j]
		for i in rim.size():
			var p:Vector2=rim[i]
			var h:=layer.y+.043*sin(i*2.73)
			points.append(Vector3(p.x*layer.x,h,p.y*layer.x))
			normals.append(Vector3(p.x,h*(2.1 if j==0 or j==3 else .19),p.y).normalized())
			colors.append(shades[j])
	for j in 2:
		points.append(Vector3(.09,1. if j else -1.,-.13))
		normals.append(Vector3.UP if j else Vector3.DOWN)
		colors.append(Color("bfeaffaf") if j else Color("77b5d49d"))
	for i in 8:
		var next:=(i+1)%8
		var ids:=[32,i,next,33,24+next,24+i]
		for j in 3:
			var a:=j*8+i
			var b:=j*8+next
			ids.append_array([a,a+8,b+8,a,b+8,b])
		# Split the bevels from the sides, preserving a soft roll across
		# each facet. Small changes in cut and depth break up the flat top.
		for j in range(0,ids.size(),3):
			var a:Vector3=points[ids[j]]
			var face:Vector3=(points[ids[j+2]]-a).cross(points[ids[j+1]]-a).normalized()
			for index in ids.slice(j,j+3):
				var tone:=colors[index]
				if j>=18 and index>=24:tone=Color("d2f9ff93")
				elif j==3 and index!=33:tone=Color("78caff58")
				tool.set_color(tone)
				tool.set_normal(normals[index].lerp(face,.61).normalized())
				tool.add_vertex(points[index])
	tool.set_material(ice())
	tool.index()
	_chip=tool.commit()
	return _chip
