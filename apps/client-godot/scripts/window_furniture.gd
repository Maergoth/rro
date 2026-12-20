extends "res://scripts/home_furniture.gd"
## Use the same silhouettes and palettes as the walkable plan. Capture each
## design once as low-detail primitives shared by all the visible windows.
## No tweens, timers, lights, water, characters, or collision are constructed.
static var patterns:={}
var pattern:=[]

func _part(shape:String,at:Vector3,radii:Vector3,tint:String,angles:=Vector3.ZERO) -> void:
	# Omit tiny stitches, book titles and fittings that are below street LOD.
	if radii[radii.max_axis_index()]<.024 or shape in ["ring","rim"]:return
	var kind:="box"
	if shape in ["disk","button"]:kind="tube"
	elif shape in ["bowl","tumbler"]:kind="pot"
	elif shape in ["ball","pearl"]:kind="ball"
	pattern.append([kind,Transform3D(Basis.from_euler(angles)*Basis.from_scale(radii*2.),at),Color(tint,.7)])

func _ceramic(p:Vector3) -> void:
	_part("ball",p+Vector3.UP*.13,Vector3(.114,.137,.114),SEA)
	_part("disk",p+Vector3.UP*.244,Vector3(.048,.054,.048),GOLD)
	for i in 4:
		var point:=Vector3(cos(1.6*i)*.093,.42+i*.025,sin(1.6*i)*.093)
		_part("disk",p+point*.7,Vector3(.005,.141,.005),"456a44",Basis(Quaternion(Vector3.UP,point.normalized())).get_euler())
		_part("ball",p+point,Vector3(.061,.045,.051),RUST if i%2 else LINEN)

func _bowl_shell() -> void:
	_part("tumbler",Vector3(0,.313,.082),Vector3(.218,.123,.304),LINEN)
	_part("disk",Vector3(0,.441,.082),Vector3(.194,.024,.284),"d8e0e0")

func stage(kit,frame:Transform3D,pieces:Array) -> void:
	for piece in pieces:
		var id:String=piece[0]
		if not patterns.has(id):
			pattern=[]
			var w:=float(piece[4])*.5-.044
			var d:=float(piece[5])*.5-.044
			if piece.size()>6:draw_collection(id,w,d,piece[6],piece[7] if piece.size()>7 else "")
			else:draw_design(id,w,d)
			patterns[id]=pattern
		var turn:=Basis(Vector3.UP,-deg_to_rad(piece[3]))
		var pivot:Transform3D=frame*Transform3D(turn,Vector3(piece[1]*.5,0,piece[2]*.5))
		for part in patterns[id]:
			kit.enqueue(part[0],pivot*part[1],part[2])

func draw_design(id:String,w:float,d:float) -> void:
	match id:
		"bed":_bed(w,d)
		"armchair","sofa":_sofa(w,d,id=="armchair")
		"bookcase","nightstand","dresser","tv":
			_cabinet(id,w,d)
			if id=="dresser":_drawer_front(w,d*.5-.017,.145+2.5*(.922-.176)/3.,(.922-.176)/3.)
		"wardrobe":
			_feet(w*.5-.08,d*.5-.084,.137)
			_box(Vector3(0,.98,0),Vector3(w-.022,1.76,d-.017),WALNUT)
			_box(Vector3(0,1.88,0),Vector3(w,.042,d),OAK)
			for sign_x in [-1.,1.]:
				_box(Vector3(w*.23*sign_x,1.,d*.5),Vector3(w*.45,1.72,.027),OAK)
				for y in [.53,1.38]:
					_box(Vector3(w*.23*sign_x,y,d*.5+.021),Vector3(w*.374,.748,.012),"b96e3f")
				_box(Vector3(sign_x*.059,1.,d*.5+.041),Vector3(.034,.21,.027),GOLD)
		"floor-lamp":_lamp(0.,1.637)
		"fridge","sink":_kitchen(id,w,d)
		"counter","counter-sink","island","vanity":_worktop(id,w+.043,d)
		"rug","runner","kilim":
			var shade:String={"rug":"164360","runner":"bb692b","kilim":"8d3633"}[id]
			_box(Vector3(0,.004,0),Vector3(w,.008,d-.088),shade)
			_box(Vector3(0,.01,0),Vector3(w-.058,.002,d-.15),GOLD)
			_box(Vector3(0,.012,0),Vector3(w-.119,.002,d-.211),shade)
		"toilet","shower","washer":_bath(id)
		"chair":
			_feet(.157,.157,.445)
			_box(Vector3(0,.457,0),Vector3(w,.073,d),WALNUT)
			_box(Vector3(0,.511,0),Vector3(w-.04,.052,d-.04),SEA)
			for side in [-1.,1.]:_box(Vector3(.172*side,.721,-.181),Vector3(.054,.539,.055),OAK)
			_box(Vector3(0,.814,-.181),Vector3(w-.111,.276,.051),SEA)
		"desk","coffee-table","table-two":
			var h:=.416 if id=="coffee-table" else .742
			_feet(w*.5-.095,d*.5-.088,h)
			_box(Vector3(0,h-.061,0),Vector3(w-.076,.071,d-.081),EDGE)
			_box(Vector3(0,h,0),Vector3(w,.061,d),OAK)
			if id=="desk":
				_box(Vector3(0,h+.29,-.26),Vector3(.071,.489,.049),INK)
				_box(Vector3(0,h+.39,-.235),Vector3(.672,.42,.045),INK)
				_box(Vector3(0,h+.39,-.206),Vector3(.628,.371,.023),SEA)
			else:
				_part("tumbler",Vector3(.164,h+.094,0),Vector3(.062,.063,.062),LINEN)
				_box(Vector3(-.174,h+.047,0),Vector3(.214,.03,.293),SEA)
		"range":
			_box(Vector3(0,.478,0),Vector3(w,.886,d),"8e9ca8")
			_box(Vector3(0,.921,0),Vector3(w,.051,d),INK)
			_box(Vector3(0,.41,d*.5),Vector3(w*.86,.436,.028),INK)
			for x in [-.42,0.,.42]:
				_part("disk",Vector3(x,.958,.165),Vector3(.149,.022,.149),"52616a")
				_box(Vector3(x,.78,d*.5),Vector3(.078,.078,.052),EDGE)
		"plants":
			_box(Vector3(0,.391,0),Vector3(w,.73,d),WALNUT)
			_box(Vector3(0,.731,0),Vector3(w,.118,d),OAK)
			for i in 4:
				var x:=.335*(i-1.5)
				_part("bowl",Vector3(x,.881,0),Vector3(.144,.099,.144),RUST)
				for j in 5:
					var angle:float=TAU*j/5.
					_part("ball",Vector3(x+.086*sin(angle),1.032,.082*cos(angle)),Vector3(.061,.15,.046),"64944b",Vector3(0,angle,.49))


