extends "res://scripts/service_props.gd"
## One plumbed ice maker per kitchen. It shares the host fixture's
## footprint and approach, even on an older floor with no spare tiles.
const Water=preload("res://scripts/home_water.gd")
const STEEL:="879daa"
const EDGE:="c3d8dc"
const BRIGHT:="edfffc"
const INDIGO:="163d53"
const DARK:="102739"
const AQUA:="57e4ec"
# Match the kitchen host order in bar-ice.ts for editor and street previews.
const HOSTS:=["three-comp-sink","dish-machine","dish-machine-high-temp","prep","prep-table-refrigerated","service-station","bar-well"]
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
	# Older layouts sometimes have a pit and no sink. A compact side
	# basin gives them a real tap without taking another worker's tile.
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

func _assembly(key:String,base:Vector3,sink:bool,faucet:Vector3,bottom:float) -> Mesh:
	if meshes.has(key):return meshes[key]
	_start()
	var shelf:=base
	if not sink:
		_basin(faucet)
		shelf.x=(base.x+.3+faucet.x-.151)*.5
	var span:float=.617 if sink else base.x+.3-faucet.x+.155
	_panel(shelf-Vector3.UP*.012,span,.032,.446,STEEL)
	_panel(shelf+Vector3(0.,-.015,.22),span,.033,.009,EDGE)
	for side:float in [-1.,1.]:
		var foot:=shelf+Vector3(side*(span*.5-.047),-.02,-.176)
		_pipe(Vector3(foot.x,bottom,foot.z),foot,.023,EDGE)
		_pipe(foot-Vector3.UP*.122,foot+Vector3(0.,0.,.26),.014,STEEL)
		_part("button",Vector3(foot.x,bottom+.018,foot.z),Vector3(.036,.019,.036),INDIGO)
	var lead:=base+Vector3(-.307,.178,-.16)
	_pipe(lead,lead-Vector3.UP*.216,.009,BLUE)
	_pipe(lead,lead+Vector3.RIGHT*.06,.011,BRASS)
	return _textured(key,"steel")

func _attach(name:String,at:Vector3,shape:Mesh) -> void:
	var mesh:=MeshInstance3D.new()
	mesh.name=name
	mesh.position=at
	mesh.mesh=shape
	unit.add_child(mesh)

func place(view,layout:Dictionary,preferred:="") -> void:
	reset()
	var best:=HOSTS.size()
	for obj in layout.objects:
		if not view.placed.has(obj.id):continue
		var score:=HOSTS.find(obj.definitionId)
		if obj.id==preferred:
			object_id=obj.id
			break
		if score<0 or score>=best or obj.get("state")=="broken" or obj.get("wear",0)>=100:continue
		if layout.has("interactionPoints") and not layout.interactionPoints.get(obj.id):continue
		object_id=obj.id
		best=score
	if not object_id:return
	var host:Node3D=view.placed[object_id]
	unit=Node3D.new()
	unit.name="IceMachine"
	host.add_child(unit)
	var key:String=host.get_meta("model_key")
	var entry:Dictionary=view.library.index[key]
	var sink:bool=entry.id=="three-comp-sink" or str(entry.id).ends_with("-pot-wash-sink")
	var half_width:=float(entry.footprint[0])*.25
	var base:=Vector3(half_width-.346,maxf(1.16,float(entry.max[2])+.061),-.023)
	if sink:base.y=.996
	elif entry.id=="bar-well":base.y=1.63
	if entry.footprint[1]<2 or half_width<=.5:unit.scale=Vector3(.91,1.,.8)
	var faucet:=Vector3(base.x-.531,base.y,.034)
	if sink:
		outlet=Vector3(0.,1. if key.ends_with("-alt") else .9,-.032)
		drop=outlet.y-.622
	else:
		outlet=faucet+Vector3.UP*.242
		drop=.193
	_attach("CubedIce",base,_cabinet())
	var bottom:=.664 if sink else minf(base.y-.055,float(entry.max[2])-.012)
	_attach("Plumbing",Vector3.ZERO,_assembly(key,base,sink,faucet,bottom))
	var frame:=host.transform*unit.transform
	point=frame*(base+Vector3(0.,.2,.227))
	bounds=frame*AABB(base+Vector3(-.302,.003,-.222),Vector3(.604,.733,.492))
	tap=frame*outlet
	tap_bounds=frame*AABB(outlet+Vector3(-.154,-drop,-.32 if sink else -.138),Vector3(.308,drop+(.31 if sink else .075),.502 if sink else .273))

func sync(view,data:Dictionary) -> void:
	if not data.get("bar",{}).has("machineId"):return
	var preferred:String=data.bar.machineId
	if preferred==object_id:return
	if preferred and view.placed.has(preferred):place(view,data.layout,preferred)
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
