extends "res://scripts/service_props.gd"
## Sculpt each figure once, in the same coordinate units as the arena.
## Bake by material so a complete articulated suit uses just a few surfaces.
const Rules=preload("res://scripts/salt_crypt.gd")
const Relief=preload("res://runtime3d/surface_relief.gd")
const M:=.04
const BRASS:="e4ae59"
const IRON:="445261"
const INK:="182337"
const IVORY:="efdeb3"
const MINT:="83fff3"
const COATS:=["109b8f","d85420","4765d4"]
const SPIRITS:=[MINT,"ffcb55","91eaff"]
enum {ROCK,STEEL,CLOTH,SHELL,EMBER,TIMBER}
var relief:=Relief.new()
var paints:Dictionary={}
var layers:Dictionary={}

func _init() -> void:
	relief.root="res://runtime3d/data/"
	relief.level=int(Engine.get_meta("rro_video",{}).get("surfaces",2))

func _material(kind:int) -> StandardMaterial3D:
	if paints.has(kind):return paints[kind]
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=[.83,.31,.92,.38,.32,.66][kind]
	mat.metallic=.69 if kind==STEEL else .08 if kind==SHELL else 0.
	if kind==EMBER:
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	elif relief.level>0:
		mat.uv1_triplanar=true
		mat.uv1_scale=Vector3.ONE*(.79 if kind==ROCK else 1.38)
		mat.normal_enabled=true
		mat.normal_texture=relief.load_map(["rock","steel","woven","scales","","timber"][kind])
		mat.normal_scale=[.85,.23,.53,.56,0.,.62][kind]
	paints[kind]=mat
	return mat

func _piece(kind:int,shape:String,p:Vector3,extent:Vector3,tint:String,r:=Vector3.ZERO) -> void:
	if not layers.has(kind):
		var batch:=SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch.set_material(_material(kind))
		layers[kind]=batch
	surface=layers[kind]
	surface.set_uv(Vector2.ZERO)
	_part(shape,p*M,extent*M,tint,r)

func _bake(key:String) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	for group:SurfaceTool in layers.values():
		group.index()
		group.commit(mesh)
	mesh.resource_name="Salt Crypt · "+key
	layers.clear()
	surface=null
	meshes[key]=mesh
	return mesh

func _shaft(kind:int,a:Vector3,b:Vector3,r:float,tint:String,shape:="button") -> void:
	var delta:=b-a
	_piece(kind,shape,(a+b)*.5,Vector3(r,delta.length()*.5,r),tint,Quaternion(Vector3.UP,delta.normalized()).get_euler())

func knight(index:int) -> ArrayMesh:
	var key:="hero%d"%index
	if meshes.has(key):return meshes[key]
	var shade:String=COATS[index]
	var glint:String=SPIRITS[index]
	var heavy:=index==Rules.BASTION
	for d in [-1,1]:
		_piece(CLOTH,"ball",Vector3(d*4,6,1),Vector3(3.6,6,4),INK)
		_piece(STEEL,"ball",Vector3(d*4,3,3),Vector3(3.8,2.9,6),IRON)
		_piece(STEEL,"button",Vector3(d*4,6,1),Vector3(3.9,.7,4.1),BRASS)
		_piece(CLOTH,"ball",Vector3(d*7,17,-6),Vector3(5,8,12),shade,Vector3(-.48,d*.19,0))
		_piece(STEEL,"ball",Vector3(d*7,16,4),Vector3(3,4,4.6),IRON)
		var shoulder:=Vector3(10*d,23,0)
		_piece(STEEL,"ball",shoulder,Vector3(6,6,8) if heavy else Vector3(4,4.7,6),BRASS)
		_piece(STEEL if heavy else CLOTH,"ball",shoulder+Vector3.UP*1.1,Vector3(5.4,5.5,7.4) if heavy else Vector3(4,4.3,5.6),IRON if heavy else shade)
		_piece(EMBER,"pearl",shoulder+Vector3.UP*5.4,Vector3.ONE*1.65,glint)
	_piece(CLOTH,"tumbler",Vector3(0,17,0),Vector3(9,8,7),shade)
	_piece(STEEL,"disk",Vector3(0,14,0),Vector3(8.6,1.3,7.1),BRASS)
	_piece(STEEL,"rim",Vector3(0,25,0),Vector3(9.3,12,8.8),BRASS)
	_piece(STEEL if heavy else CLOTH,"ball",Vector3(0,29,0),Vector3(8,8,8),IRON if heavy else shade)
	_piece(STEEL,"ball",Vector3(0,29,5.6),Vector3(7.1,5.7,4.7),INK)
	_piece(STEEL,"rim",Vector3(0,29,7.4),Vector3(7.8,7,6),BRASS,Vector3(1.2,0,0))
	_piece(EMBER,"box",Vector3(0,30,10),Vector3(4.7,.94,.5),glint)
	if heavy:
		# Plume, fluted shield and war pick.
		_piece(CLOTH,"ball",Vector3(0,38,-3),Vector3(2.7,4.1,11),shade,Vector3(.3,0,0))
		for i in 3:
			_piece(STEEL,"disk",Vector3(-12,15+i,7+i),[Vector3(10,1.5,12),Vector3(8.8,1.6,10.6),Vector3(4,2,4)][i],[BRASS,IRON,BRASS][i],Vector3(.81,-.36,0))
		_shaft(TIMBER,Vector3(12,6,1),Vector3(17,26,10),1.7,BRASS)
		_piece(STEEL,"box",Vector3(17,27,10),Vector3(7,3.5,3.4),"bac6d2",Vector3(.05,0,-.32))
	else:
		_shaft(TIMBER,Vector3(13,3,4),Vector3(18,33,8),1.3,BRASS)
		if index==Rules.FROST:
			_piece(CLOTH,"cone",Vector3(0,40,-5),Vector3(7,12,7),shade,Vector3(PI-.4,0,0))
			for d in [-1,0,1]:
				_piece(EMBER,"cone",Vector3(18+d*4,35,8),Vector3(2,8-abs(d)*3,2),glint,Vector3(PI,0,-d*.41))
		else:
			for y in [28,39]:_piece(STEEL,"button",Vector3(18,y,8),Vector3(5,1.3,5),BRASS)
			_piece(EMBER,"ball",Vector3(18,33.6,8),Vector3(4,5,4),glint)
			for d in [-1,1]:_piece(STEEL,"box",Vector3(18+d*3,33,11),Vector3(.54,5,.54),BRASS)
	return _bake(key)

