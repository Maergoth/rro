extends RefCounted
## The models share the existing cooking, faucet and wash-cycle anchors.
## Only the washer needs children, for its animated glass and removable load.
const Kitchen=preload("res://scripts/collection_kitchen.gd")
const Laundry=preload("res://scripts/home_laundry.gd")
const INK:="172533"
const BLACK:="101926"
const STEEL:="a9bbc2"
const SILVER:="d5e2e5"
const IRON:="425564"
const WHITE:="f5f3df"
const BRASS:="e9af56"
const GOLD:="ffc75e"
const COPPER:="ba6141"
const OAK:="c88547"
const PINE:="e9b877"
const WALNUT:="78402c"
const RED:="c34738"
const JADE:="287470"
const MINT:="7abeb3"
const ICE:="8be4ef"
const FACE:=Vector3(PI*.5,0,0)
const AXLE:=Vector3(0,0,PI*.5)
const PAN_Z:=.222
const RANGES:={
	"galley":[JADE,STEEL],"daisy":["f4bb48",WHITE],"camp":["384342",BRASS],"mill":["71828a",SILVER],
	"poppy":[RED,SILVER],"loft":[IRON,STEEL],"cedar":[WALNUT,PINE],"olive":["546c38",BRASS],
	"simmer":["2b5581",STEEL],"garnet":["782536",BRASS],"turbine":[STEEL,IRON],
	"prism":["3b528c",ICE],"coronet":["212645",GOLD]
}

static func build(art,id:String,w:float,d:float,_reverse:bool) -> void:
	var line:=id.get_slice("-",0)
	if line=="mini":
		_compact(art,id,w,d)
		return
	match id.get_slice("-",1):
		"range":_range(art,line,w,d)
		"fridge":_fridge(art,line,w,d)
		"sink":_sink(art,line,w,d)
		"washer":_washer(art,line,w,d)

static func mount(art,model:MeshInstance3D,id:String,_w:float,_d:float) -> void:
	if id=="mini-range":model.set_meta("single_burner",true)
	if id.ends_with("-washer"):Laundry.mount(model,art._wash_load(),id=="mini-washer")

# Half-metre studio modules. Keep the working heights and hand-sized controls
# of their larger counterparts. Each fitting has its own enclosure.
static func _compact(art,id:String,w:float,d:float) -> void:
	for side in [-1.,1.]:
		for end in [-1.,1.]:
			var foot:=Vector3(side*.169,.021,end*.154-.019)
			art._part("button",foot,Vector3(.031,.021,.031),INK)
			art._part("disk",foot+Vector3.UP*.016,Vector3(.033,.006,.033),STEEL)
	match id:
		"mini-fridge":
			# An under-counter cooler with a split freezer drawer.
			art._joint(Vector3(0,.341,-.047),Vector3(w,.606,.354),JADE,.032)
			art._joint(Vector3(0,.359,.124),Vector3(w-.017,.526,.039),INK,.013)
			for section in [Vector2(.282,.358),Vector2(.547,.144)]:
				art._joint(Vector3(0,section.x,.157),Vector3(w-.024,section.y,.066),WHITE,.022)
				art._part("disk",Vector3(.213,section.x+.022,.135),Vector3(.013,.042,.013),STEEL)
			_pull(art,Vector3(-.143,.344,.186),.181,BRASS,true)
			_pull(art,Vector3(0,.548,.186),.159,BRASS)
			_vents(art,Vector3(0,.071,.131),.322,2,INK)
			art._box(Vector3(.109,.403,.191),Vector3(.115,.036,.006),JADE)
			for i in 3:art._part("button",Vector3(.081+i*.026,.403,.196),Vector3(.007,.003,.007),ICE if i else GOLD,FACE)
		"mini-range":
			# One central induction ring above a broiler and pan drawer.
			art._joint(Vector3(0,.428,-.027),Vector3(w-.01,.782,d-.068),JADE,.023)
			art._joint(Vector3(0,.832,-.006),Vector3(w,.027,d-.021),STEEL,.009)
			_burner(art,0.,0.,.163,"induction",SILVER)
			art._joint(Vector3(0,.746,.175),Vector3(w-.012,.119,.033),WHITE)
			_knobs(art,Vector3(-.107,.748,.193),2,.11,IRON,JADE,.032)
			_vents(art,Vector3(.114,.746,.193),.134,3,IRON)
			art._joint(Vector3(0,.475,.171),Vector3(.407,.389,.038),INK)
			art._joint(Vector3(0,.453,.192),Vector3(.355,.258,.012),IRON)
			art._box(Vector3(0,.451,.199),Vector3(.326,.224,.006),BLACK)
			_vents(art,Vector3(0,.418,.202),.29,3,IRON)
			_pull(art,Vector3(0,.619,.185),.328,BRASS)
			art._joint(Vector3(0,.162,.175),Vector3(.407,.192,.039),MINT)
			_pull(art,Vector3(0,.205,.191),.17,STEEL)
		"mini-sink":
			# The cutout fits the full tap, drain and visible water ripple.
			var hole:=Vector2(.346,.328)
			art._joint(Vector3(0,.379,-.021),Vector3(.421,.682,.391),JADE,.017)
			art._joint(Vector3(0,.396,.18),Vector3(.387,.593,.039),WHITE)
			art._box(Vector3(0,.396,.201),Vector3(.32,.496,.006),MINT)
			_pull(art,Vector3(.118,.566,.203),.143,BRASS,true)
			Kitchen._layer(art,w,d,hole,.799,.152,WHITE)
			Kitchen._basin(art,"porcelain",hole,.196)
		"mini-washer":
			art._joint(Vector3(0,.387,-.028),Vector3(w-.015,.703,d-.064),WHITE,.029)
			art._joint(Vector3(0,.738,-.015),Vector3(w,.04,d-.034),JADE,.016)
			art._joint(Vector3(0,.634,.17),Vector3(.416,.139,.035),JADE)
			art._joint(Vector3(-.068,.634,.191),Vector3(.236,.068,.016),BLACK)
			_knobs(art,Vector3(.133,.634,.19),1,0.,STEEL,WHITE,.041)
			art._part("disk",Vector3(0,.341,.168),Vector3(.176,.023,.176),STEEL,FACE)
			art._part("disk",Vector3(0,.341,.199),Vector3(.157,.012,.157),INK,FACE)
			art._part("rim",Vector3(0,.341,.215),Vector3(.145,.086,.145),JADE,FACE)
			art._joint(Vector3(.168,.34,.201),Vector3(.033,.098,.047),BRASS)
			_vents(art,Vector3(0,.106,.168),.216,2,IRON)

