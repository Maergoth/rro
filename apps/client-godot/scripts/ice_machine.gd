extends "res://scripts/service_props.gd"
## The kitchen's ice bin and hot fill tap share a freestanding compressor cabinet.
## The floor planner supplies its two-cell footprint, rotation and approach.
const Water=preload("res://scripts/home_water.gd")
const STEEL:="879daa"
const EDGE:="c3d8dc"
const BRIGHT:="edfffc"
const INDIGO:="163d53"
const DARK:="102739"
const AQUA:="57e4ec"
const BLUE:="156b99"
const BRASS:="efa552"
var unit:Node3D
var object_id:=""
var point:=Vector3.ZERO
var bounds:=AABB()
var tap:=Vector3.ZERO
var tap_bounds:=AABB()
var outlet:=Vector3.ZERO
var drop:=0.

func reset() -> void:
	if is_instance_valid(unit):unit.free()
	unit=null
	object_id=""
	point=Vector3.ZERO
	tap=Vector3.ZERO
	bounds=AABB()
	tap_bounds=AABB()

func _panel(p:Vector3,w:float,h:float,d:float,tone:String,tilt:=0.) -> void:
	_part("box",p,Vector3(w,h,d)*.5,tone,Vector3(tilt,0.,0.))

func _pipe(a:Vector3,b:Vector3,r:float,tone:String) -> void:
	var delta:=b-a
	_part("button",(a+b)*.5,Vector3(r,delta.length()*.5+.001,r),tone,Basis(Quaternion(Vector3.UP,delta.normalized())).get_euler())

func _badge() -> void:
	# Raised white enamel letters and a tiny snowflake indicator.
	_panel(Vector3(-.117,.566,.115),.284,.111,.015,INDIGO)
	for x:float in [-.151,-.092,-.034]:
		_panel(Vector3(x,.566,.124),.011,.076,.006,BRIGHT)
		for y:float in [.533,.599]:
			_panel(Vector3(x+(.015 if x>-.14 else 0.),y,.124),.04,.011,.006,BRIGHT)
	_panel(Vector3(-.019,.566,.124),.035,.01,.006,BRIGHT)
	for turn in 3:_part("box",Vector3(-.219,.566,.124),Vector3(.004,.038,.003),AQUA,Vector3(0.,0.,turn*PI/3.))
	_panel(Vector3(.142,.566,.117),.198,.086,.014,DARK)
	_panel(Vector3(.127,.565,.126),.126,.047,.005,BLUE)
	for i in 4:_panel(Vector3(.082+i*.028,.566,.13),.017,.025,.004,AQUA)
	_part("button",Vector3(.215,.565,.127),Vector3(.01,.003,.01),BRASS,Vector3(PI*.5,0.,0.))

