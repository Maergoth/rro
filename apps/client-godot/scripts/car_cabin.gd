extends Node3D
## All dimensions are in metres in the seated driver's frame. Touch targets
## share the local frames of their controls, including the swing of each door.
const Trim=preload("res://scripts/car_trim.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("101820")
const PAD=Color("202934")
const EDGE=Color("394453")
const STEEL=Color("aabac48c")
const BLACK=Color("070f17")
const HINGE_Z=-.65
const SWING=1.04
var material:=ShaderMaterial.new()
const Cluster=preload("res://scripts/car_instruments.gd")
const Navigation=preload("res://scripts/car_navigation.gd")
const Mirrors=preload("res://scripts/car_mirrors.gd")
const Audio=preload("res://scripts/car_audio.gd")
var cluster:Cluster
var navigation:Navigation
var mirrors:Mirrors
var audio:Audio
var media:=preload("res://scripts/car_media.gd").new()
var dashboard:Trim
var build_step:=0
var center:float
var half:float
var accent:=Color("62edda")
var hide_color:=Color("354254")
var inlay:=Color("6274898c")
var thread:=Color("b5c6ce")
var doors:Array[Node3D]=[]
var windows:Array[MeshInstance3D]=[]
var open:=[false,false]
var lowered:=[false,false]
var swing:=[0.,0.]
var labels:Array[Label3D]=[]
var lights:=false
var focus:=""
var hint:=""
var wheel:Node3D
var body_paint:=Color("2d67778c")
var roadster:=false
const Design=preload("res://scripts/car_design.gd")
var design:Design

func setup(view,day:float) -> void:
	var cockpit=get_parent()
	half=clampf(view.car_width*.43,.80,1.055)
	center=-cockpit.position.x
	body_paint=Color(preload("res://scripts/car_paint.gd").finish(view.exterior_model),.55)
	wheel=cockpit.controls
	var recipe:String=view.vehicle_recipe
	roadster=recipe=="speedster"
	design=Design.new(recipe,view.catalog_price,view.base_price,body_paint)
	hide_color=design.leather
	inlay=design.trim
	thread=design.stitch
	accent=design.accent
	material.shader=Trim.MATERIAL
	material.set_shader_parameter("day",day)
	lights=day<.72

# Amortize the draw batches and SVG rasterization while on the street.
# Each stage owns its nodes before yielding so cancelling midway is safe.
func build_next(view) -> bool:
	var day:float=material.get_shader_parameter("day")
	match build_step:
		0:
			dashboard=Trim.new()
			bodywork(dashboard,view.car_length)
		1,2:seat(dashboard,center*2.*(build_step-1))
		3,4:build_door(build_step-3)
		5:
			cluster=Cluster.new()
			instrument_panel(dashboard,day)
		6:
			navigation=Navigation.new()
			console(dashboard,day)
			add_child(media)
			media.build(dashboard,self)
			dashboard.build(self,material,"Cockpit")
			dashboard=null
		7:preload("res://scripts/car_wheel.gd").new().build(wheel,material,design)
		8:
			mirrors=Mirrors.new()
			add_child(mirrors)
			mirrors.setup(view,center,half,doors[0],doors[1],day)
		9:
			audio=Audio.new()
			add_child(audio)
			audio.setup()
		10:cluster.update(view,0.)
	build_step+=1
	return build_step>10

func bodywork(t,car_length:float) -> void:
	t.place(Vector3.ZERO)
	t.plate(Vector3(center,.095,.99),2.*half,.085,2.05,INK)
	t.plate(Vector3(center,.49,.85),2.*half,.87,.18,PAD,.05)
	t.plate(Vector3(center,.54,-.89),2.*half,.85,.14,INK)
	t.plate(Vector3(center,.943,-.68),2.*half,.125,.47,PAD,.05)
	t.plate(Vector3(center,.751,-.624),2.*half-.03,.36,.33,INK,.072)
	fascia(t)
	for side:float in [-1.,1.]:
		var x:=center+side*half
		# Windscreen seal, painted hood crease, fixed pillars and door frame.
		t.tube(Vector3(x,.96,-.718),Vector3(x-side*.055,1.624,-.335),.038,INK,10)
		t.tube(Vector3(x-side*.017,.96,-.704),Vector3(x-side*.073,1.624,-.324),.026,EDGE,10)
		t.tube(Vector3(x-side*.36,.936,-1.09),Vector3(x-side*.41,.872,-car_length*.478),.011,body_paint)
		t.plate(Vector3(x,.55,-.644),.09,.865,.44,INK)
		t.plate(Vector3(x,.534,.9),.088,.853,.36,hide_color)
		t.plate(Vector3(x,.17,.61),.09,.083,1.36,body_paint)
		if not roadster:
			t.tube(Vector3(x,.9,.595),Vector3(x-side*.03,1.635,.595),.059,PAD)
			t.plate(Vector3(x-side*.027,1.597,.82),.092,.067,1.16,INK)
	t.place(Vector3(center,.92,-1.055),-.058)
	t.plate(Vector3.ZERO,2.*half,.058,car_length*.5-1.05,body_paint,.022)
	t.place(Vector3.ZERO)
	t.plate(Vector3(center,1.638,-.292),2.*half-.052,.085,.112,PAD,.032)
	if not roadster:
		t.plate(Vector3(center,1.676,.92),2.*half,.113,1.28,EDGE,.05)

func seat(t,x:float) -> void:
	t.place(Vector3(x,0.,.34))
	t.plate(Vector3(0,.277,.13),.454,.265,.383,INK,.05)
	t.plate(Vector3(0,.416,.154),.494,.116,.552,hide_color,.048)
	t.place(Vector3(x,.45,.511),.17)
	t.plate(Vector3(0,.299,0),.483,.727,.142,hide_color,.086)
	# Front of a backrest faces the windshield.
	t.place(t.frame.origin,-.17,PI)
	t.plate(Vector3(0,.28,.155),.351,.545,.067,PAD,.07)
	if design.luxury or design.grade>=3:
		for j in 5:
			for i in 8:
				t.place(Vector3(x,.45,.511),-.17,PI,PI*.25)
				var at:=Basis(Vector3.BACK,-PI*.25)*Vector3((j-2)*.056,.112+i*.056,.159)
				t.plate(at,.038,.038,.014,hide_color,.007)
		t.place(Vector3(x,.45,.511),-.17,PI)
	else:
		for j in 8:
			t.plate(Vector3(0,.08+j*.059,.16),.274,.057,.025,EDGE,.029)
	for s:float in [-1.,1.]:
		t.plate(Vector3(s*.206,.28,.186),.108,.62,.144,hide_color,.052)
		t.tube(Vector3(s*.192,.043,.186),Vector3(s*.192,.521,.186),.0016,thread)
		t.tube(Vector3(s*.074,.6,.088),Vector3(s*.074,.76,.088),.009,STEEL)
	t.plate(Vector3(0,.836,.189),.29,.222,.18,hide_color,.055)
	t.plate(Vector3(0,.841,.195),.224,.154,.01,PAD,.048)

func vent(t,x:float,y:float,z:float,width:float) -> void:
	if design.tube_vent and width<.31 and z<-.1:
		var radius:=minf(width*.46,.064)
		var p:=Vector3(x,y,z)
		for j in 2:
			t.tube(p+Vector3.FORWARD*.038,p+Vector3.BACK*(.004*j),radius-j*.007,design.chrome if j==0 else BLACK,32)
		for j in range(-3,4):
			t.plate(p+Vector3(0,j*.012,.008),sqrt(maxf(.00001,pow(radius-.009,2)-pow(j*.012,2)))*2.,.005,.008,EDGE)
		t.plate(p+Vector3.BACK*.011,.034,.009,.012,design.chrome)
		return
	t.plate(Vector3(x,y,z),width,.076,.04,design.chrome,.023)
	t.plate(Vector3(x,y,z+.003),width-.009,.067,.018,BLACK,.019)
	for j in range(-2,3):
		t.plate(Vector3(x,y+j*.011,z+.007),width-.022,.004,.005,EDGE)
	t.plate(Vector3(x,y,z+.01),.036,.009,.011,STEEL)

func instrument_panel(t,day:float) -> void:
	t.place(Vector3.ZERO)
	vent(t,(center-half-.198)*.5,.89,-.581,half-center-.258)
	vent(t,center+half-.15,.89,-.581,.163)
	# A continuous double return over the dials with a shadowed inner lip.
	add_child(cluster)
	cluster.setup(day,accent,design.recipe,design.price)
	cluster.position=Vector3(0,.959,-.553)
	cluster.scale=Vector3(.87,.90,1.)
	cluster.rotation.x=-.29
	t.frame=cluster.transform
	t.plate(Vector3(0,-.02,-.013),.451,.247,.195,PAD,.063)
	t.plate(Vector3(0,0,-.007),.408,.199,.039,design.chrome,.049)
	t.plate(Vector3(0,0,-.003),.399,.19,.01,BLACK,.046)
	if not cluster.digital and design.family in ["twin","scuttle","wing","touring","blade","cage","track"]:
		for s:float in [-1.,1.]:
			t.frame=cluster.transform
			t.frame.origin+=t.frame.basis.x*s*.103
			t.rim(.082,.005,.006,design.chrome,-PI,PI,48,8)
			if design.family in ["twin","cage","blade"]:
				t.rim(.091,.011,.008,PAD,-1.72,1.72,24,6)
		t.frame=cluster.transform
	var path:=PackedVector3Array()
	for j in 31:
		var a:=(j-15)*PI/30.
		path.append(Vector3(.221*sin(a),.127*pow(maxf(cos(a),0.),.48)-.006,0))
	if design.family not in ["glass","scuttle","wing","pod"]:
		t.sweep(path,PackedVector2Array([Vector2(-.019,-.18),Vector2(-.021,.001),Vector2(-.013,.019),Vector2(.003,.019),Vector2(.007,.004),Vector2(.003,-.174)]),INK)

func touch_display() -> bool:
	return design.luxury or design.family=="glass"

func side_keys() -> bool:
	return touch_display() and design.family in ["glass","track","blade","touring"]

func button_at(i:int) -> Vector3:
	if not touch_display():return Vector3((i-1)*.091,-.17,.008)
	if side_keys():return Vector3(.19,.052-i*.052,.008)
	return Vector3((i-1)*.091,-.112,.008)

func console(t,day:float) -> void:
	t.place(Vector3(center,.32,.43))
	t.plate(Vector3.ZERO,.231,.323,1.27,PAD,.033)
	t.plate(Vector3(0,.174,-.012),.219,.084,.389,hide_color,.039)
	t.place(Vector3(center,.493,-.23),-PI*.5)
	t.plate(Vector3.ZERO,.213,.384,.02,inlay,.033)
	for j in 2:
		t.plate(Vector3(0,j*.141-.067,.008),.121,.121,.013,STEEL,.06)
		t.plate(Vector3(0,j*.141-.067,.011),.11,.11,.011,BLACK,.055)
		t.plate(Vector3(0,j*.141-.067,.012),.081,.081,.013,INK,.04)
	add_child(navigation)
	var premium:=touch_display()
	navigation.position=Vector3(maxf(.547,center+.171),.957 if premium else .902,-.437)
	navigation.rotation=Vector3(-.325,-.385,0.)
	navigation.scale=Vector3.ONE*(minf(1.14,design.screen_scale) if premium else 1.)
	t.frame=navigation.transform
	var housing:=Vector3(.048,0.,0.) if side_keys() else Vector3(0,-.031,0.)
	var width:=.397 if side_keys() else .335
	var span:=.19 if side_keys() else .243
	if not premium:
		housing=Vector3(0,-.065,0)
		span=.289
		width=.365
	# One continuous centre stack, with a lip, recessed face and ventilation.
	var foot:=-.339 if premium else -.21
	var top:=housing.y+span*.5
	var panel_center:=Vector3(housing.x,(foot+top)*.5,-.111)
	t.plate(panel_center,width+.034,top-foot+.028,.215,PAD,.024)
	t.plate(panel_center+Vector3.BACK*.095,width+.016,top-foot+.012,.021,design.chrome,.017)
	t.plate(panel_center+Vector3.BACK*.101,width+.008,top-foot+.006,.014,BLACK,.014)
	if premium:
		t.plate(Vector3(0,0,-.003),.266,.154,.006,EDGE)
		navigation.setup(day,accent)
	else:
		vent(t,0.,.051,.004,width-.052)
		navigation.radio_only()
	for i in 3:
		var pos:=button_at(i)
		var bezel:=design.chrome if design.wood or design.family=="wing" else EDGE
		if design.family=="glass":bezel=Color(accent,.0)
		t.plate(pos-Vector3.BACK*.004,.085,.046,.016,bezel,.011)
		t.plate(pos-Vector3.BACK*.002,.08,.042,.008,inlay if design.sporting else PAD,.009)
		var label:=Label3D.new()
		label.font=UI.font(795)
		label.outline_size=0
		label.font_size=60
		label.pixel_size=.000263
		label.position=pos
		label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		navigation.add_child(label)
		labels.append(label)

func fascia(t) -> void:
	var width:=2.*half
	var x:=center+half*.53
	var capacity:=half*.67
	var chrome:Color=design.chrome
	var family:String=design.family
	var band:=.134 if design.wood or family in ["wing","twin"] else .062
	var upholstery:=hide_color if family not in ["track","blade","slat","cage"] else PAD
	t.plate(Vector3(center,.812,-.616),width-.045,.198,.021,upholstery,.047)
	t.plate(Vector3(center,.907-band*.5,-.607),width-.06,band,.036,inlay,.014)
	t.plate(Vector3(center,.907-band,-.605),width-.068,.006,.008,chrome)
	if design.piping:t.plate(Vector3(center,.90-band,-.61),width-.07,.005,.011,Color(accent,0.))
	t.plate(Vector3(center,.934,-.594),width-.024,.07,.113,PAD,.029)
	if design.luxury or design.grade>=2:
		for j in int(width/.014)-10:
			t.tube(Vector3(center-half+.07+j*.014,.929,-.593),Vector3(center-half+.078+j*.014,.929,-.593),.00075,thread,4)
	match family:
		"pod":
			t.plate(Vector3(x,.83,-.593),capacity,.125,.042,INK,.044)
			t.plate(Vector3(x,.809,-.557),capacity,.028,.043,EDGE,.012)
			t.plate(Vector3(x,.826,-.552),capacity-.035,.008,.013,body_paint)
		"utility","cage":
			# Bolted passenger handhold with a recessed grip.
			var rail:=accent if family=="cage" else EDGE
			t.tube(Vector3(x-.22,.812,-.5),Vector3(x+.22,.812,-.5),.023,rail,12)
			for sign_x:float in [-1.,1.]:
				t.tube(Vector3(x+sign_x*.247,.812,-.622),Vector3(x+sign_x*.207,.812,-.502),.023,rail)
				t.plate(Vector3(x+sign_x*.23,.812,-.582),.072,.117,.034,INK,.016)
				for sign_y:float in [-1.,1.]:
					t.tube(Vector3(x+sign_x*.23,.812+sign_y*.041,-.59),Vector3(x+sign_x*.23,.812+sign_y*.041,-.576),.008,chrome,6)
			for j in 19:
				t.tube(Vector3(x-.15+j*.016,.812,-.5),Vector3(x-.139+j*.016,.812,-.5),.026,INK,12)
		"timber","scuttle","touring":
			for h:float in [.9,.78]:
				t.plate(Vector3(center,h,-.604),width-.1,.005,.008,chrome)
			if family=="timber":
				for j in 7:t.plate(Vector3(x+.086+j*.015,.844,-.602),.006,.074,.012,INK)
			if family=="touring":
				t.plate(Vector3(x,.753,-.587),capacity,.029,.042,hide_color)
				t.tube(Vector3(x-capacity*.46,.747,-.586),Vector3(x+capacity*.46,.747,-.586),.0012,thread)
		"wing":
			for j in 4:t.plate(Vector3(x,.823+j*.019,-.598),capacity-j*.071,.007,.02,chrome)
			t.plate(Vector3(center,.951,-.601),width-.05,.033,.022,body_paint,.014)
		"twin":
			for j in 12:t.plate(Vector3(x-.083+j*.021,.839,-.599),.012,.084,.014,INK,.006)
			for y:float in [.784,.895]:t.plate(Vector3(x,y,-.601),.324,.005,.01,chrome)
		"slat","glass":
			t.plate(Vector3(center,.859,-.592),width-.083,.091,.03,BLACK,.014)
			for j in 6:t.plate(Vector3(center,.833+j*.011,-.586),width-.12,.004,.019,EDGE)
			t.plate(Vector3(center,.899,-.584),width-.09,.006,.02,Color(accent,0.))
		"blade","track":
			var points:=PackedVector3Array([Vector3(center,.738,-.57),Vector3(x-.12,.749,-.571),Vector3(x+.06,.861,-.57),Vector3(center+half-.1,.86,-.57)])
			t.sweep(points,PackedVector2Array([Vector2(-.032,-.072),Vector2(-.017,0),Vector2(.014,0),Vector2(.03,-.072)]),inlay)
			t.sweep(points,PackedVector2Array([Vector2(0,.002),Vector2(.005,.002),Vector2(.005,.005),Vector2(0,.005)]),Color(accent,0.))
	# Rally tubing, stepped sports binnacles and tinted vintage visors.
	if family=="cage":
		for s:float in [-1.,1.]:
			t.tube(Vector3(center+s*(half-.058),.98,-.711),Vector3(center+s*(half-.117),1.625,-.334),.025,accent,12)
	if family=="wing":
		for s:float in [-1.,1.]:
			t.plate(Vector3(center+s*half*.5,1.571,-.3),half*.68,.132,.036,hide_color,.038)

func build_door(i:int) -> void:
	var side:=i*2.-1.
	var door:=Node3D.new()
	doors.append(door)
	add_child(door)
	door.position=Vector3(center+side*half,0.,HINGE_Z)
	var t:=Trim.new()
	t.place(Vector3(0.,.59,.598),0.,-side*PI*.5)
	t.plate(Vector3.ZERO,1.192,.756,.059,body_paint,.052)
	t.plate(Vector3(0,-.006,.028),1.163,.721,.039,PAD,.057)
	t.plate(Vector3(0,.034,.037),1.044,.475,.034,hide_color,.072)
	t.plate(Vector3(0,.312,.053),1.151,.111,.053,INK,.037)
	t.plate(Vector3(0,.227,.047),1.026,.073,.033,inlay,.02)
	t.plate(Vector3(0,.189,.046),1.003,.006,.013,STEEL)
	if design.piping:t.plate(Vector3(0,.183,.045),1.,.004,.012,Color(accent,0.))
	t.plate(Vector3(0,.019,.108),.78,.079,.088,hide_color,.028)
	t.plate(Vector3(0,-.024,.106),.741,.012,.082,EDGE)
	t.plate(Vector3(-side*.143,.114,.051),.231,.098,.023,INK,.035)
	t.plate(Vector3(-side*.143,.115,.056),.21,.082,.013,BLACK,.035)
	t.plate(Vector3(-side*.217,.116,.077),.049,.052,.038,design.chrome,.018)
	t.plate(Vector3(-side*.153,.119,.082),.153,.031,.021,STEEL,.015)
	t.plate(Vector3(-side*.139,.122,.083),.116,.01,.008,Color("e8eaee92"))
	# Power glass rocker with a recessed window glyph.
	t.plate(Vector3(-side*.308,.11,.047),.074,.082,.026,INK,.015)
	t.plate(Vector3(-side*.308,.11,.052),.059,.066,.009,EDGE)
	t.plate(Vector3(-side*.308,.11,.055),.035,.027,.005,Color(accent,0.))
	t.plate(Vector3(-side*.308,.107,.057),.029,.023,.005,PAD)
	for j in 53:
		t.plate(Vector3(-.363+j*.014,.028,.109),.008,.0013,.002,thread)
	for j in 13:
		t.plate(Vector3(-side*(.316+j*.012),-.124,.042),.005,.116,.008,INK)
	t.build(door,material,"DoorTrim")
	var pane:=MeshInstance3D.new()
	var glass:=QuadMesh.new()
	glass.size=Vector2(1.165,.657)
	pane.mesh=glass
	pane.position=Vector3(side*.008,1.289,.598)
	pane.rotation.y=-side*PI*.5
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint:=StandardMaterial3D.new()
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.albedo_color=Color("769cbc22")
	tint.cull_mode=BaseMaterial3D.CULL_DISABLED
	pane.material_override=tint
	door.add_child(pane)
	windows.append(pane)

var high_beams:=false

func door_open() -> bool:
	return open[0] or open[1] or swing[0]>0. or swing[1]>0.

func move_door(i:int,amount:float) -> void:
	swing[i]=amount
	doors[i].rotation.y=(i*2.-1.)*smoothstep(0.,1.,amount)*SWING

func latch() -> void:
	if door_open():audio.door(false)
	for i in 2:
		open[i]=false
		move_door(i,0.)

func animate(dt:float) -> void:
	for i in 2:
		var target:=1. if open[i] else 0.
		if swing[i]!=target:
			move_door(i,move_toward(swing[i],target,dt*2.35))
			if swing[i]==0.:audio.door(false)
		var y:=.622 if lowered[i] else 1.289
		windows[i].position.y=move_toward(windows[i].position.y,y,dt*.81)

# Ray in the local frame of a physical face. No input leaks through a
# handle, the wheel or the back of an open door.
func aim(lens:Camera3D,surface:Node3D,depth:float) -> Vector2:
	var relative:=surface.global_transform.affine_inverse()*lens.global_transform
	if relative.basis.z.z<.055 or relative.origin.z<=depth:return Vector2.INF
	var hit:=relative.origin-relative.basis.z*((relative.origin.z-depth)/relative.basis.z.z)
	return Vector2(hit.x,hit.y)

func target(lens:Camera3D) -> String:
	var p:=aim(lens,wheel,.026)
	if p.length()<.087:return "horn"
	if p.length()>.16 and p.length()<.215:return ""
	var control:=media.target(aim(lens,media,.008))
	if control:return control
	p=aim(lens,navigation,.004)
	if absf(p.x)<(.14 if touch_display() else .10) and absf(p.y)<(.08 if touch_display() else .026):return "map"
	for i in 3:
		var button:=button_at(i)
		if absf(p.x-button.x)<.045 and absf(p.y-button.y)<.026:return ["beams","route","door0"][i]
	for i in 2:
		var ray:=doors[i].global_transform.affine_inverse()*lens.global_transform
		if absf(ray.basis.z.x)<.03:continue
		var d:=(ray.origin.x-(1.-i*2.)*.06)/ray.basis.z.x
		if d<=0.:continue
		var pt:=ray.origin-ray.basis.z*d
		if pt.y>.643 and pt.y<.779 and pt.z>.206 and pt.z<.341:return "glass"+str(i)
		if pt.y>.602 and pt.y<.84 and pt.z>.341 and pt.z<.65:return "door"+str(i)
	return ""

func action_text(view) -> String:
	if media.controls.has(focus):return media.hint(focus)
	match focus:
		"map":return "Open map"
		"horn":return "Honk"
		"route":return "Open map" if view.dealer and view.dealer.seated else "Take control" if view.automatic else "Drive automatically" if view.destination else "Choose route"
		"beams":return "Switch on low beams" if not lights else "Switch to high beams" if not high_beams else "Switch off headlights"
		"door0","door1":
			var i:=int(focus[-1])
			return ("Close" if open[i] else "Open")+(" driver’s door" if i==0 else " passenger door")
		"glass0","glass1":
			var i:=int(focus[-1])
			return ("Raise" if lowered[i] else "Lower")+(" driver’s window" if i==0 else " passenger window")
	return ""

func snapshot() -> Dictionary:
	return {"radio":media.station,"cue":media.cue,"fan":media.fan,"heat":media.heat,
		"glass0":int(lowered[0]),"glass1":int(lowered[1]),"door0":int(open[0]),
		"door1":int(open[1]),"lights":2 if high_beams else int(lights)}

func restore(data:Dictionary) -> void:
	media.restore(data)
	lights=data.lights>0
	high_beams=data.lights==2
	for i in 2:
		var opening:bool=data["door"+str(i)]==1
		if opening and not open[i]:audio.door(true)
		open[i]=opening
		lowered[i]=data["glass"+str(i)]==1

func available(view) -> String:
	var key:=target(view.lens)
	if view.ride and view.ride.rider and not media.controls.has(key) and key not in ["door1","glass1"]:return ""
	return key

func interact(view) -> void:
	if not view.driving or view.arrival or view.choosing or view.hud.map_open:return
	view.orbit_delay=2.
	focus=available(view)
	var before:=snapshot()
	if media.controls.has(focus):
		media.press(focus)
		audio.click()
	else:operate(view)
	if view.ride and view.ride.peer:
		var after:=snapshot()
		for key in after:
			if after[key]!=before[key]:view.ride.control(key,after[key])

func operate(view) -> void:
	match focus:
		"door0","door1":
			if view.automatic or absf(view.speed)>.05 or (view.ride and view.ride.rider and view.ride.packet.locked):
				view.hud.tell("Stop before opening a door")
				return
			var i:=int(focus[-1])
			view.speed=0.
			open[i]=not open[i]
			if open[i]:audio.door(true)
		"glass0","glass1":
			var i:=int(focus[-1])
			lowered[i]=not lowered[i]
			audio.click()
		"map":
			audio.click()
			view.hud.show_map()
		"route":
			audio.click()
			if view.dealer and view.dealer.seated:view.hud.show_map()
			elif view.automatic:view.manual()
			elif view.destination:view.start_auto()
			else:view.hud.show_map()
		"horn":audio.horn()
		"beams":cycle_lights(view,false)

func cycle_lights(view,send:=true) -> void:
	if not view.driving or view.arrival or view.choosing or view.hud.map_open or (view.ride and view.ride.rider):return
	var level:=(int(lights)+int(high_beams)+1)%3
	lights=level!=0
	high_beams=level==2
	audio.click()
	view.hud.tell(["Headlights off","Low beams","High beams"][level])
	if send and view.ride and view.ride.peer:view.ride.control("lights",level)

func update(view,dt:float) -> void:
	media.update(dt)
	animate(dt)
	cluster.update(view,dt)
	navigation.update(view)
	mirrors.update(view,dt)
	focus="" if view.arrival or view.choosing or view.hud.map_open else available(view)
	hint=action_text(view)
	var mode:="MANUAL" if view.automatic else "AUTO" if view.destination else "MAP"
	var door:="CLOSE" if open[0] else "DOOR"
	if view.dealer and view.dealer.seated:
		mode="MAP"
	var lamp:="HIGH" if high_beams else "LOW" if lights else "OFF"
	if labels[0].text!=lamp:labels[0].text=lamp
	if labels[1].text!=mode:labels[1].text=mode
	if labels[2].text!=door:labels[2].text=door
	labels[0].modulate=Cluster.HIGH if high_beams else Cluster.DIPPED if lights else Color.WHITE
	labels[1].modulate=accent if view.automatic else Color.WHITE
	labels[2].modulate=accent if door_open() else Color.WHITE