# Only the outline and large colour fields read through a street window.
# Reuse the room swatches without constructing a surface or action nodes.
const Lounge=COLLECTIONS.lounge
const Decor=COLLECTIONS.decor
const Kitchen=COLLECTIONS.kitchen
const Interior=COLLECTIONS.interior
const Arcade=COLLECTIONS.arcade
const Appliance=COLLECTIONS.appliance
const Bathroom=COLLECTIONS.bathroom
const Tub=COLLECTIONS.tub
const SWATCHES:={
	"harbor":[Lounge.OAK,Lounge.NAVY,Lounge.IVORY],
	"orchard":[Lounge.HONEY,Lounge.SAGE,Lounge.IVORY],
	"metro":[Lounge.WALNUT,Lounge.TEAL,Lounge.OCHRE],
	"foundry":[Lounge.IRON,Lounge.SADDLE,Lounge.BRASS],
	"sakura":[Lounge.INK,Lounge.PINK,Lounge.ASH],
	"royale":[Lounge.WALNUT,Lounge.PLUM,Lounge.GOLD],
	"glacier":[Lounge.STEEL,Lounge.INDIGO,Lounge.ICE],
	"solstice":[Lounge.CLAY,Lounge.AQUA,Lounge.BRASS]
}

func draw_collection(id:String,w:float,d:float,category:String,series:String) -> void:
	var paint:Array=SWATCHES.get(series,[WALNUT,SEA,OAK])
	var frame:String=paint[0]
	var fabric:String=paint[1]
	var trim:String=paint[2]
	match category:
		"bed":_window_bed(id,w,d,frame,fabric,trim)
		"sofa","armchair":_window_lounge(id,w,d,frame,fabric,trim)
		"chair":_window_chair(id,w,d,frame,fabric,trim)
		"counter","island","vanity","counter-sink":_window_counter(id,w,d,category,series)
		"table-two","coffee-table":_window_table(id,w,d,category=="table-two",frame,fabric,trim)
		"floor-lamp":_window_lamp(id,w,frame,fabric)
		"plants":_window_garden(id,w,d,frame,fabric)
		"bookcase":_window_shelves(id,w,d,frame,fabric,trim)
		"wardrobe","nightstand","dresser","tv","desk":_window_interior(id,w,d,category)
		"pool-table","dart-board","pinball":_window_arcade(id,w,d,category)
		"range","sink","washer","fridge":_window_appliance(id,w,d,category)
		"shower":_window_shower(id,w,d)
		"toilet":_window_toilet(id,w)
		"bath":_window_tub(id,w,d)
		"carpet":
			var yarn:Array=Decor.WEAVES[id]
			for i in 3:
				var span:=Vector3(w-.107*i,.004,d-.107*i)*.5
				_part("disk" if id.ends_with("-round") else "box",Vector3(0,.004+i*.003,0),span,yarn[i])

func _window_bed(id:String,w:float,d:float,frame:String,fabric:String,trim:String) -> void:
	if id=="solstice-bed":
		_part("disk",Vector3.UP*.142,Vector3(w*.459,.142,d*.459),frame)
		_part("disk",Vector3.UP*.414,Vector3(w*.456,.149,d*.456),fabric)
		_part("disk",Vector3(0,.565,.265),Vector3(.361,.009,.361),trim)
		for i:int in range(-2,3):
			var t:=i*.304
			var h:=.912-.089*i*i
			_box(Vector3(sin(t)*1.116,.285+h*.5,-cos(t)*1.116),Vector3(.356,h,.139),frame,Vector3(0,-t,0))
		return
	var top:=.285 if id=="sakura-bed" else .485 if id=="harbor-cot" else .627
	var base:=top*.538
	_box(Vector3.UP*base*.5,Vector3(w,base,d),frame)
	_box(Vector3.UP*(base+top)*.5,Vector3(w-.065,top-base,d-.083),LINEN)
	_box(Vector3(0,top,d*.113),Vector3(w-.037,.091,d*.724),trim if id=="metro-bed" else fabric)
	if id!="harbor-cot":
		var h:float={"sakura-bed":.627,"royale-bed":1.054,"foundry-bed":.672,
			"orchard-bed":.884,"metro-bed":.757}.get(id,.822)
		var z:=-d*.5+.052
		_box(Vector3(0,base+h*.5,z),Vector3(w-.036,h,.103),frame if id in ["foundry-bed","cherry-sleigh-bed"] else fabric)
		_box(Vector3(0,base+h-.05,z+.011),Vector3(w,.084,.124),trim)
		if id=="orchard-bed":_box(Vector3(0,.938,z+.147),Vector3(w-.121,.271,.202),frame)
		if id in ["foundry-bed","cherry-sleigh-bed"]:_box(Vector3(0,.509,-z),Vector3(w,.433,.103),frame)
	if id=="glacier-bed":
		for side in [-1.,1.]:
			var x:float=(w*.5-.074)*side
			for end in [-1.,1.]:_box(Vector3(x,1.139,(d*.5-.079)*end),Vector3(.074,2.278,.074),frame)
			_box(Vector3(x,2.175,0),Vector3(.069,.069,d-.083),frame)
			_box(Vector3(0,2.175,(d*.5-.079)*side),Vector3(w-.081,.069,.069),frame)
	_box(Vector3(0,top+.075,-d*.316),Vector3(w*.746,.154,.343),LINEN)

