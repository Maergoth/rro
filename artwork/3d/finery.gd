extends RefCounted
## Small rigid pieces. Work in millimetres, combine the details by metal or
## enamel once, then share the meshes between every actor and preview.
static var cache: Dictionary={}
var groups: Dictionary={}

static func piece(id: String) -> ArrayMesh:
	if cache.has(id):return cache[id]
	var maker:=new()
	match id:
		"opal_cuff":maker.cuff()
		"pocket_watch":maker.watch()
		"hoop":maker.hoop()
		"garnets":maker.garnets()
		_:assert(false,"Missing jewelry mesh "+id)
	var mesh:=ArrayMesh.new()
	for color in maker.groups:
		var builder: SurfaceTool=maker.groups[color]
		builder.commit(mesh)
		var metal:=StandardMaterial3D.new()
		metal.albedo_color=Color(color)
		mesh.surface_set_material(mesh.get_surface_count()-1,metal)
	cache[id]=mesh
	return mesh

func add(mesh: PrimitiveMesh,shade: String,at: Vector3,axes:=Basis.IDENTITY) -> void:
	if not groups.has(shade):
		var group:=SurfaceTool.new()
		group.begin(Mesh.PRIMITIVE_TRIANGLES)
		groups[shade]=group
	groups[shade].append_from(mesh,0,Transform3D(axes,at))

func ring(at: Vector3,radius: float,wire: float,shade: String,axes:=Basis.IDENTITY) -> void:
	var shape:=TorusMesh.new()
	shape.rings=32 if radius>10. else 12
	shape.ring_segments=6
	shape.inner_radius=radius-wire
	shape.outer_radius=radius+wire
	add(shape,shade,at,axes)

func disc(at: Vector3,radius: float,height: float,shade: String,axes: Basis,caps:=true) -> void:
	var shape:=CylinderMesh.new()
	shape.top_radius=radius
	shape.bottom_radius=radius
	shape.height=height
	shape.cap_top=caps
	shape.cap_bottom=caps
	shape.radial_segments=32 if radius>10. else 12
	shape.rings=1
	add(shape,shade,at,axes)

func stone(at: Vector3,radii: Vector3,shade: String) -> void:
	var shape:=SphereMesh.new()
	shape.radial_segments=16 if radii.x>5. else 8
	shape.rings=8 if radii.x>5. else 4
	add(shape,shade,at,Basis.from_scale(2.*radii))

func hoop() -> void:
	var face:=Basis(Vector3.UP,-.84)*Basis(Vector3.RIGHT,PI*.5)
	ring(Vector3.ZERO,10.,2.3,"edaa41",face)
	ring(Vector3.ZERO,11.7,.7,"ffe59c",face)
	stone(Vector3(0,10,0),Vector3.ONE*3.,"d99032")

func garnets() -> void:
	# Centre the red drops inside the gold settings on the existing head rig.
	for side in [-1.,1.]:
		var p:=Vector3(side*83.52,0,0)
		stone(p,Vector3(5.6,7.4,5.6),"edaa41")
		stone(p+Vector3(side*.4,0,2.),Vector3(5.1,6.8,5.1),"841732")
		stone(p+Vector3(side*1.6,0,4.5),Vector3(3.9,5.1,3.3),"dc3551")
		stone(p+Vector3(side*2.,2.7,7.1),Vector3(.95,1.46,.95),"fff4cb")

func cuff() -> void:
	var silver:="dce0f4"
	var pewter:="72748c"
	disc(Vector3.ZERO,38.,27.,pewter,Basis.IDENTITY,false)
	for sign_x in [-1.,1.]:
		ring(Vector3(0,12.5*sign_x,0),38.,2.,silver)
		ring(Vector3(0,8.8*sign_x,0),38.,1.,silver)
		for i in 3:
			var a:float=sign_x*(.56+i*.29)
			var p:=Vector3(sin(a),0,cos(a))*38.
			stone(p,Vector3(4.,5.8,4.),silver)
			stone(p*1.06,Vector3(2.6,3.6,2.6),pewter)
	stone(Vector3(0,0,37),Vector3(17.,20.,6.),"36364f")
	stone(Vector3(0,0,40),Vector3(15.,18.,6.),silver)
	for i in 20:
		var a:=i*TAU/20.
		stone(Vector3(14.6*cos(a),17.4*sin(a),42),Vector3.ONE*1.6,silver)
	stone(Vector3(0,0,42),Vector3(12.2,15.4,6.),"384c9b")
	stone(Vector3(0,1,43.5),Vector3(10.6,13.2,6.),"27b6bb")
	stone(Vector3(-3,5,48.5),Vector3(3.5,4.1,1.4),"ebffeb")
	stone(Vector3(3,-7,47.5),Vector3(3.,1.8,1.),"9ceaca")

func watch() -> void:
	var brass:="ae662c"
	var gold:="f8c875"
	var ink:="203656"
	var face:=Basis(Vector3.RIGHT,PI*.5)
	disc(Vector3.ZERO,24.,8.,brass,face)
	ring(Vector3(0,0,4),22.2,2.2,gold,face)
	disc(Vector3(0,0,4),20.,2.,"fff0c5",face)
	ring(Vector3(0,-10,5.2),5.,.6,brass,face)
	disc(Vector3(0,25,0),4.,5.,gold,Basis.IDENTITY)
	ring(Vector3(0,32,0),6.5,1.5,brass,face)
	for i in 12:
		var tick:=BoxMesh.new()
		tick.size=Vector3(1.5,4.5 if i%3==0 else 3.,1.)
		var axis:=Basis(Vector3.BACK,i*TAU/12.)
		add(tick,ink,axis.y*17.+Vector3(0,0,5.4),axis)
	for angle in [-.91,1.05]:
		var hand:=BoxMesh.new()
		hand.size=Vector3(1.9,16. if angle<0 else 12.,1.1)
		var axis:=Basis(Vector3.BACK,angle)
		add(hand,ink,axis.y*(hand.size.y*.5-1.)+Vector3(0,0,6.2),axis)
	disc(Vector3(0,0,6.8),2.8,2.,brass,face)
	# Links climb to a belt clip over the lip of the notebook pocket.
	for i in 10:
		var t:=i/9.
		var direction:=Basis(Vector3.UP,.91*(i%2))
		ring(Vector3(-4.-t*33.,37.+t*t*22.,-t*15.),3.2,1.,gold,direction*face)
	var clip:=BoxMesh.new()
	clip.size=Vector3(8.,16.,5.)
	add(clip,brass,Vector3(-38.,62.,-17.))
