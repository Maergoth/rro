extends "res://scripts/service_clerk.gd"
## The stop is the visitor's spot at reception. Leave both sides open
## from the parking rows to the entrance, including the mobility ramp.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Signs=preload("res://scripts/dealer_lot.gd")
const Parking=preload("res://scripts/public_parking.gd")
const Grove=preload("res://scripts/street_grove.gd")
const TEAL:="087d79"
const DEEP:="124856"
const IVORY:="fff3d8"
const MINT:="7ad0be"
const STONE:="c5bfae"+Tag.PAVING
const ALLOY:="758c8a"+Tag.METAL
const OAK:="c88955"+Tag.WOOD
const NAVY:="203842"
const LIGHT:="ffda81"+Tag.LAMP

static func at_reception(offset:Vector2) -> bool:
	# Inside the open lobby, on the guest side of the desk. Prevent
	# checking in from behind the windows or in either treatment room.
	return offset.length_squared()<=25. and absf(offset.x)<=2.8 and offset.y>=-2.46 and offset.y<.9

static func emblem(b,x:float,y:float,z:float,s:float) -> void:
	# Rounded lobes and a pulse, raised off the fascia as enamel strips.
	var heart:PackedVector2Array=[Vector2(0.,.254),Vector2(.19,.412),Vector2(.368,.412),
		Vector2(.524,.259),Vector2(.524,.05),Vector2(.42,-.12),Vector2(0.,-.514)]
	for side:float in [-1.,1.]:
		for j in range(1,heart.size()):
			var p:=heart[j-1]
			var q:=heart[j]
			var mid:=(p+q)*s*.5
			b._box(x+mid.x*side,y+mid.y,z,s*(p.distance_to(q)+.055),s*.085,.07,IVORY,-side*(q-p).angle())
	b._box(x,y+.025*s,z,.137*s,.42*s,.068,MINT)
	b._box(x,y+.025*s,z,.415*s,.137*s,.068,MINT)

static func frontage(b,x:float,z:float,branch:String) -> void:
	# A level flush entrance with retracted glass panels under the canopy.
	b._box(x,.02,z+3.05,22.8,.058,11.63,"e2daca"+Tag.TILE)
	b._box(x,.02,z-3.22,3.27,.053,1.39,STONE)
	b._box(x,.052,z-2.36,2.82,.011,.712,TEAL)
	b._box(x,1.83,z+8.8,22.8,3.66,.22,IVORY)
	b.solids.append(Rect2(x-11.4,z+8.69,22.8,.22))
	for side:float in [-1.,1.]:
		var outer:=x+side*11.29
		b._box(outer,1.83,z+3.05,.22,3.66,11.63,IVORY)
		b.solids.append(Rect2(outer-.11,z-2.765,.22,11.63))
		b._box(outer+side*.094,.42,z+3.05,.167,.84,11.64,TEAL)
		for j in 6:b._box(outer+side*.12,2.21,z-2.46+j*2.19,.17,2.97,.205,STONE)
		var window:=x+side*6.48
		b.solids.append(Rect2(window-4.919,z-2.852,9.838,.29))
		b._box(window,.362,z-2.71,9.799,.724,.29,TEAL)
		b._box(window,.708,z-2.71,9.853,.102,.36,STONE)
		b._box(window,1.857,z-2.711,9.753,2.205,.053,"78aaba44")
		b._box(window,1.351,z-2.747,9.756,.086,.021,MINT)
		for j in 7:b._box(window+(j-3)*1.604,1.857,z-2.73,.097,2.34,.2,DEEP)
		b._box(x+side*1.60,1.53,z-2.78,.147,3.06,.263,DEEP)
		b._box(x+side*2.34,1.49,z-2.913,1.42,2.869,.057,"7ebaba44")
		b._box(x+side*3.043,1.49,z-2.939,.067,2.882,.078,ALLOY)
		b._box(x+side*2.341,1.366,z-2.939,1.479,.106,.062,IVORY)
		b._box(x+side*2.188,2.892,z-3.554,.132,.07,1.087,LIGHT)
		b._box(x+side*3.36,1.487,z-3.58,.248,2.974,.257,DEEP)
		b.solids.append(Rect2(x+side*3.36-.126,z-3.71,.252,.26))
		b._box(x+side*3.36,.412,z-3.58,.348,.824,.359,STONE)
		b._box(x+side*3.36,2.317,z-3.735,.129,.622,.096,LIGHT)
		# Waiting area light wells and a separate examination light strip.
		for offset:float in [3.35,8.23]:
			b._box(x+side*offset,3.435,z+2.96,.535,.089,9.716,IVORY)
			b._box(x+side*offset,3.39,z+2.96,.375,.04,9.578,LIGHT)
	b._box(x,3.154,z-2.71,22.85,.437,.271,IVORY)
	b._box(x,3.56,z+3.02,23.18,.19,12.01,DEEP)
	b._box(x,3.876,z+3.02,23.245,.473,12.091,TEAL)
	b._box(x,4.152,z+3.02,23.433,.117,12.223,IVORY)
	b._box(x,3.067,z-3.874,8.645,.206,2.684,DEEP)
	b._box(x,3.668,z-3.874,8.563,1.011,2.61,TEAL)
	b._box(x,4.244,z-3.874,8.74,.143,2.744,IVORY)
	emblem(b,x+3.27,3.679,z-5.235,.862)
	Signs.label_3d(b,Vector3(x-.54,3.677,z-5.21),PI,"CLINIC   ·   "+branch.to_upper(),IVORY,.677,6.62)
	Signs.label_3d(b,Vector3(x,3.86,z+9.096),0.,"CLINIC    •    RECEPTION AT FRONT",IVORY,.38,11.2)