static func _pull(art,at:Vector3,length:float,color:String,vertical:=false) -> void:
	var axis:=Vector3.UP if vertical else Vector3.RIGHT
	for s in [-1.,1.]:
		art._part("button",at+axis*(length*.44*s),Vector3(.016,.022,.016),color,FACE)
	art._part("button",at+Vector3.BACK*.022,Vector3(.014,length*.5,.014),color,Vector3.ZERO if vertical else AXLE)

static func _knobs(art,p:Vector3,count:int,span:float,trim:String,cap:String,r:=.034) -> void:
	for i in count:
		var at:=p+Vector3.RIGHT*(i-(count-1)*.5)*span/maxi(count-1,1)
		art._part("disk",at,Vector3(r+.008,.007,r+.008),trim,FACE)
		art._part("button",at+Vector3.BACK*.017,Vector3(r,.019,r),cap,FACE)
		art._box(at+Vector3(0,r*.52,.037),Vector3(.006,r*.61,.004),WHITE)
		for k in [-1.,0.,1.]:
			var a:float=k*.76
			art._box(at+Vector3(-sin(a)*(r+.013),cos(a)*(r+.013),0),Vector3(.005,.01,.005),trim,Vector3(0,0,a))

static func _vents(art,at:Vector3,width:float,rows:int,shade:String) -> void:
	for j in rows:
		art._box(at+Vector3.UP*((j-(rows-1)*.5)*.019),Vector3(width,.009,.007),shade)

static func _feet(art,x:float,z:float,h:float,color:String) -> void:
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			var p:=Vector3(x*s,0,z*t)
			art._part("button",p+Vector3.UP*.017,Vector3(.052,.017,.052),INK)
			art._part("bowl",p+Vector3.UP*(.015+h*.5),Vector3(.055,h*.5,.055),color)

# The skillet's bottom rests at .875 m, with the handle extending to +X.
static func _burner(art,x:float,z:float,r:float,kind:String,metal:String) -> void:
	var p:=Vector3(x,0,z)
	if kind=="gas":
		art._part("disk",p+Vector3.UP*.844,Vector3(r,.005,r),IRON)
		art._part("disk",p+Vector3.UP*.851,Vector3(r*.458,.009,r*.458),metal)
		art._part("button",p+Vector3.UP*.862,Vector3(r*.49,.006,r*.49),INK)
		for i in 4:
			var axis:=Vector3.RIGHT.rotated(Vector3.UP,PI*.5*i)
			art._box(p+axis*r*.753+Vector3.UP*.86,Vector3(r*.59,.03,.03),BLACK,Vector3(0,PI*.5*i,0))
		return
	var coil:=kind=="coil"
	var solid:=kind=="iron"
	art._part("disk",p+Vector3.UP*.854,Vector3(r,.012,r),metal)
	art._part("disk",p+Vector3.UP*.868,Vector3(r-.007,.005,r-.007),IRON if solid else BLACK)
	if coil:
		# The bright edge of the pressed trough shows between the coils.
		for i in 4:
			var rad:=r*(.873-i*.185)
			art._part("disk",p+Vector3.UP*(.8733+i*.00036),Vector3(rad,.0006,rad),STEEL if i%2==0 else INK)
	else:
		art._part("disk",p+Vector3.UP*.873,Vector3(r*.781,.001,r*.781),metal)
		art._part("disk",p+Vector3.UP*(.874 if solid else .8735),Vector3(r*.735,.001,r*.735),INK if solid else BLACK)
		if not solid:
			for i in 2:
				art._box(p+Vector3.UP*.8745,Vector3(.05,.001,.005),metal,Vector3(0,PI*.5*i,0))

