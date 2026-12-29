extends "res://scripts/service_props.gd"
## Static props are baked once per footprint. Local +Z faces out of the
## cooler, but back toward the restaurant on the exterior refuse pad.
const FACES:={"north":Vector3.FORWARD,"east":Vector3.RIGHT,"south":Vector3.BACK,"west":Vector3.LEFT}
const DARK:="223742"
const STEEL:="839fa8"
const LIGHT:="e0edef"
const TEAL:="206c79"
const GOLD:="ffbb45"
var door:Node3D
var racks:RefCounted
var hold:=0.
var opening:=0.
var rack_models:={}
var pending_racks:RefCounted
var cabinet:=""
var cabinet_keys:Array[String]=[]

# Keep the two most recent cabinet sizes for the walk back, and one
# industrial rack set even when the intervening kitchen is compact.
# Cabinet keys include dimensions and the door's actual offset.
# Bins, door transforms, timers and displayed quantities are always local.
func reuse_models(previous) -> void:
	meshes=previous.meshes.duplicate()
	cabinet_keys.assign(previous.cabinet_keys)
	if previous.racks:
		for key:String in previous.racks.meshes:
			if not key.begins_with("rack-") or key in previous.racks.active_models:
				rack_models[key]=previous.racks.meshes[key]
	else:rack_models=previous.rack_models.duplicate()

func _box(at:Vector3,span:Vector3,color:String,angle:=Vector3.ZERO) -> void:
	_part("box",at,span*.5,color,angle)

func _mount(parent:Node3D,key:String,at:=Vector3.ZERO) -> MeshInstance3D:
	var model:=MeshInstance3D.new()
	model.name=key
	model.mesh=meshes[key] if meshes.has(key) else _finish(key)
	parent.add_child(model)
	model.position=at
	return model

func _plate(parent:Node3D,at:Vector3,word:String,height:float) -> void:
	var label:=Label3D.new()
	parent.add_child(label)
	label.text=word
	label.position=at
	label.font_size=64
	label.pixel_size=height/64.
	label.modulate=Color(LIGHT)
	label.outline_size=0
	label.double_sided=false

func prepare(layout:Dictionary,until:int) -> bool:
	if not layout.get("walkIn"):return true
	var area:Dictionary=layout.walkIn
	if minf(area.width,area.height)<5.:return true
	if not pending_racks:
		pending_racks=preload("res://scripts/cooler_racks.gd").new()
		pending_racks.meshes.merge(rack_models)
	var side:bool=FACES[area.door.edge].x!=0.
	return pending_racks.prepare((area.height if side else area.width)*.5,(area.width if side else area.height)*.5,until)

func place(view,layout:Dictionary) -> void:
	door=null
	racks=null
	cabinet=""
	hold=0.
	opening=0.
	for key in ["walkIn","dumpster"]:
		if not layout.get(key):continue
		var area:Dictionary=layout[key]
		var facing:Vector3=FACES[area.door.edge]
		if key=="dumpster":facing=-facing
		var section:=Node3D.new()
		section.name="WalkIn" if key=="walkIn" else "DumpsterPad"
		view.dressing.add_child(section)
		section.position=Vector3(area.x+area.width*.5,0,area.y+area.height*.5)*.5
		section.rotation.y=atan2(facing.x,facing.z)
		if key=="dumpster":
			_dumpster(section)
			continue
		var w:=float(area.width if facing.z else area.height)*.5
		var d:=float(area.height if facing.z else area.width)*.5
		var entry:=Vector3(area.door.x,0,area.door.y)*.5
		var x:=section.transform.affine_inverse()*entry
		_cooler(section,w,d,clampf(x.x,-w*.5+.48,w*.5-.48))
	pending_racks=null

