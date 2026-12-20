extends RefCounted
## These fixtures share the room's water surfaces, jet paths and player
## anchor. Only the bodywork around those moving parts varies by model.
const Water=preload("res://scripts/home_water.gd")
const WHITE:="f7f7ed"
const PEARL:="d9e8e4"
const STEEL:="a4c3d0"
const CHARCOAL:="233341"
const SLATE:="415765"
const BRASS:="edb756"
const COPPER:="bc6941"
const OAK:="d39550"
const TEAK:="935435"
const WALNUT:="5c3630"
const TEAL:="147578"
const MINT:="8bd5bb"
const SAGE:="618962"
const PLUM:="562756"
const ROSE:="e59198"
const INK:="28335a"
const NAVY:="214b66"
const SKY:="77c4dd"
const FRONT:=Vector3(PI*.5,0,0)
const SIDES:=[-1.,1.]

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	if id.ends_with("-toilet"):
		art._bowl_shell()
		art._part("button",Vector3(0,.292,-.222),Vector3(.072,.108,.072),PEARL,FRONT)
		_toilet(art,id,w)
	else:_shower(art,id,w,d)

static func mount(_art,model:MeshInstance3D,id:String,_w:float,_d:float) -> void:
	if id.ends_with("-toilet"):Water.mount_pool(model)

static func _tube(art,a:Vector3,b:Vector3,r:float,tint:String) -> void:
	var v:=b-a
	art._part("button",(a+b)*.5,Vector3(r,v.length()*.5,r),tint,Quaternion(Vector3.UP,v.normalized()).get_euler())

static func _brace(art,a:Vector3,b:Vector3,width:float,depth:float,tint:String) -> void:
	var v:=b-a
	art._box((a+b)*.5,Vector3(width,v.length(),depth),tint,Quaternion(Vector3.UP,v.normalized()).get_euler())

static func _disc(art,p:Vector3,r:float,h:float,tint:String) -> void:
	art._part("disk",p,Vector3(r,h*.5,r),tint)

# Collars wrap solid pipes. The hidden caps are omitted.
static func prepare_collar(art) -> void:
	if not art.parts.has("pipe-band"):
		var collar:=CylinderMesh.new()
		collar.cap_bottom=false
		collar.cap_top=false
		collar.top_radius=1.
		collar.bottom_radius=1.
		collar.radial_segments=10
		collar.rings=0
		art.parts["pipe-band"]=collar.get_mesh_arrays()

static func _band(art,p:Vector3,r:float,h:float,tint:String) -> void:
	prepare_collar(art)
	art._part("pipe-band",p,Vector3(r,h*.5,r),tint)

static func _penny(art,p:Vector3,tint:String) -> void:
	var surface:SurfaceTool=art.surface
	surface.set_normal(Vector3.BACK)
	surface.set_color(Color(tint))
	var edge:=p+Vector3(.03,-.03,0)
	for i in range(2,8):
		var u:=Vector2.from_angle(-PI*.25*i)*.043
		surface.add_vertex(p+Vector3.RIGHT*.043)
		surface.add_vertex(edge)
		edge=p+Vector3(u.x,u.y,0)
		surface.add_vertex(edge)

static func _stud(art,p:Vector3,r:float,tint:String) -> void:
	art._part("button",p,Vector3(r,.009,r),tint,FRONT)

static func _facet(art,a:Vector3,b:Vector3,c:Vector3,tint:String) -> void:
	var surface:SurfaceTool=art.surface
	var normal:=(c-a).cross(b-a).normalized()
	surface.set_color(Color(tint))
	surface.set_normal(normal)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
	surface.set_normal(-normal)
	surface.add_vertex(c)
	surface.add_vertex(b)
	surface.add_vertex(a)

static func _arch(art,p:Vector3,r:float,width:float,depth:float,tint:String,back:="") -> void:
	var a:=p+Vector3.RIGHT*r
	for j in 20:
		var v:=Vector2.from_angle((j+1)*PI/20.)
		var b:=p+Vector3(v.x,v.y,0)*r
		_brace(art,a,b,width,depth,tint)
		if back:_facet(art,p,b,a,back)
		a=b

static func _toiletries(art,p:Vector3,body:String,accent:String) -> void:
	art._box(p,Vector3(.219,.028,.139),body)
	for i in 2:
		var center:=p+Vector3((i-.5)*.089,.083+i*.028,0)
		art._part("button",center,Vector3(.036,.069+i*.028,.036),accent if i else WHITE)
		art._box(center+Vector3.BACK*.034,Vector3(.044,.04,.004),WHITE if i else accent)
		art._part("button",center+Vector3.UP*(.081+i*.028),Vector3(.022,.013,.022),BRASS)

