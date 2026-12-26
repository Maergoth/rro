extends "res://scripts/service_props.gd"
## Physical tap coordinates in metres, shared by the steelwork, camera and input.
const HUES:=["cd3c27","227880","db9220","2f5989","b54270","358651","754abe","e16f37","528de0","247669"]
const GUN:=Vector3(.45,1.257,.338)
const GUN_HIT:=AABB(Vector3(.359,.947,.22),Vector3(.193,.414,.242))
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

func mount(model:Node3D,count:int) -> void:
	var key:="SodaGun"+str(count)
	if not meshes.has(key):
		_start()
		# Retractable hose curls into a moulded counter socket. The gun
		# rests in a raised fork so the runner can see the whole cup.
		var socket:=GUN+Vector3(0,-.313,-.11)
		for j in 3:
			_part("disk",socket+Vector3.UP*(j*.008),Vector3(.045-.006*j,.006,.045-.006*j),[GRIP,BRASS,CHROME][j])
		_line(socket,GUN+Vector3(0,0,-.11),.014,CHROME)
		_line(GUN+Vector3(0,0,-.11),GUN+Vector3(0,0,-.063),.015,BRASS)
		_line(GUN+Vector3(0,0,-.143),GUN,.022,GRIP)
		for i in 6:
			_line(GUN-Vector3(0,0,.036+i*.015),GUN-Vector3(0,0,.039+i*.015),.023,"386173")
		var last:=GUN-Vector3(0,0,.14)
		for i in range(1,17):
			var t:float=i/16.
			var next:=socket if i==16 else GUN+Vector3(-.066*sin(t*PI),-.286*t,-.14-.15*sin(t*PI)+.03*t)
			_line(last,next,.009,GRIP)
			last=next
		var half:=.068 if count==10 else .039
		_part("box",GUN,Vector3(half,.038,.026),GRIP)
		_part("box",GUN+Vector3(0,0,.026),Vector3(half-.002,.036,.002),BRASS)
		_part("box",GUN+Vector3(0,0,.028),Vector3(half-.005,.033,.002),GRIP)
		_line(GUN-Vector3.UP*.037,GUN-Vector3.UP*.052,.016,CHROME)
		_line(GUN-Vector3.UP*.052,GUN-Vector3.UP*.066,.012,GRIP)
		for i in count:
			var point:=button(i,count,true)
			_line(point-Vector3.BACK*.005,point,.011,CHROME)
			_line(point,point+Vector3.BACK*.002,.009,HUES[i])
		_textured(key,"steel")
	var node:=MeshInstance3D.new()
	node.name="SodaGun"
	node.mesh=meshes[key]
	model.add_child(node)
	model.set_meta("tap_count",count)
