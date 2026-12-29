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
const COWL_Z:=-1.15
const DOOR_CENTER=.598
const DOOR_WIDTH=1.192
const SHUT_Z=HINGE_Z+DOOR_CENTER+DOOR_WIDTH*.5
const PILLAR_Z=SHUT_Z+.051
const SWING=1.04
var material:=ShaderMaterial.new()
const Cluster=preload("res://scripts/car_instruments.gd")
const Navigation=preload("res://scripts/car_navigation.gd")
const Devices=preload("res://scripts/personal_devices.gd")
const Mirrors=preload("res://scripts/car_mirrors.gd")
const Audio=preload("res://scripts/car_audio.gd")
var cluster:Cluster
var navigation:Navigation
var mirrors:Mirrors
var audio:Audio
const Media=preload("res://scripts/car_media.gd")
var media:Media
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
var pane_height:=.648
var rake:=.31
var frame:Dictionary={}
var window_drop:=[0.,0.]
var cracked:=[false,false]
var phone:Navigation
var mount:Node3D
var mounted_model:=""
var fahrenheit:=false
var listener:=""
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
	body_paint=Color(preload("res://scripts/car_paint.gd").finish(view.exterior_model),.46)
	wheel=cockpit.controls
	var recipe:String=view.vehicle_recipe
	roadster=recipe=="speedster"
	pane_height=.485 if roadster else .648
	fahrenheit=view.region.begins_with("us-")
	listener=view.listener_id
	design=Design.new(recipe,view.catalog_price,view.base_price,body_paint)
	hide_color=design.leather
	inlay=design.trim
	thread=design.stitch
	accent=design.accent
	material.shader=Trim.MATERIAL
	var paint:=preload("res://runtime3d/coach_finish.gd").for_car(view.vehicle_sku)
	frame=paint.get("frame",{})
	if frame:
		# Glass bounds come from this actual trim, excluding wing mirrors,
		# roof racks and spoilers. Preserve headroom and the actor's reach.
		half=maxf(frame.half+.019,center+.428)
		roadster=frame.open
		cockpit.position.y=clampf(frame.sill-.934,-.13,.18)
		cockpit.position.z=clampf(-frame.header+.15,-.33,.14)
		pane_height=clampf(frame.roof-cockpit.position.y-.934,.492,.69)
		rake=clampf(frame.front-frame.header,.27,.56)
	material.set_shader_parameter("clear_coat",paint.gloss)
	material.set_shader_parameter("rainbow",paint.rainbow)
	const Normals=preload("res://runtime3d/normal_pages.gd")
	Normals.bind(material,Normals.TRIM)
	material.set_shader_parameter("day",day)
	lights=day<.72

# Amortize the draw batches and SVG rasterization while on the street.
# Each stage owns its nodes before yielding so cancelling midway is safe.
func build_next(view) -> bool:
	var day:float=material.get_shader_parameter("day")
	match build_step:
		0:
			dashboard=Trim.new()
			bodywork(dashboard,view.exterior_model)
		1,2:seat(dashboard,center*2.*(build_step-1))
		3,4:build_door(build_step-3)
		5:
			cluster=Cluster.new()
			instrument_panel(dashboard,day)
		6:
			navigation=Navigation.new()
			console(dashboard,day)
			if not touch_display() and view.has_navigation():install_mount(view.navigation_model())
			media=Media.new()
			add_child(media)
			media.build(dashboard,self)
			dashboard.build(self,material,"Cockpit")
			dashboard=null
		7:preload("res://scripts/car_wheel.gd").new().build(wheel,material,design)
		8:
			mirrors=Mirrors.new()
			add_child(mirrors)
			mirrors.setup(view,center,half,doors[0],doors[1],day,pane_height,rake)
		9:
			audio=Audio.new()
			add_child(audio)
			audio.setup()
		10:cluster.update(view,0.)
	build_step+=1
	return build_step>10

# Use the owned car's actual hood, stripes, ornament and finish. The front
# clip shares the staged mesh. A local material hides the rest of the shell.
func bonnet(model:Node3D) -> void:
	if frame.is_empty() or not model.has_meta("coach_material"):return
	var source:=model.find_child("body*",true,false) as MeshInstance3D
	var panel:=MeshInstance3D.new()
	panel.name="Bonnet"
	panel.mesh=source.mesh
	panel.transform=get_parent().transform.affine_inverse()*model.transform*source.transform
	var coat:ShaderMaterial=model.get_meta("coach_material").duplicate()
	# The leading edge of the dash can be farther forward than the
	# original windscreen. Clip in body coordinates at the rubber seal.
	var seal:=panel.transform.affine_inverse()*Vector3(0.,0.,COWL_Z+.008)
	coat.set_shader_parameter("bonnet",maxf(frame.front-source.position.x-.012,seal.x))
	panel.material_override=coat
	# An unaccepted invitation can prepare this hood off the street.
	# Only the installed cockpit should receive damage or tint updates.
	panel.tree_entered.connect(model.set_meta.bind("hood_material",coat),CONNECT_ONE_SHOT)
	panel.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.layers=Mirrors.MAIN_ONLY
	add_child(panel)