static func _roll(art,p:Vector3,r:float,tint:String) -> void:
	art._part("disk",p,Vector3(r,.071,r),tint,FRONT)
	_stud(art,p+Vector3.BACK*.066,r*.368,WALNUT)
	_stud(art,p+Vector3.BACK*.07,r*.258,CHARCOAL)

static func _flush_panel(art,p:Vector3,tint:String) -> void:
	art._box(p,Vector3(.206,.118,.015),tint)
	art._box(p+Vector3.BACK*.01,Vector3(.177,.092,.01),CHARCOAL)
	_stud(art,p+Vector3(-.034,0,.019),.036,tint)
	_stud(art,p+Vector3(.041,0,.019),.024,tint)

static func _foot(art,ceramic:String,band:String) -> void:
	var p:=Vector3(0,0,Water.BOWL_Z)
	art._part("disk",p+Vector3.UP*.027,Vector3(.152,.027,.216),ceramic)
	art._part("disk",p+Vector3.UP*.058,Vector3(.141,.008,.209),band)
	art._part("tumbler",p+Vector3.UP*.132,Vector3(.127,.069,.177),ceramic)

static func _toilet(art,id:String,w:float) -> void:
	var center:=Vector3(0,0,Water.BOWL_Z)
	var back:=Vector3(0,0,-.329)
	match id:
		"plinth-toilet":
			_foot(art,WHITE,COPPER)
			art._soft(back+Vector3.UP*.39,Vector3(.346,.78,.202),PEARL)
			art._box(back+Vector3.UP*.766,Vector3(.371,.032,.219),COPPER)
			art._soft(back+Vector3.UP*.804,Vector3(.393,.064,.24),WHITE)
			_disc(art,back+Vector3.UP*.837,.039,.014,STEEL)
			art._box(back+Vector3(0,.51,.106),Vector3(.266,.026,.009),WHITE)
		"slate-toilet":
			# Short cantilever under the trap keeps the floor exposed.
			art._box(Vector3(0,.541,-.36),Vector3(w-.023,1.082,.192),CHARCOAL)
			for j in 8:
				art._box(Vector3(0,.067+j*.135,-.257),Vector3(w-.034,.127,.019),SLATE if j%3 else "586f7a")
			art._box(Vector3(0,1.094,-.357),Vector3(w,.034,.212),STEEL)
			art._soft(Vector3(0,.269,-.111),Vector3(.271,.184,.342),WHITE)
			art._part("disk",center+Vector3.UP*.18,Vector3(.126,.026,.165),WHITE)
			_flush_panel(art,Vector3(0,.758,-.244),STEEL)
		"chain-toilet":
			_foot(art,WHITE,BRASS)
			art._box(back+Vector3.UP*.059,Vector3(.318,.118,.218),TEAL)
			_tube(art,back+Vector3.UP*.097,back+Vector3.UP*1.615,.038,BRASS)
			_tube(art,back+Vector3.UP*.285,Vector3(0,.285,-.101),.056,WHITE)
			for y in [.174,.446,1.37,1.532]:_disc(art,back+Vector3.UP*y,.055,.033,TEAL)
			art._soft(back+Vector3.UP*1.702,Vector3(.386,.294,.216),TEAL)
			for y in [1.577,1.842]:art._box(back+Vector3.UP*y,Vector3(.414,.034,.242),BRASS)
			art._box(back+Vector3(0,1.711,.11),Vector3(.196,.116,.017),WHITE)
			_stud(art,Vector3(0,1.711,-.205),.047,BRASS)
			_tube(art,Vector3(.109,1.78,-.242),Vector3(.175,1.78,-.157),.015,BRASS)
			_tube(art,Vector3(.175,1.78,-.157),Vector3(.175,1.062,-.157),.005,BRASS)
			for i in 13:art._part("button",Vector3(.175,1.707-i*.05,-.157),Vector3(.009,.006,.009),WALNUT)
			art._part("ball",Vector3(.175,1.05,-.157),Vector3(.03,.072,.03),WALNUT)
		"chrome-toilet":
			art._soft(Vector3(0,.106,-.021),Vector3(.297,.212,.556),WHITE)
			_tube(art,back+Vector3.UP*.294,Vector3(0,.294,-.091),.052,STEEL)
			_tube(art,back+Vector3.UP*.292,back+Vector3.UP*1.142,.026,STEEL)
			for y in [.346,.794,.949,1.052]:_disc(art,back+Vector3.UP*y,.046,.028,CHARCOAL)
			_disc(art,back+Vector3.UP*.92,.071,.152,STEEL)
			_stud(art,back+Vector3(0,.92,.071),.04,CHARCOAL)
			_tube(art,back+Vector3.UP*.9,back+Vector3(-.159,.966,0),.019,STEEL)
			_tube(art,back+Vector3.UP*1.134,back+Vector3(.137,1.134,0),.031,STEEL)
			_tube(art,back+Vector3(.131,1.134,0),back+Vector3(.131,.764,0),.024,STEEL)
			_tube(art,back+Vector3(.131,.767,0),back+Vector3(.131,.767,-.13),.038,CHARCOAL)
		"bamboo-toilet":
			_foot(art,PEARL,TEAK)
			art._box(back+Vector3.UP*.461,Vector3(w-.044,.922,.215),WALNUT)
			for j in 16:
				var x:=(j-7.5)*.055
				art._box(back+Vector3(x,.452,.109),Vector3(.047,.865,.029),[TEAK,OAK,"c08146"][j%3])
			art._box(back+Vector3.UP*.922,Vector3(w,.054,.263),OAK)
			_flush_panel(art,back+Vector3(0,.717,.128),BRASS)
			_toiletries(art,back+Vector3(-.274,.963,.023),TEAK,TEAL)
			_roll(art,back+Vector3(.318,1.015,.01),.067,WHITE)
		"tulip-toilet":
			art._part("bowl",center+Vector3.UP*.045,Vector3(.149,.045,.207),PEARL,Vector3(PI,0,0))
			art._part("bowl",center+Vector3.UP*.143,Vector3(.14,.061,.187),WHITE)
			art._part("disk",center+Vector3.UP*.094,Vector3(.107,.016,.144),BRASS)
			art._part("ball",back+Vector3.UP*.651,Vector3(.192,.253,.125),ROSE)
			art._part("tumbler",back+Vector3.UP*.247,Vector3(.148,.247,.102),WHITE)
			for i in 10:
				var a:=TAU*i/10.
				art._part("pearl",back+Vector3(.156*sin(a),.536,.103*cos(a)),Vector3(.044,.136,.022),PEARL,Vector3(.237,a,0))
			art._part("disk",back+Vector3.UP*.883,Vector3(.123,.013,.076),BRASS)
			_disc(art,back+Vector3.UP*.91,.038,.032,WHITE)
		"linen-toilet":
			_foot(art,WHITE,STEEL)
			art._soft(back+Vector3.UP*.403,Vector3(.383,.806,.211),WHITE)
			_flush_panel(art,back+Vector3(0,.643,.109),STEEL)
			for side in SIDES:
				for z in [-.431,-.138]:
					art._box(Vector3(side*.409,.758,z),Vector3(.041,1.516,.042),TEAK)
				art._box(Vector3(side*.407,.629,-.299),Vector3(.048,.044,.339),OAK)
			for y in [.909,1.196,1.486]:art._box(Vector3(0,y,-.291),Vector3(.889,.039,.371),OAK)
			for j in 5:_roll(art,Vector3((j-2)*.15,1.001,-.225),.075,WHITE if j%2 else PEARL)
			for j in 3:
				art._box(Vector3(-.165,1.252+j*.069,-.255),Vector3(.381,.069,.26),[TEAL,PEARL,ROSE][j])
				art._box(Vector3(-.165,1.252+j*.069,-.124),Vector3(.353,.008,.006),WHITE)
			_toiletries(art,Vector3(.216,1.229,-.238),TEAK,TEAL)
		"ziggurat-toilet":
			for i in 4:
				art._box(center+Vector3.UP*(.027+i*.052),Vector3(.32-i*.028,.054,.407-i*.04),BRASS if i==1 else INK)
			art._box(back+Vector3.UP*.304,Vector3(.311,.608,.176),INK)
			for i in 5:
				var y:=.609+.072*i
				art._box(back+Vector3.UP*y,Vector3(.422-i*.048,.072,.226-i*.012),INK)
				art._box(back+Vector3.UP*(y+.034),Vector3(.436-i*.048,.013,.234-i*.012),BRASS)
			art._box(back+Vector3(0,.545,.127),Vector3(.114,.114,.027),BRASS,Vector3(0,0,PI*.25))
			_stud(art,back+Vector3(0,.545,.146),.035,WHITE)
		"rail-toilet":
			_foot(art,WHITE,SLATE)
			art._box(back+Vector3.UP*.462,Vector3(.418,.924,.218),PEARL)
			_flush_panel(art,back+Vector3(0,.738,.111),STEEL)
			for side in SIDES:
				var p:=Vector3(.349*side,.713,0)
				for z in [-.305,.251]:
					_disc(art,Vector3(p.x,.018,z),.072,.036,SLATE)
					_tube(art,Vector3(p.x,.036,z),p+Vector3.BACK*z,.024,STEEL)
					art._part("pearl",p+Vector3.BACK*z,Vector3.ONE*.029,STEEL)
				_tube(art,p-Vector3.BACK*.305,p+Vector3.BACK*.251,.024,STEEL)
				_tube(art,p-Vector3.BACK*.104,p+Vector3.BACK*.168,.039,TEAL)
				for j in 6:art._part("button",p+Vector3.BACK*(.043*j-.079),Vector3(.042,.007,.042),MINT,FRONT)
		"shell-toilet":
			_foot(art,PEARL,BRASS)
			art._box(back+Vector3.UP*.29,Vector3(.447,.58,.235),TEAL)
			for j in 9:
				var a:=(j-4)*.262
				var reach:=.656-absf(j-4)*.053
				var tip:=back+Vector3(-sin(a)*reach,.489+cos(a)*reach,0)
				_brace(art,back+Vector3.UP*.489,tip,.152,.139,TEAL if j%2 else MINT)
				art._part("button",tip,Vector3(.077,.069,.077),TEAL if j%2 else MINT,FRONT)
				_brace(art,back+Vector3(0,.489,.079),tip+Vector3.BACK*.079,.013,.017,BRASS)
			_disc(art,back+Vector3.UP*.534,.118,.059,BRASS)
			art._part("ball",back+Vector3(0,.544,.115),Vector3(.093,.093,.069),WHITE)
		"alcove-toilet":
			_foot(art,WHITE,TEAL)
			art._box(back+Vector3.UP*.48,Vector3(w-.049,.96,.181),INK)
			_arch(art,back+Vector3.UP*.96,.424,.064,.182,TEAL,INK)
			_arch(art,back+Vector3(0,.96,.092),.375,.028,.028,BRASS)
			for i in 9:
				for j in 8:
					art._box(back+Vector3((i-4)*.091,.055+j*.113,.091),Vector3(.083,.106,.016),[TEAL,SKY,"317897"][(i+2*j)%3])
			for side in SIDES:
				art._box(back+Vector3(.425*side,.483,.093),Vector3(.045,.966,.036),BRASS)
			for i in 10:
				var a:=PI*(i+.5)/10.
				var p:=back+Vector3(.271*cos(a),.96+.271*sin(a),.043)
				art._box(p,Vector3(.061,.062,.018),PEARL,Vector3(0,0,a+.785))
			_flush_panel(art,back+Vector3(0,.718,.107),BRASS)
		"garden-toilet":
			_foot(art,WHITE,SAGE)
			art._soft(back+Vector3.UP*.414,Vector3(.387,.828,.218),PEARL)
			_flush_panel(art,back+Vector3(0,.637,.117),TEAK)
			for i in 9:
				art._box(Vector3((i-4)*.097,.726,-.42),Vector3(.066,1.452,.047),TEAK if i%2 else OAK)
			for y in [.196,.848,1.459]:
				art._box(Vector3(0,y,-.339),Vector3(.917,.037,.246),WALNUT)
			for k in SIDES:
				for j in 2:
					var p:=Vector3(.30*k,.214+j*.651,-.297)
					art._part("bowl",p+Vector3.UP*.092,Vector3(.123,.092,.122),COPPER)
					_disc(art,p+Vector3.UP*.183,.126,.024,BRASS)
					_disc(art,p+Vector3.UP*.197,.109,.007,WALNUT)
					for i in 9:
						var a:float=i*2.393+k
						var h:=.131+.027*(i%4)
						var root:=p+Vector3.UP*.192
						var radial:=Vector3(sin(a),0,cos(a))
						var mid:=root+Vector3.UP*h+radial*.051
						var tip:=root+Vector3.UP*h*1.663+radial*.148
						for side in SIDES:
							var edge:Vector3=mid+radial.cross(Vector3.UP)*side*.046+radial*.029
							_facet(art,root,edge,mid,TEAL)
							_facet(art,mid,edge,tip,[SAGE,TEAL,"91ba65"][i%3])
		"crown-toilet":
			_foot(art,PLUM,BRASS)
			art._soft(back+Vector3.UP*.641,Vector3(.749,1.282,.219),PLUM)
			for i in 5:
				var x:=(i-2)*.146
				var y:=1.271+.085*(i%2)+(.142 if i==2 else 0.)
				art._box(back+Vector3(x,y,.018),Vector3(.16,.177,.137),BRASS,Vector3(0,0,PI*.25))
				_stud(art,back+Vector3(x,y+.041,.089),.034,"d33254")
				for j in 3:_stud(art,back+Vector3(x,.684+j*.171+i%2*.079,.107),.021,BRASS)
			_flush_panel(art,back+Vector3(0,.544,.121),BRASS)
			for side in SIDES:
				for z in [-.323,.208]:
					var p:=Vector3(.355*side,0,z)
					_tube(art,p,p+Vector3.UP*(1.291 if z<0 else .711),.049,BRASS)
					_disc(art,p+Vector3.UP*.031,.081,.062,WALNUT)
					art._part("pearl",p+Vector3.UP*(1.32 if z<0 else .69),Vector3.ONE*.067,BRASS)
				art._soft(Vector3(.355*side,.672,-.046),Vector3(.169,.125,.646),PLUM)
				art._box(Vector3(.355*side,.61,-.046),Vector3(.158,.034,.607),BRASS)
				_stud(art,Vector3(.355*side,.669,.282),.033,BRASS)

