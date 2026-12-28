extends RefCounted
## The street block owns all geometry and captions. Only the storefront
## needs a new collider. Pier markers sit on the existing canal wall.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Lettering=preload("res://scripts/dealer_lot.gd")
const TEAL:="155454"
const INK:="18363d"+Tag.METAL
const BRASS:="dc9953"+Tag.METAL
const IVORY:="fff0c4"
const WOOD:="9a5d39"+Tag.WOOD
const LAMP:="ffda81"

static func build(b,origin:Vector2,pier:int) -> void:
	var center:=origin+Vector2(20.,20.)
	var nameplate:String=["Tide & Timber","Heron Quay","Lantern Basin"][pier]
	var paint:String=[TEAL,"294f70","77334b"][pier]
	for side:float in [-1.,1.]:
		var x:=center.x+side*2.68
		var z:=center.y+side*13.08
		for edge:float in [-1.,1.]:
			var post:=x+2.32*edge
			b._box(post,1.4,z,.15,2.1,.15,INK)
			b._box(post,2.5,z,.19,.16,.19,BRASS)
			b._box(post,2.69,z,.15,.26,.15,LAMP+Tag.LAMP)
			b._box(post,2.85,z,.24,.065,.24,INK)
		b._box(x,1.91,z,4.66,.94,.18,INK)
		b._box(x,1.91,z,4.42,.82,.21,paint)
		for trim:float in [-.43,.43]:b._box(x,1.91+trim,z,4.52,.057,.23,BRASS)
		Lettering.label_3d(b,Vector3(x,1.91,z+side*.116),PI if side<0. else 0.,nameplate,IVORY,.55,4.1)
	match pier:
		0:shop(b,origin+Vector2(9.,10.))
		1:heron(b,origin+Vector2(14.8,11.54))
		2:lanterns(b,center)

static func shop(b,at:Vector2) -> void:
	var x:=at.x
	var z:=at.y
	# Keep the entire east-hand quay open between the kiosk and water.
	# The north-facing counter is reachable from the public walk.
	b.solids.append(Rect2(x-2.18,z-2.46,4.36,4.74))
	b._box(x,.112,z,4.36,.224,4.55,"776350")
	b._box(x,1.37,z+.84,4.2,2.55,2.75,TEAL)
	b._box(x,1.58,z-.55,4.1,2.1,.1,INK)
	for side:float in [-1.,1.]:
		b._box(x+side*2.02,1.44,z,.19,2.65,4.42,TEAL)
		for j in 14:b._box(x+side*2.13,1.42,z-2.+j*.31,.048,2.44,.041,"236769")
		b._box(x+side*2.02,1.43,z-2.185,.22,2.81,.24,WOOD)
		b._box(x+side*2.02,2.12,z-2.324,.16,.34,.13,LAMP+Tag.LAMP)
		for height:float in [1.91,2.33]:b._box(x+side*2.02,height,z-2.33,.24,.077,.21,INK)
	b._box(x,.55,z-2.08,4.1,1.07,.56,WOOD)
	for slat in 21:b._box(x-1.89+.189*slat,.58,z-2.372,.166,.91,.043,"bd8050" if slat%3 else "ae7044")
	b._box(x,1.087,z-2.086,4.31,.1,.752,"e8ba79")
	b._box(x,1.016,z-2.403,4.28,.05,.061,INK)
	# Merchandising shelves, rows of hinged tackle boxes, hooks and floats.
	for tier in 3:
		var height:=1.09+tier*.42
		b._box(x-.27,height,z-.829,2.37,.073,.52,"d9995f")
		for i in 7:
			var rack:=x-1.26+i*.33
			var tint:String=["80aa91","cc5345","dba84b","4798bc"][(i+tier)%4]
			b._box(rack,height+.166,z-.86,.266,.26,.26,tint)
			b._box(rack,height+.199,z-.995,.187,.064,.02,IVORY)
			b._box(rack,height+.311,z-.86,.277,.052,.276,INK)
	for i in 5:
		var pole:=x+1.12+i*.17
		var length:=1.63+float(i%3)*.177
		b._box(pole,1.36,z-1.27,.033,length,.033,IVORY,.08)
		b._box(pole-.043,.819,z-1.27,.068,.49,.066,"ca8554",.08)
		b._box(pole-.017,1.089,z-1.354,.118,.126,.066,"71939c")
		b._box(pole+.014,1.544,z-1.35,.065,.133,.073,"f3643a")
	b._box(x-.93,1.22,z-2.,.6,.19,.44,INK)
	b._box(x-.93,1.414,z-2.,.42,.224,.17,"355361")
	b._box(x-.93,1.43,z-2.089,.343,.12,.018,"95eebd")
	b._box(x+.6,1.22,z-2.086,.92,.165,.46,"ba764b")
	for i in 8:
		b._box(x+.24+i*.103,1.33,z-2.09,.087,.117,.265,"f57948" if i%2 else IVORY)
	# Ribbed metal roof and striped awning above the counter.
	b._box(x,2.718,z,4.84,.242,5.05,INK)
	for i in 15:
		var u:=x+(i-7)*.31
		var tint:=IVORY if i%2 else "d45439"
		b._box(u,2.858,z,.063,.065,5.01,"396463")
		var tilt:=Basis(Vector3.RIGHT,-.255)*Basis.from_scale(Vector3(.31,.084,1.19))
		b._boxes.append([Transform3D(tilt,Vector3(u,2.607,z-2.64)),tint])
		b._box(u,2.381,z-3.207,.304,.163,.094,tint)
	b._box(x,3.311,z-2.09,4.5,1.1,.25,WOOD)
	b._box(x,3.311,z-2.09,4.367,.98,.304,TEAL)
	Lettering.label_3d(b,Vector3(x,3.451,z-2.25),PI,"Tide & Timber",IVORY,.549,4.)
	Lettering.label_3d(b,Vector3(x,3.023,z-2.25),PI,"TACKLE   ·   BAIT   ·   FISH",LAMP,.221,3.9)

