extends "res://scripts/service_props.gd"
## The counter keeps the enamel case and drip grille as one static mesh
## with its cold dispenser. Only the player at the machine needs moving parts.
const OFFSET:=Vector3(-.188,1.04,-.227)
const FOCUS:=Vector3(0,.276,.045)
const DIAL:=Vector3(.100,.387,.133)
const PUMP:=Vector3(-.048,.388,.139)
const CUP:=Vector3(-.043,.151,.066)
const PRESS:=Vector3(.103,.276,.076)
const DROP:=.072
const TAG:=Vector3(-.142,.287,.1)
const ENAMEL:="186269"
const BRASS:="e6aa59"
const TRIM:="fed793"
const INK:="152732"
const STEEL:="bcc8c7"
const WALNUT:="843f24"
const FRONT:=Vector3(PI*.5,0,0)

static func shell(parts_at,base:=OFFSET) -> void:
	# Lower knock drawer also encloses the two mugs in the baked shelf art.
	for row in [
		[.063,.126,.38,.295,INK],[.065,.104,.376,.299,ENAMEL],
		[.124,.01,.378,.302,BRASS],[.136,.015,.377,.301,STEEL]]:
		parts_at._part("box",base+Vector3(0,row[0],0),Vector3(row[2],row[1],row[3])*.5,row[4])
	for x in [-.094,.094]:
		parts_at._part("box",base+Vector3(x,.065,.152),Vector3(.087,.045,.004),INK)
		parts_at._part("box",base+Vector3(x,.065,.158),Vector3(.083,.041,.004),"175057")
		for side in [-1.,1.]:
			parts_at._part("disk",base+Vector3(x+side*.043,.07,.167),Vector3(.007,.007,.007),TRIM,FRONT)
		parts_at._part("disk",base+Vector3(x,.07,.176),Vector3(.005,.05,.005),BRASS,Vector3(0,0,PI*.5))
	for i in 23:
		parts_at._part("box",base+Vector3((i-11)*.015,.146,.035),Vector3(.004,.002,.096),INK)
	parts_at._part("box",base+Vector3(0,.243,-.094),Vector3(.184,.1,.054),INK)
	parts_at._part("box",base+Vector3(0,.24,-.038),Vector3(.16,.09,.003),STEEL)
	for side in [-1.,1.]:
		parts_at._part("box",base+Vector3(side*.172,.246,-.05),Vector3(.015,.101,.087),ENAMEL)
		parts_at._part("box",base+Vector3(side*.172,.246,.04),Vector3(.009,.101,.004),BRASS)
		for i in 5:
			parts_at._part("box",base+Vector3(side*.187,.231+i*.013,-.068),Vector3(.003,.003,.042),INK)
	for row in [[.329,.009,.182,.134,INK],[.338,.004,.189,.136,BRASS],[.395,.054,.19,.133,ENAMEL],
			[.449,.003,.19,.135,TRIM],[.458,.006,.187,.129,INK],[.467,.004,.174,.12,STEEL]]:
		parts_at._part("box",base+Vector3(0,row[0],-.022),Vector3(row[2],row[1],row[3]),row[4])
	for i in 12:
		parts_at._part("box",base+Vector3((i-5.5)*.026,.472,-.022),Vector3(.003,.002,.09),INK)
	for row in [[.324,.051,STEEL],[.316,.054,INK],[.309,.05,BRASS],[.301,.045,INK]]:
		parts_at._part("disk",base+Vector3(CUP.x,row[0],CUP.z),Vector3(row[1],.005,row[1]),row[2])
	for knob in [PUMP,DIAL]:
		var knob_radius:=.041 if knob==PUMP else .05
		for ring in [[.116,knob_radius,BRASS],[.124,knob_radius-.004,INK],[.129,knob_radius-.01,STEEL],[.133,knob_radius-.013,INK]]:
			parts_at._part("disk",base+Vector3(knob.x,knob.y,ring[0]),Vector3(ring[1],.005,ring[1]),ring[2],FRONT)
	for i in 4:
		parts_at._part("box",base+Vector3(-.141,.37+i*.013,.114),Vector3(.022,.002,.004),TRIM)
	for x in [-.176,.176]:
		for y in [.354,.435]:
			parts_at._part("disk",base+Vector3(x,y,.113),Vector3(.004,.003,.004),STEEL,FRONT)

