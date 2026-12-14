extends "res://scripts/service_props.gd"
## Fixtures are in metres. Merge by object so an entire place setting,
## including the flatware, moves with its table in a single draw.
const INK:="222935"
const WALNUT:="522d23"
const COPPER:="b96a33"
const GOLD:="e5b764"
const PORCELAIN:="f8eacb"
const ENAMEL:="175654"
const STEEL:="9eacb1"
const TABLES:=["table-two","table-four","booth","banquette"]
const UI=preload("res://scripts/atlas_ui.gd")
var high:Node3D
var minute_hands:Array[Node3D]=[]
var hour_hands:Array[Node3D]=[]
var clock_time:=""
var receipts:Array[Node3D]=[]

func _mesh(parent:Node3D,key:String,at:=Vector3.ZERO,yaw:=0.,flat:=false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=key
	parent.add_child(node)
	node.position=at
	node.rotation.y=yaw
	if not meshes.has(key):
		var made:=_finish(key)
		var mat:=made.surface_get_material(0) as StandardMaterial3D
		mat.vertex_color_is_srgb=true
		if flat:mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	node.mesh=meshes[key]
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _box(at:Vector3,size:Vector3,tint:String,tilt:=Vector3.ZERO) -> void:
	_part("box",at,size*.5,tint,tilt)

func _round(at:Vector3,width:float,height:float,tint:String) -> void:
	_part("disk",at,Vector3(width,height,width)*.5,tint)

# Revolve an enamel or metal section. The profile can turn back under a
# rim so that a fixture seen from below has a real underside.
func _profile(at:Vector3,rings:Array,tints:Array,steps:=24) -> void:
	for i in range(1,rings.size()):
		var a:Vector2=rings[i-1]
		var b:Vector2=rings[i]
		var slope:=Vector2(a.y-b.y,b.x-a.x).normalized()
		var tint:=Color(tints[i-1])
		for j in steps:
			for k in [0,1,2,2,1,3]:
				var angle:float=TAU*(j+(k&1))/steps
				var radial:=Vector3(sin(angle),0,cos(angle))
				var section:=a if k<2 else b
				surface.set_color(tint)
				surface.set_normal(radial*slope.x+Vector3.UP*slope.y)
				surface.add_vertex(at+radial*section.x+Vector3.UP*section.y)

func _pendant(parent:Node3D,point:Vector3,finish:String) -> void:
	var key:="Pendant-"+finish
	if not meshes.has(key):
		_start()
		_round(Vector3(0,.472,0),.148,.026,INK)
		_round(Vector3(0,.453,0),.086,.018,GOLD)
		_round(Vector3(0,.337,0),.011,.235,INK)
		_round(Vector3(0,.215,0),.048,.075,COPPER)
		_round(Vector3(0,.199,0),.076,.02,GOLD)
		_profile(Vector3.ZERO,[Vector2(.037,.186),Vector2(.082,.174),Vector2(.131,.147),
			Vector2(.178,.099),Vector2(.219,.03),Vector2(.239,.021),Vector2(.239,.003),
			Vector2(.229,0),Vector2(.208,.009),Vector2(.161,.07),Vector2(.09,.094)],
			[GOLD,finish,finish,finish,COPPER,GOLD,INK,PORCELAIN,PORCELAIN,GOLD],32)
	_mesh(parent,key,point)
	if not meshes.has("FrostedGlass"):
		_start()
		_part("ball",Vector3(0,.063,0),Vector3(.099,.085,.099),"fff1be")
	_mesh(parent,"FrostedGlass",point,0.,true)

func _ceiling(view,layout:Dictionary,cells:Dictionary) -> void:
	# A single ceiling mesh replaces separate grid tiles in worker view
	# and a second, incompatible ceiling in guest view.
	var width:float=view.map_size.x
	var depth:float=view.map_size.y
	var h:float=view.WALL_HEIGHT
	for key in ["CofferedCeiling","Diffusers"]:meshes.erase(key)
	_start()
	_box(Vector3(width*.5,h+.032,depth*.5),Vector3(width+.032,.068,depth+.032),"f1ddbc")
	for x in range(1,ceili(width),2):
		_box(Vector3(x,h-.018,depth*.5),Vector3(.096,.057,depth),WALNUT)
		_box(Vector3(x,h-.048,depth*.5),Vector3(.067,.009,depth),"995935")
	for z in range(1,ceili(depth),2):
		_box(Vector3(width*.5,h-.009,z),Vector3(width,.026,.067),"a46f4a")
	var lights:Array[Vector3]=[]
	for x in range(4,int(layout.width),6):
		for z in range(3,int(layout.height),6):
			var section:String=cells.get(Vector2i(x,z),"")
			if section!="kitchen":continue
			var p:=Vector3(x*.5,h-.05,z*.5)
			lights.append(p)
			_box(p,Vector3(.872,.066,.302),"718387")
			_box(p+Vector3.DOWN*.034,Vector3(.837,.015,.27),INK)
	_mesh(high,"CofferedCeiling")
	if lights:
		_start()
		for p in lights:
			for side in [-1.,1.]:_box(p+Vector3(0,-.047,.062*side),Vector3(.786,.021,.101),"fff4d7")
		_mesh(high,"Diffusers",Vector3.ZERO,0.,true)

func _setting(p:Vector3,side:float,small:bool) -> void:
	# Use the outside edge opposite the guest's glass. The cleared centre
	# remains free for the actual meal, menu and table checks.
	var span:=.163 if small else .245
	var cloth:=p+Vector3(0,.7505,0)
	_box(cloth,Vector3(span,.002,.316),"4b3025")
	_box(cloth+Vector3.UP*.001,Vector3(span-.006,.002,.309),"b98047")
	_box(cloth+Vector3.UP*.002,Vector3(span-.011,.002,.305),"e4ca9c")
	var n:=p+Vector3(0,.756,side*.133)
	_box(n,Vector3(.144,.006,.047),ENAMEL)
	_box(n+Vector3.UP*.004,Vector3(.136,.004,.041),"317570")
	for offset in [-.055,.055]:
		_box(n+Vector3(offset,.0065,0),Vector3(.003,.001,.04),PORCELAIN)
	# Fork and spoon. Keep distinct tines even at the closest guest FOV.
	for sw in [-1,1]:
		var handle:=n+Vector3(-.022*side,.009,sw*.009)
		_box(handle,Vector3(.103,.003,.006),STEEL)
		_box(handle+Vector3(0,.0016,.001),Vector3(.097,.001,.002),PORCELAIN)
		var head:=n+Vector3(.047*side,.009,sw*.009)
		if sw<0:
			_box(head-Vector3(.017*side,0,0),Vector3(.014,.003,.014),STEEL)
			for j in 4:_box(head+Vector3(0,0,(j-1.5)*.004),Vector3(.023,.002,.002),PORCELAIN)
		else:_part("ball",head,Vector3(.021,.004,.009),"dae3df")
	_box(n-Vector3(.018*side,-.012,0),Vector3(.011,.003,.047),GOLD)

func _shakers(p:Vector3) -> void:
	_box(p+Vector3.UP*.006,Vector3(.074,.012,.139),WALNUT)
	_box(p+Vector3.UP*.013,Vector3(.07,.003,.134),GOLD)
	for direction in [-1.,1.]:
		var q:=p+Vector3(0,.015,direction*.033)
		_round(q+Vector3.UP*.005,.051,.009,STEEL)
		_round(q+Vector3.UP*.043,.047,.075,PORCELAIN if direction<0. else "473031")
		_round(q+Vector3.UP*.081,.047,.012,INK)
		_round(q+Vector3.UP*.089,.043,.009,GOLD)
		for j in 4:_round(q+Vector3(sin(j*PI*.5)*.009,.094,cos(j*PI*.5)*.009),.004,.001,INK)

func _table(model:Node3D,obj:Dictionary) -> void:
	var id:String=obj.definitionId
	# Owner-selected centrepieces and alternate circular tops use their
	# own footprint. Never duplicate a place setting or cover a socket.
	if obj.get("tabletop",{}).get("sku") or (id=="table-two" and obj.get("variant")=="alternate"):return
	var key:="Setting-"+id
	if not meshes.has(key):
		_start()
		match id:
			"table-two":
				for side in [-1.,1.]:_setting(Vector3(-side*.116,0,0),side,true)
			"table-four","booth":
				for side in [-1.,1.]:
					for z in [-1.,1.]:
						_setting(Vector3(-side*(.23 if id=="booth" else .255),0,z*.214),side,false)
				_shakers(Vector3(0,.749,0))
			"banquette":
				for side in [-1.,1.]:
					var p:=Vector3(.516*side,.749,-.012)
					_shakers(p)
	_mesh(model,key)

func _hood(point:Vector3,yaw:float) -> void:
	if not meshes.has("Extractor"):
		_start()
		_box(Vector3(0,2.445,0),Vector3(.747,.412,.498),"748491")
		for y in [2.332,2.565]:_box(Vector3(0,y,0),Vector3(.766,.034,.516),"475763")
		_box(Vector3(0,2.229,0),Vector3(1.312,.166,.649),"78828a")
		_box(Vector3(0,2.134,0),Vector3(1.464,.164,.794),STEEL)
		_box(Vector3(0,2.043,0),Vector3(1.478,.061,.813),"4c5760")
		_box(Vector3(0,2.02,0),Vector3(1.486,.027,.824),"d4dcdf")
		_box(Vector3(0,2.003,0),Vector3(1.38,.024,.742),INK)
		for side in [-1.,1.]:
			_box(Vector3(.483*side,2.112,.399),Vector3(.288,.077,.016),"425560")
			for i in 4:
				_box(Vector3(.483*side+(i-1.5)*.058,2.115,.409),Vector3(.039,.03,.012),"90dfb6" if i==0 else "95a4ae")
		for i in 26:
			_box(Vector3((i-12.5)*.049,1.986,-.044),Vector3(.028,.034,.517),"82939b",Vector3(0,0,-.41))
	_mesh(high,"Extractor",point,yaw)
	if not meshes.has("TaskLight"):
		_start()
		_box(Vector3(0,1.987,.297),Vector3(1.164,.018,.063),"fff6d4")
	_mesh(high,"TaskLight",point,yaw,true)

func _fountain(model:Node3D) -> void:
	if not meshes.has("Fountain"):
		_start()
		# Keep the existing cups on the left, clear of the drip tray.
		_box(Vector3(.191,1.057,-.232),Vector3(.354,.034,.266),INK)
		_box(Vector3(.191,1.075,-.224),Vector3(.341,.011,.229),STEEL)
		for i in 14:_box(Vector3(.044+.022*i,1.082,-.188),Vector3(.01,.006,.132),INK)
		_box(Vector3(.191,1.227,-.327),Vector3(.348,.329,.086),"576575")
		_box(Vector3(.191,1.406,-.237),Vector3(.37,.101,.245),INK)
		_box(Vector3(.191,1.457,-.237),Vector3(.349,.017,.222),COPPER)
		_box(Vector3(.191,1.405,-.361),Vector3(.323,.073,.006),ENAMEL)
		for i in 8:
			_box(Vector3(.191,1.135+.021*i,-.371),Vector3(.273,.008,.005),INK)
		for side in [-1.,1.]:
			_box(Vector3(.191+.174*side,1.232,-.327),Vector3(.005,.298,.062),"798e9a")
			for j in 5:_box(Vector3(.191+.178*side,1.132+.017*j,-.327),Vector3(.004,.008,.047),INK)
		var hues:=["cd3c27","227880","db9220","2f5989"]
		for i in 4:
			var x:=.062+i*.086
			_box(Vector3(x,1.412,-.111),Vector3(.074,.069,.008),hues[i])
			_part("disk",Vector3(x,1.415,-.104),Vector3(.019,.003,.019),PORCELAIN,Vector3(PI*.5,0,0))
			_box(Vector3(x,1.41,-.1),Vector3(.023,.006,.003),hues[i],Vector3(0,0,.35))
			_round(Vector3(x,1.345,-.172),.044,.036,STEEL)
			_round(Vector3(x,1.327,-.172),.024,.024,INK)
			_box(Vector3(x,1.237,-.253),Vector3(.029,.145,.012),"c5d1cd",Vector3(.2,0,0))
	_mesh(model,"Fountain")

func _letter(parent:Node3D,at:Vector3,word:String,size:float,reverse:=false) -> Label3D:
	var title:=Label3D.new()
	parent.add_child(title)
	title.font=UI.font(780,true)
	title.text=word
	title.font_size=64
	title.pixel_size=size/64.
	title.modulate=Color(PORCELAIN)
	title.outline_size=0
	title.position=at
	title.double_sided=false
	if reverse:title.rotation.y=PI
	return title

func _host(model:Node3D) -> void:
	if not meshes.has("HostSign"):
		_start()
		_box(Vector3(0,.783,0),Vector3(.39,.027,.084),WALNUT)
		_box(Vector3(0,.801,0),Vector3(.361,.011,.053),GOLD)
		_box(Vector3(0,.9,0),Vector3(.389,.19,.026),WALNUT)
		_box(Vector3(0,.9,0),Vector3(.373,.174,.028),GOLD)
		_box(Vector3(0,.9,0),Vector3(.363,.165,.032),ENAMEL)
		for side in [-1.,1.]:
			for x in [-.139,.139]:
				_box(Vector3(x,.9,.017*side),Vector3(.012,.012,.002),GOLD,Vector3(0,0,PI*.25))
		# A row of upright menu covers and a horizontal brass retainer.
		for i in 5:
			var x:float=-.336
			var z:float=-.024+i*.013
			_box(Vector3(x,.904+.006*(i%2),z),Vector3(.161,.266,.012),ENAMEL if i%2 else "193c3d")
			_box(Vector3(x,.908+.006*(i%2),z),Vector3(.157,.261,.005),PORCELAIN)
			_box(Vector3(x-.071,.904,z),Vector3(.005,.263,.013),GOLD)
		_box(Vector3(-.336,.812,.041),Vector3(.174,.019,.012),GOLD)
		for x in [-.417,-.255]:_box(Vector3(x,.792,.041),Vector3(.012,.044,.012),COPPER)
	var signboard:=_mesh(model,"HostSign",Vector3(0,0,-.16))
	for side in [-1.,1.]:
		_letter(signboard,Vector3(0,.9,.018*side),"Please wait\nto be seated",.043,side<0.)

func _bottle(p:Vector3,tint:String) -> void:
	_round(p+Vector3.UP*.066,.067,.132,tint)
	_round(p+Vector3.UP*.075,.068,.06,PORCELAIN)
	_round(p+Vector3.UP*.066,.069,.012,tint)
	_round(p+Vector3.UP*.137,.071,.015,INK)
	_round(p+Vector3.UP*.154,.021,.023,STEEL)
	_box(p+Vector3(.016,.168,0),Vector3(.052,.01,.016),INK)

func _prep(model:Node3D) -> void:
	if not meshes.has("Seasoning"):
		_start()
		for i in 2:_bottle(Vector3(.555+i*.092,.718,.098),"b6432a" if i==0 else "d79826")
		# A folded striped towel, beside the board and clear of the food.
		_box(Vector3(-.591,.728,.092),Vector3(.162,.027,.183),PORCELAIN)
		for i in 3:_box(Vector3(-.634+i*.012,.742,.092),Vector3(.006,.002,.183),ENAMEL)
	_mesh(model,"Seasoning")

func _shelf(p:Vector3,yaw:float) -> void:
	if not meshes.has("Shelf"):
		_start()
		for side in [-1.,1.]:
			_box(Vector3(side*.471,-.061,.018),Vector3(.041,.197,.031),INK)
			_box(Vector3(side*.471,-.09,.081),Vector3(.027,.184,.027),STEEL,Vector3(.927,0,0))
		_box(Vector3(0,0,.133),Vector3(1.205,.034,.261),STEEL)
		_box(Vector3(0,-.011,.256),Vector3(1.214,.038,.019),INK)
		for i in 3:
			var at:=Vector3(-.474+.154*i,.017,.132)
			var hue:String=["aa4933","dca148","487764"][i]
			_round(at+Vector3.UP*.122,.128,.244,hue)
			_round(at+Vector3.UP*.111,.13,.083,PORCELAIN)
			_round(at+Vector3.UP*.138,.131,.008,hue)
			_round(at+Vector3.UP*.086,.131,.004,hue)
			_round(at+Vector3.UP*.249,.138,.023,INK)
			_round(at+Vector3.UP*.264,.121,.009,GOLD)
		for i in 7:
			var y:=.029+.019*i
			_round(Vector3(.086,y,.133),.206,.018,PORCELAIN)
			_round(Vector3(.086,y+.007,.133),.211,.005,ENAMEL)
		for i in 4:
			var pos:=Vector3(.382,.073+.051*i,.131)
			_part("bowl",pos,Vector3(.113,.056,.113),PORCELAIN)
			_round(pos+Vector3.UP*.05,.224,.011,"238682")
	_mesh(high,"Shelf",p,yaw)

func _pass(model:Node3D) -> void:
	if not meshes.has("TicketRail"):
		_start()
		_box(Vector3(0,1.111,.037),Vector3(1.243,.04,.025),INK)
		_box(Vector3(0,1.115,.052),Vector3(1.234,.016,.008),STEEL)
		_box(Vector3(.618,.771,.132),Vector3(.135,.136,.134),INK)
		_box(Vector3(.618,.847,.132),Vector3(.133,.016,.131),"606f74")
		_box(Vector3(.618,.856,.12),Vector3(.108,.006,.017),INK)
		_box(Vector3(.618,.873,.121),Vector3(.093,.03,.003),PORCELAIN,Vector3(-.08,0,0))
		_box(Vector3(.66,.815,.2),Vector3(.011,.007,.003),"60e6a7")
	_mesh(model,"TicketRail")
	if receipts:return
	if not meshes.has("OrderSlip"):
		_start()
		_box(Vector3(0,0,0),Vector3(.111,.15,.003),PORCELAIN)
		_box(Vector3(0,.049,.002),Vector3(.096,.041,.002),"be4633")
		for line in 5:
			_box(Vector3(-.012,.023-.016*line,.002),Vector3(.061 if line%2 else .043,.006,.002),INK)
			_box(Vector3(.037,.023-.016*line,.002),Vector3(.011,.006,.002),INK)
	for i in 7:
		var slip:=_mesh(model,"OrderSlip",Vector3(-.49+i*.162,1.021,.045))
		_letter(slip,Vector3(0,.049,.004),"",.03)
		slip.hide()
		receipts.append(slip)

func service(data:Dictionary) -> void:
	var tickets:={}
	var loaded:={}
	var tables:={}
	for party in data.get("parties",[]):tables[party.id]=party.get("tableLabel")
	for task in data.get("tasks",[]):
		if task.get("challengeKind")=="tray" and int(task.get("phaseIndex",0))>0:loaded[task.id]=true
		if task.get("activityId")=="cook-heat-control" and task.get("partyId"):
			tickets[task.id]=tables.get(task.partyId,"")
	for row in data.get("pass",[]):
		if row.get("taskId") and not loaded.has(row.taskId):tickets[row.taskId]=row.get("table","")
	var labels:=tickets.values()
	for i in receipts.size():
		var slip:=receipts[i]
		slip.visible=i<labels.size()
		if slip.visible:
			var title:=slip.get_child(0) as Label3D
			title.text=str(labels[i]).get_slice(" ",0).left(4) if labels[i] else ""
	var local:String=data.get("shift",{}).get("service",{}).get("localTime","")
	if clock_time==local or not local.contains(":"):return
	clock_time=local
	var minute:=int(local.get_slice(":",1))
	var hour:=int(local.get_slice(":",0))%12
	for hand in minute_hands:hand.rotation.z=-TAU*minute/60.
	for hand in hour_hands:hand.rotation.z=-TAU*(hour+minute/60.)/12.

func _clock(p:Vector3,yaw:float) -> void:
	if not meshes.has("HouseClock"):
		_start()
		for ring in [[.195,.029,.02,INK],[.184,.022,.038,GOLD],[.168,.018,.047,PORCELAIN]]:
			_part("disk",Vector3(0,0,ring[2]),Vector3(ring[0],ring[1],ring[0]),ring[3],Vector3(PI*.5,0,0))
		for i in 12:
			var angle:=i*TAU/12.
			_box(Vector3(sin(angle)*.143,cos(angle)*.143,.069),Vector3(.009,.029 if i%3==0 else .013,.004),INK,Vector3(0,0,-angle))
		_part("disk",Vector3(0,0,.085),Vector3(.014,.006,.014),"a83b29",Vector3(PI*.5,0,0))
	var clock:=_mesh(high,"HouseClock",p,yaw)
	for long_hand in [true,false]:
		var length:=.128 if long_hand else .084
		var key:="Minutes" if long_hand else "Hours"
		if not meshes.has(key):
			_start()
			_box(Vector3(0,length*.43,.075 if long_hand else .08),Vector3(.008 if long_hand else .014,length,.005),INK)
		var hand:=_mesh(clock,key)
		if long_hand:minute_hands.append(hand)
		else:hour_hands.append(hand)

func _paint(coords:Array,z:float,tint:String) -> void:
	# The painted shapes occupy a local 100 x 68 print. Each layer is
	# flush with the mat, with its own depth to retain a crisp silhouette.
	var points:=PackedVector2Array()
	for i in range(0,coords.size(),2):
		points.append(Vector2(coords[i]-50.,34-coords[i+1])*.01)
	var indices:=Geometry2D.triangulate_polygon(points)
	for i in range(0,indices.size(),3):
		for k in [2,1,0]:
			var pt:=points[indices[i+k]]
			surface.set_color(Color(tint))
			surface.set_normal(Vector3.BACK)
			surface.add_vertex(Vector3(pt.x,pt.y,z))

func _sun(x:float,y:float,r:float,color:String,z:float) -> void:
	_part("disk",Vector3((x-50)*.01,(34-y)*.01,z),Vector3(r*.01,.0006,r*.01),color,Vector3(PI*.5,0,0))

func _harbor() -> void:
	_paint([0,0,100,0,100,68,0,68],.04,"edb361")
	_sun(66,20,13,"fff3cd",.042)
	_paint([0,29,22,15,41,29,55,23,81,37,100,22,100,52,0,52],.044,"d37748")
	_paint([0,38,24,27,39,34,53,31,69,37,85,28,100,34,100,51,0,51],.046,"825364")
	_paint([0,40,100,40,100,68,0,68],.048,"257c81")
	_paint([0,45,19,37,35,38,47,48,17,52,0,55],.05,"154854")
	_paint([18,40,22,17,29,17,33,40],.052,PORCELAIN)
	_paint([19,33,20,28,31,28,32,33],.054,"c54632")
	_paint([20,26,21,21,30,21,31,26],.054,"c54632")
	_paint([18,16,25,10,33,16,30,16,30,20,21,20,21,16],.056,INK)
	_paint([23,16,28,16,28,19,23,19],.058,"ffcf50")
	_paint([65,49,76,24,76,49],.052,PORCELAIN)
	_paint([78,31,87,48,78,48],.051,"e58b40")
	_paint([61,50,90,50,84,55,66,55],.054,INK)
	for i in 12:
		var x:=fmod(i*29.,61.)+29.
		var y:=fmod(i*7.,12.)+55.
		_paint([x-6,y,x+6,y,x-1,y+1],.056,"ffd28b" if i%3 else "50b6b0")
	for x in [44.,53.,81.]:
		var y:=6.+fmod(x,5.)
		_paint([x-4,y,x,y+1,x+4,y-1,x,y+3],.05,"493a44")

func _grove() -> void:
	_paint([0,0,100,0,100,68,0,68],.04,"87b9b0")
	_sun(27,21,15,"f9ce74",.042)
	_paint([0,26,27,32,58,17,100,31,100,68,0,68],.044,"3c7272")
	_paint([0,28,38,33,69,27,100,37,100,68,0,68],.046,"b1b04e")
	_paint([0,46,44,29,100,42,100,68,0,68],.048,"ecab48")
	_paint([0,39,36,41,62,52,100,46,100,68,0,68],.05,"d8643e")
	_paint([37,68,59,50,37,42,39,39,64,48,50,68],.052,"f9df99")
	for x in [26.,43.,56.]:
		var y:=24.+fmod(x,6.)
		_paint([x,y,x+13,y,x+13,y+12,x,y+12],.054,PORCELAIN)
		_paint([x-2,y,x+3,y-6,x+11,y-6,x+15,y],.056,"963e2d")
		_paint([x+5,y+5,x+8,y+5,x+8,y+12,x+5,y+12],.058,INK)
	for x in [5.,14.,74.,83.,95.]:
		var tip:=3.+fmod(x,12.)
		_paint([x,tip,x+4,tip+16,x+3,45,x,52,x-3,45,x-4,tip+16],.059,"163f41")
		_paint([x,tip+2,x-1,38,x-3,28],.061,"548663")
	_paint([0,49,12,45,27,49,47,61,38,68,0,68],.063,"244d45")
	_paint([55,68,70,51,82,47,100,53,100,68],.063,"244d45")

func _print(p:Vector3,yaw:float,variant:int) -> void:
	if not meshes.has("WalnutFrame"):
		_start()
		_box(Vector3.ZERO,Vector3(1.215,.895,.064),"321f1b")
		_box(Vector3(0,0,.031),Vector3(1.19,.87,.022),"884727")
		_box(Vector3(0,0,.035),Vector3(1.129,.809,.022),GOLD)
		_box(Vector3(0,0,.044),Vector3(1.11,.79,.012),PORCELAIN)
		_box(Vector3(0,0,.051),Vector3(1.013,.693,.006),INK)
	var frame:=_mesh(high,"WalnutFrame",p,yaw)
	var key:="Harbor" if variant==0 else "Grove"
	if not meshes.has(key):
		_start()
		if variant==0:_harbor()
		else:_grove()
	_mesh(frame,key,Vector3(0,0,.018),0.,true)

func _sconce(p:Vector3,yaw:float) -> void:
	if not meshes.has("Sconce"):
		_start()
		_part("disk",Vector3.ZERO,Vector3(.081,.021,.081),INK,Vector3(PI*.5,0,0))
		_part("disk",Vector3(0,0,.026),Vector3(.063,.014,.063),GOLD,Vector3(PI*.5,0,0))
		_box(Vector3(0,0,.096),Vector3(.023,.026,.139),COPPER)
		_round(Vector3(0,.031,.155),.063,.082,COPPER)
		_round(Vector3(0,.062,.155),.108,.022,GOLD)
		_round(Vector3(0,.25,.155),.12,.018,COPPER)
		_round(Vector3(0,.264,.155),.087,.012,INK)
	var obj:=_mesh(high,"Sconce",p,yaw)
	if not meshes.has("MilkGlass"):
		_start()
		_round(Vector3(0,.157,.155),.108,.174,"ffedc1")
	_mesh(obj,"MilkGlass",Vector3.ZERO,0.,true)

func _walls(layout:Dictionary,cells:Dictionary) -> void:
	# Only full exterior stretches, leaving doors, windows and their jambs
	# clear. Kitchen zones take open shelving instead of framed prints.
	var edges:={}
	for wall in layout.walls:
		if wall.openingType!="solid":continue
		var x:=int(wall.x)
		var z:=int(wall.y)
		var cell:=Vector2i(x,z)
		var axis:Vector2i
		var face:Vector3
		match wall.edge:
			"north" when z==0:axis=Vector2i.RIGHT;face=Vector3.BACK
			"south" when z==layout.height-1:axis=Vector2i.RIGHT;face=Vector3.FORWARD
			"west" when x==0:axis=Vector2i.DOWN;face=Vector3.RIGHT
			"east" when x==layout.width-1:axis=Vector2i.DOWN;face=Vector3.LEFT
			_:continue
		if layout.get("restroom"):
			var r:Dictionary=layout.restroom
			if Rect2i(r.x,r.y,r.width,r.height).has_point(cell):continue
		if layout.get("walkIn"):
			var cooler:Dictionary=layout.walkIn
			if Rect2i(cooler.x,cooler.y,cooler.width,cooler.height).has_point(cell):continue
		var section:String=cells.get(cell,"")
		if section not in ["dining","kitchen"]:continue
		var key:String=wall.edge+section
		if not edges.has(key):edges[key]={"axis":axis,"face":face,"section":section,"cells":{}}
		edges[key].cells[cell]=true
	var prints:=0
	var stock:=0
	for run in edges.values():
		var step:Vector2i=run.axis
		var face:Vector3=run.face
		var yaw:=atan2(face.x,face.z)
		for a:Vector2i in run.cells:
			if run.cells.has(a-step):continue
			var end:=a
			while run.cells.has(end+step):end+=step
			var length:=(Vector2(a-end).length()+1.)*.5
			var p:=Vector3(a.x+end.x+1,0,a.y+end.y+1)*.25-face*.167+Vector3.UP*1.69
			if run.section=="kitchen":
				if length>=1.83 and stock<3:
					_shelf(p+Vector3.UP*.075,yaw)
					stock+=1
				continue
			if length<2.:
				if length>=1.2:_sconce(p,yaw)
				continue
			var axis:=Vector3(step.x,0,step.y)
			if length>=3.:
				for sign in [-1.,1.]:_sconce(p+axis*sign*minf(1.89,length*.352),yaw)
			if prints==1:_clock(p,yaw)
			else:_print(p,yaw,int(prints>1)%2)
			prints+=1

func build(view,layout:Dictionary) -> void:
	high=Node3D.new()
	high.name="EyeLevelFixtures"
	view.dressing.add_child(high)
	high.visible=view.eye_view
	minute_hands.clear()
	hour_hands.clear()
	receipts.clear()
	clock_time=""
	var cells:={}
	for c in layout.cells:cells[Vector2i(c.x,c.y)]=c.get("roomTag","")
	_ceiling(view,layout,cells)
	_walls(layout,cells)
	var lights:Array[Vector3]=[]
	for obj in layout.objects:
		if obj.definitionId in ["pendants","pendant-light"] and view.placed.has(obj.id):
			lights.append(view.placed[obj.id].position)
	for obj in layout.objects:
		var model:=view.placed.get(obj.id) as Node3D
		if not model:continue
		if obj.definitionId in TABLES:
			_table(model,obj)
			if lights.any(func(p:Vector3):return p.distance_squared_to(model.position)<.81):continue
			var finish:=ENAMEL if obj.definitionId in ["table-two","table-four"] else "9d402f"
			_pendant(high,model.position+Vector3.UP*2.165,finish)
		elif obj.definitionId=="range":_hood(model.position,model.rotation.y)
		elif obj.get("variant")!="alternate":
			match obj.definitionId:
				"host-stand":_host(model)
				"service-station":_fountain(model)
				"prep":_prep(model)
				"pass":_pass(model)