func _window_lounge(id:String,w:float,d:float,frame:String,fabric:String,trim:String) -> void:
	if id=="corded-pouf":
		_part("disk",Vector3.UP*.153,Vector3(.22,.153,.22),RUST)
		_part("disk",Vector3.UP*.153,Vector3(.224,.029,.224),GOLD)
		return
	if id=="harbor-sling":
		for side in [-1.,1.]:
			_box(Vector3(.381*side,.496,.054),Vector3(.049,1.194,.059),frame,Vector3(-.64,0,0))
			_box(Vector3(.344*side,.235,-.046),Vector3(.044,.851,.055),frame,Vector3(1.056,0,0))
		_box(Vector3(0,.374,.101),Vector3(.657,.047,.484),fabric,Vector3(-.22,0,0))
		for i:int in range(-1,2):
			_box(Vector3(i*.219,.643,-.206),Vector3(.219,.039,.658),trim if i else fabric,Vector3(1.271,0,0))
		return
	if id=="solstice-sofa":
		for i:int in range(-1,2):
			var turn:=Transform3D(Basis(Vector3.UP,-i*.463),Vector3(i*.627,0,abs(i)*.152-.175))
			_box(turn.origin+Vector3.UP*.212,Vector3(.677,.424,.805),frame,turn.basis.get_euler())
			_box(turn*Vector3(0,.641,-.315),Vector3(.793,.527,.2),fabric,turn.basis.get_euler())
		return
	if id=="corner-sectional":
		fabric="66849a"
		frame="465b73"
		trim="a1bbbe"
		_box(Vector3(-.711,.23,.485),Vector3(.745,.46,.486),trim)
	elif id=="tufted-sofa":
		fabric="713345"
		trim="924451"
	var depth:=d-.455 if id=="corner-sectional" else d
	var z:=(depth-d)*.5
	var top:=.29 if id=="sakura-sofa" else .462
	var fill:=trim if id in ["tufted-sofa","corner-sectional"] else fabric
	_box(Vector3(0,top*.312,z),Vector3(w-.141,top*.624,depth-.108),frame)
	_box(Vector3(0,top*.807,z),Vector3(w-.086,top*.386,depth-.046),fill)
	if id=="harbor-daybed":
		for side in [-1.,1.]:
			_part("disk",Vector3(side*(w*.5-.175),.539,0),Vector3(.122,d*.441,.122),trim,Vector3(PI*.5,0,0))
		return
	if id=="royale-chaise":
		for i in 4:
			var h:=.639-i*.152
			_box(Vector3((i-1.5)*w*.239,top+h*.5,z-depth*.4),Vector3(w*.239,h,.158),fabric)
		_part("disk",Vector3(-w*.41,.651,z),Vector3(.15,depth*.42,.15),fabric,Vector3(PI*.5,0,0))
		return
	var h:float={"royale-wingback":.83,"glacier-orbit":.66,"orchard-rocker":.728}.get(id,.501)
	_box(Vector3(0,top+h*.5,z-depth*.341),Vector3(w-.161,h,.18),trim if id=="metro-settee" else fabric,Vector3(-.145,0,0))
	if id=="solstice-nest":
		_box(Vector3(0,.869,-.412),Vector3(.061,1.738,.052),trim)
		_box(Vector3(0,1.735,-.282),Vector3(.073,.059,.313),trim)
	for side in [-1.,1.]:
		var x:float=side*(w*.5-.078)
		_box(Vector3(x,top,z),Vector3(.139,.419,depth-.15),frame if id in ["orchard-rocker","metro-settee","sakura-sofa"] else fabric)
		if id=="solstice-nest":
			_box(Vector3(x*.55,1.196,-.192),Vector3(.064,1.172,.072),trim,Vector3(0,0,side*.385))
		elif id=="royale-wingback":
			_box(Vector3(x,.917,-.222),Vector3(.158,.534,.219),fabric)
		elif id in ["glacier-sofa","corner-sectional","sakura-sofa"]:
			_box(Vector3(x*.75,top+.148,z-.03),Vector3(.342,.311,.179),trim,Vector3(-.26,0,-.18*side))

func _window_chair(id:String,w:float,d:float,frame:String,fabric:String,trim:String) -> void:
	var stool:=id in ["foundry-stool","soda-stool"]
	var h:=.664 if stool else .466
	if id=="soda-stool" or id=="tulip-chair":
		frame=LINEN
		fabric=RUST
	if id=="bentwood-chair":fabric=Lounge.CHERRY
	if id=="channel-bench":fabric="a34858"
	if id=="cantilever-chair":
		frame=Lounge.CHROME
		fabric=INK
	if stool or id=="tulip-chair":
		_part("disk",Vector3.UP*h*.5,Vector3(.051,h*.5,.051),frame)
		_part("bowl",Vector3.UP*.039,Vector3(.209,.039,.209),frame,Vector3(PI,0,0))
		_part("disk",Vector3.UP*(h-.041),Vector3(.216,.051,.216),fabric)
		if stool:return
	else:
		for side in [-1.,1.]:
			_box(Vector3(side*w*.363,h*.435,0),Vector3(.064,h*.87,d-.086),frame)
		_box(Vector3(0,h-.041,0),Vector3(w,.082,d),trim if id in ["orchard-bench","saddle-stool"] else fabric)
		if id in ["orchard-bench","saddle-stool"]:return
	var z:=-d*.5+.031
	var width:=w-.058
	var back:=.381 if id in ["metro-wishbone","cantilever-chair"] else .544 if id=="channel-bench" else .446
	for side in [-1.,1.]:_box(Vector3(side*width*.456,h+back*.5-.015,z),Vector3(.043,back+.03,.046),frame)
	_box(Vector3(0,h+.66*back,z),Vector3(width,.62*back,.058),frame if id=="tulip-chair" else fabric)
	_box(Vector3(0,h+back,z),Vector3(w,.049,.06),trim if id=="sakura-chair" else frame)