static func _grill(art,x:float,width:float,length:float) -> void:
	art._box(Vector3(x,.847,0),Vector3(width,.022,length),BLACK)
	var n:=floori(width/.042)
	for j in n:
		art._box(Vector3(x+width*((j+.5)/n-.5),.865,0),Vector3(.018,.02,length-.028),IRON)

static func _cooktop(art,line:String,w:float,d:float,edge:String) -> void:
	var width:=w*.5
	var glass:=line in ["cedar","simmer","prism"]
	art._box(Vector3.UP*.812,Vector3(w,.034,d),edge)
	art._box(Vector3.UP*.834,Vector3(w-.018,.016,d-.02),BLACK if glass else INK)
	if glass:art._box(Vector3.UP*.855,Vector3(w-.041,.032,d-.044),BLACK)
	match line:
		"galley","simmer":
			for z in [-PAN_Z,PAN_Z]:_burner(art,0,z,.176,"glass" if glass else "iron",ICE if glass else STEEL)
			for s in [-1.,1.]:
				if line=="galley":
					for j in 3:
						art._box(Vector3((.25+j*.073)*s,.855,0),Vector3(.072,.032,d-.114),[OAK,PINE,"d99c5d"][j])
				else:
					for j in 5:
						art._box(Vector3(.349*s,.872,.046*(j-2)),Vector3(.071,.002,.008),ICE if j==2 else STEEL)
		"daisy","poppy":
			var style:="gas" if line=="poppy" else "coil"
			_burner(art,0,PAN_Z,.187,style,edge)
			for s in [-1.,1.]:
				_burner(art,.222*s,-.215,.158,style,edge)
				if line=="poppy":_burner(art,.334*s,.174,.09,"gas",edge)
		"camp":
			art._box(Vector3.UP*.85,Vector3(w-.063,.024,d-.066),"3e4943")
			_burner(art,0,PAN_Z,.184,"iron",BRASS)
			_burner(art,-.184,-.184,.19,"iron",IRON)
			_burner(art,.233,-.21,.128,"iron",BRASS)
		"mill":
			for x in [-.458,0.,.458]:_burner(art,x,PAN_Z,.167,"coil",STEEL)
			art._box(Vector3(0,.851,-.206),Vector3(w-.137,.024,.348),IRON)
			art._box(Vector3(0,.862,-.206),Vector3(w-.163,.011,.321),INK)
		"loft","olive","turbine":
			for z in [-PAN_Z,PAN_Z]:
				_burner(art,0,z,.17,"gas",edge)
				if line!="loft":_burner(art,-.452,z,.145,"gas",edge)
			_grill(art,width*.63,width*.594,d-.111)
			if line=="loft":_grill(art,-width*.63,width*.594,d-.111)
			if line=="turbine":
				art._box(Vector3(-.797,.853,0),Vector3(.244,.026,d-.088),IRON)
				for j in 10:
					art._box(Vector3(-.797,.867,(j-4.5)*.072),Vector3(.183,.009,.022),INK)
		"cedar","prism":
			for x in [-.45,0.,.45]:
				_burner(art,x,PAN_Z,.186 if x==0. else .145,"glass",edge)
			if line=="cedar":
				for x in [-.301,.301]:_burner(art,x,-PAN_Z,.184,"glass",STEEL)
			else:
				for x in [-.45,0.,.45]:_burner(art,x,-PAN_Z,.165,"glass",ICE)
				for x in [-.224,.224]:
					art._box(Vector3(x,.871,0),Vector3(.007,.003,d-.16),ICE)
		"garnet","coronet":
			art._box(Vector3.UP*.846,Vector3(.484,.026,d-.079),IRON)
			for z in [-PAN_Z,PAN_Z]:_burner(art,0,z,.185,"iron",edge)
			for s in [-1.,1.]:
				if line=="garnet":
					_burner(art,.466*s,0,.2,"gas",edge)
					for z in [-.336,.336]:_burner(art,.466*s,z,.096,"gas",edge)
				else:
					for z in [-PAN_Z,PAN_Z]:_burner(art,.476*s,z,.151,"gas",edge)
					_grill(art,.79*s,.246,d-.091)

static func _oven(art,x:float,y:float,w:float,h:float,paint:String,trim:String,round_door:=false) -> void:
	var at:=Vector3(x,y,.405)
	if round_door:art._soft(at,Vector3(w,h,.067),paint)
	else:art._box(at,Vector3(w,h,.036),paint)
	var window:=Vector3(x,y-.033,.438 if round_door else .424)
	art._box(window,Vector3(w-.122,h-.154,.012),trim)
	art._box(window+Vector3.BACK*.008,Vector3(w-.151,h-.18,.009),BLACK)
	for i in 3:
		art._box(window+Vector3(0,(i-1)*(h-.18)*.211,.014),Vector3(w-.193,.006,.005),"344651")
	_pull(art,Vector3(x,y+h*.5-.057,.442 if round_door else .434),w*.716,trim)

static func _drawer(art,x:float,y:float,w:float,h:float,tint:String,pull:String) -> void:
	art._box(Vector3(x,y,.405),Vector3(w,h,.038),tint)
	_pull(art,Vector3(x,y,.437),w*.571,pull)