func bodywork(t,model:Node3D) -> void:
	bonnet(model)
	var roof:=.961+pane_height
	var foot:float=-(frame.get("front",.718)+get_parent().position.z)
	var top:=HINGE_Z+rake
	var hatch:float=-frame.get("rear",-1.29)-get_parent().position.z
	var liner:float=-frame.get("back",-1.08)-get_parent().position.z
	t.place(Vector3.ZERO)
	t.plate(Vector3(center,.095,.99),2.*half,.085,2.05,INK)
	t.plate(Vector3(center,.49,.85),2.*half,.87,.18,PAD,.05)
	t.plate(Vector3(center,.54,-.89),2.*half,.85,.14,INK)
	t.plate(Vector3(center,.943,-.68),2.*half,.125,-.68-COWL_Z,PAD,.02)
	t.plate(Vector3(center,1.009,COWL_Z+.035),2.*half-.054,.014,.039,INK,.006)
	t.plate(Vector3(center,.751,-.624),2.*half-.03,.36,.33,INK,.072)
	fascia(t)
	for side:float in [-1.,1.]:
		var x:=center+side*half
		# Seal, body-coloured A pillar and interior windscreen trim.
		t.tube(Vector3(x,.96,HINGE_Z),Vector3(x-side*.055,roof,top),.04,body_paint,12)
		t.tube(Vector3(x-side*.018,.96,HINGE_Z),Vector3(x-side*.074,roof,top),.03,INK,12)
		t.plate(Vector3(x,.55,HINGE_Z),.09,.865,.44,INK)
		t.plate(Vector3(x,.17,.61),.09,.083,1.36,body_paint)
		# Trim.plate runs from the specified Z towards the windshield.
		# One fixed quarter panel ends at the rubber seal. All leather
		# between the jambs belongs to the moving door, on both sides.
		var quarter_end:=.90 if roadster else hatch
		t.plate(Vector3(x,.558,quarter_end),.093,.816,quarter_end-SHUT_Z-.012,hide_color,.04)
		t.plate(Vector3(x,.584,SHUT_Z+.012),.087,.766,.01,INK,.024)
		if not roadster:
			t.tube(Vector3(x,.95,PILLAR_Z),Vector3(x-side*.03,roof,PILLAR_Z),.049,PAD)
			t.plate(Vector3(x-side*.027,roof,liner),.092,.067,liner-top,INK)
		else:
			# Match the twin rollover hoops of the open roadster.
			var hoop:=Vector3(center+side*center,1.05,.73)
			for k in 16:
				var a:=PI*k/16.
				var b:=PI*(k+1)/16.
				t.tube(hoop+Vector3(.19*cos(a),.31*sin(a),0.),hoop+Vector3(.19*cos(b),.31*sin(b),0.),.031,STEEL,10)
	# A recessed scuttle joins the dash to the base of the windscreen.
	t.plate(Vector3(center,.849,(foot-.87)*.5),2.*half,.185,-foot-.37,INK,.027)
	t.plate(Vector3(center,.944,foot),2.*half,.032,.074,body_paint,.014)
	t.plate(Vector3(center,roof+.022,top),2.*half-.052,.064,.112,PAD,.03)
	if not roadster:
		t.plate(Vector3(center,roof+.079,liner),2.*half,.113,liner-top,EDGE,.05)
		t.plate(Vector3(center,.77,hatch),2.*half,.37,.18,PAD,.05)
		t.plate(Vector3(center,.56,hatch-.18),2.*half,.36,hatch-.18-.85,hide_color,.08)
		if liner>1.08:
			for s:float in [-1.,1.]:
				t.plate(Vector3(center+s*center,.87,hatch-.26),.49,.45,.19,hide_color,.064)
				t.plate(Vector3(center+s*center,1.105,hatch-.256),.287,.146,.14,hide_color,.04)
		for s:float in [-1.,1.]:
			t.tube(Vector3(center+s*half,.939,hatch),Vector3(center+s*(half-.06),roof,liner),.07,hide_color)
	# Fixed panes share one lightly tinted draw. The two roll-down panes
	# remain independent children of their actual door hinges.
	var points:=PackedVector3Array()
	var indices:=PackedInt32Array()
	for z:Vector2 in [Vector2(HINGE_Z,top),Vector2(hatch,liner)]:
		if roadster and z.x>0.:continue
		var start:=points.size()
		points.append_array([Vector3(center-half,.96,z.x),Vector3(center+half,.96,z.x),
			Vector3(center+half-.055,roof,z.y),Vector3(center-half+.055,roof,z.y)])
		for i in [0,1,2,0,2,3]:indices.append(start+i)
	if not roadster:
		for s:float in [-1.,1.]:
			var x:=center+s*half
			var start:=points.size()
			points.append_array([Vector3(x,.96,PILLAR_Z),Vector3(x,.96,hatch),
				Vector3(x-s*.055,roof,liner),Vector3(x-s*.03,roof,PILLAR_Z)])
			for i in [0,1,2,0,2,3]:indices.append(start+i)
	add_child(fixed_glass(points,indices))