func beast(kind:int) -> ArrayMesh:
	var key:="foe%d"%kind
	if meshes.has(key):return meshes[key]
	var color:String=["cd421f","9450cb","758a99","b05327","b72731","99312b","13866c","0f9cad"][kind]
	var eye:="ffc768" if kind!=Rules.MOTH else MINT
	if kind==Rules.CRAB:
		_piece(SHELL,"ball",Vector3(0,8,0),Vector3(11,7,9),color)
		for d in [-1,1]:
			for i in 3:
				var joint:=Vector3(d*13,6,i*6-9)
				_shaft(SHELL,Vector3(d*7,7,i*5-7),joint,1.85,color)
				_shaft(SHELL,joint+Vector3(d*4,-6,-2),joint,1.5,"fb8755","cone")
			_piece(SHELL,"ball",Vector3(d*12,10,9),Vector3(4.7,5.3,6),"ef5a31")
			_piece(SHELL,"cone",Vector3(d*14,11,15),Vector3(2.6,4,2.5),IVORY,Vector3(-1.5,-d*.4,0))
	elif kind==Rules.MOTH:
		for d in [-1,1]:
			for j in 2:
				var p:=Vector3((11-j*3)*d,16,5-j*12)
				_piece(SHELL,"ball",p,Vector3(11-j*4,2,6),"58cfa6",Vector3(.3,-d*.47,d*.38))
				_piece(SHELL,"ball",p+Vector3.UP*1.4,Vector3(7-j*2,1.2,4),color,Vector3(.3,-d*.47,d*.38))
			_piece(EMBER,"ball",Vector3(15*d,20,7),Vector3(2,1,2),eye)
		_piece(SHELL,"ball",Vector3(0,15,0),Vector3(5,6,11),INK)
	elif kind==Rules.EEL:
		for i in 6:
			var r:=7.5-i
			_piece(SHELL,"ball",Vector3(sin(i*1.1)*4,9-i*.9,4-i*5),Vector3(r,r,6),color if i%2==0 else "38798a")
			_piece(EMBER,"cone",Vector3(sin(i*1.1)*4,9+r-i*.9,4-i*5),Vector3(1.4,4,2),MINT,Vector3(PI-.6,0,0))
	elif kind==Rules.RAM:
		_piece(SHELL,"ball",Vector3(0,12,0),Vector3(10,10,15),color)
		_piece(STEEL,"ball",Vector3(0,13,7),Vector3(10,9,9),IRON)
		for d in [-1,1]:
			_piece(STEEL,"rim",Vector3(9*d,17,8),Vector3(8,28,8),BRASS,Vector3(.8,0,d*.98))
			_shaft(SHELL,Vector3(11*d,15,23),Vector3(8*d,13,11),3,IVORY,"cone")
	elif kind==Rules.MAGE:
		_piece(CLOTH,"cone",Vector3(0,16,0),Vector3(11,13,10),color)
		_piece(STEEL,"rim",Vector3(0,28,0),Vector3(13,10,13),"cb9beb")
		_piece(EMBER,"button",Vector3(0,25,0),Vector3(6,7,6),"df94ff")
		for d in [-1,1]:_piece(SHELL,"cone",Vector3(d*11,19,0),Vector3(3,9,3),color,Vector3(0,0,-d*.45))
	else:
		var chief:=kind in [Rules.KEEPER,Rules.LORD]
		_piece(CLOTH,"ball",Vector3(0,14,-5),Vector3(11,13,12),color)
		_piece(STEEL,"bowl",Vector3(0,14,0),Vector3(10,9,9),IRON)
		_piece(STEEL,"button",Vector3(0,25,0),Vector3(7,7,7),color)
		for d in [-1,1]:
			_piece(STEEL,"ball",Vector3(10*d,21,1),Vector3(5,6,8),BRASS if chief else "abbac5")
			_piece(STEEL,"button",Vector3(5*d,5,1),Vector3(4,5,5),IRON)
			_shaft(STEEL,Vector3(d*12,12,4),Vector3(d*14,21,16),2,BRASS)
			_piece(STEEL,"box",Vector3(d*14,21,16),Vector3(5,4,2),color)
		if chief:
			for i in 7:
				var a:=i*TAU/7.
				_piece(STEEL,"cone",Vector3(cos(a)*6.8,33,sin(a)*6.8),Vector3(2.3,6,2.3),BRASS,Vector3(PI,a,0))
			_piece(EMBER,"pearl",Vector3(0,34,0),Vector3(3,5,3),eye)
	var face:=Vector3(0,[11,20,26,26,26,16,16,10][kind],[6,8,6,6,6,12,8,9][kind])
	_piece(STEEL,"ball",face,Vector3(6,3.7,3),INK)
	for d in [-1,1]:_piece(EMBER,"pearl",face+Vector3(3*d,1,2.7),Vector3(1.4,1.5,1.2),eye)
	return _bake(key)