var body:Node3D
var glass:MeshInstance3D
var pump:MeshInstance3D
var tamper:MeshInstance3D
var basket:MeshInstance3D
var sachet:MeshInstance3D
var liquid:MeshInstance3D
var stream:MeshInstance3D
var crema:MeshInstance3D
var steam:=[]
var height:=.108
var radius:=.045
var blend:=Color.WHITE
var tea:=false



func _piece(key:String,p:Vector3) -> MeshInstance3D:
	var piece:=MeshInstance3D.new()
	piece.name=key
	var page:String={"Cup":"glazed","Infuser":"paper","Tamper":"steel","Portafilter":"steel","Pump":"steel"}.get(key,"")
	piece.mesh=_textured(key,page)
	piece.position=p
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(piece)
	return piece

func _cylinder(key:String,p:Vector3,r:float,tint:Color) -> MeshInstance3D:
	_start()
	_part("disk",Vector3.UP*.5,Vector3(r,.5,r),"ffffff")
	var part:=_piece(key,p)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.roughness=.46
	if tint.a<1.:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	part.material_override=mat
	return part

func _make_cup() -> void:
	_start()
	for y in [0.,height]:
		_part("rim",Vector3.UP*y,Vector3(radius+.003,.034,radius+.003),"e6ece4")
		_part("rim",Vector3.UP*(.007 if y==0. else y-.006),Vector3(radius+.001,.017,radius+.001),BRASS)
	_part("disk",Vector3.ZERO,Vector3(radius,.004,radius),"dfefe6")
	_part("ring",Vector3(radius+.01,height*.51,0),Vector3(.021,.013,height*.31),"fcf0d0",FRONT)
	for side in [-1.,1.]:
		_part("box",Vector3(radius+.003,height*(.51+side*.225),0),Vector3(.008,.005,.008),BRASS)
		_part("disk",Vector3(radius*.88*side,height*.5,radius*.47),Vector3(.0009,height*.487,.0009),"d4e3dd")
	_part("disk",Vector3(radius*-.77,height*.57,radius*.65),Vector3(.0011,height*.31,.0011),"f8ffff")
	_piece("Cup",CUP)
	glass=_cylinder("Glass",CUP,radius,Color("aadced52"))
	glass.scale.y=height
	liquid=_cylinder("Drink",CUP,radius-.001,blend)
	if tea:
		liquid.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		liquid.material_override.render_priority=-1
	liquid.hide()
	stream=_cylinder("Stream",CUP,.004 if tea else .003,Color("a9e7f5be") if tea else Color("6f341d"))
	stream.hide()
	if not tea:
		crema=_cylinder("Crema",CUP,radius-.002,Color("daa05c"))
		crema.hide()
	# Soft vapour, only above the active mug. No world particles or physics.
	var plume:=QuadMesh.new()
	plume.size=Vector2(.024,.058)
	var tex:=GradientTexture2D.new()
	tex.width=32
	tex.height=64
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(.5,.5)
	tex.fill_to=Vector2(1.,.5)
	tex.gradient=Gradient.new()
	tex.gradient.colors=PackedColorArray([Color.WHITE,Color("ffffff00")])
	for i in 4:
		var mist:=MeshInstance3D.new()
		mist.mesh=plume
		mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat:=StandardMaterial3D.new()
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture=tex
		mist.material_override=mat
		body.add_child(mist)
		steam.append(mist)
		mist.hide()

func _infuser(mint:bool) -> void:
	_start()
	var leaf:="649445" if mint else "ad5028"
	_part("box",Vector3.ZERO,Vector3(.016,.014,.002),leaf)
	_part("box",Vector3(0,0,.002),Vector3(.013,.011,.001),"fff4d6")
	_part("ball",Vector3(0,0,.004),Vector3(.008,.004,.002),leaf,Vector3(0,0,.59))
	_part("disk",Vector3(0,-.032,0),Vector3(.0007,.032,.0007),"e5d7ab")
	_part("box",Vector3(0,-.082,0),Vector3(.015,.022,.007),"f9dba1")
	_part("box",Vector3(0,-.088,.006),Vector3(.013,.014,.002),leaf)
	for i in 4:_part("box",Vector3((i-1.5)*.006,-.088,.008),Vector3(.001,.014,.001),"c69766")
	sachet=_piece("Infuser",TAG)