static func reception(b,x:float,z:float) -> void:
	# Recess a lower writing ledge into the oak counter and leave the
	# centre clear for the staff member's face and hands.
	b._box(x,.443,z+1.41,5.71,.783,.861,TEAL)
	b._box(x,.869,z+1.41,5.86,.083,.926,IVORY)
	b.solids.append(Rect2(x-2.96,z+.94,5.92,2.33))
	for side:float in [-1.,1.]:
		var at:=x+side*1.874
		b._box(at,.982,z+1.41,1.98,.268,.846,DEEP)
		b._box(at,1.117,z+1.41,2.065,.067,.927,OAK)
		for i in 11:b._box(at+(i-5)*.178,.621,z+.96,.134,.862,.065,OAK)
	b._box(x,1.396,z+3.23,6.02,2.79,.159,DEEP)
	b._box(x,2.835,z+3.23,6.06,.089,.224,OAK)
	emblem(b,x,2.024,z+3.10,1.008)
	Signs.label_3d(b,Vector3(x,2.813,z+1.55),PI,"RECEPTION",TEAL,.424,3.11)
	b._box(x,2.82,z+1.632,3.622,.618,.135,IVORY)
	for i:float in [-1.61,1.61]:b._box(x+i,3.32,z+1.632,.042,.42,.042,ALLOY)
	b._box(x-1.512,1.306,z+1.52,.139,.337,.134,ALLOY)
	b._box(x-1.512,1.531,z+1.487,.823,.517,.092,NAVY)
	b._box(x-1.512,1.531,z+1.541,.751,.436,.028,MINT)
	b._box(x-1.512,1.179,z+1.778,.683,.037,.212,NAVY)
	b._box(x+1.479,1.184,z+1.368,.633,.07,.605,DEEP)
	for j in 3:
		b._box(x+1.479,1.279+j*.098,z+1.335,.569,.065,.44,IVORY)
		b._box(x+1.479,1.313+j*.098,z+1.342,.643,.031,.533,TEAL)
	# Hand gel and a pen on the guest side.
	b._box(x+.637,1.017,z+1.165,.09,.212,.119,MINT)
	b._box(x+.611,1.141,z+1.165,.098,.026,.057,IVORY)
	b._box(x-.58,.934,z+1.265,.041,.022,.21,NAVY)

