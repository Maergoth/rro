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
			draw_design(id,piece[4]*.5-.044,piece[5]*.5-.044)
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