func _cooler(section:Node3D,w:float,d:float,x:float) -> void:
	var key:="InsulatedCabinet-%d-%d-%d"%[roundi(w*100),roundi(d*100),roundi(x*100)]
	cabinet=key
	cabinet_keys.erase(key)
	cabinet_keys.append(key)
	if cabinet_keys.size()>2:meshes.erase(cabinet_keys.pop_front())
	var front:=d*.5
	var half:=w*.5
	if not meshes.has(key):
		_start()
		_box(Vector3(0,.01,0),Vector3(w,.02,d),"596f79")
		_box(Vector3(0,2.435,0),Vector3(w,.09,d),"b1cfda")
		_box(Vector3(0,1.202,-front+.055),Vector3(w,2.4,.11),"adbec8")
		_box(Vector3(0,2.285,front-.049),Vector3(w,.33,.098),STEEL)
		_box(Vector3(0,2.458,front+.006),Vector3(w,.046,.032),DARK)
		_box(Vector3(0,2.125,front+.014),Vector3(w,.05,.058),DARK)
		for side in [-1.,1.]:
			var j:float=half-.413-x*side
			var middle:float=side*(half-j*.5)
			_box(Vector3(side*(half-.054),1.204,0),Vector3(.108,2.4,d-.012),"bbced5")
			_box(Vector3(side*(half-.054),.127,0),Vector3(.118,.223,d),STEEL)
			_box(Vector3(middle,1.059,front-.043),Vector3(j,2.118,.086),"c9dcdf")
			_box(Vector3(middle,.13,front),Vector3(j,.224,.017),STEEL)
			for i in 3:
				_box(Vector3(side*half,1.341,d*(i-1)*.31),Vector3(.012,2.198,.012),STEEL)
			_box(Vector3(x+side*.431,1.053,front-.028),Vector3(.048,2.106,.112),DARK)
			_box(Vector3(x+side*.465,1.053,front+.024),Vector3(.029,2.106,.021),STEEL)
		# Threshold, insulated jambs, compressor vent and a mounted badge.
		_box(Vector3(x,.022,front),Vector3(.852,.027,.146),"bbc8ca")
		_box(Vector3(x,2.284,front+.012),Vector3(.894,.229,.037),"195568")
		_snowflake(Vector3(x-.328,2.284,front+.034))
		if w>=1.5:
			_box(Vector3(x+.571,1.456,front+.029),Vector3(.14,.239,.061),DARK)
			_box(Vector3(x+.571,1.498,front+.063),Vector3(.105,.079,.014),"65c0c6")
			for i in 3:
				_box(Vector3(x+.535+i*.036,1.39,front+.064),Vector3(.022,.02,.012),GOLD if i==0 else LIGHT)
			for i in 6:
				for side in [-1.,1.]:
					_box(Vector3(side*(half-.14),2.215+i*.028,front+.006),Vector3(.16,.011,.011),"475e68")
		if minf(w,d)>=2.5:_industrial(w,d)
		else:_stock(w,d)
		_mount_finish(key)
	_mount(section,key)
	if minf(w,d)>=2.5:
		racks=pending_racks if pending_racks else preload("res://scripts/cooler_racks.gd").new()
		racks.meshes.merge(rack_models)
		rack_models.clear()
		racks.build(section,w,d)
	_plate(section,Vector3(x+.081,2.284,front+.034),"WALK-IN",.138)
	door=Node3D.new()
	door.name="CoolerDoor"
	section.add_child(door)
	door.position=Vector3(x,0,front)
	for side in [-1.,1.]:
		var panel:="ColdDoorL" if side<0 else "ColdDoorR"
		if not meshes.has(panel):
			_start()
			_box(Vector3(0,1.067,0),Vector3(.417,2.067,.071),DARK)
			for face in [-1.,1.]:
				_box(Vector3(0,1.074,.038*face),Vector3(.391,2.019,.016),"b7d4dd")
				_box(Vector3(0,.337,.049*face),Vector3(.388,.542,.008),STEEL)
				_box(Vector3(0,1.641,.051*face),Vector3(.29,.506,.021),DARK)
				_box(Vector3(0,1.641,.064*face),Vector3(.238,.446,.013),"5e8e9f")
				for i in 2:
					_box(Vector3(0,1.597+i*.069,.073*face),Vector3(.219,.025 if i else .061,.006),"95bcc8",Vector3(0,0,.47))
				for y in [.82,1.185]:
					_box(Vector3(-side*.126,y,.069*face),Vector3(.039,.048,.06),DARK)
				_box(Vector3(-side*.126,1.004,.1*face),Vector3(.031,.399,.029),GOLD)
				for screw in [-.16,.16]:
					for y in [.11,.56]:
						_part("button",Vector3(screw,y,.055*face),Vector3(.01,.004,.01),LIGHT,Vector3(PI*.5,0,0))
		_mount(door,panel,Vector3(side*.209,0,0))

func _mount_finish(key:String) -> void:
	var mat:=_textured(key,"steel").surface_get_material(0) as StandardMaterial3D
	mat.roughness=.52
	mat.metallic=.2

