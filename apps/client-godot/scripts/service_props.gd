extends RefCounted
## Small, reusable room meshes. Bake the parts of each serving together once
## so a full service window still costs one instance per actual plate.
var meshes:={}
var parts:={}
var surface: SurfaceTool

func _start() -> void:
	surface=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

func _finish(key: String) -> ArrayMesh:
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=.72
	surface.set_material(material)
	var mesh:=surface.commit()
	surface=null
	meshes[key]=mesh
	return mesh

func _part(shape: String,at: Vector3,radii: Vector3,tint: String,angles:=Vector3.ZERO) -> void:
	if not parts.has(shape):
		var piece: PrimitiveMesh
		if shape=="box":
			var box:=BoxMesh.new()
			box.size=Vector3.ONE*2.
			piece=box
		elif shape=="disk" or shape=="bowl":
			var disk:=CylinderMesh.new()
			disk.radial_segments=20
			disk.rings=0
			disk.top_radius=1.
			disk.bottom_radius=.67 if shape=="bowl" else 1.
			piece=disk
		else:
			var ball:=SphereMesh.new()
			ball.radius=1.
			ball.height=2.
			ball.radial_segments=12
			ball.rings=5
			piece=ball
		parts[shape]=piece.get_mesh_arrays()
	var arrays: Array=parts[shape]
	var basis:=Basis.from_euler(angles)
	var shade:=Color(tint)
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in arrays[Mesh.ARRAY_INDEX]:
		surface.set_color(shade)
		surface.set_normal((basis*(normals[i]/radii)).normalized())
		surface.add_vertex(at+basis*(points[i]*radii))

func serving(row: Dictionary) -> ArrayMesh:
	var dish: String=row.get("extra","tomato" if row.get("tomato",false) else row.get("menuId","house"))
	var side: String=row.get("side","")
	var key:="plate/"+dish+"/"+side
	if meshes.has(key):return meshes[key]
	_start()
	_part("bowl",Vector3(0,.01,0),Vector3(.15,.01,.15),"c5cdd3")
	_part("disk",Vector3(0,.021,0),Vector3(.15,.003,.15),"fff5db")
	_part("disk",Vector3(0,.025,0),Vector3(.132,.002,.132),"2c6b70")
	_part("disk",Vector3(0,.028,0),Vector3(.125,.003,.125),"f1ece2")
	var p:=Vector3(-.035 if side else 0.,.031,0.)
	match dish:
		"garden":_salad(p,1.)
		"cake":
			_part("box",p+Vector3.UP*.046,Vector3(.054,.046,.074),"562c25")
			for y in [.04,.09]:_part("box",p+Vector3.UP*y,Vector3(.057,.007,.076),"c78858" if y<.08 else "301b25")
			_part("ball",p+Vector3.UP*.11,Vector3(.033,.021,.033),"fff3d3")
			_part("ball",p+Vector3.UP*.136,Vector3.ONE*.018,"db243b")
		"sundae":
			_part("bowl",p+Vector3.UP*.034,Vector3(.079,.035,.079),"57acb3")
			for i in 3:
				_part("ball",p+Vector3(.032*cos(i*2.1),.08,.032*sin(i*2.1)),Vector3.ONE*.041,["f390a4","fff9d4","b14070"][i])
			_part("ball",p+Vector3.UP*.133,Vector3.ONE*.021,"aa113f")
		"tomato":
			for i in 2:
				var q:=p+Vector3((i-.5)*.116,.018,0)
				_part("disk",q,Vector3(.056,.018,.056),"d43e20")
				_part("disk",q+Vector3.UP*.019,Vector3(.043,.003,.043),"fc7540")
				for n in 3:_part("box",q+Vector3(0,.022,(n-1)*.022),Vector3(.043,.002,.004),"7a3021")
				_part("ball",q+Vector3(.012,.026,0),Vector3(.02,.006,.012),"7dae32")
		"special","tasting":
			_part("ball",p+Vector3.UP*.03,Vector3(.071,.037,.106),"743425")
			for i in 5:
				_part("box",p+Vector3(0,.064-absf(i-2)*.005,(i-2)*.028),Vector3(.059-absf(i-2)*.009,.003,.005),"3a221f",Vector3(0,.37,0))
			if dish=="tasting":
				for i in 4:_part("ball",p+Vector3(.036,.062,i*.026-.038),Vector3(.027,.009,.008),"d08a2c",Vector3(0,-.46,0))
			else:_part("box",p+Vector3.UP*.073,Vector3(.019,.007,.019),"ffcf54")
		_:
			for layer in [[.013,.014,.071,"c07a39"],[.036,.012,.079,"572a1a"],[.056,.008,.075,"e6402f"]]:
				_part("disk",p+Vector3.UP*layer[0],Vector3(layer[2],layer[1],layer[2]),layer[3])
			_part("box",p+Vector3.UP*.048,Vector3(.067,.004,.067),"ffbb27")
			_part("ball",p+Vector3.UP*.065,Vector3(.082,.014,.082),"87b733")
			_part("ball",p+Vector3.UP*.083,Vector3(.074,.035,.074),"e29439")
			for i in 7:_part("ball",p+Vector3(cos(i*.9)*.038,.114,sin(i*.9)*.038),Vector3(.006,.002,.003),"ffe8ae")
	if side:
		p=Vector3(.075,.034,0)
		if "salad" in side.to_lower():_salad(p,.49)
		elif "potato" in side.to_lower():
			for i in 4:_part("box",p+Vector3(.03*(i%2),.022,.04*(i-2)),Vector3(.018,.019,.018),"d6933e",Vector3(.1,i,.24))
		else:
			for i in 7:
				var shade: String=(["85ad28","df7122"] if "veg" in side.to_lower() else ["ffd361","eda32c"])[i%2]
				_part("box",p+Vector3(.018*((i%3)-1),.011+.017*floorf(i/3.),.012*(i-3)),Vector3(.008,.008,.052),shade,Vector3(.12,.4*sin(i),.05))
	return _finish(key)