# Pan finish, deck, pipework, trim and head shape. The top of the pan is
# also the player's stance height, just below the ripple plane at .132 m.
const SHOWERS:={
	"poolside-shower":[TEAK,OAK,STEEL,TEAL,"round"],
	"subway-shower":[SLATE,PEARL,CHARCOAL,STEEL,"square"],
	"cabana-shower":[NAVY,WHITE,BRASS,NAVY,"bell"],
	"penny-shower":[MINT,PEARL,STEEL,TEAL,"round"],
	"cedar-shower":[WALNUT,TEAK,CHARCOAL,COPPER,"square"],
	"corner-shower":[STEEL,SKY,SLATE,WHITE,"round"],
	"factory-shower":[CHARCOAL,SLATE,COPPER,CHARCOAL,"bell"],
	"loft-shower":[SLATE,PEARL,STEEL,CHARCOAL,"square"],
	"bamboo-shower":[SAGE,OAK,BRASS,TEAK,"bell"],
	"arcade-shower":[TEAL,MINT,BRASS,TEAL,"round"],
	"aurora-shower":[INK,SKY,STEEL,INK,"square"],
	"pavilion-shower":[WALNUT,PEARL,CHARCOAL,BRASS,"bell"],
	"solar-shower":[CHARCOAL,INK,BRASS,WALNUT,"round"]
}