func _window_counter(id:String,w:float,d:float,category:String,series:String) -> void:
	var paint:String=Kitchen.CASES.get(series,LINEN)
	var trim:String=Kitchen.EDGES.get(series,Kitchen.STEEL)
	var top:String=Kitchen.SLABS.get(series,OAK if series else Kitchen.CHALK)
	if id=="foundry-island":
		for side in [-1.,1.]:
			for end in [-1.,1.]:_box(Vector3((w*.5-.061)*side,.418,(d*.5-.061)*end),Vector3(.074,.836,.074),paint)
			_part("bowl",Vector3(.305*side,.341,0),Vector3(.183,.144,.183),Kitchen.SADDLE)
		_box(Vector3.UP*.186,Vector3(w-.08,.039,d-.081),top)
		_box(Vector3.UP*.845,Vector3(w+.043,.06,d),top)
		return
	if id=="porcelain-stand":
		_part("bowl",Vector3.UP*.356,Vector3(.117,.356,.131),paint)
		_part("bowl",Vector3.UP*.756,Vector3(.228,.119,.219),paint)
	elif category=="vanity":
		for side in [-1.,1.]:
			_box(Vector3(side*w*.406,.38,0),Vector3(.066,.76,d-.093),paint)
		_box(Vector3(0,.594,0),Vector3(w-.096,.475,d-.076),paint)
		_box(Vector3.UP*.85,Vector3(w,.05,d),top)
		_box(Vector3(0,.574,d*.5-.039),Vector3(w*.713,.046,.044),trim)
	else:
		_box(Vector3.UP*.055,Vector3(w-.126,.11,d-.155),INK)
		_box(Vector3.UP*.456,Vector3(w-.012,.717,d-.054),paint)
		_box(Vector3.UP*.809,Vector3(w,.04,d-.011),trim)
		_box(Vector3.UP*.85,Vector3(w+.043,.05,d),top)
		var count:=3 if w>1.25 else 2
		for i in count:
			var x:=w*((i+.5)/count-.5)
			_box(Vector3(x,.712,d*.5-.024),Vector3(.131,.04,.042),trim)
	if category in ["vanity","counter-sink"]:
		var lip:=1.242 if series in ["harbor","orchard","royale","solstice",""] else 1.118
		_box(Vector3(0,.876,0),Vector3(minf(.585,w-.114),.018,.296),Kitchen.STEEL)
		_box(Vector3(0,(lip+.875)*.5,-.191),Vector3(.039,lip-.875,.039),trim)
		_box(Vector3(0,lip,-.072),Vector3(.041,.048,.271),trim)
		if lip>1.2:_box(Vector3(0,1.18,.045),Vector3(.04,.144,.04),trim)

func _window_table(id:String,w:float,d:float,dining:bool,frame:String,fabric:String,trim:String) -> void:
	var h:=.748 if dining else .376 if id=="sakura-kotatsu" else .447
	if id in ["metro-oval","glacier-facet","tulip-bistro","solstice-sun"]:
		_part("bowl",Vector3.UP*.04,Vector3(w*.262,.04,d*.279),frame,Vector3(PI,0,0))
		_part("disk",Vector3.UP*h*.5,Vector3(.097,h*.45,.097),frame)
		_part("disk",Vector3.UP*(h-.045),Vector3(w*.5,.036,d*.5),trim)
		_part("disk",Vector3.UP*(h-.013),Vector3(w*.48,.013,d*.48),LINEN if id=="tulip-bistro" else fabric)
	else:
		if id in ["harbor-trunk","sakura-kotatsu"]:
			_box(Vector3.UP*(h-.064)*.5,Vector3(w-.046,h-.064,d-.036),fabric)
		else:
			for side in [-1.,1.]:
				_box(Vector3(side*w*.344,(h-.064)*.5,0),Vector3(.091,h-.064,d-.149),frame)
			_box(Vector3.UP*.143,Vector3(w-.054,.044,d*.741 if not dining else .077),frame)
		_box(Vector3.UP*(h-.032),Vector3(w,.064,d),frame if dining else trim)
		if id=="royale-banquet":_box(Vector3.UP*h,Vector3(.448,.013,d-.008),fabric)

func _window_lamp(id:String,w:float,frame:String,fabric:String) -> void:
	var point:Vector3=Decor.LIGHTS[id][0]
	var shade:String=Decor.LIGHTS[id][1]
	if id=="sakura-lantern":
		_box(Vector3.UP*.653,Vector3(.355,1.246,.355),shade)
		for side in [-1.,1.]:
			_box(Vector3(.177*side,.637,0),Vector3(.041,1.274,.368),frame)
		for y in [.117,.624,1.253]:_box(Vector3.UP*y,Vector3(.381,.064,.381),frame)
		return
	if id=="foundry-tripod":
		for side in [-1.,1.]:_box(Vector3(.086*side,.659,0),Vector3(.04,1.325,.047),frame,Vector3(0,0,side*.13))
		_part("disk",point-Vector3.BACK*.141,Vector3(.144,.156,.144),frame,Vector3(PI*.5,0,0))
		_part("disk",point+Vector3.BACK*.022,Vector3(.118,.017,.118),shade,Vector3(PI*.5,0,0))
		return
	var base:=-.247 if id=="royale-arc" else 0.
	var h:=1.52 if base else point.y
	_part("disk",Vector3(base,.033,0),Vector3(.197,.033,.197),frame)
	_box(Vector3(base,h*.5,0),Vector3(.058,h,.058),frame)
	if base:
		for side in [-1.,1.]:_box(Vector3(.011+side*.134,h+.122,0),Vector3(.043,.373,.047),GOLD,Vector3(0,0,side*.787))
		_box(Vector3(point.x,h-.047,0),Vector3(.043,.149,.043),GOLD)
	if id in ["harbor-beacon","orchard-lamp","solstice-sundial"]:
		_part("disk",Vector3.UP*h*.318,Vector3(.119,h*.318,.119),fabric)
		_part("disk",Vector3.UP*h*.6,Vector3(w*.47,.027,w*.47),frame)
	var r:=.129 if id=="orchard-lamp" else .248 if id=="metro-tulip" else .192
	_part("bowl",point,Vector3(.181,r,.181),shade,Vector3(PI,0,0))
	_part("disk",point-Vector3.UP*(r-.019),Vector3(.189,.021,.189),fabric)