static func fixed_glass(points:PackedVector3Array,indices:PackedInt32Array) -> MeshInstance3D:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_INDEX]=indices
	var screen:=MeshInstance3D.new()
	screen.name="FixedPanes"
	screen.mesh=ArrayMesh.new()
	screen.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.layers=Mirrors.MAIN_ONLY
	screen.material_override=window_tint(Color("8ab3c713"))
	return screen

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
	# Set the steering angle to the actual speed digits and fitted seat.
	# The EV reads above its power bar and sports trims read below it.
	wheel.position.y=.96+.52*cluster.speed.position.y+.28*(get_parent().eye.y-1.365)
	# The fixed column runs up from below the dials. Only the hub turns.
	t.tube(Vector3(0,.787,-.605),wheel.position-wheel.basis.z*.042,.044,INK,28)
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
				t.rim(.091,.011,.008,PAD,-1.02,1.02,24,6)
		t.frame=cluster.transform
	var path:=PackedVector3Array()
	for j in 31:
		var a:=(j-15)*PI/30.
		path.append(Vector3(.221*sin(a),.127*pow(maxf(cos(a),0.),.48)-.006,0))
	if design.family not in ["glass","scuttle","wing","pod"]:
		t.sweep(path,PackedVector2Array([Vector2(-.019,-.18),Vector2(-.021,.001),Vector2(-.013,.019),Vector2(.003,.019),Vector2(.007,.004),Vector2(.003,-.174)]),INK)
	# Place the fuel gauge above the driver's outer vent, clear of the
	# rotating rim, hands, dial rings and the centre-stack phone cradle.
	t.place(Vector3(-.294,1.007,-.424),-.41,.40)
	t.plate(Vector3(0,-.024,-.078),.127,.105,.166,PAD,.022)
	t.plate(Vector3(0,0,.006),.114,.061,.013,design.chrome,.012)
	t.plate(Vector3(0,0,.012),.108,.055,.009,BLACK,.010)
	cluster.energy_panel.transform=cluster.transform.affine_inverse()*t.frame*Transform3D(Basis.from_scale(Vector3(1.13,1.13,1.)),Vector3.BACK*.018)

func touch_display() -> bool:
	return Design.built_in_tablet(design.recipe,design.price)

func has_gps() -> bool:
	return touch_display() or is_instance_valid(phone)

func install_mount(model:="slate") -> void:
	if mount or touch_display():return
	mounted_model=model if Devices.STYLES.has(model) else "slate"
	mount=Node3D.new()
	add_child(mount)
	mount.transform=Transform3D(Basis.from_euler(Vector3(-.16,-.29,0.)),Vector3(center+.035,1.084,-.489))
	mount.scale=Vector3.ONE*clampf(Devices.STYLES[mounted_model].height/.085,.88,1.25)
	var t:=Trim.new()
	t.tube(Vector3(0.,-.093,-.104),Vector3(0.,-.061,-.104),.045,INK,18)
	t.tube(Vector3(0.,-.075,-.104),Vector3(0.,0.,-.029),.014,EDGE,12)
	t.plate(Vector3(0,0,-.009),.120,.072,.025,PAD,.016)
	t.plate(Vector3(0,0,-.004),.108,.060,.008,INK,.014)
	for side in [-1.,1.]:
		t.plate(Vector3(.093*side,0,.008),.010,.049,.027,EDGE,.004)
		t.plate(Vector3(.093*side,0,.009),.009,.025,.002,accent,.004)
		t.plate(Vector3(.061*side,-.055,.008),.023,.011,.023,INK,.004)
	t.build(mount,material,"PhoneCradle")

