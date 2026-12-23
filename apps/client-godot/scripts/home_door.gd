extends Node3D
## One hinged, two-sided entry leaf. The street and the walkable room use
## the same mesh. Only the nearest permitted home animates.
static var panel:ArrayMesh
var hinge:=MeshInstance3D.new()
var angle:=0.
const WIDTH:=.834
const HEIGHT:=2.16

func _init() -> void:
	name="FrontDoor"
	if not panel:panel=make_panel()
	hinge.mesh=panel
	hinge.position=Vector3(-WIDTH*.5,.018,0.)
	add_child(hinge)

func swing(open:bool,delta:float) -> void:
	var target:=1. if open else 0.
	if angle==target:return
	angle=move_toward(angle,target,delta*(3.9 if open else 2.15))
	hinge.rotation.y=smoothstep(0.,1.,angle)*1.48

static func make_panel() -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube:=BoxMesh.new().get_mesh_arrays()
	var part:=func(x:float,y:float,z:float,w:float,h:float,d:float,hex:String):
		var tone:=Color(hex).srgb_to_linear()
		var extent:=Vector3(w,h,d)
		for idx in cube[Mesh.ARRAY_INDEX]:
			tool.set_normal(cube[Mesh.ARRAY_NORMAL][idx])
			tool.set_color(tone)
			tool.add_vertex(Vector3(x+WIDTH*.5,y,z)+cube[Mesh.ARRAY_VERTEX][idx]*extent)
	part.call(0.,HEIGHT*.5,0.,WIDTH,HEIGHT,.047,"174949")
	for side in [-1.,1.]:
		# Inset satin glass lights over two raised timber panels.
		part.call(0.,1.546,.026*side,.655,.926,.014,"102f38")
		for i in 3:
			part.call(0.,1.267+.28*i,.036*side,.57,.24,.014,"78a7ad")
			part.call(0.,1.363+.28*i,.044*side,.57,.035,.005,"a0c2be")
		for i in [-1.,1.]:
			part.call(i*.157,.58,.029*side,.287,.808,.016,"102f38")
			part.call(i*.157,.58,.039*side,.246,.764,.018,"236664")
			part.call(i*.157,.952,.05*side,.246,.014,.007,"478882")
		part.call(0.,.077,.03*side,.725,.091,.014,"ad7841")
		part.call(.346,1.006,.04*side,.058,.198,.025,"d09a4b")
		part.call(.346,1.036,.069*side,.031,.039,.05,"714323")
		part.call(.289,1.036,.098*side,.156,.031,.026,"f3c778")
		part.call(.346,.965,.054*side,.01,.031,.006,"473127")
	for y in [.23,1.05,1.95]:part.call(-WIDTH*.5,y,-.023,.028,.115,.036,"dda455")
	tool.index()
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=.5
	tool.set_material(material)
	return tool.commit()