static func _range(art,line:String,w:float,d:float) -> void:
	var color:String=RANGES[line][0]
	var metal:String=RANGES[line][1]
	_cooktop(art,line,w,d,metal)
	if line in ["galley","loft"]:
		_open_range(art,line,w,d,color,metal)
		return
	var vintage:=line in ["daisy","camp","poppy","olive","garnet","coronet"]
	var base:=.118 if vintage else .071
	if vintage:_feet(art,w*.5-.105,d*.5-.114,.128,metal)
	else:art._box(Vector3.UP*.04,Vector3(w-.119,.08,d-.139),INK)
	art._box(Vector3(0,(base+.8)*.5,-.031),Vector3(w-.047,.8-base,d-.099),color)
	art._box(Vector3(0,.408,.395),Vector3(w-.057,.659 if not vintage else .579,.018),BLACK)
	art._box(Vector3(0,.734,.405),Vector3(w-.047,.122,.035),metal if line=="mill" else color)
	match line:
		"daisy":
			_oven(art,0,.432,w-.067,.456,color,WHITE,true)
			_vents(art,Vector3(0,.163,.413),w*.64,3,INK)
			for s in [-1.,1.]:_knobs(art,Vector3(.258*s,.728,.426),2,.145,WHITE,IRON)
			_clock(art,Vector3(0,.73,.428),WHITE)
		"camp":
			_iron_door(art,0,.434,w-.086,.449,color,BRASS)
			_drawer(art,0,.164,w-.135,.079,IRON,BRASS)
			for s in [-1.,1.]:_vents(art,Vector3(.28*s,.733,.423),.191,4,INK)
			_knobs(art,Vector3(0,.731,.425),2,.155,BRASS,INK)
		"mill":
			_oven(art,-.191,.375,w-.458,.569,color,SILVER)
			_drawer(art,.51,.241,.354,.311,color,STEEL)
			_vents(art,Vector3(.506,.529,.405),.273,9,STEEL)
			_knobs(art,Vector3(0,.73,.427),4,w*.617,IRON,BLACK)
		"poppy":
			_oven(art,0,.372,w-.078,.392,color,SILVER,true)
			_trim(art,.628,w-.028,SILVER)
			_knobs(art,Vector3(0,.738,.428),5,w*.703,WHITE,INK)
		"cedar":
			for s in [-1.,1.]:
				for i in 3:
					_drawer(art,s*w*.244,.181+.19*i,w*.462,.179,["945334","a76142","895137"][i],PINE)
			art._box(Vector3(0,.736,.426),Vector3(w-.055,.11,.02),INK)
			_knobs(art,Vector3(0,.737,.432),5,w*.676,OAK,IRON)
		"olive","garnet":
			var split:=.538 if line=="olive" else .68
			var x:=(w-.076-split)*.5
			_iron_door(art,-x,.399,split,.514,color,metal)
			_oven(art,split*.5,.444,x*2.-.011,.431,color,metal)
			_drawer(art,split*.5,.175,x*2.-.011,.089,color,metal)
			if line=="olive":
				_knobs(art,Vector3(0,.737,.428),5,w*.72,metal,INK)
			else:
				_clock(art,Vector3(0,.736,.428),BRASS)
				for s in [-1.,1.]:_knobs(art,Vector3(.381*s,.734,.428),4,.417,BRASS,BLACK)
		"simmer":
			for j in 2:_oven(art,0,.223+.292*j,w-.067,.281,color,SILVER)
			_clock(art,Vector3(0,.736,.424),SILVER)
			for s in [-1.,1.]:_knobs(art,Vector3(.245*s,.733,.426),1,0.,STEEL,INK)
		"turbine":
			_oven(art,0,.371,.878,.57,IRON,SILVER)
			for s in [-1.,1.]:
				_drawer(art,.687*s,.544,.468,.22,STEEL,IRON)
				_vents(art,Vector3(.687*s,.252,.406),.37,12,IRON)
			_knobs(art,Vector3(0,.731,.427),7,w*.804,IRON,RED)
		"prism":
			_oven(art,0,.419,.861,.477,INK,ICE)
			for s in [-1.,1.]:
				Kitchen._panel(art,"glacier",s*.557,.372,.438,.229,.572)
			_trim(art,.124,.872,ICE)
			_knobs(art,Vector3(0,.735,.428),6,w*.73,ICE,Kitchen.INDIGO)
		"coronet":
			_royal_range(art,w,color)

static func _trim(art,y:float,w:float,metal:String) -> void:
	art._box(Vector3(0,y,.41),Vector3(w,.054,.038),metal)
	art._box(Vector3(0,y,.428),Vector3(w-.077,.018,.009),INK)

static func _clock(art,p:Vector3,metal:String) -> void:
	art._part("disk",p,Vector3(.053,.011,.053),metal,FACE)
	art._part("disk",p+Vector3.BACK*.014,Vector3(.045,.006,.045),WHITE,FACE)
	for i in 9:
		var angle:=(i-4)*.53
		art._box(p+Vector3(sin(angle)*.035,cos(angle)*.035,.021),Vector3(.004,.009,.003),RED if i>6 else IRON,Vector3(0,0,-angle))
	art._box(p+Vector3(-.009,.011,.024),Vector3(.005,.033,.004),RED,Vector3(0,0,.68))
	art._part("button",p+Vector3.BACK*.026,Vector3(.007,.004,.007),INK,FACE)

