extends RefCounted
## Match street-parking.ts. Rear bays open onto the cross street. Neither
## the front door, existing garden, quay rails nor the public walk moves.
const Letters=preload("res://scripts/dealer_lot.gd")
const PITCH:=3.2
const WHITE:="fff2d7"
const BLUE:="206397"
const INK:="263c46"
const AMBER:="e3ac5b"

static func wide(place:Dictionary) -> bool:
	return place.get("shopShape","single") in ["block","wide"]

static func deep(place:Dictionary) -> bool:
	return place.get("shopShape","single") in ["block","deep"]

# Position the front wall 6.62 m from the road centre. Leave half a metre
# for trim along either side and a clear gap in front of the rear bays.
static func envelope(place:Dictionary) -> Rect2:
	var inward:=1. if fposmod(place.x,40.)<20. else -1.
	var center:float=place.x+inward*(10. if wide(place) else 3.)
	var front:float=place.z+place.facing*3.38
	var width:=27. if wide(place) else 13.
	var depth:=20.35 if deep(place) else 6.35
	return Rect2(center-width*.5,front-depth if place.facing>0 else front,width,depth)

static func lots(place:Dictionary) -> Array[Vector2]:
	var at:=Vector2(place.x,place.z)
	var side:=Vector2(20. if fposmod(at.x,40.)<20. else -20.,0.)
	var rear:=Vector2(0.,-20.*place.facing)
	var cells:Array[Vector2]=[at]
	if deep(place):cells.append(at+rear)
	if wide(place):
		cells.append(at+side)
		if deep(place):cells.append(at+side+rear)
	return cells

static func count(place:Dictionary) -> int:
	if not place.get("id",""):return 0
	if place.kind in ["fishing","fuel","clinic"]:return 6
	if place.kind=="restaurant":return 4 if wide(place) else 2
	return 0

static func slot(place:Dictionary,i:int) -> Dictionary:
	if place.kind in ["fuel","clinic"]:
		var side:float=-1. if i<3 else 1.
		return {"kind":"lot","placeId":place.id,"bay":i,"x":place.x+10.85*side,"z":place.z+13.2+PITCH*(i%3),"yaw":-side*PI*.5}
	var pier:bool=place.kind=="fishing"
	var x:=float(place.x)
	if not pier and i>=2:x+=20. if fposmod(x,40.)<20. else -20.
	var east:=pier or fposmod(x,40.)>20.
	x+=21.2 if pier else .85 if east else -.85
	var z:float=place.z-1.3+i*PITCH+(6.6 if i>=3 else 0.) if pier else place.z-place.facing*(5.15+(i%2)*PITCH+(14. if deep(place) else 0.))
	return {"kind":"lot","placeId":place.id,"bay":i,"x":x,"z":z,"yaw":-PI*.5 if east else PI*.5}

static func first(place:Dictionary) -> Dictionary:
	for i in count(place):
		if not int(place.get("takenBays",0))&(1<<i):return slot(place,i)
	return {}

static func entrance(bay:Dictionary) -> Vector2:
	if bay.kind=="pump":return Vector2(bay.x,bay.z-10.)
	return Vector2(roundf(bay.x/40.)*40.,bay.z)

# Pump stops leave the driver in the seat and never claim a parking bay.
# A nearby occupied pump sends automatic traffic to the second lane.
static func destination(place:Dictionary,bicycle:bool,traffic:Array) -> Dictionary:
	if place.get("kind")=="fuel" and not bicycle:
		for side:float in [-1.,1.]:
			var at:=Vector2(place.x+3.7*side,place.z)
			if traffic.any(func(p:Vector2):return absf(p.x-at.x)<2.8 and absf(p.y-at.y)<5.5):continue
			return {"kind":"pump","placeId":place.id,"x":at.x,"z":at.y,"yaw":0.}
	return first(place)

static func nearby(place:Dictionary,p:Vector2) -> Dictionary:
	var best:={}
	var score:=INF
	for i in count(place):
		var bay:=slot(place,i)
		var road:=entrance(bay)
		var across:float=(p.x-road.x)*signf(bay.x-road.x)
		var lateral:=absf(p.y-road.y)
		if across< -3. or across>10.6 or lateral>2.5 or lateral>=score:continue
		score=lateral
		best=bay
		if int(place.get("takenBays",0))&(1<<i):best.taken=true
	return best

static func build(block,place:Dictionary) -> void:
	# All paint, stops and lamp brackets join the ordinary static block.
	# The only extra draw per row is its distance-limited P sign.
	for i in count(place):
		var bay:=slot(place,i)
		var x:=float(bay.x)
		var z:=float(bay.z)
		var out:=signf(entrance(bay).x-x)
		var side:float=1. if place.kind=="fishing" else -place.facing
		var row_start:=i%(3 if place.kind in ["fishing","fuel","clinic"] else 2)==0
		var taken:=bool(int(place.get("takenBays",0))&(1<<i))
		block._box(x,.009,z,5.95,.026,PITCH,"545d67")
		block._box(x+out*2.92,.025,z,.08,.016,PITCH-.12,WHITE)
		block._box(x,.028,z+side*1.56,5.86,.014,.085,WHITE)
		block._box(x-out*2.83,.074,z,.24,.148,1.74,"c7c4ad")
		for s:float in [-1.,1.]:
			block._box(x-out*2.83,.152,z+s*.58,.2,.014,.32,AMBER)
		# A red striped gate means reserved, even when the other driver's
		# vehicle isn't streamed here. Never transmit their name or plate.
		if taken:
			var stop:=x+out*2.35
			for s:float in [-1.,1.]:block._box(stop,.29,z+s*.93,.11,.58,.11,INK)
			block._box(stop,.53,z,.12,.16,2.35,"b44238")
			for stripe in range(-2,3):block._box(stop+out*.072,.53,z+stripe*.46,.03,.16,.18,WHITE)
			block.solids.append(Rect2(stop-.09,z-1.18,.18,2.36))
		if not row_start:continue
		block._box(x,.028,z-side*1.56,5.86,.014,.085,WHITE)
		var post:=x-out*2.65
		var end:=z-side*1.48
		block.solids.append(Rect2(post-.09,end-.09,.18,.18))
		block._box(post,.97,end,.095,1.94,.095,INK)
		block._box(post,.18,end,.18,.36,.18,AMBER)
		block._box(post,1.96,end,.116,.91,.77,WHITE)
		block._box(post,1.96,end,.133,.84,.704,BLUE)
		block._box(post,2.48,end,.27,.085,.86,INK)
		block._box(post+out*.081,2.43,end,.086,.028,.68,"ffda81")
		Letters.label_3d(block,Vector3(post+out*.071,1.965,end),out*PI*.5,"P",WHITE,.62,.59)