static func heron(b,at:Vector2) -> void:
	# White and slate harbour sculpture on a timber piling.
	var x:=at.x
	var z:=at.y
	b._box(x,.48,z,.49,.96,.49,WOOD)
	b._box(x,.87,z,.519,.11,.519,INK)
	b._box(x,1.,z,.59,.086,.59,BRASS)
	for s:float in [-1.,1.]:
		b._box(x+s*.1,1.51,z,.042,.97,.042,INK,.092*s)
		b._box(x+s*.116,1.068,z-.067,.072,.056,.21,BRASS)
	b._box(x,2.14,z,.477,.55,.92,"d2e3ec")
	for s:float in [-1.,1.]:
		for n in 4:b._box(x+s*.23,2.28-n*.102,z+.067+n*.122,.147,.133,.822,"728e9b")
	b._box(x,2.586,z-.319,.224,.76,.224,"e9f4ed")
	b._box(x,2.925,z-.431,.31,.282,.51,"e9f4ed")
	b._box(x,2.912,z-.91,.122,.113,.553,BRASS)
	for s:float in [-1.,1.]:b._box(x+s*.157,2.976,z-.54,.025,.059,.054,INK)

static func lanterns(b,center:Vector2) -> void:
	# Suspended lanterns over the water, clear of the towpaths and boats.
	for row:float in [-1.,1.]:
		var z:=center.y+row*7.63
		for s:float in [-1.,1.]:
			b._box(center.x+6.92*s,1.98,z,.099,3.96,.099,INK)
		for i:int in range(-6,7):
			var x:=center.x+i*1.07
			var h:=3.14+.019*i*i
			b._box(x,h,z,1.113,.035,.035,INK,-.036*i)
			if i%2:continue
			b._box(x,h-.17,z,.024,.36,.024,INK)
			b._box(x,h-.54,z,.34,.515,.34,LAMP+Tag.LAMP)
			for cap:float in [-.293,.293]:b._box(x,h-.54+cap,z,.35,.082,.35,"923c36")
			b._box(x,h-.957,z,.054,.243,.054,BRASS)