func _window_garden(id:String,w:float,d:float,frame:String,fabric:String) -> void:
	if id in ["sakura-trellis","herb-ladder"]:
		var height:=1.39 if id=="herb-ladder" else 1.46
		for side in [-1.,1.]:
			_box(Vector3(side*.401,height*.5,-.143),Vector3(.066,height,.063),frame)
		for i in 3:
			var p:=Vector3(0,.213+.406*i,.017)
			_box(p,Vector3(.858,.198,.357),fabric)
			_part("ball",p+Vector3.UP*.153,Vector3(.354,.174,.168),"669858")
		return
	var lift:=.688 if id in ["hanging-herbs","basil-pedestal"] else 0.
	var h:=.226 if lift else .586 if id=="foundry-sage" else .345 if id=="thyme-barrel" else .414
	if lift:
		_part("disk",Vector3.UP*.035,Vector3(.206,.035,.206),frame)
		if id=="hanging-herbs":
			_box(Vector3(-.192,.798,0),Vector3(.046,1.596,.046),frame)
			_box(Vector3(-.092,1.58,0),Vector3(.241,.041,.041),frame)
			_box(Vector3(0,1.228,0),Vector3(.031,.704,.031),GOLD)
		else:_part("disk",Vector3.UP*.359,Vector3(.087,.661*.5,.087),LINEN)
	_part("box" if w>d else "bowl",Vector3.UP*(lift+h*.5),Vector3(w*.45,h*.5,d*.451),frame if id=="solstice-chives" else fabric)
	var leaf:=.288 if id in ["foundry-sage","solstice-chives","basil-pedestal"] else .19
	for i:int in range(-1,2):
		_part("ball",Vector3(w*.261*i,lift+h+leaf*.56,0),Vector3(w*.222,leaf,d*.373),"79a558" if i else "4a814e")

func _window_shelves(id:String,w:float,d:float,frame:String,fabric:String,trim:String) -> void:
	if id=="book-tree":
		_box(Vector3.UP*.92,Vector3(.103,1.84,.271),frame)
		for i in 7:
			var side:=1 if i%2 else -1
			_box(Vector3(side*.196,.277+i*.241,0),Vector3(.429,.202,.271),BOOKS[i],Vector3(0,0,.456*side))
		return
	if id in ["metro-steps","glacier-globe"]:
		for i in 3:
			var h:=(.831+i*.32) if id=="metro-steps" else (1.06 if i==1 else 1.751)
			var x:=(i-1)*w/3.
			_box(Vector3(x,h*.5,0),Vector3(w/3.-.01,h,d),frame)
			_box(Vector3(x,h*.59,.026),Vector3(w/3.-.104,h*.665,d-.028),fabric)
		if id=="glacier-globe":_part("ball",Vector3.UP*1.263,Vector3.ONE*.211,trim)
		return
	var h:float={"cookbook-rack":1.163,"folio-tower":1.775,"index-bureau":1.692}.get(id,1.556)
	_box(Vector3.UP*h*.5,Vector3(w,h,d-.072),frame)
	for i in 4:
		var p:=Vector3(0,h*(.16+.231*i),d*.5-.044)
		_box(p,Vector3(w-.113,h*.169,.083),BOOKS[i] if i%2 else fabric)
		_box(p-Vector3.UP*(h*.091),Vector3(w-.065,.033,.087),trim)
	if id=="royale-arch":_part("disk",Vector3.UP*h,Vector3(.441,.172,.399),fabric,Vector3(PI*.5,0,0))
	if id=="harbor-skiff":_box(Vector3.UP*h,Vector3(.516,.516,.368),fabric,Vector3(0,0,.785))