static func _iron_door(art,x:float,y:float,w:float,h:float,paint:String,trim:String) -> void:
	art._box(Vector3(x,y,.408),Vector3(w,h,.032),paint)
	art._box(Vector3(x,y,.425),Vector3(w-.056,h-.052,.011),trim)
	art._box(Vector3(x,y,.431),Vector3(w-.072,h-.071,.011),paint)
	var p:=Vector3(x,y,.44)
	art._part("disk",p,Vector3(.144,.005,.144),INK,FACE)
	art._part("disk",p+Vector3.BACK*.006,Vector3(.121,.006,.121),trim,FACE)
	for i in 8:
		var a:=i*PI*.25
		art._box(p+Vector3(.072*sin(a),.072*cos(a),.013),Vector3(.015,.059,.006),INK,Vector3(0,0,-a))
	art._part("button",p+Vector3.BACK*.022,Vector3(.037,.012,.037),INK,FACE)
	for s in [-1.,1.]:
		art._box(p+Vector3(-w*.451,h*.298*s,-.009),Vector3(.078,.042,.018),IRON)
		art._part("button",p+Vector3(-w*.471,h*.298*s,-.006),Vector3(.016,.037,.016),trim)
	_pull(art,p+Vector3.RIGHT*(w*.5-.069),h*.392,trim,true)

static func _open_range(art,line:String,w:float,d:float,paint:String,metal:String) -> void:
	var loft:=line=="loft"
	for s in [-1.,1.]:
		var x:float=s*(w*.5-.071)
		for t in [-1.,1.]:
			var z:float=t*(d*.5-.113)
			art._box(Vector3(x,.36,z),Vector3(.066,.72,.066),paint)
			art._box(Vector3(x,.034,z),Vector3(.072,.068,.072),metal)
			art._part("button",Vector3(x,.181,z+t*.038),Vector3(.015,.009,.015),metal,FACE)
		Kitchen._beam(art,Vector3(x,.169,-.341),Vector3(x,.684,.341),.017,metal)
		art._box(Vector3(0,.158,s*.363),Vector3(w-.132,.072,.053),paint)
	art._box(Vector3(0,.732,-.018),Vector3(w-.05,.132,d-.066),paint)
	_knobs(art,Vector3(0,.731,.436),4 if loft else 2,w*.57,STEEL,RED if loft else BLACK)
	for i in 10:
		art._box(Vector3(0,.189,(i-4.5)*.079),Vector3(w-.123,.031,.053),metal if loft else OAK)
	if loft:
		for i in 3:
			var x:=(i-1)*.423
			var height:=.182+i*.036
			art._part("tumbler",Vector3(x,.203+height*.5,0),Vector3(.169,height*.5,.169),[COPPER,STEEL,IRON][i])
			art._part("disk",Vector3(x,.209+height,0),Vector3(.175,.013,.175),SILVER)
			art._part("button",Vector3(x,.246+height,0),Vector3(.036,.024,.036),INK)
	else:
		art._box(Vector3.UP*.385,Vector3(w-.165,.039,d-.296),PINE)
		for i in 2:
			var x:=(i-.5)*.344
			for j in 5:
				art._part("bowl",Vector3(x,.416+j*.032,0),Vector3(.138,.016,.138),WHITE if j%2 else MINT)

static func _royal_range(art,w:float,color:String) -> void:
	_oven(art,0,.398,.846,.526,color,GOLD,true)
	_clock(art,Vector3(0,.735,.426),GOLD)
	for s in [-1.,1.]:
		var x:float=s*.691
		_knobs(art,Vector3(s*.522,.737,.426),4,.598,GOLD,INK)
		art._box(Vector3(x,.453,.41),Vector3(.444,.418,.039),GOLD)
		art._box(Vector3(x,.453,.433),Vector3(.423,.397,.019),color)
		Kitchen._fan(art,Vector3(x,.314,.444),.394,.291)
		_drawer(art,x,.181,.444,.093,color,GOLD)
		for dx in [-.231,.231]:
			art._part("button",Vector3(x+dx,.393,.432),Vector3(.022,.267,.022),BRASS)
			for y in [.154,.631]:
				art._part("button",Vector3(x+dx,y,.432),Vector3(.031,.018,.031),GOLD)
	for y in [.678,.796]:
		art._box(Vector3(0,y,.418),Vector3(w-.032,.009,.022),GOLD)