func connect_phone() -> void:
	if phone or not mount:return
	var t:=Trim.new()
	var style:Dictionary=Devices.STYLES[mounted_model]
	t.plate(Vector3(0,0,.003),.177,.103,.008,Color(style.trim),style.curve)
	t.plate(Vector3(0,0,.006),.173,.099,.003,Color(style.inner),style.curve-.001)
	t.plate(Vector3(0,0,.007),.168,.095,.002,BLACK,style.curve-.002)
	t.tube(Vector3(-.082,0,.008),Vector3(-.082,0,.009),.002,EDGE,12)
	if mounted_model=="ridge":
		for sx in [-1.,1.]:
			for sy in [-1.,1.]:
				t.plate(Vector3(sx*.085,sy*.046,.008),.008,.012,.005,Color(style.shell),.002)
	t.build(mount,material,"Handset")
	phone=Navigation.new()
	mount.add_child(phone)
	phone.position.z=.009
	phone.scale=Vector3.ONE*.618
	phone.setup(material.get_shader_parameter("day"),accent)

func side_keys() -> bool:
	return touch_display() and design.family in ["glass","track","blade","touring"]

func button_at(i:int) -> Vector3:
	if not touch_display():return Vector3((i-1)*.091,-.17,.01)
	if side_keys():return Vector3(.19,.052-i*.052,.01)
	return Vector3((i-1)*.091,-.112,.01)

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
	# Seat each bezel in the dashboard cross-member. A tapered backing
	# joins both edges to the fascia, including the angled sports console.
	var angle:=-.30 if design.sporting else -.17 if design.wood else -.22
	navigation.position=Vector3(maxf(.506,center+.098),.934 if premium else .878,-.42)
	navigation.rotation=Vector3(-.245 if premium else -.185,angle,0.)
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
	t.plate(panel_center,width+.034,top-foot+.028,.252,hide_color,.024)
	t.plate(panel_center+Vector3.BACK*.069,width+.026,top-foot+.019,.093,inlay,.021)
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
			t.tube(Vector3(center+s*(half-.058),.98,HINGE_Z),Vector3(center+s*(half-.117),.961+pane_height,HINGE_Z+rake),.025,accent,12)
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
	t.place(Vector3(0.,.59,DOOR_CENTER),0.,-side*PI*.5)
	t.plate(Vector3.ZERO,DOOR_WIDTH,.756,.059,body_paint,.052)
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
	# Share the windshield rake and beltline with the door frame. Expose
	# only the part of the pane above its seal as it drops into the door.
	pane.position=Vector3(0.,1.289,DOOR_CENTER)
	pane.mesh=window_mesh(side,1.)
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.material_override=window_tint(Color("769cbc22"))
	door.add_child(pane)
	windows.append(pane)

static func window_tint(color:Color) -> StandardMaterial3D:
	var tint:=StandardMaterial3D.new()
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.albedo_color=color
	tint.cull_mode=BaseMaterial3D.CULL_DISABLED
	return tint

func window_mesh(side:float,amount:float) -> ArrayMesh:
	var mesh:=ArrayMesh.new()
	var bottom:=.961-1.289
	var height:=amount*pane_height
	var front:=.008+rake*(1.-amount)-DOOR_CENTER
	var top:=.008+rake-DOOR_CENTER
	var tail:=DOOR_WIDTH*.5-.002
	var vertices:=PackedVector3Array([
		Vector3(side*.003,bottom,front),Vector3(side*.003,bottom,tail),
		Vector3(-side*.024*amount,bottom+height,tail-.009*amount),
		Vector3(-side*.052*amount,bottom+height,top)])
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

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
		var drop:=1. if lowered[i] else .46 if cracked[i] else 0.
		if window_drop[i]!=drop:
			window_drop[i]=move_toward(window_drop[i],drop,dt*1.3)
			var pane:=windows[i]
			pane.visible=window_drop[i]<.998
			if pane.visible:
				pane.position.y=1.289
				pane.mesh=window_mesh(i*2.-1.,1.-window_drop[i])
			else:pane.position.y=.622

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
	if mount:
		var screen:=aim(lens,mount,.009)
		if absf(screen.x)<.1 and absf(screen.y)<.064:
			return phone.control_at(aim(lens,phone,0.)) if phone else "mount"
	var control:=media.target(aim(lens,media,.008))
	if control:return control
	p=aim(lens,navigation,.004)
	if touch_display() and absf(p.x)<.14 and absf(p.y)<.08:return navigation.control_at(aim(lens,navigation,0.))
	for i in 3:
		var button:=button_at(i)
		if absf(p.x-button.x)<.045 and absf(p.y-button.y)<.026:return ["beams","route","mute"][i]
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
		"map":return "Open Maps   ·   Scroll to zoom"
		"map_in":return "Zoom in"
		"map_out":return "Zoom out"
		"mount":return "Mount tablet for GPS" if mounted_model=="harbor" else "Mount phone for GPS"
		"mute":return "Mute radio" if media.setting else "Restore volume"
		"horn":return "Honk"
		"route":
			if view.automatic:return "Take control"
			if view.destination and view.can_auto():return "Drive automatically"
			return "Show Celsius" if media.fahrenheit else "Show Fahrenheit"
		"beams":return "Switch on low beams" if not lights else "Switch to high beams" if not high_beams else "Switch off headlights"
		"door0","door1":
			var i:=int(focus[-1])
			return ("Close" if open[i] else "Open")+(" driver’s door" if i==0 else " passenger door")
		"glass0","glass1":
			var i:=int(focus[-1])
			return ("Open halfway" if lowered[i] else "Raise" if cracked[i] else "Lower")+(" driver’s window" if i==0 else " passenger window")
	return ""