func _window_interior(id:String,w:float,d:float,category:String) -> void:
	match category:
		"wardrobe":
			var swatch:Array=Interior.WARDROBES[id]
			var h:=2.041 if id=="cane-wardrobe" else 1.94
			_box(Vector3(0,h*.5,-.025),Vector3(w,h,d-.051),swatch[0])
			for side in [-1.,1.]:
				_box(Vector3(.219*side,.994,.192),Vector3(.432,1.706,.066),swatch[1])
				_box(Vector3(.061*side,.961,.23),Vector3(.035,.231,.037),swatch[2])
			if id=="arch-wardrobe":
				_part("disk",Vector3.UP*1.813,Vector3(.456,.209,.402),swatch[0],Interior.FRONT)
				_box(Vector3.UP*1.878,Vector3(w,.062,d),swatch[2])
		"dresser":
			var swatch:Array=Interior.DRESSERS[id]
			var h:float=swatch[0]
			_box(Vector3(0,h*.5,-.044),Vector3(w,h,d-.088),swatch[1])
			var n:=5 if id=="tool-dresser" else 3
			for i in n:
				var p:=Vector3(0,h*((i+.5)*.85/n+.105),.173)
				_box(p,Vector3(w-.091,h*.807/n,.084),swatch[2])
				_box(p+Vector3.BACK*.05,Vector3(w*.378,.035,.033),swatch[3])
			if id=="apothecary-dresser":_box(Vector3(0,h+.128,-.081),Vector3(w-.097,.254,.26),swatch[2])
			elif id=="bobbin-dresser":_box(Vector3(0,h+.073,-.159),Vector3(w-.092,.161,.081),swatch[3])
			elif id=="waterfall-dresser":_box(Vector3(-.432,h+.047,0),Vector3(.251,.103,.197),swatch[3])
		"nightstand":
			var p:Vector3=Interior.LIGHTS[id][0]
			if id=="stack-nightstand":
				for i in 3:_box(Vector3(.037 if i%2 else -.037,.115+i*.23,0),Vector3(.384,.224,.412),Interior.STEEL if i%2 else Interior.INK)
			elif id=="tripod-nightstand":
				for side in [-1.,1.]:
					_box(Vector3(.127*side,.302,0),Vector3(.053,.606,.059),Interior.TEAK,Vector3(0,0,.162*side))
				_part("disk",Vector3.UP*.587,Vector3(.223,.048,.223),Interior.ASH)
			else:
				_part("disk",Vector3.UP*.274,Vector3(.193,.274,.193),Interior.RED if id=="moon-nightstand" else Interior.TEAK)
				_part("disk",Vector3.UP*.548,Vector3(.222,.028,.222),Interior.ASH)
			_box(Vector3(p.x,p.y-.131,p.z),Vector3(.038,.317,.038),Interior.BRASS)
			_part("ball" if id=="moon-nightstand" else "bowl",p,Vector3(.158,.161,.154),Interior.LIGHTS[id][1],Vector3(PI,0,0))
			if id=="moon-nightstand":_box(Vector3(-.134,.833,0),Vector3(.057,.557,.057),GOLD,Vector3(0,0,-.221))
		"tv":
			var center:Vector3=Interior.DISPLAYS[id][0]
			var zoom:float=Interior.DISPLAYS[id][1]
			if id=="tube-tv":
				_box(Vector3(0,.687,-.023),Vector3(w,.559,.393),Interior.OAK)
				for side in [-1.,1.]:
					_box(Vector3(.334*side,.225,0),Vector3(.078,.45,.236),Interior.TEAK)
					_box(Vector3(.145*side,1.141,0),Vector3(.037,.505,.036),Interior.STEEL,Vector3(0,0,-.583*side))
			elif id=="easel-tv":
				for side in [-1.,1.]:_box(Vector3(side*.326,.775,0),Vector3(.078,1.57,.168),Interior.OAK,Vector3(0,0,.21*side))
			else:
				var cinema:=id=="cinema-tv"
				var height:=2.024 if cinema else 1.432
				_box(Vector3.UP*.092,Vector3(w,.184,d),Interior.EBONY)
				_box(Vector3(0,center.y*.5,-.109),Vector3(.214,center.y,.146),INK)
				for side in [-1.,1.]:
					_box(Vector3((w*.5-.128)*side,height*.5,0),Vector3(.229,height,.352),Interior.RED if cinema else INK)
				if cinema:_box(Vector3.UP*1.947,Vector3(w,.151,d),Interior.EBONY)
			_box(center-Vector3.BACK*.048,Vector3(1.176*zoom,.709*zoom,.082),Interior.INK)
			_box(center,Vector3(1.115*zoom,.627*zoom,.019),Interior.CERULEAN)
		"desk":
			var double:=id=="broadcast-desk"
			var hood:=id=="rolltop-desk"
			var slab:String=Interior.INK if double else Interior.TEAK if hood else Interior.ASH
			for side in [-1.,1.]:
				_box(Vector3(w*.366*side,.349,0),Vector3(.304 if hood else .091,.698,d-.114),Interior.CERULEAN if id=="studio-desk" else Interior.EBONY)
			_box(Vector3(0,.721,0),Vector3(w,.064,d),slab)
			if hood:
				_box(Vector3(0,1.138,-.405),Vector3(w,.773,.137),slab)
				_box(Vector3(0,1.519,-.239),Vector3(w,.15,.47),Interior.TEAK)
			var h:=1.061 if id=="sawhorse-desk" else 1.326 if double else 1.268
			if double or hood:_box(Vector3(0,1.021,-.292),Vector3(w*.813,.074,.184),Interior.STEEL)
			for i in (2 if double else 1):
				var x:=(i-.5)*.745 if double else 0.
				_box(Vector3(x,.879,-.232),Vector3(.076,.268,.059),INK)
				_box(Vector3(x,h-.145,-.184),Vector3(.56,.29,.051),INK)
				_box(Vector3(x,h-.145,-.15),Vector3(.515,.247,.019),Interior.CERULEAN)
			_box(Vector3(0,.778,.144),Vector3(.562,.051,.162),INK)

func _window_arcade(id:String,w:float,d:float,category:String) -> void:
	var line:=id.get_slice("-",0)
	var colors:Array=Arcade.PAINT[line]
	var base:String=colors[0]
	var paint:String=colors[1]
	var trim:String=colors[2]
	match category:
		"pool-table":
			for side in [-1.,1.]:
				if line=="rail":
					for end in [-1.,1.]:
						_part("disk",Vector3(side*.815,.264,.486*end),Vector3(.264,.073,.264),trim,Interior.FRONT)
				elif line=="opal":_part("bowl",Vector3(side*.661,.253,0),Vector3(.29,.253,.393),base)
				else:_box(Vector3(side*.858,.254,0),Vector3(.204,.508,1.165),base)
			_box(Vector3.UP*.649,Vector3(w,.382,d),base)
			_box(Vector3.UP*.837,Vector3(w-.17,.012,d-.168),paint)
			_box(Vector3.UP*.649,Vector3(w+.005,.038,d+.007),trim)
		"dart-board":
			var center:=Vector3(0,1.461,-.091)
			if line=="porthole":
				_part("disk",Vector3.UP*.077,Vector3(.409,.077,.213),base)
				_part("disk",Vector3.UP*.504,Vector3(.134,.431,.134),base)
				_part("disk",center,Vector3(.471,.083,.471),trim,Interior.FRONT)
			else:
				var top:=2.108 if line=="marquee" else 2.026
				if line=="coach":
					for side in [-1.,1.]:_box(Vector3(.256*side,.478,0),Vector3(.091,.96,.157),base,Vector3(0,0,.238*side))
				else:
					_box(Vector3.UP*.466,Vector3(.755,.932,.29),base)
					_box(Vector3(0,.512,.148),Vector3(.609,.633,.024),paint)
				_box(center,Vector3(w-.043,1.036,.157),base)
				_box(Vector3(0,top-.071,-.084),Vector3(w,.142,.232),paint)
			_box(Vector3.UP*.941,Vector3(w,.081,d-.02),trim)
			for i in 4:_part("disk",Vector3(0,1.461,.009+i*.018),Vector3(.391-i*.108,.011,.391-i*.108),[INK,LINEN,INK,RUST][i],Interior.FRONT)
		"pinball":
			var top:=1.822 if line=="pier" else 1.932
			for side in [-1.,1.]:
				for end in [-1.,1.]:
					_box(Vector3(.333*side,.336,.545*end),Vector3(.111,.672,.124),trim if line=="pier" else base)
			_box(Vector3.UP*.803,Vector3(w-.037,.359,d-.037),base)
			_box(Vector3.UP*.977,Vector3(w,.062,d),trim)
			_box(Vector3.UP*1.007,Vector3(w-.133,.012,d-.093),INK)
			_box(Vector3(0,(top+1.)*.5,-.588),Vector3(w,top-1.,.227),base)
			_box(Vector3(0,1.413,-.459),Vector3(w-.119,.587,.036),paint)
			_part("disk",Vector3(0,1.413,-.434),Vector3(.178,.011,.178),trim,Interior.FRONT)
			_box(Vector3(0,.802,d*.5-.011),Vector3(.219,.155,.027),INK)