static func _fridge(art,line:String,w:float,d:float) -> void:
	if line=="market":
		_market_cooler(art,w,d)
		return
	var compact:=line=="pocket"
	var french:=line=="pantry"
	var color:=RED if compact else STEEL if french else "ef9565"
	var height:=.864 if compact else 1.916 if french else 1.756
	var front:=d*.5-.062
	art._box(Vector3.UP*.057,Vector3(w-.078,.114,d-.125),IRON)
	art._box(Vector3(0,(height+.087)*.5,-.058),Vector3(w-.014,height-.087,d-.121),INK)
	if french:
		for s in [-1.,1.]:
			var x:float=(w*.5-.021)*s
			art._joint(Vector3(x,1.,-.059),Vector3(.042,1.83,d-.124),IRON,.011)
			art._joint(Vector3(w*.249*s,1.293,front-.014),Vector3(w*.481,1.221,.096),color,.018)
			art._box(Vector3((w*.5-.034)*s,1.282,front+.035),Vector3(.022,1.205,.005),SILVER)
			_pull(art,Vector3(.074*s,1.207,front+.026),.774,IRON,true)
			art._joint(Vector3(s*(w*.5-.079),1.896,front-.073),Vector3(.112,.038,.132),SILVER)
			art._part("button",Vector3(s*(w*.5-.079),1.912,front-.075),Vector3(.022,.004,.022),IRON)
			for j in 3:
				art._box(Vector3(.21*s,.049+.021*j,front+.005),Vector3(.366,.009,.012),BLACK)
		for y in [.257,.534]:
			art._joint(Vector3(0,y,front-.016),Vector3(w-.018,.259,.09),STEEL,.018)
			_pull(art,Vector3(0,y+.067,front+.024),w*.727,IRON)
		art._joint(Vector3(-.267,1.344,front+.033),Vector3(.218,.371,.013),IRON,.005)
		art._box(Vector3(-.267,1.295,front+.041),Vector3(.195,.249,.008),BLACK)
		art._box(Vector3(-.267,1.168,front+.048),Vector3(.204,.021,.024),SILVER)
		art._part("disk",Vector3(-.267,1.409,front+.054),Vector3(.018,.013,.013),SILVER)
		art._joint(Vector3(-.267,1.309,front+.047),Vector3(.052,.115,.008),IRON,.003)
		for i in 7:art._box(Vector3(-.267+(i-3)*.024,1.179,front+.05),Vector3(.007,.003,.017),INK)
		_vents(art,Vector3(-.267,1.466,front+.041),.134,3,SILVER)
		return
	art._soft(Vector3(0,(height+.08)*.5,-.067),Vector3(w,height-.076,d-.137),color)
	art._soft(Vector3(0,(height+.092)*.5,front-.013),Vector3(w-.009,height-.105,.093),color)
	if compact:
		_pull(art,Vector3(-.019,.724,front+.024),.306,WHITE)
		_vents(art,Vector3(0,.216,front+.034),.277,4,WALNUT)
		art._part("disk",Vector3(.103,.517,front+.04),Vector3(.058,.012,.058),WHITE,FACE)
		art._box(Vector3(.103,.517,front+.053),Vector3(.044,.044,.005),JADE,Vector3(0,0,PI*.25))
	else:
		_pull(art,Vector3(-.319,1.071,front+.024),.634,SILVER,true)
		for s in [-1.,1.]:
			art._box(Vector3(0,.455+s*.033,front+.028),Vector3(w-.109,.017,.018),WHITE)
		art._part("disk",Vector3(0,1.51,front+.035),Vector3(.134,.007,.046),WHITE,FACE)
		for j in 3:
			art._box(Vector3((j-1)*.041,1.51,front+.046),Vector3(.024,.046,.01),JADE,Vector3(0,0,-.371))
		var tilt:=Vector3(0,0,-.12)
		var note:=Vector3(.18,1.111,front+.037)
		art._box(note,Vector3(.252,.287,.008),WHITE,tilt)
		for i in 5:
			art._box(note+Basis.from_euler(tilt)*Vector3(-.016,.044-i*.031,.005),Vector3(.132+.032*(i%2),.009,.003),IRON,tilt)
		art._part("button",note+Vector3(0,.106,.01),Vector3(.033,.012,.033),RED,FACE)