static func waiting(b,x:float,z:float,side:float) -> void:
	var at:=x+side*8.688
	b.solids.append(Rect2(at-.413,z-1.841,.826,4.06))
	for j in 5:
		var seat:=z-1.432+j*.805
		b.seats.append(Vector3(at,seat,-side))
		b._box(at,.463,seat,.664,.177,.704,(MINT if j%2 else TEAL)+Tag.FABRIC)
		b._box(at+side*.305,.777,seat,.123,.674,.7,(MINT if j%2 else TEAL)+Tag.FABRIC,side*.115)
		b._box(at,.348,seat,.593,.071,.718,DEEP)
		b._box(at,.708,seat-.369,.596,.067,.065,OAK)
		b._box(at,.522,seat-.369,.074,.343,.065,ALLOY)
		if j%2==0:
			for leg:float in [-1.,1.]:b._box(at+leg*.225,.199,seat,.079,.326,.611,ALLOY)
	b._box(at,.708,z+2.163,.596,.067,.065,OAK)
	b._box(at,.522,z+2.163,.074,.343,.065,ALLOY)
	# A pair of open examination alcoves, each screened from the street.
	var room:=x+side*7.881
	b._box(room,1.112,z+3.499,6.634,2.224,.153,"b5d6cb")
	b._box(room,2.236,z+3.499,6.644,.066,.218,TEAL)
	b.solids.append(Rect2(room-3.317,z+3.411,6.634,.177))
	for j in 8:b._box(room+(j-3.5)*.765,1.229,z+3.41,.06,1.827,.037,IVORY)
	b._box(room,.369,z+6.083,2.12,.641,.725,DEEP)
	b._box(room,.735,z+6.083,2.355,.158,.829,TEAL)
	b._box(room,.842,z+6.083,2.297,.116,.815,IVORY)
	b._box(room+side*.832,.981,z+6.083,.569,.192,.685,MINT,side*.14)
	b.solids.append(Rect2(room-1.179,z+5.668,2.358,.83))
	b._box(room,.526,z+8.25,5.357,.961,.781,STONE)
	b._box(room,1.027,z+8.25,5.492,.088,.857,DEEP)
	b.solids.append(Rect2(room-2.75,z+7.822,5.5,.863))
	for j in 6:
		var f:=room+(j-2.5)*.875
		b._box(f,.537,z+7.847,.836,.841,.08,IVORY)
		b._box(f,.846,z+7.788,.272,.053,.065,ALLOY)
		b._box(f,1.236,z+8.292,.614,.316,.454,MINT if j%2 else IVORY)
		b._box(f,1.254,z+8.053,.438,.123,.027,TEAL if j%2 else DEEP)

func build(b,place:Dictionary) -> void:
	var x:=float(place.x)
	var z:=float(place.z)
	staff(Vector3(x,.05,z+2.341),"Clinic/"+place.id,int(place.get("firstLot",0)),TEAL,IVORY)
	# The clerk, players and their equipment use lit materials, unlike
	# the baked architecture. One short-range light covers the desk.
	var lamp:=OmniLight3D.new()
	lamp.name="ReceptionLight"
	lamp.position=Vector3(0.,2.92,-1.91)
	lamp.light_color=Color("fff3de")
	lamp.light_energy=2.35
	lamp.omni_range=4.6
	lamp.omni_attenuation=.7
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=26.
	lamp.distance_fade_length=10.
	lamp.shadow_enabled=false
	add_child(lamp)
	b._box(x,.002,z+10.,27.94,.02,27.94,"b0ab9f")
	frontage(b,x,z,place.get("branchName","Central"))
	reception(b,x,z)
	Parking.build(b,place)
	b._box(x,.196,z+16.61,13.75,.392,9.618,IVORY)
	b._box(x,.391,z+16.61,13.659,.131,9.513,"90a55f")
	b.solids.append(Rect2(x-6.875,z+11.801,13.75,9.618))
	for side:float in [-1.,1.]:
		waiting(b,x,z,side)
		# Side markers face drivers leaving the two rows of parking.
		var outer:=x+side*11.492
		b._box(outer,2.491,z+3.05,.13,.717,5.851,DEEP)
		Signs.label_3d(b,Vector3(outer+side*.081,2.49,z+3.05),side*PI*.5,"RECEPTION   →" if side>0. else "←   RECEPTION",IVORY,.442,4.594)
		for j in 2:Grove.tree(b,x+side*4.284,z+14.16+j*4.884,1.1,"",.45)
		for j in 9:b._crown(x+side*6.488,.604,z+12.725+j*.949,.77,.778,1.052,"609060" if j%2 else "668252")
