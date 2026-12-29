extends "res://scripts/service_props.gd"
## A run is assembled from whole modules. Each section has its own check,
## fixed stool anchors, and a single batched mesh shared across the room.
const SIZES:={"bar-seat":1,"bar-pair":2}
const LIFT:=.19
const WOOD:="62382d"
const OAK:="9f5334"
const DARK:="102632"
const BRASS:="e8b05b"
const GOLD:="ffdc8a"
var geometry:={}

static func register(ids:Dictionary,index:Dictionary) -> void:
	for sku in SIZES:
		ids[sku]=sku
		var count:int=SIZES[sku]
		var seats:=[]
		for i in count:
			# Facing the bartender. The root is raised by the distance from
			# the floor to the brass footrest, including the first-person lens.
			seats.append({"type":"bench","x":0. if count==1 else (i-.5)*1.5,"y":.554,
				"yaw":0.,"park":0.,"pull":1.02,"access":0.,"surface":.82,"reach":.46,"lift":LIFT})
		for key in [sku,sku+"-alt"]:
			index[key]={"id":sku,"key":key,"seats":seats,"footprint":[count+1,2],"counter":true,
				"min":[-(count+1)*.25,-.5,0.],"max":[(count+1)*.25,.5,.94]}

func _slab(p:Vector3,w:float,h:float,d:float,tint:String) -> void:
	_part("box",p,Vector3(w,h,d)*.5,tint)

func _stool(x:float,cloth:String,welt:String) -> void:
	var base:=Vector3(x,0,-.277)
	# Glides, conical socket and a turned stem.
	for piece in [[.012,.185,.012,DARK],[.027,.179,.005,BRASS],[.041,.153,.009,DARK],
			[.075,.081,.028,WOOD],[.103,.074,.008,BRASS],[.288,.043,.181,DARK],
			[.452,.062,.012,BRASS],[.483,.088,.019,WOOD],[.506,.172,.012,DARK],
			[.524,.196,.009,BRASS],[.547,.2,.016,cloth]]:
		_part("disk",base+Vector3.UP*piece[0],Vector3(piece[1],piece[2],piece[1]),piece[3])
	_part("rim",base+Vector3.UP*.561,Vector3(.205,.11,.205),welt)
	_part("cushion",base+Vector3.UP*.561,Vector3(.2,.039,.2),cloth)
	# Curved padded back with a brass wrap and individual rivets.
	for side in [-1.,1.]:
		_slab(base+Vector3(side*.126,.605,-.146),.025,.227,.024,WOOD)
		_slab(base+Vector3(side*.126,.61,-.16),.012,.198,.005,BRASS)
	for i in range(-3,4):
		var yaw:=float(i)*.231
		var rim:=base+Vector3(0,.743,-.206).rotated(Vector3.UP,yaw)
		_part("box",rim,Vector3(.026,.075,.012),WOOD,Vector3(0,yaw,0))
		_part("box",rim+Vector3.UP*.073,Vector3(.026,.006,.013),BRASS,Vector3(0,yaw,0))
		_part("cushion",rim+Vector3(0,0,.016).rotated(Vector3.UP,yaw),Vector3(.038,.072,.026),cloth,Vector3(0,yaw,0))
		_part("pearl",rim+Vector3(0,-.049,-.013).rotated(Vector3.UP,yaw),Vector3.ONE*.005,GOLD)

# Only the four fixed module shapes cross restaurant boundaries. The room
# library installs its own worktop shader and tracks its quality settings.
func prepare_shapes() -> void:
	for shape in ["box","disk","rim","cushion","pearl"]:_prepare_shape(shape)

func bake(entry:Dictionary) -> Array:
	_assemble(entry.key,entry)
	surface.index()
	var arrays:=surface.commit_to_arrays()
	surface=null
	return arrays

func _counter(key:String,entry:Dictionary) -> ArrayMesh:
	if meshes.has(key):return meshes[key]
	if geometry.has(key):
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,geometry[key])
		meshes[key]=mesh
		return mesh
	_assemble(key,entry)
	return _finish(key)

func _assemble(key:String,entry:Dictionary) -> void:
	_start()
	var width:=float(entry.footprint[0])*.5
	var alt:=key.ends_with("-alt")
	var cloth:="973f36" if alt else "166269"
	var welt:="e48a56" if alt else "5aaba3"
	# Match the well's top at .94 m. Recess the plinth behind the knees.
	_slab(Vector3(0,.095,.345),width-.06,.19,.232,DARK)
	_slab(Vector3(0,.497,.334),width-.018,.775,.293,WOOD)
	_slab(Vector3(0,.159,.33),width-.012,.065,.302,OAK)
	_slab(Vector3(0,.206,.33),width-.014,.012,.303,BRASS)
	for seat in entry.seats:
		var x:float=seat.x*.5
		var span:float=width/entry.seats.size()
		_slab(Vector3(x,.55,.18),span-.054,.603,.028,OAK)
		_slab(Vector3(x,.55,.164),span-.092,.569,.01,WOOD)
		_slab(Vector3(x,.55,.156),span-.125,.535,.012,cloth)
		for flute in 7:
			_slab(Vector3(x+(flute-3)*.072,.551,.147),.012,.495,.008,DARK)
		_slab(Vector3(x,.535,.485),span-.036,.613,.016,OAK)
		_slab(Vector3(x,.535,.494),span-.085,.565,.006,WOOD)
		_slab(Vector3(x,.763,.497),.183,.014,.006,BRASS)
		_stool(x,cloth,welt)
	for end in [-1.,1.]:
		var x:float=end*(width*.5-.093)
		_slab(Vector3(x,.163,.096),.028,.036,.169,WOOD)
		_part("disk",Vector3(x,.175,.023),Vector3(.028,.023,.028),BRASS,Vector3(0,0,PI*.5))
	_part("disk",Vector3(0,.175,.023),Vector3(.016,width*.5-.035,.016),BRASS,Vector3(0,0,PI*.5))
	_slab(Vector3(0,.876,.224),width-.022,.034,.532,BRASS)
	_slab(Vector3(0,.914,.22),width-.002,.04,.56,WOOD)
	_slab(Vector3(0,.937,.22),width-.003,.006,.56,OAK)
	_slab(Vector3(0,.913,-.061),width-.007,.008,.004,GOLD)
	for z in [-.033,.475]:_slab(Vector3(0,.9405,z),width-.018,.001,.005,BRASS)

func place(parent:Node3D,point:Vector3,entry:Dictionary) -> MeshInstance3D:
	var model:=MeshInstance3D.new()
	model.mesh=_counter(entry.key,entry)
	model.name=entry.key
	model.position=point
	parent.add_child(model)
	return model