func _window_appliance(id:String,w:float,d:float,category:String) -> void:
	var line:=id.get_slice("-",0)
	match category:
		"range":
			var paint:String=Appliance.RANGES[line][0]
			var trim:String=Appliance.RANGES[line][1]
			if line in ["camp","mill"]:
				for side in [-1.,1.]:_box(Vector3((w*.5-.082)*side,.352,0),Vector3(.081,.704,d-.145),paint)
				_box(Vector3.UP*.146,Vector3(w-.057,.049,d-.076),trim)
				_box(Vector3.UP*.738,Vector3(w,.202,d-.049),paint)
			else:
				_box(Vector3.UP*.414,Vector3(w-.027,.828,d-.056),paint)
				var n:=2 if line in ["olive","turbine","coronet"] else 1
				for i in n:
					var x:=w*((i+.5)/n-.5)
					_box(Vector3(x,.39,d*.5-.031),Vector3(w*.822/n,.361,.054),Appliance.INK)
					_box(Vector3(x,.608,d*.5),Vector3(w*.643/n,.045,.031),trim)
			_box(Vector3.UP*.83,Vector3(w,.046,d),Appliance.BLACK)
			for side in [-1.,1.]:
				for end in [-1.,1.]:
					_part("disk",Vector3(w*.242*side,.862,end*.223),Vector3(.151,.013,.151),Appliance.IRON)
				_box(Vector3(side*w*.234,.74,d*.5),Vector3(.163,.068,.03),trim)
		"fridge":
			if line=="market":
				_box(Vector3(0,.96,-.057),Vector3(w,1.92,d-.127),Appliance.JADE)
				_box(Vector3(0,1.011,d*.5-.118),Vector3(w-.177,1.474,.05),INK)
				for i in 4:
					_box(Vector3(0,.438+i*.36,d*.5-.065),Vector3(w-.236,.221,.062),BOOKS[i])
					_box(Vector3(0,.302+i*.36,d*.5-.062),Vector3(w-.164,.047,.116),Appliance.SILVER)
				return
			var h:=.866 if line=="pocket" else 1.916 if line=="pantry" else 1.758
			var paint:String=Appliance.RED if line=="pocket" else Appliance.STEEL if line=="pantry" else "ef9565"
			_box(Vector3.UP*h*.5,Vector3(w,h,d-.041),paint)
			if line!="pocket":_box(Vector3(0,h*.326,0),Vector3(w+.003,.023,d-.029),Appliance.INK)
			if line=="pantry":
				_box(Vector3(0,h*.656,d*.5-.023),Vector3(.033,h*.67,.018),Appliance.IRON)
				for side in [-1.,1.]:_box(Vector3(.083*side,1.195,d*.5),Vector3(.037,.557,.04),Appliance.BLACK)
			else:_box(Vector3(-w*.31,h*.61,d*.5),Vector3(.038,.223,.04),Appliance.SILVER)
		"sink":
			var paint:String={"copper":Appliance.COPPER,"laundry":Appliance.WHITE,"dock":Appliance.STEEL,"bakery":"9eb9cb"}[line]
			var top:=1.164 if line=="dock" else 1.338
			if line=="copper":_box(Vector3.UP*.352,Vector3(w-.118,.704,d-.102),Appliance.WALNUT)
			else:
				for side in [-1.,1.]:
					_box(Vector3((w*.5-.095)*side,.358,0),Vector3(.084,.716,d-.161),Appliance.JADE if line=="bakery" else paint)
				if line!="laundry":_box(Vector3.UP*.195,Vector3(w-.15,.035,d-.116),OAK if line=="bakery" else INK)
			_box(Vector3.UP*.781,Vector3(w,.188,d),paint)
			_box(Vector3.UP*.875,Vector3(.591,.012,.463),Appliance.IRON)
			_box(Vector3(0,(top+.875)*.5,-.332),Vector3(.047,top-.875,.043),Appliance.STEEL)
			_box(Vector3(0,top-.021,-.181),Vector3(.047,.044,.342),Appliance.STEEL)
			_box(Vector3(0,top-.082,-.03),Vector3(.046,.131,.044),Appliance.STEEL)
		"washer":
			var paint:String={"sky":"79bad9","garage":Appliance.IRON,"coast":"215473","linen":Appliance.MINT}[line]
			var trim:String={"sky":Appliance.WHITE,"garage":"e57632","coast":Appliance.BRASS,"linen":Appliance.OAK}[line]
			_box(Vector3(0,.46,-.045),Vector3(w,.92,d-.099),paint)
			_box(Vector3.UP*.932,Vector3(w,.044,d-.012),trim)
			_box(Vector3(0,.821,.401),Vector3(.725,.14,.052),trim)
			_part("disk",Vector3(0,.405,.405),Vector3(.316,.043,.316),Appliance.SILVER,Interior.FRONT)
			_part("disk",Vector3(0,.405,.449),Vector3(.262,.015,.262),Appliance.INK,Interior.FRONT)