static func _market_cooler(art,w:float,d:float) -> void:
	# An open-front merchandiser with an insulated back and chilled shelves.
	art._box(Vector3.UP*.143,Vector3(w-.031,.286,d-.044),JADE)
	art._box(Vector3(0,1.014,-d*.5+.079),Vector3(w-.033,1.714,.13),IRON)
	art._box(Vector3.UP*1.836,Vector3(w,.179,d-.016),JADE)
	art._box(Vector3(0,1.755,d*.5-.082),Vector3(w-.095,.048,.093),WHITE)
	_vents(art,Vector3(0,.137,d*.5-.021),w*.808,7,INK)
	for s in [-1.,1.]:
		art._box(Vector3((w*.5-.049)*s,.918,0),Vector3(.086,1.757,d-.072),JADE)
		art._box(Vector3((w*.5-.05)*s,1.03,d*.5-.034),Vector3(.046,1.448,.013),MINT)
		_vents(art,Vector3(.404*s,1.831,d*.5-.005),.513,5,WHITE)
	for j in 4:
		var y:=.305+.358*j
		art._box(Vector3(0,y,0),Vector3(w-.145,.038,d-.132),SILVER)
		art._box(Vector3(0,y+.012,d*.5-.079),Vector3(w-.174,.077,.021),STEEL)
		for i in 6:
			var p:=Vector3((i-2.5)*.205,y+.019,.179)
			var hue:String=[RED,BRASS,MINT,JADE,COPPER,IRON][(j+i)%6]
			if j==3:
				art._box(p+Vector3.UP*.112,Vector3(.145,.224,.222),WHITE)
				art._box(p+Vector3.UP*.111,Vector3(.147,.12,.225),hue)
				for s in [-1.,1.]:
					art._box(p+Vector3(.037*s,.249,0),Vector3(.103,.022,.222),WHITE,Vector3(0,0,-.728*s))
				art._box(p+Vector3.UP*.29,Vector3(.017,.034,.22),hue)
			elif j==1:
				art._part("button",p+Vector3.UP*.081,Vector3(.078,.081,.078),hue)
				art._part("button",p+Vector3.UP*.166,Vector3(.08,.011,.08),BRASS)
				art._box(p+Vector3(0,.084,.078),Vector3(.083,.061,.008),WHITE)
			else:
				for level in 2:
					var at:=p+Vector3.UP*(.068+level*.136)
					art._box(at,Vector3(.182,.118,.344),hue)
					art._box(at+Vector3.UP*.052,Vector3(.189,.019,.351),SILVER)
					art._box(at+Vector3(0,0,.174),Vector3(.101,.041,.008),WHITE)

static func _sink(art,line:String,w:float,d:float) -> void:
	var fixture:String={"copper":"orchard","laundry":"porcelain","dock":"foundry","bakery":"harbor"}[line]
	var shell:String={"copper":COPPER,"laundry":WHITE,"dock":STEEL,"bakery":"9eb9cb"}[line]
	var cut:=Vector2(.693,.546) if line=="dock" else Vector2(.617,.486)
	Kitchen._layer(art,w,d,cut,.85,.05,shell)
	Kitchen._layer(art,w-.077,d-.064,cut,.779,.102,shell)
	art._box(Vector3.UP*.711,Vector3(w-.091,.046,d-.088),shell)
	Kitchen._basin(art,fixture,cut,cut.y*.5+.085)
	if line in ["dock","bakery"]:
		for s in [-1.,1.]:
			var x:float=(w*.5-.084)*s
			for t in [-1.,1.]:
				var p:=Vector3(x,.351,(d*.5-.085)*t)
				if line=="dock":art._part("button",p,Vector3(.036,.351,.036),IRON)
				else:art._box(p,Vector3(.079,.702,.079),JADE)
				art._box(p-Vector3.UP*.317,Vector3(.084,.068,.084),shell)
			art._box(Vector3(x,.156,0),Vector3(.058,.059,d-.105),shell)
		for i in 10:
			art._box(Vector3(0,.194,(i-4.5)*.078),Vector3(w-.139,.029,.044),IRON if line=="dock" else PINE)
		if line=="dock":
			_pull(art,Vector3(0,.775,d*.5-.037),.702,IRON)
			art._box(Vector3(.117,.627,d*.5-.022),Vector3(.251,.296,.023),MINT)
			for j in 2:
				art._box(Vector3(.117,.522+.026*j,d*.5-.01),Vector3(.251,.009,.004),WHITE)
			for j in 6:
				art._box(Vector3((j-2.5)*.118,.925,-d*.5+.028),Vector3(.112,.102,.044),IRON)
		else:
			for s in [-1.,1.]:
				for i in 7:
					art._box(Vector3(s*(.366+.045*i),.878,0),Vector3(.017,.012,.527),SILVER)
				for j in 5:
					art._part("bowl",Vector3(.363*s,.242+j*.038,0),Vector3(.218,.035,.218),WHITE if j%2 else MINT)
			art._box(Vector3(0,.751,d*.5-.033),Vector3(.682,.234,.06),WHITE)
			for j in 15:
				art._box(Vector3((j-7)*.042,.752,d*.5-.008),Vector3(.027,.188,.015),SILVER)
	elif line=="laundry":
		# Exposed drain and water supply between the ceramic piers.
		for s in [-1.,1.]:
			art._box(Vector3(.342*s,.35,0),Vector3(.117,.7,d-.186),WHITE)
			art._box(Vector3(.342*s,.039,0),Vector3(.16,.078,d-.102),STEEL)
			art._part("button",Vector3(.123*s,.346,-.312),Vector3(.023,.346,.023),COPPER)
		art._part("disk",Vector3(0,.509,.032),Vector3(.043,.212,.043),STEEL)
		art._part("disk",Vector3(0,.295,-.188),Vector3(.043,.24,.043),STEEL,FACE)
		art._part("disk",Vector3(0,.176,-.397),Vector3(.043,.176,.043),STEEL)
		art._part("button",Vector3(0,.404,.032),Vector3(.056,.044,.056),IRON)
		art._box(Vector3(0,.961,-.431),Vector3(w-.021,.212,.067),"83b1c3")
		for i in 8:
			art._box(Vector3((i-3.5)*.112,.977,-.393),Vector3(.106,.146,.012),MINT if i%2 else WHITE)
	else:
		_feet(art,w*.5-.107,d*.5-.124,.144,WALNUT)
		art._box(Vector3(0,.418,-.031),Vector3(w-.078,.572,d-.107),WALNUT)
		for s in [-1.,1.]:
			var x:float=s*w*.222
			art._box(Vector3(x,.418,.411),Vector3(.408,.512,.036),OAK)
			for j in 6:
				art._box(Vector3(x+.06*(j-2.5),.423,.434),Vector3(.052,.417,.015),PINE)
			Kitchen._knob(art,Vector3(.074*s,.521,.441),COPPER)
		art._box(Vector3(0,.781,.442),Vector3(w-.067,.181,.054),COPPER)
		for j in 13:
			art._part("button",Vector3((j-6)*.061,.782,.469),Vector3(.012,.005,.012),BRASS,FACE)

