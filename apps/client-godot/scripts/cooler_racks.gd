extends "res://scripts/service_props.gd"
## Commercial walk-ins reserve a half-metre strip against three walls.
## The frame and cases are separate so a pickup never rebuilds a shelf.
const FRAME:="546f81"
const EDGE:="d7e5eb"
const DARK:="253c4b"
const LEVELS:=5
var bins:Dictionary={}
var positions:Dictionary={}
var last_counts:Dictionary={}
var active_models:={}

func _box(at:Vector3,size:Vector3,color:String) -> void:
	_part("box",at,size*.5,color)

# Limit a cold walk-in to a rack or crate type at a time. Hits on an
# earlier slice cost one lookup. No scene nodes exist until build().
func prepare(w:float,d:float,until:int) -> bool:
	var along:=roundi(d*2)-2
	for key:String in ["case","whole","produce","greens"]:
		_case(key)
		if Time.get_ticks_usec()>=until:return false
	for spec in [[roundi(w*2)-1,false],[along,false],[along,true]]:
		_frame(spec[0],spec[1])
		if Time.get_ticks_usec()>=until:return false
	return true

func _frame(bays:int,produce:bool) -> ArrayMesh:
	var key:="rack-%d-%s"%[bays,produce]
	active_models[key]=true
	var width:=bays*.5
	if not meshes.has(key):
		_start()
		var strip:="208669" if produce else "276998"
		for i in bays+1:
			if i!=bays and i%2!=0:continue
			var x:=i*.5-width*.5
			for z in [-.145,.145]:
				_box(Vector3(x,1.03,z),Vector3(.034,2.02,.034),FRAME)
				_box(Vector3(x,.055,z),Vector3(.052,.078,.052),DARK)
			_box(Vector3(x,2.03,0),Vector3(.04,.04,.326),EDGE)
		for level in LEVELS:
			var y:=.16+.37*level
			_box(Vector3(0,y,0),Vector3(width,.044,.35),FRAME)
			_box(Vector3(0,y+.009,.177),Vector3(width,.031,.012),EDGE)
			_box(Vector3(0,y-.012,.181),Vector3(width,.015,.01),strip)
			for i in bays:
				_box(Vector3((i+.5)*.5-width*.5,y+.002,.189),Vector3(.096,.033,.008),"ffdd98")
		_box(Vector3(0,1.993,0),Vector3(width+.036,.079,.35),FRAME)
		_box(Vector3(0,1.997,.177),Vector3(width,.054,.01),strip)
		_textured(key,"steel")
	return meshes[key]

func _rack(aisle:Node3D,center:Vector3,yaw:float,bays:int,produce:bool) -> void:
	var transform:=Transform3D(Basis(Vector3.UP,yaw),center)
	var rack:=MeshInstance3D.new()
	rack.name="ProduceRack" if produce else "ProteinRack"
	aisle.add_child(rack,true)
	rack.transform=transform
	rack.mesh=_frame(bays,produce)
	var width:=bays*.5
	for level in LEVELS:
		for i in bays:
			var location:=Vector3((i+.5)*.5-width*.5,.183+.37*level,0)
			var slot:=transform.translated_local(location)
			if produce:
				positions["produce" if level<3 else "greens"].append(slot)
			else:
				positions["case" if level>0 else "whole"].append(slot)

