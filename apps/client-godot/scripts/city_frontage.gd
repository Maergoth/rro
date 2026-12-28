extends RefCounted
## Ordinary unoccupied addresses. The caller owns terrain, culling and the
## final bake. Keep the normal district roof, sash, stair and grove batches.
const Grove=preload("res://scripts/street_grove.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const STONE:="c7c4ad"+Tag.PAVING
const BRICK:="a3604b"+Tag.BRICK
const GRAVEL:="a09989"+Tag.GRAVEL
const SLATE:="656e79"+Tag.SLATE

static func path(block,ground,x:float,edge:float,entry:float,width:float,finish:String) -> void:
	var side:=signf(edge-entry)
	var verge:=edge-side*3.
	block._box(x,.014,(verge+entry)*.5,width,.028,absf(verge-entry),finish)
	if not ground:return
	# Finish the path at the actual back of the walk. Its top follows
	# the same terrain triangles sampled by a player's feet.
	var count:=ceili(width/.8)
	var w:=width/count
	for i in count:
		var at:=x-width*.5+w*(i+.5)
		var rise:float=ground.height_at(Vector2(at,edge))-block.position.y
		var axes:=Basis(Vector3.RIGHT*w,Vector3.UP*.056,Vector3(0.,rise*side,3.))
		block._boxes.append([Transform3D(axes,Vector3(at,rise*.5,(edge+verge)*.5)),finish])

static func plant_vacant(block,region:String,lot:Dictionary) -> void:
	# Leave the street end clear for the sign and an uninterrupted walk
	# into the clearing. The same seeded planting retires on purchase.
	var center:=Vector2(lot.x+lot.width*.5,lot.z+lot.depth*.5)
	if lot.width<20.:
		var p:Vector2=center+Vector2.DOWN*block._rng.randf_range(-.32,.32)*lot.depth
		Grove.tree(block,p.x,p.y,1.08,region)
		block.solids.append(Rect2(p-Vector2.ONE*.21,Vector2.ONE*.42))
		return
	if lot.width<35.:
		Grove.green_space(block,center,region)
		return
	var offset:float=lot.width*.5-10.
	for i in (4 if lot.width>=70. else 2):
		var flank:=1. if i%2 else -1.
		var depth:float=block._rng.randf_range(-5.,5.)
		depth+=flank*lot.depth*.23 if lot.width<70. else (-17. if i<2 else 17.)
		Grove.green_space(block,center+Vector2(flank*offset,depth),region)

static func build(block,region:String,lot:Dictionary,studio:Dictionary,ground=null) -> void:
	if lot.model=="plot":
		plant_vacant(block,region,lot)
		return
	# Every surveyed parcel records the side facing its own street.
	var side:float=lot.facing
	var x:float=lot.x+lot.width*.5
	var edge:float=lot.z if side<0. else lot.z+lot.depth
	var inward:=1. if fposmod(x,40.)<20. else -1.
	var entrance:=-inward*side
	var narrow:bool=lot.width<20.
	var apartments:bool=lot.model=="studio"
	var setback:float=block._rng.randf_range(10.,11.5) if apartments else block._rng.randf_range(8.5,10.5)+lot.width*.076
	var front:float=edge-side*setback
	var stories:int=block._rng.randi_range(1,2) if lot.width>35. else 2
	var place:={"kind":"scenery","dwelling":true,"id":lot.id,"facing":side,
		"style":block._rng.randi_range(0,block.PAINT.size()-1),"stories":stories,
		"x":x,"z":front-side*3.38,"hasGarage":not apartments}
	if apartments:
		# An unopened unit has no private interior or process loop. Its
		# public stair still provides a real landing at each floor.
		place.listingId="studio" if studio.snapshot.width<=10 else "loft"
		place.apartmentStories=4
		place.stories=place.apartmentStories
		place.z=front-side*Facade.FRONT
	block.facade(place,region)
	if apartments:
		var stair=block.apartments_by_id[lot.id]
		var access:Vector2=stair.point(2.44*entrance,.81)
		# Meet the open side of the landing clear of the first riser.
		path(block,ground,access.x,edge,front,1.78,STONE)
	else:
		var bay:=x+5.*inward
		path(block,ground,x,edge,front+side*.85,1.82,STONE)
		path(block,ground,bay,edge,front+side*.72,3.73,GRAVEL if lot.width>=35. else STONE)
		for s:float in [-1.,1.]:
			path(block,ground,bay+s*1.94,edge,front+side*.72,.15,SLATE)
	# Reserve the centre path and the clear side entrance of a walk-up.
	var garden:float=inward if apartments else -inward
	var count:int=1 if lot.width<35. else 2 if lot.width<70. else 4
	for i in count:
		var flank:=garden if i%2==0 else -garden
		var offset:float=3.46 if narrow else lot.width*(.265 if i<2 else .391)
		var depth:float=5.2 if i<2 else setback+5.5
		var scale:float=.91 if narrow else 1.15 if count==1 else block._rng.randf_range(1.21,1.53)
		var p:=Vector2(x+flank*offset,edge-side*depth)
		Grove.tree(block,p.x,p.y,scale,region)
		block.solids.append(Rect2(p-Vector2.ONE*.21,Vector2.ONE*.42))
		if i>=2:continue
		for s:float in [-1.,1.]:
			block._crown(p.x,.277,p.y+s*.634,1.14,.85,1.13,block._pick(block.LEAVES))
	if lot.width>=35.:
		# Low brick beds frame the view down the deeper detached lots.
		# Leave the driveway unobstructed and keep both beds on the pad.
		var bed:=Vector2(x+garden*3.8,edge-side*(setback-3.68))
		block.solids.append(Rect2(bed-Vector2(.99,2.29),Vector2(1.98,4.58)))
		block._box(bed.x,.166,bed.y,1.94,.332,4.54,BRICK)
		block._box(bed.x,.377,bed.y,1.98,.09,4.58,STONE)
		block._box(bed.x,.433,bed.y,1.73,.026,4.33,"584431"+Tag.GRAVEL)
		block.flowers(bed,.435,block._pick(["feac66","f5dca8","eb91a7"]))

# The survey fixes the building and its facing. Follow the door on the
# finished home rather than rolling a second, unrelated frontage here.
static func approach(block,ground,lot:Dictionary,place:Dictionary) -> void:
	var side:float=lot.facing
	var edge:float=lot.road-side*10.
	var x:float=place.x+block.door_offset(place)
	var front:float=place.z+side*Facade.front_z(place)
	var stair=block.apartments_by_id.get(place.id)
	if stair:
		var landing:Vector2=stair.point(2.35,.85)
		path(block,ground,landing.x,edge,landing.y,1.65,STONE)
		block._box(landing.x-side*.84,.012,landing.y,1.9,.024,1.53,STONE)
	elif not Facade.custom(place):
		path(block,ground,x,edge,front+side*1.5,1.82,STONE)
		if place.hasGarage:
			var bay:float=x+Facade.frontage_direction(place)*Facade.DRIVE-side*Facade.ENTRY_SHIFT
			path(block,ground,bay,edge,front+side*5.45,4.,GRAVEL)
	if lot.width<30. or Facade.custom(place):return
	for direction:float in [-1.,1.]:
		var p:=Vector2(lot.centerX+direction*(lot.width*.39),edge-side*6.)
		if absf(p.x-x)<2.:continue
		Grove.tree(block,p.x,p.y,1.37,lot.region)
		block.solids.append(Rect2(p-Vector2.ONE*.21,Vector2.ONE*.42))
		for s:float in [-1.,1.]:
			block._crown(p.x,.277,p.y+s*.634,1.14,.85,1.13,block._pick(block.LEAVES))