static func _shower_fittings(art,metal:String,trim:String,shape:String) -> void:
	# Keep the spray plate centred over the drain and rotate it with the lot.
	var head:=Vector3(0,1.902,0)
	_tube(art,Vector3(0,1.012,-.363),Vector3(0,2.031,-.363),.018,metal)
	_tube(art,Vector3(0,2.016,-.423),Vector3(0,2.016,.015),.019,metal)
	_tube(art,head,Vector3(0,2.031,0),.022,metal)
	for y in [1.024,1.719]:
		art._part("button",Vector3(0,y,-.394),Vector3(.034,.05,.034),metal,FRONT)
	match shape:
		"square":
			art._box(head,Vector3(.336,.045,.336),metal)
			art._box(head-Vector3.UP*.027,Vector3(.297,.012,.297),trim)
		"bell":
			art._part("cone",head+Vector3.UP*.031,Vector3(.175,.059,.175),metal,Vector3(PI,0,0))
			_disc(art,head-Vector3.UP*.026,.181,.016,trim)
		"round":
			_disc(art,head,.171,.051,metal)
			_disc(art,head-Vector3.UP*.028,.16,.012,trim)
	for i in Water.NOZZLES:
		art._part("button",Water.nozzle(i),Vector3(.007,.004,.007),metal)
	_tube(art,Vector3(-.158,1.021,-.361),Vector3(.158,1.021,-.361),.031,metal)
	for side in SIDES:
		var tap:=Vector3(.121*side,1.021,-.356)
		art._part("button",tap,Vector3(.046,.056,.046),trim,FRONT)
		_stud(art,tap+Vector3.BACK*.054,.019,"e86544" if side<0 else "499ed8")

