extends "res://scripts/service_props.gd"
## Physical tap coordinates in metres, shared by the steelwork, camera and input.
const HUES:=["cd3c27","227880","db9220","2f5989","b54270","358651","754abe","e16f37","528de0","247669"]
const GUN:=Vector3(.912,1.257,.376)
const GUN_HIT:=AABB(Vector3(.829,1.18,.26),Vector3(.17,.125,.161))
const CUP:=Vector3(.713,.947,.39)
const SWIVEL:=Vector3(0,-.048,-.075)
const SOCKET:=Vector3(GUN.x,1.096,GUN.z+SWIVEL.z)
const LINKS:=20
const GRIP:="153546"
const CHROME:="b3c8d1"
const BRASS:="e7b958"
static func capacity(obj:Dictionary) -> int:
	return int(obj.get("softDrinkCapacity",10 if int(obj.get("rank",1))>=5 else 4))

static func spout_x(i:int,count:int) -> float:
	return .191+(i-(count-1)*.5)*.344/count

static func button(i:int,count:int,gun:bool) -> Vector3:
	if not gun:return Vector3(spout_x(i,count),1.412,-.102)
	var columns:=count>>1
	return GUN+Vector3((i%columns-(columns-1)*.5)*.024,.013 if i<columns else -.013,.034)

func _line(a:Vector3,b:Vector3,r:float,paint:String) -> void:
	var d:=b-a
	_part("button",(a+b)*.5,Vector3(r,d.length()*.5+.001,r),paint,Basis(Quaternion(Vector3.UP,d.normalized())).get_euler())

func _holder() -> ArrayMesh:
	if meshes.has("holder"):return meshes.holder
	_start()
	var base:=Vector3(SOCKET.x,.94,SOCKET.z)
	for j in 3:
		var r:=.045-j*.006
		_part("disk",base+Vector3.UP*(.004+j*.008),Vector3(r,.004,r),[GRIP,BRASS,CHROME][j])
	_line(base+Vector3.UP*.024,SOCKET-Vector3.UP*.015,.02,CHROME)
	_line(SOCKET-Vector3.UP*.032,SOCKET-Vector3.UP*.013,.023,GRIP)
	_line(SOCKET-Vector3.UP*.013,SOCKET-Vector3.UP*.009,.024,BRASS)
	_line(SOCKET-Vector3.UP*.009,SOCKET,.017,GRIP)
	var mesh:=_textured("holder","steel")
	var metal:StandardMaterial3D=mesh.surface_get_material(0)
	metal.metallic=.58
	metal.roughness=.32
	return mesh

func _mat() -> ArrayMesh:
	if meshes.has("mat"):return meshes.mat
	_start()
	# A 4 mm glass foot rests on the low ridges inside the spill lip.
	_part("disk",Vector3.DOWN*.0055,Vector3(.079,.0015,.079),"0c2028")
	_part("rim",Vector3.DOWN*.003,Vector3(.078,.06,.078),GRIP)
	for i in 5:
		var r:=.012+i*.012
		_part("rim",Vector3.DOWN*.004,Vector3(r,.02,r),"24515b")
	return _textured("mat","rubber")

func _gun(count:int) -> ArrayMesh:
	var key:="SodaGun"+str(count)
	if meshes.has(key):return meshes[key]
	_start()
	# The rear elbow turns down before the blender. The final nozzle
	# edge coincides with the stream origin 66 mm below the buttons.
	var elbow:=Vector3(0,0,SWIVEL.z)
	_line(elbow,Vector3.ZERO,.021,GRIP)
	for i in 4:
		_line(Vector3.FORWARD*(.032+i*.01),Vector3.FORWARD*(.034+i*.01),.022,"386173")
	_part("ball",elbow,Vector3.ONE*.021,GRIP)
	_line(elbow,SWIVEL,.016,GRIP)
	_line(SWIVEL+Vector3.UP*.019,SWIVEL+Vector3.UP*.006,.018,CHROME)
	_line(SWIVEL+Vector3.UP*.005,SWIVEL,.017,BRASS)
	var half:=.068 if count==10 else .039
	_part("box",Vector3.ZERO,Vector3(half,.038,.026),GRIP)
	_part("box",Vector3.BACK*.026,Vector3(half-.002,.036,.002),BRASS)
	_part("box",Vector3.BACK*.028,Vector3(half-.005,.033,.002),"09202b")
	_line(Vector3.DOWN*.037,Vector3.DOWN*.052,.016,CHROME)
	_part("disk",Vector3.DOWN*.059,Vector3(.012,.007,.012),GRIP)
	for i in count:
		var point:=button(i,count,true)-GUN
		_line(point-Vector3.BACK*.005,point,.011,CHROME)
		_line(point,point+Vector3.BACK*.002,.009,HUES[i])
	return _textured(key,"resin")

func _piece(model:Node3D,id:String,at:Vector3,mesh:ArrayMesh) -> void:
	var node:=MeshInstance3D.new()
	node.name=id
	node.position=at
	node.mesh=mesh
	model.add_child(node)

func mount(model:Node3D,count:int) -> void:
	_piece(model,"SodaHolder",Vector3.ZERO,_holder())
	_piece(model,"SodaMat",CUP,_mat())
	_piece(model,"SodaGun",GUN,_gun(count))
	if not meshes.has("hose"):
		_start()
		_part("button",Vector3.ZERO,Vector3(.009,.5,.009),GRIP)
		_textured("hose","rubber")
	var hose:=MultiMeshInstance3D.new()
	hose.name="SodaHose"
	hose.multimesh=MultiMesh.new()
	hose.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	hose.multimesh.mesh=meshes.hose
	hose.multimesh.instance_count=LINKS
	model.add_child(hose)
	_route(hose.multimesh,GUN+SWIVEL)
	model.set_meta("tap_count",count)

static func pose(model:Node3D,offset:Vector3) -> void:
	if not is_instance_valid(model):return
	var gun:=model.get_node_or_null("SodaGun") as MeshInstance3D
	if not gun or gun.position==GUN+offset:return
	gun.position=GUN+offset
	var hose:=model.get_node_or_null("SodaHose") as MultiMeshInstance3D
	if hose:_route(hose.multimesh,gun.position+SWIVEL)

static func _route(hose:MultiMesh,tip:Vector3) -> void:
	# The sprung line feeds vertically from the counter and turns into
	# the swivel above the glass. Only transforms change as it pays out.
	var a:=SOCKET.lerp(tip,.034)+Vector3.UP*.059
	var b:=tip.lerp(SOCKET,.034)-Vector3.UP*.059
	var last:=SOCKET
	for i in LINKS:
		var p:=SOCKET.bezier_interpolate(a,b,tip,float(i+1)/LINKS)
		var d:=p-last
		var basis:=Basis(Quaternion(Vector3.UP,d.normalized()))
		# Overlap the outer edges of each bend, even at full extension.
		basis.y*=d.length()+.0045
		hose.set_instance_transform(i,Transform3D(basis,(p+last)*.5))
		last=p