func _salad(p: Vector3,factor: float) -> void:
	for i in 9:
		var at:=p+Vector3(.057*cos(i*2.1),.024+.012*floorf(i/3.),.052*sin(i*2.1))*factor
		_part("ball",at,Vector3(.062,.024,.04)*factor,["428351","90c44d","bfd84a"][i%3],Vector3(.24,i*.63,i*.31))
	for i in 3:_part("ball",p+Vector3(.04*cos(i*2.1),.073,.04*sin(i*2.1))*factor,Vector3.ONE*.02*factor,"d9442b")

func shelf(width: float,base_height: float) -> ArrayMesh:
	var key:="rack/%f/%f"%[width,base_height]
	if meshes.has(key):return meshes[key]
	_start()
	_part("box",Vector3(0,-.016,0),Vector3(width,.016,.183),"89969e")
	for side in [-1,1]:
		_part("box",Vector3(0,-.013,.184*side),Vector3(width,.013,.005),"764931")
		_part("box",Vector3(0,-.005,.19*side),Vector3(width,.004,.003),"ffc96e")
	for sign_x in [-1,1]:
		for sign_z in [-1,1]:
			_part("box",Vector3((width-.02)*sign_x,-base_height*.5,.15*sign_z),Vector3(.014,base_height*.5,.014),"475462")
	return _finish(key)

func dirt(station: String) -> ArrayMesh:
	var key:="crumbs" if station.begins_with("chairs:") else station
	if meshes.has(key):return meshes[key]
	_start()
	if key=="floor":
		for i in 3:
			var shoe:=Vector3(.086 if i%2 else -.086,.007,.27*(i-1))
			_part("ball",shoe,Vector3(.06,.003,.089),"774a32",Vector3(0,.19,0))
			_part("ball",shoe+Vector3(.014,0,.113),Vector3(.049,.003,.037),"774a32")
	elif key=="drinks":
		for i in 14:
			var angle:=TAU*i/14.
			_part("ball",Vector3(.057*cos(angle),0,.057*sin(angle)),Vector3(.009,.006,.019),"af5621",Vector3(0,-angle,0))
	elif key in ["prep","crumbs"]:
		for i in 12:
			var size:=.011+.006*(i%3)
			var shade: String=(["985127","e38e39","7b3113"] if key=="crumbs" else ["da431c","538524","ce4724"])[i%3]
			var p:=Vector3(.116*cos(2.4*i),.008,.057*sin(3.9*i))
			_part("box",p,Vector3(size,.009,.014),shade,Vector3(.08,i,.25))
	else:
		var shade: String={"grill":"542e15","pass":"bf4125","sink":"72876f"}.get(key,"845435")
		for i in 7:
			var size:=.019+.013*(i%3)
			var p:=Vector3(.075*cos(i*2.4),.002,.04*sin(i*4.1))
			_part("ball",p,Vector3(size,.006,size*.63),shade)
			if i%3==2:_part("ball",p+Vector3(.012,.006,.005),Vector3(.013,.002,.004),"ffe6a0")
	return _finish(key)

func spill(juice: bool) -> ArrayMesh:
	var key:="juice" if juice else "water"
	if meshes.has(key):return meshes[key]
	_start()
	# An irregular meniscus with scattered droplets, a tipped takeout cup and
	# glints on the liquid. Keep the footprint clear of floating labels.
	var edge:="963a20" if juice else "15587a"
	var fill:="eb8032" if juice else "249bbd"
	for layer in 2:
		var center:=Vector3(0,.002+.003*layer,0)
		var last:=Vector3.ZERO
		for i in 49:
			var a:=TAU*i/48.
			var radius:=(.43+.062*sin(3*a)+.051*sin(7*a+.29)-.022*layer)
			var point:=center+Vector3(cos(a),0,.76*sin(a))*radius
			if i:
				for v in [center,last,point]:
					surface.set_color(Color(fill if layer else edge))
					surface.set_normal(Vector3.UP)
					surface.add_vertex(v)
			last=point
	for i in 7:
		var p:=Vector3(.536*cos(i*2.45),.004,.415*sin(i*2.45))
		var r:=.027+.013*(i%3)
		_part("ball",p,Vector3(r,.004,r*.8),edge)
		_part("ball",p+Vector3.UP*.003,Vector3(r*.78,.004,r*.59),fill)
	for i in 4:
		var at:=Vector3([-.24,-.16,.12,.26][i],.009,[-.07,.18,-.19,.085][i])
		_part("ball",at,Vector3(.057 if i%2 else .03,.002,.01),"fff6d3",Vector3(0,.38,0))
	var turn:=Vector3(0,0,PI*.5)
	_part("bowl",Vector3(.23,.054,.1),Vector3(.058,.102,.058),"faf3e1",turn)
	_part("bowl",Vector3(.22,.054,.1),Vector3(.059,.044,.059),"d64b38",turn)
	_part("disk",Vector3(.126,.054,.1),Vector3(.062,.007,.062),"fff9e5",turn)
	_part("disk",Vector3(.117,.054,.1),Vector3(.05,.003,.05),edge,turn)
	_part("disk",Vector3(.035,.026,.1),Vector3(.006,.1,.006),"fee09a",turn+Vector3(0,0,.18))
	return _finish(key)