func _window_tub(id:String,w:float,d:float) -> void:
	var colors:Array=Tub.FINISH[id]
	var h:float=colors[0]
	var soft:bool=colors[1]>.6
	var trim:String=colors[4]
	var style:String=colors[5]
	var rise:=.143 if style=="feet" else 0.
	if rise:
		for side in [-1.,1.]:
			for end in [-1.,1.]:_part("ball",Vector3(w*.248*side,.098,d*.193*end),Vector3(.093,.098,.094),trim)
	_part("bowl" if soft else "box",Vector3.UP*(h+rise)*.5,Vector3(w*.472,(h-rise)*.5,d*.472),colors[2])
	_part("disk" if soft else "box",Vector3.UP*(h-.018),Vector3(w*.496,.026,d*.496),trim)
	_part("disk" if soft else "box",Vector3.UP*(h+.008),Vector3(w*.455,.01,d*.455),colors[3])
	_part("disk",Vector3.UP*(h+.019),Vector3(w*.391,.006,d*.391),Tub.DARK)
	var top:=h+(.211 if style in ["slab","spa","sunrise","panel"] else .288)
	_box(Vector3(w*.462,(top+h)*.5,0),Vector3(.056,top-h,.055),trim)
	_box(Vector3(w*.369,top-.022,0),Vector3(w*.223,.044,.057),trim)

func _window_toilet(id:String,w:float) -> void:
	const TANKS:={
		"plinth":[.844,Bathroom.PEARL],"slate":[1.111,Bathroom.SLATE],"chain":[1.859,Bathroom.TEAL],
		"chrome":[1.165,Bathroom.STEEL],"bamboo":[1.196,Bathroom.TEAK],"tulip":[.926,Bathroom.ROSE],
		"linen":[1.516,Bathroom.WHITE],"ziggurat":[.938,Bathroom.INK],"rail":[.924,Bathroom.PEARL],
		"shell":[1.217,Bathroom.TEAL],"alcove":[1.416,Bathroom.INK],"garden":[1.478,Bathroom.SAGE],
		"crown":[1.532,Bathroom.PLUM]
	}
	var line:=id.get_slice("-",0)
	var top:float=TANKS[line][0]
	var paint:String=TANKS[line][1]
	_bowl_shell()
	if line!="slate":_part("bowl",Vector3(0,.115,.071),Vector3(.146,.115,.183),Bathroom.PEARL,Vector3(PI,0,0))
	var h:=.855 if line in ["garden","linen"] else .929 if line in ["shell","alcove"] else top
	if line in ["chrome","chain"]:
		_part("disk",Vector3(0,top*.452,-.327),Vector3(.036,top*.452,.036),Bathroom.BRASS if line=="chain" else paint)
		_box(Vector3(0,top-.157,-.327),Vector3(.392 if line=="chain" else .094,.314,.196),paint)
		return
	if line=="tulip":_part("ball",Vector3(0,.639,-.338),Vector3(.195,.287,.131),paint)
	else:
		var span:=.388 if line in ["rail","garden","linen"] else w-.059
		_box(Vector3(0,h*.5,-.344),Vector3(span,h,.215),paint)
		_box(Vector3(0,h-.026,-.34),Vector3(span+.031,.051,.231),Bathroom.BRASS if line in ["crown","ziggurat"] else Bathroom.STEEL)
	if line in ["shell","alcove"]:_part("disk",Vector3(0,.921,-.337),Vector3(.424,.122,top-.921),Bathroom.TEAL,Interior.FRONT)
	elif line in ["linen","garden","rail"]:
		for side in [-1.,1.]:
			_box(Vector3(.373*side,top*.5,-.33),Vector3(.066,top,.171),Bathroom.TEAK if line=="garden" else Bathroom.STEEL)
			if line=="garden":_part("ball",Vector3(.31*side,1.266,-.309),Vector3(.14,.209,.139),Bathroom.SAGE)
			if line=="rail":_box(Vector3(.373*side,.758,.023),Vector3(.059,.06,.715),Bathroom.STEEL)
		if line=="linen":_box(Vector3(0,1.421,-.319),Vector3(w-.09,.136,.192),Bathroom.PEARL)

func _window_shower(id:String,w:float,d:float) -> void:
	var swatch:Array=Bathroom.SHOWERS[id]
	var frame:String=swatch[0]
	var panel:String=swatch[1]
	var metal:String=swatch[2]
	var line:=id.get_slice("-",0)
	var h:float={"poolside":2.138,"subway":2.144,"penny":2.048,"arcade":2.082,"solar":2.11,"aurora":2.31}.get(line,2.2)
	var back:=-d*.5+.047
	_box(Vector3.UP*.064,Vector3(w,.128,d),frame)
	_box(Vector3.UP*.128,Vector3(w-.132,.036,d-.132),panel)
	if line=="aurora":
		for i:int in range(-2,3):
			var height:=h-.12*i*i
			_box(Vector3(.27*i,height*.5,back+.087*i*i),Vector3(.257,height,.095),panel if i%2 else frame)
	else:
		var span:=.144 if line=="poolside" else w-.046
		_box(Vector3(0,h*.5,back),Vector3(span,h,.083),panel)
		if line in ["penny","arcade"]:
			_part("disk",Vector3(0,h,back),Vector3(span*.467,.044,.445 if line=="penny" else .354),frame,Interior.FRONT)
		elif line in ["pavilion","solar"]:
			_box(Vector3(0,h+.062,0),Vector3(w,.12,d),frame)
			_box(Vector3(0,h+.16,0),Vector3(w-.32,.136,d-.242),metal)
			if line=="solar":
				_part("disk",Vector3(0,1.463,back+.051),Vector3(.312,.021,.312),metal,Interior.FRONT)
				_box(Vector3(0,2.384,0),Vector3(.639,.14,.519),frame)
	if line in ["cabana","corner","loft","factory","pavilion","cedar","bamboo","solar"]:
		for side in [-1.,1.]:
			var x:float=(w*.5-.053)*side
			_box(Vector3(x,h*.5,.308),Vector3(.062,h,.066),frame)
			_box(Vector3(x,h-.011,-.032),Vector3(.065,.058,.769),metal)
	_box(Vector3(0,1.492,back+.057),Vector3(.048,1.187,.05),metal)
	_box(Vector3(0,2.072,-.182),Vector3(.054,.051,.377),metal)
	_part("box" if swatch[4]=="square" else "disk",Vector3.UP*2.044,Vector3(.145,.043,.143),metal)