func _case(kind:String) -> ArrayMesh:
	if meshes.has(kind):return meshes[kind]
	_start()
	var open:=kind=="produce" or kind=="greens"
	var color:String={"produce":"ae703b","greens":"337260","case":"94bace","whole":"5b829e"}[kind]
	_box(Vector3(0,.104,0),Vector3(.408,.208,.30),color)
	_box(Vector3(0,.022,0),Vector3(.425,.027,.312),DARK)
	_box(Vector3(0,.192,0),Vector3(.432,.032,.324),EDGE)
	if open:
		_box(Vector3(0,.21,0),Vector3(.394,.008,.285),DARK)
		for i in 4:
			for j in 2:
				var tint:String=(["6ca14a","93be54","527c3b"] if kind=="greens" else ["cd5034","f3ac45","df6a3e"])[(i+j)%3]
				var point:=Vector3((i-1.5)*.089,.217+.01*((i+j)%2),(j-.5)*.12)
				_part("pearl",point,Vector3(.052,.067 if kind=="greens" else .05,.056),tint)
		for i in [-1.,1.]:
			for j in 3:_box(Vector3(.144*i,.061+.039*j,.151),Vector3(.086,.016,.004),DARK)
	else:
		_box(Vector3(0,.218,0),Vector3(.421,.019,.306),"edf8f7")
		for i in [-1.,1.]:
			_box(Vector3(i*.15,.191,.163),Vector3(.047,.054,.016),DARK)
			_box(Vector3(i*.15,.178,.174),Vector3(.049,.018,.009),"4bb9b0")
	_box(Vector3(0,.11,.154),Vector3(.145,.085,.008),"fff8e6")
	_box(Vector3(-.045,.11,.159),Vector3(.035,.066,.004),"7eb940" if open else "1878a7")
	for i in 3:_box(Vector3(.023,.129-i*.018,.159),Vector3(.074 if i!=2 else .041,.006,.004),DARK)
	return _textured(kind,"resin")

func build(parent:Node3D,w:float,d:float) -> void:
	active_models.clear()
	positions={"case":[],"whole":[],"produce":[],"greens":[]}
	bins.clear()
	last_counts.clear()
	_rack(parent,Vector3(0,0,-d*.5+.304),0,roundi(w*2)-1,false)
	var along:=roundi(d*2)-2
	_rack(parent,Vector3(-w*.5+.304,0,0),PI*.5,along,false)
	_rack(parent,Vector3(w*.5-.304,0,0),-PI*.5,along,true)
	for kind in positions:
		var cases:=MultiMesh.new()
		cases.transform_format=MultiMesh.TRANSFORM_3D
		cases.mesh=_case(kind)
		cases.instance_count=positions[kind].size()
		for i in cases.instance_count:cases.set_instance_transform(i,positions[kind][i])
		cases.visible_instance_count=0
		var group:=MultiMeshInstance3D.new()
		group.name="Cases-"+kind
		group.multimesh=cases
		parent.add_child(group)
		bins[kind]=cases
	for title in ["COLD STORAGE","PRODUCE"]:
		var placard:=Label3D.new()
		placard.text=title
		placard.font_size=56
		placard.pixel_size=.002
		placard.outline_size=0
		placard.double_sided=false
		var side:=1. if title=="PRODUCE" else -1.
		placard.position=Vector3(side*(w*.5-.13),2.2,0)
		placard.rotation.y=-side*PI*.5
		placard.modulate=Color(DARK)
		parent.add_child(placard)

func refresh(data:Dictionary) -> void:
	# Summarize inventory by cases. A portion on the line or in an
	# employee's hands has already been excluded from reserve.
	var units:={"case":0,"whole":0,"produce":0,"greens":0}
	for drawer in data.get("drawers",[]):
		for item in drawer.items:
			if drawer.kind=="protein":units.case+=int(item.reserve)*int(item.space)
			else:units["greens" if item.id in ["basil","cheese"] else "produce"]+=int(item.reserve)*int(item.space)
	for pack in data.get("wholeStock",[]):units.whole+=int(pack.units)
	for pack in data.get("pantry",[]):
		units["greens" if pack.ingredient in ["basil","cheese"] else "produce"]+=int(pack.whole)*4
	if last_counts==units:return
	last_counts=units
	for kind in bins:
		var bin_mesh:MultiMesh=bins[kind]
		var size_per_case:=4. if kind=="whole" else 64.
		bin_mesh.visible_instance_count=clampi(ceili(units[kind]/size_per_case),0,bin_mesh.instance_count)
