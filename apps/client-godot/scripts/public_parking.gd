extends RefCounted
## Match street-parking.ts. Rear bays open onto the cross street. Neither
## the front door, existing garden, quay rails nor the public walk moves.
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Letters=preload("res://scripts/dealer_lot.gd")
const PITCH:=3.2
const WHITE:="fff2d7"
const BLUE:="206397"
const INK:="263c46"+Tag.METAL
const AMBER:="e3ac5b"+Tag.METAL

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

static func on_site(place:Dictionary) -> int:
	if not place.get("id",""):return 0
	if place.kind in ["fishing","fuel","clinic","parking"]:return 6
	if place.kind=="restaurant":return 4 if wide(place) else 2
	return 0

static func count(place:Dictionary) -> int:
	return on_site(place)+(6 if place.has("parkingLot") else 0)

# Guest payloads name a real space. Refuse stale assignments when a block
# changes size or a reservation arrives before the next roster refresh.
static func guest_slot(place:Dictionary,i:int) -> Dictionary:
	if place.get("kind") not in ["parking","restaurant"]:return {}
	if i>=0:
		if i>=on_site(place) or int(place.get("takenBays",0))&(1<<i):return {}
		return slot(place,i)
	if place.kind!="restaurant" or i< -2:return {}
	var west:=i==-1
	if not wide(place) and west!=(fposmod(place.x,40.)<20.):return {}
	# Match parallel() in street-parking.ts and the curb paint. Every
	# restaurant frontage is 5.2 m wide on this side of the centre line.
	return {"x":floorf(place.x/40.)*40.+(12. if west else 28.),"z":place.z+6.*place.facing,
		"yaw":-PI*.5 if place.facing<0 else PI*.5}

# This record exists only inside its streamed block. Keep the venue's
# public ID and numbering, with the six local gate bits starting at zero.
static func parcel(place:Dictionary) -> Dictionary:
	var lot:Dictionary=place.parkingLot
	var start:=on_site(place)
	return {"id":place.id,"kind":"parking","name":place.name,"x":lot.x,"z":lot.z,"facing":lot.facing,
		"firstBay":start,"takenBays":int(place.get("takenBays",0))>>start}

static func slot(place:Dictionary,i:int) -> Dictionary:
	if place.kind=="parking" or (place.has("parkingLot") and i>=on_site(place)):
		var lot:Dictionary=place.get("parkingLot",place)
		var local:=i-on_site(place) if place.has("parkingLot") else i
		var inward:=1. if fposmod(lot.x,40.)<20. else -1.
		var flank:=local<4
		return {"kind":"lot","placeId":place.id,"bay":i+int(place.get("firstBay",0)),
			"x":lot.x+inward*(-.85 if flank else 5.+PITCH*(local-4)),
			"z":lot.z-lot.facing*(-1.8+PITCH*local if flank else -.85),
			"yaw":inward*PI*.5 if flank else PI if lot.facing>0 else 0.}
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

static func occupied(place:Dictionary) -> int:
	return int(place.get("takenBays",0))|int(place.get("guestBays",0))

static func first(place:Dictionary) -> Dictionary:
	for i in count(place):
		if not occupied(place)&(1<<i):return slot(place,i)
	if place.has("sharedLot"):return first(place.sharedLot)
	return {}

static func entrance(bay:Dictionary) -> Vector2:
	if bay.kind=="pump":return Vector2(bay.x,bay.z-10.)
	if absf(sin(bay.yaw))<.5:return Vector2(bay.x,roundf(bay.z/40.)*40.)
	return Vector2(roundf(bay.x/40.)*40.,bay.z)

# Test the stopped centre and heading, in either direction. Match the
# server's checkedBay, including the narrower tolerance across the stripes.
static func aligned(bay:Dictionary,p:Vector2,angle:float) -> bool:
	var offset:=(p-Vector2(bay.x,bay.z)).abs()
	var flank:=absf(sin(bay.yaw))>.5
	return offset.x<=(.85 if flank else .55) and offset.y<=(.55 if flank else .85) and absf(sin(angle-bay.yaw))<=.24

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
	for i in on_site(place):
		var bay:=slot(place,i)
		var road:=entrance(bay)
		var inward:=(Vector2(bay.x,bay.z)-road).normalized()
		var across:=(p-road).dot(inward)
		var lateral:=absf((p-road).cross(inward))
		if across< -3. or across>10.6 or lateral>2.5 or lateral>=score:continue
		score=lateral
		best=bay
		if occupied(place)&(1<<i):best.taken=true
	return best

# Turn each row around the corner without a separate draw or physics body.
class Stripe:
	var center:Vector2
	var out:Vector2
	var side:Vector2
	var block
	func at(x:float,z:float) -> Vector2:
		return center+out*x+side*z
	func size(w:float,d:float) -> Vector2:
		return (out*w+side*d).abs()
	func box(x:float,y:float,z:float,w:float,h:float,d:float,tone:String) -> void:
		var p:=at(x,z)
		var span:=size(w,d)
		block._box(p.x,y,p.y,span.x,h,span.y,tone)
	func solid(x:float,z:float,w:float,d:float) -> void:
		var span:=size(w,d)
		block.solids.append(Rect2(at(x,z)-span*.5,span))