func paving() -> ArrayMesh:
	if meshes.has("slate"):return meshes.slate
	var material:=StandardMaterial3D.new()
	material.albedo_texture=relief.load_map("slate-tile-color")
	material.roughness=.46
	if relief.level>0:
		material.normal_enabled=true
		material.normal_texture=relief.load_map("slate-tile")
		material.normal_scale=1.15
	var tiles:=SurfaceTool.new()
	tiles.begin(Mesh.PRIMITIVE_TRIANGLES)
	tiles.set_material(material)
	# Nine original slate faces share their 9-pixel gutters and relief UVs.
	var corners:=[Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
	for y in 10:
		for x in 14:
			var variant:=(x*5+y*2+x*y)%9
			var origin:=Vector2(variant%3,floori(variant/3.))*418.+Vector2.ONE*9.
			for i in [0,1,2,0,2,3]:
				var uv:Vector2=corners[i]
				tiles.set_uv((origin+uv*400.)/1254.)
				tiles.set_normal(Vector3.UP)
				tiles.add_vertex(Vector3((x+uv.x-7)*45,0,(y+uv.y-5)*45)*M)
	tiles.index()
	tiles.generate_tangents()
	var mesh:=tiles.commit()
	meshes.slate=mesh
	return mesh

func border(area:int,openings:=0) -> ArrayMesh:
	var key:="walls%d/%d"%[area,openings]
	if meshes.has(key):return meshes[key]
	var color:String=["647381","53736b","844b3b"][area]
	var flare:String=["80e4f2","bdff88","ff7a2a"][area]
	for d in [-1,1]:
		for i in 15:
			if i==7 and openings&(1 if d<0 else 4):continue
			var p:=Vector3((i-7)*40,5,d*207)
			_piece(ROCK,"box",p,Vector3(20,6,13),INK)
			_piece(ROCK,"box",p+Vector3.UP*7,Vector3(19.3,4,12),color)
			_piece(STEEL,"box",p+Vector3(0,11,d*6),Vector3(18,.6,1),BRASS)
		for i in 10:
			if i in [4,5] and openings&(8 if d<0 else 2):continue
			var p:=Vector3(d*294,7,(i-4.5)*40)
			_piece(ROCK,"box",p,Vector3(12,8,20),INK)
			_piece(ROCK,"box",p+Vector3.UP*10,Vector3(11,5,19),color)
			if i%3!=1:continue
			for j in 4:
				var t:=p+Vector3(-6*d,16,6*j-10)
				match area:
					0:_piece(SHELL,"cone",t,Vector3(4,8+j,4),"71b6c6",Vector3(PI+.32*j,0,d*.73))
					1:_piece(CLOTH,"ball",t,Vector3(11,2,5),"69984f",Vector3(.5,j*.6,d*.62))
					2:_piece(EMBER,"box",t,Vector3(6,1,1),flare)
		for end in [-1,1]:
			var p:=Vector3(229*d,17,187*end)
			_piece(ROCK,"button",p-Vector3.UP*9,Vector3(15,9,15),color)
			_piece(STEEL,"bowl",p,Vector3(12,4,12),BRASS)
			_piece(EMBER,"ball",p+Vector3.UP*6,Vector3(9,5,9),flare)
			for i in 5:
				var a:=TAU*i/5.
				_piece(STEEL,"cone",p+Vector3(cos(a)*10,9,sin(a)*10),Vector3(2.4,8,2.4),IRON,Vector3(PI,0,0))
	for r in [57,64]:
		_piece(STEEL,"rim",Vector3(0,-1,0),Vector3(r,23,r),"8e673c")
	for i in 12:
		var a:=TAU*i/12.
		_piece(STEEL,"box",Vector3(sin(a)*61,.25,cos(a)*61),Vector3(1.3,.31,6),BRASS,Vector3(0,a,0))
	return _bake(key)

func doorway() -> ArrayMesh:
	if meshes.has("arch"):return meshes.arch
	_piece(ROCK,"box",Vector3.ZERO,Vector3(21,2,13),INK)
	for d in [-1,1]:
		for h in [4,13,22]:
			_piece(ROCK,"box",Vector3(d*22,h,0),Vector3(5.8,4.4,11),IRON)
		_piece(STEEL,"box",Vector3(d*22,27,0),Vector3(6.5,1.6,12),BRASS)
		_piece(EMBER,"pearl",Vector3(d*22,30,0),Vector3.ONE*3,MINT)
		_piece(STEEL,"box",Vector3(d*14,2,0),Vector3(1,.6,13),BRASS)
	return _bake("arch")

func encounter(kind:int,spent:bool) -> ArrayMesh:
	var key:="encounter%d/%s"%[kind,spent]
	if meshes.has(key):return meshes[key]
	var light:=IRON if spent else MINT
	_piece(ROCK,"disk",Vector3.ZERO,Vector3(37,2,37),INK)
	_piece(STEEL,"rim",Vector3.UP*2,Vector3(35,6,35),BRASS)
	match kind:
		Rules.CHEST:
			_piece(TIMBER,"box",Vector3.UP*10,Vector3(23,8,14),"8a4130")
			_piece(STEEL,"box",Vector3.UP*18,Vector3(24,2,15),BRASS)
			_piece(TIMBER,"box",Vector3.UP*20,Vector3(20,.6,12),INK)
			var lid:=Vector3(0,30,-14) if spent else Vector3(0,24,0)
			var tilt:=Vector3(-1.4,0,0) if spent else Vector3.ZERO
			_piece(TIMBER,"box",lid,Vector3(23,5,14),"bc6240",tilt)
			for d in [-1,1]:
				_piece(STEEL,"box",lid+Vector3.RIGHT*d*16,Vector3(2,6,15),BRASS,tilt)
				_piece(STEEL,"box",Vector3(d*16,10,0),Vector3(2,9,15),BRASS)
			_piece(EMBER,"box",Vector3(0,17,16),Vector3(4,4,1),light)
		Rules.TRADER:
			_piece(TIMBER,"box",Vector3(0,9,10),Vector3(28,7,10),"9d5b39")
			_piece(CLOTH,"box",Vector3(0,17,10),Vector3(25,1,11),"9e3250")
			for i in 5:
				_piece(SHELL,"ball",Vector3(10*i-20,22,12),Vector3(4,5,4),[BRASS,MINT,"dc655d"][i%3])
				_piece(STEEL,"disk",Vector3(10*i-20,28,12),Vector3(2,2,2),BRASS)
			if not spent:
				_piece(CLOTH,"tumbler",Vector3(0,16,-12),Vector3(13,13,10),"68448d")
				_piece(CLOTH,"ball",Vector3(0,33,-10),Vector3(11,12,10),"9961bc")
				_piece(SHELL,"ball",Vector3(0,33,-4),Vector3(9,7,7),INK)
				for d in [-1,1]:
					_piece(EMBER,"pearl",Vector3(d*4,35,2),Vector3.ONE*1.7,IVORY)
					_piece(STEEL,"ball",Vector3(d*11,22,1),Vector3.ONE*4,BRASS)
				_piece(CLOTH,"cone",Vector3(0,47,-10),Vector3(16,8,16),"bc5688")
		Rules.SPRING:
			_piece(ROCK,"bowl",Vector3.UP*11,Vector3(28,11,28),IRON)
			_piece(STEEL,"rim",Vector3.UP*21,Vector3(28,6,28),BRASS)
			_piece(SHELL,"disk",Vector3.UP*20,Vector3(26,.7,26),"236b89")
			for i in 3:
				_piece(EMBER,"rim",Vector3.UP*21,Vector3(7+7*i,4,7+7*i),light)
				if not spent:_piece(EMBER,"pearl",Vector3(sin(i*3.)*6,27+7*i,0),Vector3.ONE*(4-i),MINT)
		Rules.FORGE:
			_piece(ROCK,"box",Vector3.UP*9,Vector3(23,7,17),IRON)
			for i in 6:
				_piece(EMBER,"box",Vector3(i*7-17,16,0),Vector3(2,1,15),IRON if spent else "ff804a")
			_piece(STEEL,"box",Vector3.UP*22,Vector3(8,7,7),INK)
			_piece(STEEL,"box",Vector3.UP*30,Vector3(16,3,10),"9cacb3")
			_piece(STEEL,"cone",Vector3(24,30,0),Vector3(6,9,6),IRON,Vector3(0,0,PI*.5))
			_shaft(TIMBER,Vector3(-16,35,-7),Vector3(7,35,15),2,BRASS)
			_piece(STEEL,"box",Vector3(-11,38,-3),Vector3(9,5,5),INK,Vector3(0,.8,0))
		Rules.BOSS:
			for i in 6:
				_piece(ROCK,"box",Vector3(0,3+2*i,24-9*i),Vector3(22,3,4.5),IRON)
				_piece(EMBER,"box",Vector3(0,6+2*i,28-9*i),Vector3(22,.5,.8),MINT)
	return _bake(key)

func solid(b:Dictionary,area:int) -> ArrayMesh:
	var key:="solid%d/%s"%[area,b.half]
	if meshes.has(key):return meshes[key]
	if b.powder:
		_piece(TIMBER,"disk",Vector3.UP*12,Vector3(12,12,12),"cf3021")
		for h in [3,19,24]:
			_piece(STEEL,"disk",Vector3.UP*h,Vector3(12.5,1.5,12.5),IRON if h==19 else BRASS)
		_piece(TIMBER,"disk",Vector3.UP*26,Vector3(10,.8,10),"ae301e")
		for d in [-1,1]:
			_piece(EMBER,"box",Vector3.UP*27,Vector3(8,.45,1.45),"fff4c5",Vector3(0,.785*d,0))
		_shaft(TIMBER,Vector3(8,26,0),Vector3(13,36,0),1.3,IVORY)
		_piece(EMBER,"pearl",Vector3(13,36,0),Vector3.ONE*2.6,"ff8539")
		return _bake(key)
	var stone:String=["768697","678a76","935b48"][area]
	var jewel:String=["9cd8ec","aee69c","ff955e"][area]
	var w:float=b.half.x
	var z:float=b.half.y/.848
	for layer in [[2.,2.5,0.,IRON],[5.,1.,1.,BRASS],[12.,6.,3.,stone],[19.,1.,2.,IRON],[22.,2.,0.,stone]]:
		_piece(ROCK if layer[1]>1. else STEEL,"box",Vector3.UP*layer[0],Vector3(w-layer[2],layer[1],z-layer[2]),layer[3])
	for d in [-1,1]:
		for end in [-1,1]:
			var t:=Vector3((w-4)*d,13,(z-4)*end)
			_piece(STEEL,"button",t,Vector3(2.8,12,2.8),BRASS)
			_piece(ROCK,"button",t+Vector3.UP*12,Vector3(3.5,1,3.5),IRON)
	_piece(ROCK,"box",Vector3.UP*24.4,Vector3(w-6,.8,z-6),INK)
	_piece(STEEL,"box",Vector3.UP*25.5,Vector3(w-6,1,1.3),BRASS)
	_piece(STEEL,"box",Vector3.UP*25.5,Vector3(1.3,1,z-6),BRASS)
	_piece(STEEL,"button",Vector3.UP*26,Vector3(9,2,9),BRASS)
	_piece(SHELL,"button",Vector3.UP*29,Vector3(7,2,7),jewel)
	_piece(EMBER,"pearl",Vector3.UP*31,Vector3(3,2,3),jewel)
	return _bake(key)