func snapshot() -> Dictionary:
	return {"radio":media.station,"cue":media.cue,"fan":media.fan,"heat":media.heat,"volume":media.setting,
		"glass0":2 if cracked[0] else int(lowered[0]),"glass1":2 if cracked[1] else int(lowered[1]),"door0":int(open[0]),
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
		cracked[i]=data["glass"+str(i)]==2

func available(view) -> String:
	var key:=target(view.lens)
	if view.ride and view.ride.rider and not media.controls.has(key) and key not in ["door1","glass1","map","map_in","map_out","mount"]:return ""
	return key

func zoom_dashboard(view,direction:int) -> bool:
	if view.arrival or view.choosing or view.hud.map_open or available(view) not in ["map","map_in","map_out"]:return false
	var nav:Navigation=navigation if touch_display() else phone
	nav.magnify(direction)
	view.orbit_delay=2.
	return true

func interact(view) -> void:
	if not view.driving or view.arrival or view.choosing or view.hud.map_open:return
	view.orbit_delay=2.
	focus=available(view)
	if media.controls.has(focus) or focus=="mute":
		press_media(view,focus)
		return
	var before:=snapshot()
	operate(view)
	sync_controls(view,before)

func press_media(view,key:String) -> void:
	var before:=snapshot()
	media.press(key)
	audio.click()
	sync_controls(view,before)

func sync_controls(view,before:Dictionary) -> void:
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
			var was_lowered:bool=lowered[i]
			lowered[i]=not was_lowered and not cracked[i]
			cracked[i]=was_lowered
			audio.click()
		"mount":
			connect_phone()
			audio.click()
			view.hud.tell("Tablet GPS connected" if mounted_model=="harbor" else "Phone GPS connected")
		"mute":
			media.press("mute")
			audio.click()
		"map":
			audio.click()
			view.hud.show_map()
		"map_in","map_out":
			zoom_dashboard(view,1 if focus=="map_in" else -1)
			audio.click()
		"route":
			audio.click()
			if view.automatic:view.manual()
			elif view.destination and view.can_auto():view.start_auto()
			else:
				media.fahrenheit=not media.fahrenheit
				media.update_labels()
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
	if media.listener!=view.listener_id:media.load_presets(view.listener_id)
	if not touch_display():
		var model:String=view.navigation_model()
		if mount and model!=mounted_model:
			mount.queue_free()
			mount=null
			phone=null
		if model and not mount:install_mount(model)
	if phone:phone.update(view)
	media.update(dt)
	animate(dt)
	cluster.update(view,dt)
	navigation.update(view)
	mirrors.update(view,dt)
	focus="" if view.arrival or view.choosing or view.hud.map_open else available(view)
	hint=action_text(view)
	var mode:="°C" if media.fahrenheit else "°F"
	if view.automatic:mode="MANUAL"
	elif view.destination and view.can_auto():mode="AUTO"
	var lamp:="HIGH" if high_beams else "LOW" if lights else "OFF"
	if labels[0].text!=lamp:labels[0].text=lamp
	if labels[1].text!=mode:labels[1].text=mode
	var aux:="MUTE" if media.setting else "SOUND"
	if labels[2].text!=aux:labels[2].text=aux
	labels[0].modulate=Cluster.HIGH if high_beams else Cluster.DIPPED if lights else Color.WHITE
	labels[1].modulate=accent if view.automatic else Color.WHITE
	labels[2].modulate=accent if not media.setting else Color.WHITE