static func build(block,place:Dictionary) -> void:
	# All paint, stops and lamp brackets join the ordinary static block.
	# The only extra draw per row is its distance-limited P sign.
	var row:=Stripe.new()
	row.block=block
	for i in on_site(place):
		var bay:=slot(place,i)
		row.center=Vector2(bay.x,bay.z)
		# Real-world service lots can lie anywhere between the legacy
		# grid lines. Both aisles open away from the shop on their pad.
		if place.kind in ["fuel","clinic"]:
			row.out=Vector2(signf(bay.x-place.x),0.)
		else:row.out=(entrance(bay)-row.center).normalized()
		row.side=Vector2(0.,-place.facing) if row.out.x else Vector2(1. if fposmod(place.x,40.)<20. else -1.,0.)
		var row_start:=i%4==0 if place.kind=="parking" else i%(2 if place.kind=="restaurant" else 3)==0
		var taken:=bool(int(place.get("takenBays",0))&(1<<i))
		row.box(0.,.009,0.,5.95,.026,PITCH,"545d67"+Tag.ASPHALT)
		row.box(2.92,.025,0.,.08,.016,PITCH-.12,WHITE)
		row.box(0.,.028,1.56,5.86,.014,.085,WHITE)
		row.box(-2.83,.074,0.,.24,.148,1.74,"c7c4ad"+Tag.PAVING)
		for s:float in [-1.,1.]:
			row.box(-2.83,.152,s*.58,.2,.014,.32,AMBER)
		# A red striped gate means reserved, even when the other driver's
		# vehicle isn't streamed here. Never transmit their name or plate.
		if taken:
			for s:float in [-1.,1.]:row.box(2.35,.29,s*.93,.11,.58,.11,INK)
			row.box(2.35,.53,0.,.12,.16,2.35,"b44238")
			for stripe in range(-2,3):row.box(2.422,.53,stripe*.46,.03,.16,.18,WHITE)
			row.solid(2.35,0.,.18,2.36)
		if not row_start:continue
		row.box(0.,.028,-1.56,5.86,.014,.085,WHITE)
		row.solid(-2.65,-1.48,.18,.18)
		row.box(-2.65,.97,-1.48,.095,1.94,.095,INK)
		row.box(-2.65,.18,-1.48,.18,.36,.18,AMBER)
		row.box(-2.65,1.96,-1.48,.116,.91,.77,WHITE)
		row.box(-2.65,1.96,-1.48,.133,.84,.704,BLUE)
		row.box(-2.65,2.48,-1.48,.27,.085,.86,INK)
		row.box(-2.569,2.43,-1.48,.086,.028,.68,"ffda81"+Tag.LAMP)
		var post:=row.at(-2.579,-1.48)
		# A driver's parking yaw can point either way. Face the lettering
		# along the lit side of the actual sign, toward the open aisle.
		Letters.label_3d(block,Vector3(post.x,1.965,post.y),atan2(row.out.x,row.out.y),"P",WHITE,.62,.59)
	if place.kind=="parking":court(block,place)

static func court(block,place:Dictionary) -> void:
	# The two entrances leave a footway between the rows and a protected
	# corner behind them for a lit venue sign, planting and a public bench.
	var sx:=1. if fposmod(place.x,40.)<20. else -1.
	var sz:float=-place.facing
	var x:float=place.x+sx*6.4
	var z:float=place.z+sz*6.4
	block._box(place.x+sx*3.,-.003,place.z+sz*3.,13.92,.031,13.92,"465869")
	for i in 10:
		block._box(place.x+sx*2.76,.019,place.z+sz*(i*1.33-3.),1.06,.01,1.29,"b9b6a8")
	for i in 5:
		block._box(x,.019,z+sz*(i-2)*1.33,6.45,.01,1.29,"a7a599")
	var bed:=x+sx*2.15
	block._box(bed,.24,z,1.96,.47,5.56,"938b7c")
	block._box(bed,.48,z,2.02,.09,5.62,WHITE)
	block._box(bed,.53,z,1.76,.04,5.34,"493738")
	block.solids.append(Rect2(bed-.99,z-2.78,1.98,5.56))
	for n in 4:
		var along:=z+(n-1.5)*1.29
		block._crown(bed,.95,along,1.58,1.25,1.51,"417b54")
		block._crown(bed-sx*.21,1.29,along,.93,.88,.98,"7fa358")
	block.bench(Vector2(x+sx*.67,z),-sx)
	var sign_z:=z+sz*2.67
	for s:float in [-1.,1.]:
		var post:=x-sx*1.17+s*1.43
		block._box(post,1.26,sign_z,.12,2.52,.12,INK)
		block._box(post,.22,sign_z,.24,.44,.24,AMBER)
		block.solids.append(Rect2(post-.12,sign_z-.12,.24,.24))
	block._box(x-sx*1.17,2.37,sign_z,3.99,.89,.12,BLUE)
	block._box(x-sx*1.17,2.85,sign_z,4.1,.11,.39,INK)
	block._box(x-sx*1.17,2.79,sign_z-sz*.14,3.92,.028,.065,"ffda81"+Tag.LAMP)
	Letters.label_3d(block,Vector3(x-sx*1.17,2.36,sign_z-sz*.071),PI if sz>0. else 0.,str(place.name).to_upper(),WHITE,.51,3.7)