func _cabinet() -> Mesh:
	if meshes.has("cabinet"):return meshes.cabinet
	_start()
	# Compressor with a dark recessed grille, rolled edges and end vents.
	_panel(Vector3(0.,.351,-.136),.573,.67,.162,STEEL)
	_panel(Vector3(0.,.568,-.054),.589,.299,.324,EDGE)
	_panel(Vector3(0.,.722,-.054),.604,.022,.34,STEEL)
	_panel(Vector3(0.,.633,.111),.568,.012,.009,DARK)
	_panel(Vector3(0.,.674,.11),.496,.061,.014,DARK)
	for j in 3:_panel(Vector3(0.,.653+j*.019,.123),.484,.008,.016,STEEL,.23)
	for j in 5:_panel(Vector3(0.,.435+j*.013,.116),.552,.007,.014,INDIGO)
	_badge()
	for side:float in [-1.,1.]:
		for j in 7:_panel(Vector3(side*.296,.54+j*.018,-.074),.007,.008,.19,INDIGO)
		_panel(Vector3(side*.27,.21,-.01),.043,.414,.379,STEEL)
		_panel(Vector3(side*.272,.209,.139),.046,.333,.096,EDGE)
		_panel(Vector3(side*.273,.212,.188),.03,.291,.008,BLUE)
		for y:float in [.069,.37,.698]:
			_part("button",Vector3(side*.271,y,.194 if y<.4 else .113),Vector3(.008,.003,.008),BRIGHT,Vector3(PI*.5,0.,0.))
	# Insulated bin, sanitary splash guard and sloping hinged access lid.
	_panel(Vector3(0.,.117,-.05),.519,.23,.043,INDIGO)
	_panel(Vector3(0.,.296,-.044),.514,.17,.041,DARK)
	_panel(Vector3(0.,.281,-.016),.428,.083,.016,BLUE)
	_panel(Vector3(0.,.28,-.007),.344,.059,.011,DARK)
	_panel(Vector3(0.,.041,.04),.587,.066,.391,STEEL)
	_panel(Vector3(0.,.069,.082),.502,.018,.276,INDIGO)
	_panel(Vector3(0.,.086,.209),.571,.092,.038,EDGE,-.18)
	_panel(Vector3(0.,.135,.22),.58,.018,.046,BRIGHT)
	_panel(Vector3(0.,.092,.235),.538,.047,.019,BLUE)
	_panel(Vector3(0.,.398,.154),.575,.025,.184,STEEL,.22)
	_panel(Vector3(0.,.37,.245),.519,.033,.023,INDIGO)
	_panel(Vector3(0.,.365,.26),.25,.023,.019,EDGE)
	# Staggered, faceted ice with a bright face on each upper cube.
	for j in 3:
		for i in 8:
			var tilt:=Vector3(.17*((i+j)%3-1),.134*(i*j%5),.091*(j-i%3))
			var p:=Vector3((i-3.5)*.054,.123+.017*(2-j)+.009*(i%3),.013+j*.071)
			_part("box",p,Vector3(.024,.028,.027),["92cddb","b1e7e9","80b2ca"][(i+j)%3],tilt)
			_part("box",p+Basis.from_euler(tilt).y*.028,Vector3(.022,.002,.024),BRIGHT,tilt)
	# Rest the scoop on a separate hook just inside the bin.
	_part("bowl",Vector3(-.123,.231,.121),Vector3(.049,.026,.065),EDGE,Vector3(.07,.84,.16))
	_part("bowl",Vector3(-.123,.237,.121),Vector3(.045,.025,.06),STEEL,Vector3(.07,.84,.16))
	_pipe(Vector3(-.093,.226,.157),Vector3(.075,.213,.244),.011,BRIGHT)
	_pipe(Vector3(-.021,.22,.192),Vector3(.079,.212,.246),.015,INDIGO)
	_part("rim",Vector3(.09,.212,.249),Vector3(.018,.046,.018),EDGE)
	return _textured("cabinet","steel")

func _basin(p:Vector3) -> void:
	# Keep bucket fills separate from dishwashing and the clean ice bin.
	_panel(p+Vector3(0.,.023,0.),.293,.034,.254,STEEL)
	_panel(p+Vector3(0.,.041,0.),.264,.006,.219,INDIGO)
	for side:float in [-1.,1.]:
		_panel(p+Vector3(.141*side,.044,0.),.017,.082,.255,EDGE)
		_panel(p+Vector3(0.,.044,.122*side),.292,.082,.018,EDGE)
	_part("button",p+Vector3(0.,.045,0.),Vector3(.027,.003,.027),STEEL)
	_part("button",p+Vector3(0.,.049,0.),Vector3(.014,.002,.014),DARK)
	_pipe(p+Vector3(0.,.082,-.119),p+Vector3(0.,.273,-.119),.014,STEEL)
	_pipe(p+Vector3(0.,.263,-.119),p+Vector3(0.,.295,-.075),.014,EDGE)
	_pipe(p+Vector3(0.,.295,-.076),p+Vector3(0.,.295,-.017),.014,BRIGHT)
	_pipe(p+Vector3(0.,.295,-.017),p+Vector3(0.,.275,0.),.014,EDGE)
	_pipe(p+Vector3(0.,.277,0.),p+Vector3(0.,.242,0.),.019,INDIGO)
	for side:float in [-1.,1.]:
		_part("button",p+Vector3(.077*side,.105,-.112),Vector3(.022,.027,.022),STEEL)
		_panel(p+Vector3(.077*side,.139,-.112),.05,.014,.022,BLUE if side>0. else "c74b32")

