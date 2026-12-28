extends "res://scripts/service_clerk.gd"
## A forecourt is one streamed block. Static parts join the street batches.
## Only the clerk uses a rig and only while this shop is nearby.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Signs=preload("res://scripts/dealer_lot.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Grove=preload("res://scripts/street_grove.gd")
const Kit=preload("res://scripts/relay_fittings.gd")
const NAVY:="213350"
const PETROL:="107571"
const RED:="bd4636"
const GOLD:="f1ae52"
const IVORY:="fff1cf"
const LIGHT:="ffda81"+Tag.LAMP
const RUBBER:="222e38"
const ALLOY:="869894"
const WALL:="e2d8bf"
const ICE:="5ecad4"
const Handle=preload("res://scripts/dispenser_handle.gd")
var handles:Array[Handle]=[]

static func counter(place:Dictionary) -> Vector2:
	return Vector2(place.x,place.z+12.8)

func dispenser(b,x:float,z:float,side:float,electric:bool) -> void:
	var face:=x+side*.368
	b._box(face,1.181,z-.266,.085,.18,.205,RUBBER+Tag.RUBBER)
	b._box(face+side*.047,1.177,z-.266,.02,.034,.128,ALLOY+Tag.BRUSHED)
	b._box(face+side*.058,1.177,z-.266,.004,.011,.106,"0a1620"+Tag.RUBBER)
	# The adjacent bank is a vent grille. All input is on the real handle.
	b._box(face,1.175,z+.13,.036,.108,.378,NAVY+Tag.RUBBER)
	for j in 9:
		b._box(face+side*.022,1.175,z-.024+.038*j,.019,.078,.013,ALLOY+Tag.BRUSHED)
	for s in [-1.,1.]:
		b._box(x,1.443,z+.581*s,.5,.795,.017,"aab8be"+Tag.BRUSHED)
	# Side access hatch, recessed nozzle, strain relief and hanging loop.
	for j in 3:
		b._box(face+side*.025,.836-.079*j,z,.031,.031,.414,"101d24"+Tag.RUBBER)
		b._box(face+side*.032,.851-.079*j,z,.044,.009,.433,ALLOY+Tag.BRUSHED)
	var edge:=-1. if electric else 1.
	b._box(x+side*.196,1.805,z+.598*edge,.131,.104,.048,RUBBER+Tag.RUBBER)
	b._box(x+side*.237,1.2,z+.6*edge,.201,.43,.161,NAVY+Tag.MOULDING)
	b._box(x+side*.34,1.25,z+.624*edge,.062,.246,.128,RUBBER+Tag.RUBBER)
	b._box(x+side*.384,1.401,z+.628*edge,.162,.026,.177,ALLOY+Tag.BRUSHED)
	b._box(x+side*.386,1.08,z+.628*edge,.157,.038,.162,ALLOY+Tag.BRUSHED)
	var handle:=Handle.new()
	b.add_child(handle)
	handle.setup(b._paint,x,z,side,electric)
	handles.append(handle)

func forecourt(b,x:float,z:float) -> void:
	# Twin through lanes. The shared gas island faces both lanes and an
	# electric lead reaches each outside lane from its own column.
	for offset in [-7.4,0.,7.4]:
		var at:float=x+offset
		b.solids.append(Rect2(at-.755,z-3.095,1.51,6.19))
		for s:float in [-1.,1.]:
			var post:=z+s*2.37
			b._box(at,1.956,post,.015,3.477,.44,"556785"+Tag.BRUSHED)
			for j in [-1.,1.]:
				b._box(at+j*.19,2.47,post,.018,2.318,.438,"435677"+Tag.ENAMEL)
		if offset:dispenser(b,at,z,-signf(offset),true)
		else:
			dispenser(b,at,z-.858,-1.,false)
			dispenser(b,at,z+.858,1.,false)
	for s:float in [-1.,1.]:
		var lane:=x+s*3.7
		for edge:float in [-1.,1.]:
			b._box(lane+edge*2.06,.012,z+.724,.087,.009,9.29,IVORY)
			b._box(lane+edge*2.06,.012,z+5.38,.57,.009,.104,IVORY)
			b._box(lane+edge*1.65,3.963,z,.239,.071,5.67,"455066"+Tag.BRUSHED)
			b._box(lane+edge*1.65,3.916,z,.161,.034,5.57,LIGHT)
		b._box(lane,.012,z-3.87,2.914,.009,.168,GOLD)
	b._box(x,4.13,z+.37,19.28,.229,8.92,NAVY+Tag.ENAMEL)
	for j in 13:b._box(x+(j-6)*1.52,3.976,z+.37,.012,.006,8.85,"101e32"+Tag.RUBBER)
	for j in 6:b._box(x,3.976,z+.37+(j-2.5)*1.51,19.29,.006,.012,"101e32"+Tag.RUBBER)
	for s:float in [-1.,1.]:
		b._box(x,4.56,z+.37+s*4.565,6.276,.918,.21,NAVY+Tag.ENAMEL)
		Signs.label_3d(b,Vector3(x,4.572,z+.37+s*4.69),PI if s<0. else 0.,"R E L A Y",IVORY,.82,5.3)
		for j in 3:b._box(x+s*(3.422+j*.364),4.599,z-4.205,.191,.436,.055,IVORY+Tag.ENAMEL,.32)
		for j in 3:
			var seam:=z+.37+(j-1)*3.814
			b._box(x+9.815*s,4.607,seam,.011,.572,.016,"652a27"+Tag.RUBBER)
			b._box(x+9.147*s,4.607,z+.37+4.57*s,.017,.57,.014,"652a27"+Tag.RUBBER)