func _snowflake(center:Vector3) -> void:
	for i in 6:
		var a:=i*PI/3.
		var side:=Vector3(-sin(a),cos(a),0)
		_box(center+side*.041,Vector3(.011,.082,.004),LIGHT,Vector3(0,0,a))
		for arm in [-1.,1.]:
			var turn:float=a+.75*arm
			_box(center+side*.042+Vector3(-sin(turn),cos(turn),0)*.019,Vector3(.009,.039,.004),LIGHT,Vector3(0,0,turn))

func _industrial(w:float,d:float) -> void:
	# Insulated panels, overhead strips and the fan bank above the rear rack.
	var back:=-d*.5+.11
	for i in range(1,roundi(w)):
		var x:=w*(float(i)/roundi(w)-.5)
		_box(Vector3(x,1.21,back),Vector3(.013,2.37,.008),STEEL)
		_box(Vector3(x,2.389,0),Vector3(.013,.008,d-.22),STEEL)
	for side in [-1.,1.]:
		_box(Vector3(side*(w*.5-.11),1.16,0),Vector3(.01,.045,d-.22),STEEL)
		_box(Vector3(side*w*.24,2.36,0),Vector3(.22,.061,d*.64),DARK)
		_box(Vector3(side*w*.24,2.321,0),Vector3(.174,.018,d*.63),"efffff")
	var count:=floori(w*.7)
	_box(Vector3(0,2.205,back+.175),Vector3(count*.53+.17,.344,.35),LIGHT)
	for i in count:
		var origin:=Vector3((i-(count-1)*.5)*.53,2.205,back+.358)
		_part("disk",origin,Vector3(.155,.012,.155),DARK,Vector3(PI*.5,0,0))
		for j in range(-3,4):
			_box(origin+Vector3(0,j*.035,.018),Vector3(.272-.011*j*j,.01,.008),STEEL)
	for i in 12:
		_box(Vector3(0,.022,(i-5.5)*.068),Vector3(w*.44,.005,.036),"374e5a")

func _stock(w:float,d:float) -> void:
	var back:=-d*.5+.179
	# Narrow open shelving leaves the standing space between the jambs
	# completely clear, including in the compact three-cell walk-in.
	_box(Vector3(0,1.223,back-.059),Vector3(w-.24,2.318,.024),"73949f")
	for side in [-1.,1.]:
		_box(Vector3((w*.5-.16)*side,1.04,back),Vector3(.031,2.05,.038),DARK)
	for level in 4:
		var y:=.226+.45*level
		_box(Vector3(0,y,back+.018),Vector3(w-.26,.036,.174),STEEL)
		_box(Vector3(0,y+.014,back+.104),Vector3(w-.26,.055,.018),LIGHT)
		var count:=4 if w>=1.5 else 2
		for i in count:
			var p:=Vector3((i-(count-1)*.5)*(w-.344)/count,y+.018,back+.018)
			if level in [1,3]:
				for j in [-1,0,1]:
					var bottle:=p+Vector3(.072*j,0,0)
					_part("disk",bottle+Vector3.UP*.103,Vector3(.035,.103,.035),"e8d08d" if level==1 else "f6efe1")
					_part("disk",bottle+Vector3.UP*.102,Vector3(.036,.054,.036),TEAL if level==3 else "9f4331")
					_part("disk",bottle+Vector3.UP*.213,Vector3(.034,.009,.034),DARK)
			else:
				_box(p+Vector3.UP*.091,Vector3(.239,.182,.136),"458981" if level else "9e714b")
				for j in 4:
					var color:String=["638641","c6452e","b8ca4e","db943e"][i]
					_part("pearl",p+Vector3(.054*(j-1.5),.176,.016*cos(j)),Vector3(.036,.043,.038),color)
				_box(p+Vector3(0,.126,.07),Vector3(.089,.032,.007),DARK)
	_box(Vector3(0,2.153,back),Vector3(w-.286,.319,.126),LIGHT)
	for i in 6:
		_box(Vector3(0,2.068+i*.034,back+.067),Vector3(w-.412,.022,.022),DARK)
	for i in 10:
		_box(Vector3(0,.022,(i-4.5)*.091),Vector3(w-.504,.005,.036),"374e5a")

