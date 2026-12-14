extends MeshInstance3D
## One serving, with a base at y=0 for both a server tray and a table.
static var styles:Dictionary={}
var drink:=""

func fill_with(id:String) -> void:
	if drink==id and mesh:return
	drink=id
	if not styles.has(id):styles[id]=_glass(id)
	mesh=styles[id]

static func _piece(st:SurfaceTool,shape:PrimitiveMesh,position:Vector3,color:Color,basis:=Basis.IDENTITY) -> void:
	var a:=shape.get_mesh_arrays()
	for i in a[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal(basis*a[Mesh.ARRAY_NORMAL][i])
		st.add_vertex(position+basis*a[Mesh.ARRAY_VERTEX][i])

static func _band(st:SurfaceTool,y:float,h:float,lo:float,hi:float,color:Color) -> void:
	var shape:=CylinderMesh.new()
	shape.height=h
	shape.bottom_radius=lo
	shape.top_radius=hi
	shape.radial_segments=18
	shape.rings=0
	_piece(st,shape,Vector3(0,y+h*.5,0),color)

static func _glass(id:String) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pale:=Color("c4eeef")
	var cream:=Color("fff1cc")
	var shade:=Color("639ba9")
	if id in ["coffee","espresso","latte","mocha","hot-cocoa","black-tea","mint-tea"]:
		var loop:=TorusMesh.new()
		loop.inner_radius=.014
		loop.outer_radius=.024
		loop.rings=16
		loop.ring_segments=8
		_piece(st,loop,Vector3(.043,.047,0),cream,Basis(Vector3.RIGHT,PI*.5))
		_band(st,0,.008,.033,.034,shade)
		_band(st,.008,.077,.035,.045,cream)
		_band(st,.085,.001,.039,.039,Color("bf8e58") if id in ["latte","mocha"] else Color("602f1f"))
	else:
		var liquid:=Color({"soda":"8b4933","rum-cola":"6b3528","berry":"d43a53","lime":"9dc64e",
			"orange":"ff992c","sunset":"f15f34","vanilla-shake":"ffe3a7","chocolate-shake":"8a5137",
			"berry-shake":"f78291","banana-shake":"ffdb72","peach-bellini":"ffaf68"}.get(id,"87ced9"))
		_band(st,0,.008,.032,.034,shade)
		_band(st,.008,.007,.034,.034,pale)
		_band(st,.015,.11,.033,.042,liquid)
		_band(st,.125,.006,.042,.043,pale)
		_band(st,.131,.001,.039,.039,liquid.lightened(.13))
		for i in 3:
			var cube:=BoxMesh.new()
			cube.size=Vector3(.019,.012,.019)
			var angle:=TAU*i/3.
			_piece(st,cube,Vector3(cos(angle)*.018,.132,sin(angle)*.018),pale,Basis(Vector3.UP,angle))
		var glint:=BoxMesh.new()
		glint.size=Vector3(.004,.08,.003)
		_piece(st,glint,Vector3(0,.078,.039),pale,Basis(Vector3.RIGHT,.082))
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	material.roughness=.29
	st.set_material(material)
	return st.commit()