static func _washer(art,line:String,w:float,d:float) -> void:
	var paint:String={"sky":"79bad9","garage":IRON,"coast":"215473","linen":MINT}[line]
	var trim:String={"sky":WHITE,"garage":"e57632","coast":BRASS,"linen":OAK}[line]
	var station:=line=="linen"
	var width:=.84 if station else w-.019
	art._box(Vector3(0,.059,-.036),Vector3(width-.119,.118,d-.148),INK)
	if line in ["sky","coast"]:
		art._soft(Vector3(0,.499,-.051),Vector3(width,.888,d-.116),paint)
	else:
		art._box(Vector3(0,.498,-.052),Vector3(width,.888,d-.122),paint)
	# Towels rest at y=.954. The animated label sits 4 mm proud of the
	# display, and the drum glass clears the backing plate by 3 mm.
	art._box(Vector3(0,.935,-.047),Vector3(w,.038,d-.107),trim)
	art._box(Vector3(0,.819,.378),Vector3(width-.048,.163,.043),SILVER if line=="sky" else trim)
	art._box(Vector3(-.227,.821,.399),Vector3(.299,.107,.019),IRON)
	art._box(Vector3(-.227,.821,.406),Vector3(.275,.081,.01),BLACK)
	art._part("disk",Vector3(0,.417,.39),Vector3(.307,.032,.307),trim,FACE)
	art._part("disk",Vector3(0,.417,.425),Vector3(.258,.028,.258),INK,FACE)
	art._part("rim",Vector3(0,.417,.452),Vector3(.232,.116,.232),STEEL,FACE)
	match line:
		"sky":
			_knobs(art,Vector3(.176,.816,.404),2,.161,JADE,WHITE,.05)
			art._soft(Vector3(.276,.417,.428),Vector3(.057,.169,.066),WHITE)
			art._box(Vector3(-.257,.416,.422),Vector3(.061,.114,.038),STEEL)
			_vents(art,Vector3(0,.113,.374),.369,2,IRON)
		"garage":
			_knobs(art,Vector3(.168,.818,.403),4,.328,BLACK,IRON,.033)
			for s in [-1.,1.]:
				art._box(Vector3(.404*s,.42,.384),Vector3(.074,.708,.049),BLACK)
				for y in [.131,.691]:
					art._part("button",Vector3(.404*s,y,.412),Vector3(.024,.014,.024),STEEL,FACE)
				for j in 5:
					art._box(Vector3(.406*s,.267+j*.063,.41),Vector3(.062,.018,.018),trim,Vector3(0,0,.433))
			art._box(Vector3(.289,.422,.44),Vector3(.048,.151,.061),STEEL)
			_trim(art,.095,.623,STEEL)
		"coast":
			_knobs(art,Vector3(.108,.82,.411),1,0.,IRON,WHITE,.047)
			_clock(art,Vector3(.299,.82,.415),INK)
			for i in 12:
				var angle:=TAU*i/12.
				var p:=Vector3(.279*sin(angle),.417+.279*cos(angle),.432)
				art._part("button",p,Vector3(.014,.014,.014),IRON,FACE)
			for s in [-1.,1.]:
				art._box(Vector3(.29*s,.413,.433),Vector3(.069,.124,.039),BRASS)
				art._part("button",Vector3(.29*s,.413,.444),Vector3(.021,.091,.021),SILVER)
			for j in 2:
				art._box(Vector3(0,.103+j*.027,.371),Vector3(width-.156,.014,.025),WHITE)
		"linen":
			_knobs(art,Vector3(.168,.818,.405),3,.267,WALNUT,WHITE)
			for s in [-1.,1.]:
				var x:float=.573*s
				art._box(Vector3(x,.477,-.415),Vector3(.29,.954,.094),WALNUT)
				art._box(Vector3(.695*s,.462,-.036),Vector3(.064,.924,d-.123),OAK)
				for j in 3:
					var y:=.057+.298*j
					art._box(Vector3(x,y,-.03),Vector3(.274,.04,d-.128),OAK)
					if s>0:Kitchen._towels(art,Vector3(x-.033,y+.02,.176),.177,MINT)
					else:
						art._box(Vector3(x+.028,y+.144,.121),Vector3(.217,.236,.476),PINE)
						art._box(Vector3(x+.028,y+.156,.364),Vector3(.104,.047,.018),IRON)
			_pull(art,Vector3(.267,.415,.441),.147,WALNUT,true)