func _dumpster(section:Node3D) -> void:
	if not meshes.has("RefusePad"):
		_start()
		_box(Vector3(0,-.04,0),Vector3(2.,.213,2.),"989d98")
		for x in [-.916,.916]:
			_box(Vector3(x,.071,0),Vector3(.039,.009,1.91),"efbb53")
		for i in 9:
			_box(Vector3((i-4)*.189,.071,-.21),Vector3(.083,.009,.145),"efbb53",Vector3(0,.59,0))
		var base:=Vector3(0,.068,-.622)
		for x in [-.636,.636]:
			for z in [-.207,.207]:
				_part("disk",base+Vector3(x,.083,z),Vector3(.089,.046,.085),DARK,Vector3(0,0,PI*.5))
				_box(base+Vector3(x,.152,z),Vector3(.129,.133,.089),STEEL)
		_box(base+Vector3(0,.227,0),Vector3(1.586,.079,.565),"234342")
		for side in [-1.,1.]:
			_box(base+Vector3(.809*side,.715,0),Vector3(.058,1.019,.593),"225453")
			_box(base+Vector3(.86*side,.872,0),Vector3(.089,.158,.643),"3e786f")
			_box(base+Vector3(.86*side,.872,.324),Vector3(.068,.124,.012),DARK)
			_box(base+Vector3(0,.718,.276*side),Vector3(1.617,1.016,.041),"367365")
			_box(base+Vector3(0,1.204,.308*side),Vector3(1.715,.071,.068),"1a4b47")
		for x in [-.759,-.517,.517,.759]:
			_box(base+Vector3(x,.697,.311),Vector3(.05,.95,.046),"245550")
			_box(base+Vector3(x-.011,.697,.337),Vector3(.014,.95,.006),"498d77")
		_box(base+Vector3(0,.724,.303),Vector3(.737,.27,.019),"1a4b47")
		for x in [-.611,.611]:
			_box(base+Vector3(x,1.205,.345),Vector3(.309,.043,.009),"dbc289")
			for j in [-1,0,1]:
				_box(base+Vector3(x+.102*j,1.205,.351),Vector3(.045,.043,.009),"bb4c39",Vector3(0,0,-.4))
		# Twin molded lids. One stays propped up above the tied sacks.
		for side in [-1.,1.]:
			var pivot:=base+Vector3(.416*side,1.266,-.315)
			var angle:=Vector3(-.744 if side>0 else 0.,0,0)
			var tilt:=Basis.from_euler(angle)
			_box(pivot+tilt*Vector3(0,0,.319),Vector3(.819,.043,.665),"263842",angle)
			for rib in 6:
				_box(pivot+tilt*Vector3((rib-2.5)*.124,.036,.319),Vector3(.06,.045,.619),"3d515b",angle)
			_box(pivot+tilt*Vector3(0,-.03,.644),Vector3(.295,.063,.043),"182630",angle)
		_box(base+Vector3(0,.897,0),Vector3(1.585,.389,.506),"132326")
		for i in 3:
			var center:=base+Vector3(.153+i*.216,1.112+.05*sin(i*4.),.071*cos(3.*i))
			_part("ball",center,Vector3(.168,.19,.161),"2e4252" if i%2 else "3a515d")
			_part("button",center+Vector3.UP*.184,Vector3(.046,.017,.046),GOLD)
			_part("bowl",center+Vector3.UP*.221,Vector3(.061,.026,.057),DARK)
	_mount(section,"RefusePad")
	_plate(section,Vector3(0,.792,-.306),"WASTE",.135)

func _near(point:Vector3) -> bool:
	var p:=door.to_local(point)
	return absf(p.x)<.56 and p.z>-.48 and p.z<1.09

func animate(view,delta:float) -> void:
	if not is_instance_valid(door):return
	var near:bool=view.eye_view and _near(view.lens.global_position)
	if not near:
		for person in view.actors.values():
			if is_instance_valid(person.actor) and _near(person.actor.global_position):
				near=true
				break
	hold=.49 if near else maxf(0.,hold-delta)
	var next:=move_toward(opening,1. if hold>0. else 0.,delta*(5. if hold>0. else 2.5))
	if next==opening:return
	if not opening:view.foley.door_open(view,door.global_position)
	opening=next
	# Retract into insulated pockets, never through the adjoining wall.
	var t:=smoothstep(0.,1.,opening)
	for i in 2:
		var panel:Node3D=door.get_child(i)
		panel.position.x=(.209+.211*t)*(-1. if i==0 else 1.)
		panel.scale.x=1.-.96*t
		panel.visible=t<.995