static func _shower(art,id:String,w:float,d:float) -> void:
	var finish:Array=SHOWERS[id]
	var curved:=id in ["poolside-shower","aurora-shower","solar-shower"]
	var wood:=id in ["cedar-shower","bamboo-shower","poolside-shower"]
	if curved:
		art._part("disk",Vector3(0,.053,0),Vector3(w*.5,.053,d*.5),finish[0])
		art._part("disk",Vector3(0,.111,0),Vector3(w*.5-.033,.015,d*.5-.033),finish[1])
	else:
		art._box(Vector3(0,.052,0),Vector3(w,.104,d),finish[0])
		art._box(Vector3(0,.115,0),Vector3(w-.039,.022,d-.039),finish[1])
	if wood:
		for j in 12:
			var z:=(j-5.5)*.069
			var x:=sqrt(.179-z*z)*2. if curved else w-.105
			art._box(Vector3(0,.126,z),Vector3(x,.004,.059),[OAK,TEAK,"d69f65"][j%3])
	else:
		for i in 2:
			for k in SIDES:
				var angle:=PI*.5*i
				var p:=Vector3(.157*k,.126,0).rotated(Vector3.UP,angle)
				art._box(p,Vector3(.004,.002,.805),finish[0],Vector3(0,angle,0))
	_disc(art,Vector3(0,.128,0),.075,.005,STEEL)
	for j in 5:
		art._box(Vector3((j-2)*.022,.13,0),Vector3(.009,.003,.116-.019*absf(j-2)),CHARCOAL)
	_shower_fittings(art,finish[2],finish[3],finish[4])
	match id:
		"poolside-shower":
			var p:=Vector3(0,0,-.388)
			art._box(p+Vector3.UP*1.069,Vector3(.137,2.138,.117),TEAK)
			art._box(p+Vector3.UP*1.047,Vector3(.098,2.094,.127),OAK)
			for y in [.17,.96,1.594,2.066]:
				art._box(p+Vector3.UP*y,Vector3(.156,.034,.153),STEEL)
			_tube(art,p+Vector3(-.373,1.582,0),p+Vector3(.388,1.582,0),.022,STEEL)
			art._box(p+Vector3(-.231,1.379,0),Vector3(.205,.456,.051),TEAL)
			for i in 3:art._box(p+Vector3(-.231,1.205+i*.029,.027),Vector3(.201,.016,.006),WHITE)
			_toiletries(art,Vector3(.173,.873,-.346),TEAK,TEAL)
		"subway-shower":
			art._box(Vector3(0,1.072,-.447),Vector3(.941,2.144,.048),SLATE)
			for j in 13:
				var y:=.194+j*.154
				for i in 3+j%2:
					var edge:=j%2 and i in [0,3]
					var x:=(i-1.-(j%2)*.5)*.299
					if edge:x-=signf(x)*.074
					art._box(Vector3(x,y,-.417),Vector3(.141 if edge else .29,.143,.018),TEAL if j==7 else WHITE)
			for side in SIDES:
				art._box(Vector3(.444*side,.56,.019),Vector3(.051,1.12,.859),PEARL)
				art._box(Vector3(.444*side,1.121,.019),Vector3(.064,.041,.871),TEAL)
				art._box(Vector3(.444*side,1.624,-.426),Vector3(.057,1.039,.068),TEAL)
			_toiletries(art,Vector3(-.298,1.134,-.342),SLATE,TEAL)
		"cabana-shower":
			for side in SIDES:
				for z in [-.415,.408]:
					_tube(art,Vector3(.419*side,.103,z),Vector3(.419*side,2.143,z),.024,BRASS)
					art._part("pearl",Vector3(.419*side,2.164,z),Vector3.ONE*.047,NAVY)
				_tube(art,Vector3(.42*side,2.115,-.415),Vector3(.42*side,2.115,.418),.018,BRASS)
				for i in 11:
					var z:=(i-5)*.074
					var x:=.403 if i%2 else .424
					art._box(Vector3(x*side,1.14,z),Vector3(.037,1.816,.078),NAVY if i%2 else WHITE)
					_tube(art,Vector3(x*side,2.045,z),Vector3(.42*side,2.115,z),.007,BRASS)
					art._box(Vector3(x*side,.298,z),Vector3(.041,.024,.078),BRASS)
			for i in 11:
				art._box(Vector3((i-5)*.078,1.09,-.425),Vector3(.077,2.056,.061),NAVY if i%2 else WHITE)
			art._box(Vector3(0,2.119,-.412),Vector3(.862,.042,.067),BRASS)
		"penny-shower":
			art._box(Vector3(0,1.024,-.44),Vector3(.878,2.048,.058),TEAL)
			_arch(art,Vector3(0,2.048,-.44),.414,.063,.059,MINT,TEAL)
			for i in 8:
				for j in 18:
					var p:=Vector3((i-3.5)*.103,.189+j*.109,-.406)
					_penny(art,p,[MINT,"65aba5",PEARL][(i+j)%3])
			_stud(art,Vector3(0,2.184,-.42),.161,MINT)
			_stud(art,Vector3(0,2.184,-.41),.109,PEARL)
			for side in SIDES:
				_tube(art,Vector3(.427*side,.094,-.428),Vector3(.427*side,2.051,-.428),.029,STEEL)
		"cedar-shower":
			for j in 11:
				art._box(Vector3((j-5)*.08,1.108,-.445),Vector3(.074,2.07,.054),[TEAK,OAK,"ae6442"][j%3])
			for side in SIDES:
				for z in [-.423,.352]:
					art._box(Vector3(.433*side,1.114,z),Vector3(.064,2.13,.062),WALNUT)
				for j in 15:
					art._box(Vector3(.429*side,.228+j*.129,-.047),Vector3(.049,.088,.782),OAK if j%2 else TEAK,
						Vector3(0,0,-.328*side))
				art._box(Vector3(.43*side,2.145,-.032),Vector3(.072,.066,.871),WALNUT)
			art._box(Vector3(0,2.164,-.427),Vector3(w,.064,.079),WALNUT)
		"corner-shower":
			art._box(Vector3(0,1.112,-.447),Vector3(.537,2.172,.041),SLATE)
			for side in SIDES:
				var yaw:float=-.785*side
				art._box(Vector3(.345*side,1.109,-.345),Vector3(.304,2.178,.046),SKY,Vector3(0,yaw,0))
				art._box(Vector3(.446*side,1.109,.048),Vector3(.044,2.178,.582),PEARL)
				for y in [.217,1.311,2.176]:
					art._box(Vector3(.345*side,y,-.345),Vector3(.298,.055,.059),STEEL,Vector3(0,yaw,0))
					art._box(Vector3(.446*side,y,.048),Vector3(.058,.055,.582),STEEL)
				_tube(art,Vector3(.445*side,.12,.334),Vector3(.445*side,2.198,.334),.031,SLATE)
			for j in 8:
				art._box(Vector3(0,.248+j*.252,-.419),Vector3(.492,.241,.023),SKY if j%2 else PEARL)
		"factory-shower":
			art._box(Vector3(0,1.107,-.444),Vector3(w,2.184,.06),CHARCOAL)
			for j in 5:
				art._box(Vector3(0,.328+j*.429,-.414),Vector3(.872,.403,.032),SLATE)
			for side in SIDES:
				for i in 2:
					var x:float=side*(.231+i*.095)
					_tube(art,Vector3(x,.116,-.367),Vector3(x,2.103,-.367),.022,COPPER)
					for y in [.381,.964,1.653,2.012]:_band(art,Vector3(x,y,-.367),.035,.039,BRASS)
				_tube(art,Vector3(.224*side,2.099,-.367),Vector3(.341*side,2.099,-.367),.025,COPPER)
				for j in 10:
					_stud(art,Vector3(.411*side,.181+j*.21,-.391),.018,STEEL)
				art._box(Vector3(.451*side,1.10,-.298),Vector3(.049,2.2,.312),CHARCOAL)
		"loft-shower":
			art._box(Vector3(0,1.108,-.445),Vector3(w,2.216,.059),CHARCOAL)
			for i in 6:
				for j in 3:
					art._box(Vector3((j-1)*.477,.295+i*.348,-.406),Vector3(.466,.335,.03),SLATE if (i+j)%2 else "647783")
			for side in SIDES:
				art._box(Vector3(.691*side,1.146,-.25),Vector3(.049,2.123,.428),SLATE)
			art._box(Vector3(.527,.31,-.021),Vector3(.30,.394,.736),CHARCOAL)
			for j in 6:
				art._box(Vector3(.53,.531,(j-2.5)*.121-.026),Vector3(.325,.055,.104),TEAK if j%2 else OAK)
			for y in [.898,1.487]:_toiletries(art,Vector3(-.503,y,-.33),STEEL,TEAL)
		"bamboo-shower":
			for j in 17:
				var side:=1. if j>7 else -1.
				var x:=clampf((j-8)*.085,-.417,.417)
				var z:=-.426+.087*maxi(0,absi(j-8)-5)
				var h:=2.09+.084*sin(j*2.14)
				_tube(art,Vector3(x,.092,z),Vector3(x,h,z),.042,[SAGE,"829243","bda551"][j%3])
				for i in 4:
					var y:=.228+i*.478+sin(j*1.791)*.058
					_band(art,Vector3(x,y+.014,z),.047,.028,"c8bb70")
				_tube(art,Vector3(x,h,z),Vector3(x,h+.008,z),.031,WALNUT)
				if j in [0,16]:
					art._box(Vector3(.417*side,.62,.011),Vector3(.083,1.116,.441),OAK)
			for y in [.478,1.597]:
				art._box(Vector3(0,y,-.376),Vector3(.818,.048,.033),TEAK)
			_toiletries(art,Vector3(-.293,.932,-.346),OAK,SAGE)
		"arcade-shower":
			art._box(Vector3(0,1.041,-.434),Vector3(w,2.082,.078),TEAL)
			for j in 14:
				for i in 6:
					var p:=Vector3((i-2.5)*.117,.207+j*.132,-.389)
					art._box(p,Vector3(.074,.074,.015),[SKY,MINT,PEARL][(i+j)%3],Vector3(0,0,PI*.25))
			for side in SIDES:
				for z in [-.391,.368]:
					var x:float=.415*side
					_tube(art,Vector3(x,.102,z),Vector3(x,1.981,z),.045,TEAL)
					for y in [.168,1.913,1.98]:_band(art,Vector3(x,y,z),.062,.054,BRASS)
				art._box(Vector3(.412*side,1.964,0),Vector3(.077,.083,.81),BRASS)
			_arch(art,Vector3(0,1.974,.368),.419,.084,.074,TEAL)
			_arch(art,Vector3(0,1.974,.412),.398,.025,.023,BRASS)
			_arch(art,Vector3(0,1.976,-.432),.421,.078,.076,TEAL,"299d9b")
			for i in 9:
				var a:=PI*(i+.5)/9.
				_stud(art,Vector3(.419*cos(a),1.974+.419*sin(a),.411),.022,BRASS)
		"aurora-shower":
			# Fractured crystal fins step up from the sides to a split peak.
			for j in 11:
				var a:=(j-5)*PI*.104
				var p:=Vector3(.573*sin(a),.071,-.391*cos(a))
				var high:=p+Vector3(0,1.61+.543*cos(a)+.164*sin(j*1.764),0)
				var u:=Vector3(.106*cos(a),0,.082*sin(a))
				var fold:=p+Vector3(-.068*sin(a),.918+.194*cos(j),.067*cos(a))
				_facet(art,p-u,p+u,fold,INK)
				_facet(art,p+u,high+u*.37,fold,[SKY,STEEL,"668bcc","a8e5cc"][j%4])
				_facet(art,high+u*.37,high-u,fold,"d8f7ff")
				_facet(art,high-u,p-u,fold,["668bcc","a8e5cc",SKY,STEEL][j%4])
				_tube(art,p-u,high-u,.013,STEEL)
			art._box(Vector3(0,1.103,-.413),Vector3(.152,2.092,.034),INK)
		"pavilion-shower":
			for side in SIDES:
				for z in [-.413,.405]:
					var p:=Vector3(.644*side,0,z)
					art._box(p+Vector3.UP*1.099,Vector3(.089,2.198,.092),WALNUT)
					for y in [.175,1.96]:art._box(p+Vector3.UP*y,Vector3(.103,.049,.107),BRASS)
				art._box(Vector3(.641*side,1.007,-.015),Vector3(.048,1.843,.747),PEARL)
				for i in 7:
					art._box(Vector3(.61*side,.252+i*.254,-.012),Vector3(.061,.029,.751),TEAK)
				for z in [-.194,.177]:art._box(Vector3(.608*side,1.007,z),Vector3(.04,1.811,.027),TEAK)
				art._box(Vector3(.489*side,.319,-.029),Vector3(.204,.394,.69),SLATE)
				art._box(Vector3(.488*side,.519,-.027),Vector3(.247,.049,.718),OAK)
			for j in 12:
				art._box(Vector3((j-5.5)*.101,1.093,-.433),Vector3(.092,1.979,.069),TEAK if j%3 else OAK)
			for y in [2.095,2.18]:art._box(Vector3(0,y,0),Vector3(w,.076,d),WALNUT)
			for j in 11:
				var x:=(j-5)*.127
				var h:=.051+.147*(1.-absf(x)/.635)
				art._box(Vector3(x,2.186+h*.5,0),Vector3(.129,h,.917),SLATE)
				art._box(Vector3(x,2.178+h,0),Vector3(.135,.034,.934),TEAL)
		"solar-shower":
			art._box(Vector3(0,1.055,-.423),Vector3(1.146,2.11,.082),INK)
			var sun:=Vector3(0,1.463,-.371)
			art._part("disk",sun,Vector3(.312,.021,.312),BRASS,FRONT)
			art._part("disk",sun+Vector3.BACK*.025,Vector3(.231,.017,.231),COPPER,FRONT)
			for j in 24:
				var a:=j*TAU/24.
				var u:=Vector3(cos(a),sin(a),0)
				_brace(art,sun+u*.272,sun+u*(.54 if j%2==0 else .434),.032,.041,BRASS)
			for side in SIDES:
				var x:float=.558*side
				for z in [-.342,.249]:
					_tube(art,Vector3(x,0,z),Vector3(x,2.161,z),.089,CHARCOAL)
					for y in [.09,.229,1.98,2.093]:_band(art,Vector3(x,y,z),.122,.069,BRASS)
					for j in 5:
						var a:=j*PI*.4
						art._box(Vector3(x+.084*sin(a),1.121,z+.084*cos(a)),Vector3(.012,1.706,.013),BRASS)
			art._part("disk",Vector3(0,2.162,0),Vector3(.726,.057,.476),CHARCOAL)
			art._part("disk",Vector3(0,2.221,0),Vector3(.699,.016,.449),BRASS)
			art._part("cone",Vector3(0,2.288,0),Vector3(.637,.067,.419),INK,Vector3(PI,0,0))
			art._part("ball",Vector3(0,2.386,0),Vector3.ONE*.068,BRASS)
