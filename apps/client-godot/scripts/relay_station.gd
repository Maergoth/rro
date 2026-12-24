extends "res://scripts/service_clerk.gd"
## A forecourt is one streamed block. Static parts join the street batches.
## Only the clerk uses a rig and only while this shop is nearby.
const Signs=preload("res://scripts/dealer_lot.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Grove=preload("res://scripts/street_grove.gd")
const NAVY:="193946"
const PETROL:="107571"
const RED:="bd4636"
const GOLD:="f1ae52"
const IVORY:="fff1cf"
const LIGHT:="ffda81"
const RUBBER:="222e38"
const ALLOY:="869894"
const WALL:="e2d8bf"
const ICE:="5ecad4"

static func counter(place:Dictionary) -> Vector2:
	return Vector2(place.x,place.z+12.8)

static func hose(b,points:Array[Vector3]) -> void:
	for i in range(1,points.size()):
		var a:=points[i-1]
		var v:=points[i]-a
		var axes:=Basis(Quaternion(Vector3.UP,v.normalized()))*Basis.from_scale(Vector3(.044,v.length()+.019,.044))
		b._boxes.append([Transform3D(axes,a+v*.5),RUBBER])

static func dispenser(b,x:float,z:float,side:float,electric:bool) -> void:
	var paint:=PETROL if electric else RED
	b._box(x,.8,z,.66,1.38,1.09,paint)
	b._box(x,.266,z,.735,.17,1.16,NAVY)
	b._box(x,1.458,z,.705,.89,1.15,IVORY)
	b._box(x,1.98,z,.785,.202,1.21,paint)
	b._box(x,1.887,z,.769,.046,1.19,LIGHT)
	var face:=x+side*.368
	b._box(face,1.56,z,.052,.4,.76,NAVY)
	b._box(face+side*.028,1.587,z,.018,.234,.582,"b5e8ba")
	b._box(face,1.181,z-.266,.085,.18,.205,RUBBER)
	b._box(face+side*.047,1.177,z-.266,.02,.034,.128,ALLOY)
	for j in 3:b._box(face,1.172,z+.018+.127*j,.074,.096,.09,[RED,GOLD,PETROL][j])
	# Side access hatch, recessed nozzle, strain relief and hanging loop.
	b._box(face-side*.025,.68,z,.045,.59,.8,NAVY)
	b._box(face,.68,z,.039,.56,.765,paint)
	for j in 3:b._box(face+side*.025,.836-.079*j,z,.031,.027,.414,NAVY)
	var hook:=x+side*.31
	b._box(x,1.2,z+.58,.37,.43,.1,NAVY)
	b._box(hook,1.16,z+.628,.103,.286,.11,ICE if electric else GOLD,.26*side)
	b._box(hook,1.34,z+.62,.162,.105,.15,RUBBER)
	hose(b,[Vector3(hook,1.084,z+.634),Vector3(hook+side*.095,.674,z+.742),
		Vector3(x+side*.271,.487,z+.778),Vector3(x+side*.098,.418,z+.801),
		Vector3(x-side*.174,.532,z+.774),Vector3(x-side*.259,.881,z+.72),Vector3(x-side*.264,1.815,z+.535)])

static func forecourt(b,x:float,z:float) -> void:
	# Twin through lanes. The shared gas island faces both lanes and an
	# electric lead reaches each outside lane from its own column.
	for offset in [-7.4,0.,7.4]:
		var at:float=x+offset
		b._box(at,.089,z,1.51,.179,6.19,WALL)
		b._box(at,.17,z,1.445,.058,5.998,ALLOY)
		b.solids.append(Rect2(at-.755,z-3.095,1.51,6.19))
		for s:float in [-1.,1.]:
			var post:=z+s*2.37
			b._box(at,2.09,post,.39,3.88,.42,NAVY)
			b._box(at,.72,post,.517,1.06,.523,RED if not offset else PETROL)
			b._box(at,1.22,post,.538,.096,.527,IVORY)
			b._box(at,3.854,post,.704,.44,.771,ALLOY)
			b._box(at,.459,z+s*2.92,.16,.791,.141,GOLD)
			b._box(at,.754,z+s*2.92,.182,.114,.154,IVORY)
		if offset:dispenser(b,at,z,-signf(offset),true)
		else:
			dispenser(b,at,z-.858,-1.,false)
			dispenser(b,at,z+.858,1.,false)
	for s:float in [-1.,1.]:
		var lane:=x+s*3.7
		for edge:float in [-1.,1.]:
			b._box(lane+edge*2.06,.029,z+.724,.087,.016,9.29,IVORY)
			b._box(lane+edge*2.06,.03,z+5.38,.57,.016,.104,IVORY)
			b._box(lane+edge*1.65,3.986,z,.173,.084,5.6,LIGHT)
		b._box(lane,.031,z-3.87,2.914,.018,.168,GOLD)
	b._box(x,4.13,z+.37,19.6,.268,9.08,NAVY)
	b._box(x,4.298,z+.37,19.65,.073,9.14,GOLD)
	b._box(x,4.61,z+.37,19.57,.582,9.06,RED)
	b._box(x,4.972,z+.37,19.74,.146,9.23,IVORY)
	for s:float in [-1.,1.]:
		b._box(x,4.56,z+.37+s*4.565,6.276,.918,.21,NAVY)
		Signs.label_3d(b,Vector3(x,4.572,z+.37+s*4.69),PI if s<0. else 0.,"R E L A Y",IVORY,.82,5.3)
		for j in 3:b._box(x+s*(3.422+j*.364),4.599,z-4.179,.191,.436,.055,IVORY,.32)
		Signs.label_3d(b,Vector3(x+s*6.79,4.604,z-4.186),PI,"GAS  +  EV",IVORY,.429,4.05)

static func stock(b,x:float,z:float) -> void:
	b._box(x,1.13,z+.41,2.75,2.18,.123,NAVY)
	for side:float in [-1.,1.]:b._box(x+side*1.36,1.12,z,.08,2.24,.832,PETROL)
	for tier in 4:
		var y:=.326+tier*.475
		b._box(x,y,z,2.711,.075,.756,WALL)
		b._box(x,y,z-.386,2.732,.089,.044,GOLD)
		for j in 8:
			var at:=x+(j-3.5)*.316
			var tint:String=[RED,PETROL,"ec9531","80bb54"][(tier+j)%4]
			b._box(at,y+.194,z-.124,.244,.295,.303,tint)
			b._box(at,y+.21,z-.279,.177,.08,.016,IVORY)
			b._box(at,y+.356,z-.124,.253,.039,.311,IVORY if tier==1 else tint)

static func market(b,x:float,z:float,branch:String) -> void:
	# Shop door is always open. The till faces the two pump lanes.
	b._box(x,.024,z+15.1,12.81,.067,10.24,"b3a58e")
	b._box(x,1.71,z+20.1,12.8,3.42,.23,WALL)
	b.solids.append(Rect2(x-6.4,z+19.96,12.8,.28))
	for side:float in [-1.,1.]:
		b._box(x+side*6.302,1.71,z+15.1,.216,3.42,10.18,WALL)
		b.solids.append(Rect2(x+side*6.302-.11,z+10.,.22,10.2))
		var win:=x+side*3.893
		b.solids.append(Rect2(win-2.49,z+9.867,4.98,.266))
		b._box(win,.433,z+10.,4.972,.866,.25,PETROL)
		b._box(win,2.99,z+10.,4.972,.49,.25,PETROL)
		b._box(win,1.814,z+10.,4.916,1.893,.049,"78aaba44")
		for i in 4:b._box(win+(i-1.5)*1.599,1.725,z+9.975,.098,3.45,.222,NAVY)
		b._box(win,.875,z+9.941,5.006,.087,.328,IVORY)
		b._box(x+side*1.34,1.649,z+10.,.142,3.28,.29,RED)
		b._box(x+side*2.64,3.258,z+14.,.44,.082,6.1,LIGHT)
		b._box(x+side*4.38,2.421,z+12.341,2.82,.449,.139,NAVY)
		Signs.label_3d(b,Vector3(x+side*4.38,2.423,z+12.26),PI,"Oat bar" if side<0. else "Trail mix",IVORY,.32,2.57)
		stock(b,x+side*4.38,z+12.68)
		b.solids.append(Rect2(x+side*4.38-1.41,z+12.22,2.82,.94))
		stock(b,x+side*4.38,z+18.9)
		b.solids.append(Rect2(x+side*4.38-1.41,z+18.44,2.82,.94))
	b._box(x,3.46,z+14.811,13.13,.26,11.201,NAVY)
	b._box(x,3.649,z+14.811,13.244,.125,11.279,RED)
	b._box(x,3.443,z+9.129,8.81,.861,.227,PETROL)
	Signs.label_3d(b,Vector3(x,3.459,z+9.001),PI,"RELAY  •  "+branch.to_upper()+"  MARKET",IVORY,.566,8.31)
	b._box(x,.555,z+14.,5.2,1.076,.865,NAVY)
	b._box(x,1.093,z+14.,5.362,.093,.949,"ca8a47")
	b.solids.append(Rect2(x-2.7,z+13.48,5.4,2.4))
	for j in 25:b._box(x+(j-12)*.201,.56,z+13.549,.164,.873,.063,"b76c3a")
	b._box(x-1.16,1.241,z+13.977,.702,.221,.466,RUBBER)
	b._box(x-1.16,1.461,z+14.017,.557,.314,.121,NAVY)
	b._box(x-1.16,1.468,z+13.949,.481,.209,.023,"a0e9bb")
	b._box(x+1.472,1.221,z+14.,1.677,.16,.61,ICE)
	for i in 6:
		b._box(x+.86+.246*i,1.437,z+13.94,.212,.29,.22,"ef9c34")
		b._box(x+.86+.246*i,1.6,z+13.94,.229,.042,.243,IVORY)
	Signs.label_3d(b,Vector3(x+1.47,1.227,z+13.679),PI,"Citrus cup",NAVY,.126,1.49)

func build(b,place:Dictionary) -> void:
	var x:=float(place.x)
	var z:=float(place.z)
	staff(Vector3(x,.059,z+14.883),"Relay/"+place.id,int(place.get("firstLot",0)),PETROL,GOLD)
	b._box(x,.002,z+10.,27.94,.02,27.94,"757774")
	forecourt(b,x,z)
	market(b,x,z,place.get("branchName","Central"))
	Parking.build(b,place)
	for side:float in [-1.,1.]:
		var end:=x+side*11.92
		b._box(end,.24,z+.22,2.326,.48,4.143,WALL)
		b._box(end,.492,z+.22,2.194,.047,4.021,"678a51")
		b.solids.append(Rect2(end-1.165,z-1.86,2.33,4.16))
		Grove.tree(b,end,z+1.27,1.1,"",.5)
		b._box(end,2.146,z-1.323,.246,3.374,.244,NAVY)
		b._box(end,3.515,z-1.323,2.376,1.896,.264,IVORY)
		b._box(end,3.515,z-1.323,2.245,1.764,.282,NAVY)
		Signs.label_3d(b,Vector3(end,3.974,z-1.479),PI,"RELAY",IVORY,.492,2.024)
		Signs.label_3d(b,Vector3(end,3.198,z-1.479),PI,"GAS + EV",GOLD,.378,2.024)