func _assembly(base:Vector3,faucet:Vector3) -> Mesh:
	if meshes.has("compressor-stand"):return meshes["compressor-stand"]
	_start()
	# Rubber-isolated feet, recessed kick plate, service doors and seals.
	for side:float in [-1.,1.]:
		for z:float in [-.176,.176]:
			var foot:=Vector3(.405*side,0.,z)
			_part("button",foot+Vector3.UP*.013,Vector3(.035,.013,.035),DARK)
			_pipe(foot+Vector3.UP*.026,foot+Vector3.UP*.125,.024,STEEL)
		_panel(Vector3(.461*side,.434,0.),.014,.66,.435,EDGE)
		for i in 6:
			_panel(Vector3(.469*side,.212+.021*i,0.),.005,.008,.273,INDIGO)
	_panel(Vector3(0.,.11,0.),.898,.056,.397,INDIGO)
	_panel(Vector3(0.,.44,0.),.916,.635,.427,STEEL)
	_panel(Vector3(0.,.435,.216),.901,.599,.009,DARK)
	for width:float in [.289,.586]:
		var x:=.148 if width>.4 else -.3
		_panel(Vector3(x,.445,.224),width,.556,.011,EDGE)
		_panel(Vector3(x,.444,.23),width-.018,.531,.005,STEEL)
		_panel(Vector3(x,.663,.234),width-.037,.046,.009,INDIGO)
		_panel(Vector3(x,.682,.242),width-.053,.012,.013,EDGE)
		for side:float in [-1.,1.]:
			_part("button",Vector3(x+side*(width*.5-.026),.197,.234),Vector3(.006,.002,.006),BRIGHT,Vector3(PI*.5,0.,0.))
	# Slatted condenser grille, flush drain pan and an inspection lamp.
	_panel(Vector3(.148,.35,.235),.492,.246,.005,INDIGO)
	for i in 9:_panel(Vector3(.148,.243+i*.026,.239),.473,.012,.009,EDGE,.29)
	for x:float in [-.004,.3]:_panel(Vector3(x,.35,.242),.01,.243,.004,STEEL)
	_panel(Vector3(-.3,.393,.236),.187,.092,.005,BLUE)
	_panel(Vector3(-.3,.393,.24),.155,.016,.006,AQUA)
	_panel(Vector3(0.,.765,0.),.962,.037,.475,EDGE)
	_panel(Vector3(0.,.789,0.),.955,.013,.467,STEEL)
	_panel(Vector3(0.,.759,.24),.947,.013,.005,INDIGO)
	_basin(faucet)
	var lead:=base+Vector3(-.307,.178,-.16)
	_pipe(lead,lead-Vector3.UP*.179,.009,BLUE)
	_pipe(lead,lead+Vector3.RIGHT*.06,.011,BRASS)
	return _textured("compressor-stand","steel")

func _attach(name:String,at:Vector3,shape:Mesh) -> void:
	var mesh:=MeshInstance3D.new()
	mesh.name=name
	mesh.position=at
	mesh.mesh=shape
	unit.add_child(mesh)

func place(view,layout:Dictionary) -> void:
	reset()
	if not layout.get("iceMachine"):return
	var site:Dictionary=layout.iceMachine
	object_id=site.id
	unit=Node3D.new()
	unit.name="IceMachine"
	view.dressing.add_child(unit)
	unit.position=Vector3(site.x+site.width*.5,0.,site.y+site.height*.5)*.5
	unit.rotation.y=-deg_to_rad(float(site.rotation))
	var base:=Vector3(.159,.794,-.023)
	var faucet:=Vector3(-.309,.794,.062)
	outlet=faucet+Vector3.UP*.242
	drop=.193
	_attach("CubedIce",base,_cabinet())
	_attach("Plumbing",Vector3.ZERO,_assembly(base,faucet))
	var frame:=unit.transform
	point=frame*(base+Vector3(0.,.2,.227))
	bounds=frame*AABB(base+Vector3(-.302,.003,-.222),Vector3(.604,.733,.492))
	tap=frame*outlet
	tap_bounds=frame*AABB(outlet+Vector3(-.154,-drop,-.138),Vector3(.308,drop+.075,.273))

func sync(view,data:Dictionary) -> void:
	if not data.get("bar",{}).has("machineId"):return
	var preferred:String=data.bar.machineId
	if preferred==object_id:return
	if preferred and data.layout.get("iceMachine") and data.layout.iceMachine.id==preferred:place(view,data.layout)
	else:reset()

func stop_tap() -> void:
	if is_instance_valid(unit) and unit.has_node("Flow"):unit.get_node("Flow").free()

func run_tap(seconds:=1.8) -> void:
	if not is_instance_valid(unit) or not unit.is_inside_tree() or unit.has_node("Flow"):return
	var flow:=Node3D.new()
	flow.name="Flow"
	unit.add_child(flow)
	flow.scale=Vector3(1.,drop/(Water.TAP.y-.737),1.)
	flow.position=outlet-Water.TAP*flow.scale
	Water.mount(flow,false)
	flow.create_tween().tween_interval(maxf(.01,seconds)).finished.connect(flow.queue_free)