static func stock(b,x:float,z:float) -> void:
	b._box(x,1.13,z+.41,2.75,2.18,.123,NAVY+Tag.ENAMEL)
	for side:float in [-1.,1.]:
		b._box(x+side*1.36,1.12,z,.08,2.24,.832,"463229"+Tag.WOOD)
		b._box(x+side*1.36,1.12,z-.416,.062,2.24,.032,NAVY+Tag.BRUSHED)
	for tier in 4:
		var y:=.326+tier*.475
		b._box(x,y,z,2.711,.075,.756,"674426"+Tag.WOOD)
		b._box(x,y,z-.386,2.732,.089,.044,NAVY+Tag.MOULDING)
		b._box(x,y+.035,z-.417,2.725,.016,.019,GOLD+Tag.BRUSHED)
		# The back row also carries shelf colour in the distance model.
		for j in 4:
			b._box(x+(j-1.5)*.636,y+.157,z+.182,.598,.231,.265,["984533","774932","bd802b","67944e"][(tier+j)%4]+Tag.MOULDING)
			b._box(x+(j-1.5)*.636,y-.009,z-.412,.114,.044,.017,IVORY)

static func market(b,x:float,z:float,branch:String) -> void:
	# Shop door is always open. The till faces the two pump lanes.
	b._box(x,.024,z+15.1,12.81,.067,10.24,"9c8873"+Tag.TILE)
	b._box(x,1.71,z+20.1,12.8,3.42,.23,"aa8564")
	for j in 33:
		b._box(x+(j-16)*.38,1.659,z+19.944,.352,3.179,.106,"8c5238"+Tag.WOOD if j%3 else "955a3f"+Tag.WOOD)
	# Group products by shelf. Warm shelf lights and a recessed rail at the
	# back make the depth readable through the glass from the pump.
	b._box(x,1.678,z+19.864,5.028,1.63,.087,"382c27"+Tag.WOOD)
	for j in 5:
		var shelf:=1.017+.391*j
		b._box(x,shelf,z+19.724,5.046,.068,.428,NAVY+Tag.ENAMEL)
		b._box(x,shelf+.02,z+19.504,5.052,.017,.019,GOLD+Tag.BRUSHED)
		if j==4:break
		for i in 18:
			var product:=x+(i-8.5)*.274
			var hue:String=[PETROL,"ab4528","cd8024","6b8537"][(floori(i/6.)+j)%4]
			var rise:=.24+.033*((floori(i/3.)+j)%3)
			var at:=shelf+.034
			b._box(product,at+rise*.5,z+19.698,.227,rise,.214,hue+Tag.MOULDING)
			b._box(product,at+rise-.012,z+19.695,.233,.028,.226,IVORY+Tag.MOULDING)
			b._box(product,at+rise*.52,z+19.588,.156,.067,.009,IVORY if j%2 else NAVY)
	for s in [-1.,1.]:
		b._box(x+2.51*s,1.795,z+19.725,.081,1.641,.452,NAVY+Tag.ENAMEL)
		b._box(x+2.43*s,1.795,z+19.725,.023,1.581,.047,LIGHT)
	Signs.label_3d(b,Vector3(x,2.853,z+19.847),PI,"R E L A Y   /   M A R K E T",IVORY,.209,3.54)
	b.solids.append(Rect2(x-6.4,z+19.96,12.8,.28))
	for side:float in [-1.,1.]:
		b._box(x+side*6.302,1.71,z+15.1,.216,3.42,10.18,WALL)
		b._box(x+side*6.302,.351,z+15.1,.275,.692,10.18,"77675a"+Tag.PAVING)
		for j in 9:b._box(x+side*6.302,1.962,z+10.27+j*1.184,.242,2.584,.035,"bcaf97"+Tag.BRUSHED)
		b.solids.append(Rect2(x+side*6.302-.11,z+10.,.22,10.2))
		var win:=x+side*3.893
		b.solids.append(Rect2(win-2.49,z+9.867,4.98,.266))
		b._box(win,.433,z+10.,4.972,.866,.25,PETROL+Tag.ENAMEL)
		b._box(win,2.99,z+10.,4.972,.49,.25,PETROL+Tag.ENAMEL)
		b._box(win,.131,z+9.855,4.993,.184,.105,NAVY+Tag.BRUSHED)
		b._box(win,2.761,z+9.842,4.993,.042,.194,GOLD+Tag.BRUSHED)
		b.station.windows.pane(b,Vector3(win,1.814,z+10.))
		for i in 4:b._box(win+(i-1.5)*1.599,1.725,z+9.975,.098,3.45,.222,NAVY+Tag.BRUSHED)
		b._box(win,.875,z+9.941,5.006,.087,.328,IVORY+Tag.PAVING)
		b._box(x+side*1.34,1.649,z+10.,.142,3.28,.29,RED+Tag.ENAMEL)
		b._box(x+side*2.64,3.258,z+15.4,.204,.082,5.74,LIGHT)
		b._box(x+side*4.38,2.421,z+12.341,2.82,.449,.139,NAVY+Tag.ENAMEL)
		Signs.label_3d(b,Vector3(x+side*4.38,2.423,z+12.26),PI,"Oat bar" if side<0. else "Trail mix",IVORY,.32,2.57)
		stock(b,x+side*4.38,z+12.68)
		b.solids.append(Rect2(x+side*4.38-1.41,z+12.22,2.82,.94))
		stock(b,x+side*4.38,z+18.9)
		b.solids.append(Rect2(x+side*4.38-1.41,z+18.44,2.82,.94))
	b._box(x,3.46,z+14.811,13.13,.26,11.201,NAVY+Tag.ENAMEL)
	b._box(x,3.649,z+14.811,13.244,.125,11.279,RED+Tag.ENAMEL)
	b._box(x,3.443,z+9.129,8.81,.861,.227,PETROL+Tag.ENAMEL)
	b._box(x,3.866,z+9.11,8.89,.071,.273,GOLD+Tag.BRUSHED)
	b._box(x,3.029,z+9.11,8.89,.067,.273,NAVY+Tag.ENAMEL)
	Signs.label_3d(b,Vector3(x,3.459,z+9.001),PI,"RELAY  •  "+branch.to_upper()+"  MARKET",IVORY,.493,8.22)
	b._box(x,.555,z+14.,5.2,1.076,.865,NAVY+Tag.ENAMEL)
	b._box(x,1.093,z+14.,5.362,.093,.949,"b78056"+Tag.WOOD)
	b._box(x,1.044,z+14.,5.333,.02,.946,GOLD+Tag.BRUSHED)
	b.solids.append(Rect2(x-2.7,z+13.48,5.4,2.4))
	for j in 25:b._box(x+(j-12)*.201,.56,z+13.549,.181,.873,.063,"975a35"+Tag.WOOD if j%3 else "8d5133"+Tag.WOOD)
	Signs.label_3d(b,Vector3(x-1.16,1.489,z+13.91),PI,"Welcome",IVORY,.073,.381).visibility_range_end=30.
	Signs.label_3d(b,Vector3(x+1.468,1.185,z+13.731),PI,"C I T R U S   C U P",IVORY,.066,1.07).visibility_range_end=30.