func _press() -> void:
	_start()
	_part("disk",Vector3.UP*.031,Vector3(.007,.023,.007),STEEL)
	_part("disk",Vector3.UP*.049,Vector3(.011,.01,.011),BRASS)
	_part("disk",Vector3.ZERO,Vector3(.023,.008,.023),WALNUT)
	_part("ball",Vector3(0,.006,0),Vector3(.023,.01,.023),"a65324")
	_part("disk",Vector3(0,-.017,0),Vector3(.009,.016,.009),BRASS)
	_part("disk",Vector3(0,-.033,0),Vector3(.028,.006,.028),STEEL)
	_part("disk",Vector3(0,-.041,0),Vector3(.027,.003,.027),INK)
	tamper=_piece("Tamper",PRESS)
	_start()
	_part("disk",Vector3.ZERO,Vector3(.035,.014,.035),STEEL)
	_part("rim",Vector3.UP*.014,Vector3(.037,.03,.037),BRASS)
	_part("disk",Vector3.UP*.014,Vector3(.032,.002,.032),"62331d")
	for i in 17:
		var a:=i*2.4
		_part("pearl",Vector3(sin(a),0,cos(a))*.006*sqrt(i)+Vector3.UP*.018,Vector3(.005,.004,.005),"7f4121" if i%2 else "502716")
	_part("disk",Vector3.DOWN*.02,Vector3(.008,.007,.008),INK)
	_part("disk",Vector3(0,0,.061),Vector3(.009,.032,.009),STEEL,FRONT)
	_part("disk",Vector3(0,0,.104),Vector3(.013,.044,.013),WALNUT,FRONT)
	_part("disk",Vector3(0,0,.149),Vector3(.013,.003,.013),BRASS,FRONT)
	basket=_piece("Portafilter",Vector3(PRESS.x,.171,PRESS.z))

func begin(parent:Node3D,trial:Dictionary) -> void:
	body=Node3D.new()
	body.name="Brewing"
	parent.add_child(body)
	body.position=OFFSET
	tea=trial.brew.method=="tea"
	var small:bool=trial.recipe.ml<90
	if not tea:height=.088
	if small:
		height=.069
		radius=.034
	var mint:bool=trial.brew.temperatureC==88
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(0,.372,.297)
	lamp.light_color=Color("fff1d4")
	lamp.light_energy=.19
	lamp.omni_range=.65
	body.add_child(lamp)
	blend=Color("be9635") if mint else Color("b7530e") if tea else Color("3e1c0f") if small else Color("57250f")
	_start()
	_part("disk",Vector3.ZERO,Vector3(.025,.006,.025),"ab6226",FRONT)
	for i in 3:
		_part("ball",Vector3((i-1)*.011,.0,.006),Vector3(.003,.008,.002),"fff3c9",Vector3(0,0,-.35))
	pump=_piece("Pump",PUMP)
	_make_cup()
	if tea:_infuser(mint)
	else:_press()

func update(t:float,amount:float,strength:float,running:bool) -> void:
	var surface:=height*clampf(amount,0.,1.)
	liquid.visible=surface>0.
	liquid.scale.y=maxf(.0001,surface)
	pump.position.z=PUMP.z-(.005 if running else 0.)
	if tea:
		var infusion:=Color("86c8db62").lerp(Color(blend,.92),clampf(strength*1.3,0.,1.))
		liquid.material_override.albedo_color=infusion.darkened(clampf(strength-.78,0.,.65))
	else:
		crema.visible=surface>.004
		crema.position.y=CUP.y+surface-.002
		crema.scale.y=.003+surface*.02
	stream.visible=running
	stream.position.y=CUP.y+surface
	stream.scale.y=maxf(.001,(.297 if tea else .252)-stream.position.y)
	for i in steam.size():
		var mist:MeshInstance3D=steam[i]
		mist.visible=surface>.002
		if not mist.visible:continue
		var phase:=fposmod(.68*t+i*.25,1.)
		mist.material_override.albedo_color=Color(1,1,1,.45*sin(phase*PI))
		mist.position=CUP+Vector3(.017*sin(4.*phase+2.*i),surface+.018+.077*phase,.011+.013*cos(i*3.))

func close() -> void:
	if is_instance_valid(body):
		body.hide()
		body.queue_free()
	body=null
	steam.clear()