func build(b,place:Dictionary) -> void:
	var x:=float(place.x)
	var z:=float(place.z)
	staff(Vector3(x,.059,z+14.883),"Relay/"+place.id,int(place.get("firstLot",0)),PETROL,GOLD)
	b._box(x,.002,z+10.,27.94,.02,27.94,"646166"+Tag.ASPHALT)
	Kit.mount(b,Vector3(x,0.,z))
	runoff.apron(b,Vector3(x,.014,z+2.98))
	forecourt(b,x,z)
	market(b,x,z,place.get("branchName","Central"))
	Parking.build(b,place)
	for side:float in [-1.,1.]:
		var end:=x+side*11.92
		# Continue the footway up to the planting bed. Leave the approach
		# and the marked car spaces flush with the driving surface.
		b._box(x+side*13.52,.006,z+.025,.906,.024,7.978,"cbb8a2"+Tag.PAVING)
		b.solids.append(Rect2(end-1.165,z-3.06,2.33,5.36))
		Grove.tree(b,end-.45*side,z+1.27,1.45,"",.5,Vector2(0,1),side)

var windows:=preload("res://scripts/shop_windows.gd").new()
var runoff:=preload("res://scripts/shop_windows.gd").new()

func _process(dt:float) -> void:
	super._process(dt)
	if street:
		windows.update(street,dt)
		runoff.update(street,dt)
