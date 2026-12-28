extends RefCounted
## Ordinary unoccupied addresses. The caller owns terrain, culling and the
## final bake. Keep the normal district roof, sash, stair and grove batches.
const Residence=preload("res://scripts/city_residence.gd")
const Tower=preload("res://scripts/city_tower.gd")
const Grove=preload("res://scripts/street_grove.gd")
const Facade=preload("res://scripts/home_facade.gd")
const Tag=preload("res://scripts/outdoor_surfaces.gd").Tag
const Survey=preload("res://scripts/city_survey.gd")
const STONE:="c7c4ad"+Tag.PAVING
const BRICK:="a3604b"+Tag.BRICK
const GRAVEL:="a09989"+Tag.GRAVEL
const SLATE:="656e79"+Tag.SLATE

# Lateral streets use the same plan and builder in a quarter-turned frame.
# Surveyed deed dimensions, custom foundations and player poses stay in world space.
static func local_lot(lot:Dictionary) -> Dictionary:
	if not lot.get("lateral",false):return lot
	return lot.merged({"x":-lot.z-lot.depth,"z":lot.x,"width":lot.depth,"depth":lot.width,
		"centerX":-lot.centerZ,"centerZ":lot.centerX,"lateral":false},true)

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

static func world_at(block,local:Vector2) -> Vector2:
	var p:Vector3=block.transform*Vector3(local.x,0.,local.y)
	return Vector2(p.x,p.z)

static func hardscape(block,ground,p:Vector2) -> bool:
	return ground!=null and "survey" in ground and ground.survey is Survey and ground.survey.hardscape(world_at(block,p))

static func plant_vacant(block,region:String,lot:Dictionary,ground=null) -> void:
	# Leave the street end clear for the sign and an uninterrupted walk
	# into the clearing. The same seeded planting retires on purchase.
	var center:=Vector2(lot.x+lot.width*.5,lot.z+lot.depth*.5)
	if hardscape(block,ground,center):return
	if lot.width<20.:
		var p:Vector2=center+Vector2.DOWN*block._rng.randf_range(-.32,.32)*lot.depth
		if hardscape(block,ground,p):return
		Grove.tree(block,p.x,p.y,1.08,region)
		block.solids.append(Rect2(p-Vector2.ONE*.21,Vector2.ONE*.42))
		return
	if lot.width<35.:
		for x:float in [-6.,6.]:
			for z:float in [-6.,6.]:
				if hardscape(block,ground,center+Vector2(x,z)):return
		Grove.green_space(block,center,region)
		return
	var offset:float=lot.width*.5-10.
	for i in (4 if lot.width>=70. else 2):
		var flank:=1. if i%2 else -1.
		var depth:float=block._rng.randf_range(-5.,5.)
		depth+=flank*lot.depth*.23 if lot.width<70. else (-17. if i<2 else 17.)
		var p:=center+Vector2(flank*offset,depth)
		if not hardscape(block,ground,p):Grove.green_space(block,p,region)

static func build(block,region:String,lot:Dictionary,studio:Dictionary,ground=null) -> void:
	if lot.model=="plot":
		plant_vacant(block,region,lot,ground)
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
		"x":x,"z":front-side*3.38,"hasGarage":not apartments and lot.width>=21.1 and lot.get("hasGarage",true)}
	if apartments:
		# An unopened unit has no private interior or process loop. Its
		# public stair still provides a real landing at each floor.
		place.listingId="studio" if studio.snapshot.width<=10 else "loft"
		place.apartmentStories=maxi(int(lot.get("stories",4)),2)
		place.stories=place.apartmentStories
		place.z=front-side*Facade.FRONT
	block.facade(place,region)
	if apartments:
		var stair=block.apartments_by_id[lot.id]
		var access:Vector2=stair.point(2.44*entrance,.81)
		# Meet the open side of the landing clear of the first riser.
		path(block,ground,access.x,edge,front,1.78,STONE)
	else:
		path(block,ground,x,edge,front+side*.85,1.82,STONE)
		if place.hasGarage:
			var bay:=x+5.*inward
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

# On commissioned lots the terrain shader paints the complete apron. Do
# not cover it with a raised, outlined rectangle or build a second path.
static func approach(block,ground,lot:Dictionary,place:Dictionary) -> void:
	if Facade.custom(place):return
	if lot.get("tower",false):
		Tower.build(block,lot,place)
		return
	Residence.dress(block,lot,place)
	# Seed the planting separately from room construction. Opening a second
	# apartment or changing the rendering distance must not move the trees.
	var state:int=block._rng.state
	block._rng.seed=hash([lot.id,"garden"])
	var side:float=lot.facing
	var edge:float=lot.z if side<0. else lot.z+lot.depth
	var x:float=place.x+block.door_offset(place)
	var flats:bool=place.has("apartmentStories")
	var walk:=x+2.35*side if flats else x
	var drive:=Facade.frontage_direction(place)
	var bay:float=x+drive*Facade.DRIVE-side*Facade.ENTRY_SHIFT if place.hasGarage else INF
	var garden:float=-side if flats else -drive
	var paved:bool=lot.get("paved",false) or hardscape(block,ground,Vector2(lot.centerX,edge-side*lot.depth*.5))
	if paved:
		if ground and not place.exterior.get("objects") and not place.exterior.get("cells"):
			planter(block,ground,lot,walk,bay,edge,garden)
		block._rng.state=state
		return
	var planted:=false
	for direction:float in [garden,-garden]:
		# On smaller plots stagger the second crown behind the building.
		# Keep the diagonal approach, open landing and vehicle door clear.
		var rear:bool=direction!=garden and lot.width<30.
		var inset:float=block._rng.randf_range(4.8,6.65)
		if rear:inset=lot.depth-block._rng.randf_range(3.1,4.9)
		var offset:float=lot.width*.5-clampf(lot.width*.135,2.1,4.8)
		var p:=Vector2(lot.centerX+direction*offset,edge-side*inset)
		if not rear and (absf(p.x-walk)<2.25 or absf(p.x-bay)<3.1):continue
		var free:=true
		for rect:Rect2 in block.solids:
			if rect.grow(1.65).has_point(p):
				free=false
				break
		if not free or hardscape(block,ground,p):continue
		var size:float=block._rng.randf_range(1.07,1.32) if lot.width<24. else block._rng.randf_range(1.23,1.62)
		Grove.tree(block,p.x,p.y,size,lot.region)
		planted=true
		block.solids.append(Rect2(p-Vector2.ONE*.21,Vector2.ONE*.42))
		for s:float in [-1.,1.]:
			block._crown(p.x,.277,p.y+s*.634,1.14,.85,1.13,block._pick(block.LEAVES))
	# Low flowering shrubs soften the approach without a raised kerb. The
	# public stair opens directly to either side of its lower landing.
	var row:=x+garden*(3.7 if flats else 2.35)
	var length:float=absf(place.z+side*Facade.FRONT-edge)
	var blooms:String=block._pick(["e9936b","f7bd5a","ec94a2","ffe1b5"])
	for i in 5:
		var z:=edge-side*minf(3.1+i*.685,1.2+i*maxf(.1,(length-2.)*.25))
		var delta:float=block._rng.randf_range(-.16,.16)
		var ht:float=block._rng.randf_range(.61,.88)
		if hardscape(block,ground,Vector2(row+delta,z)):continue
		block._crown(row+delta,.23,z,1.14,ht,1.16,block._pick(block.LEAVES))
		for j in 2:
			block._crown(row+delta+(j-.5)*.42,.2+ht*.49,z+block._rng.randf_range(-.21,.21),.28,.25,.27,blooms)
	if lot.width<=30. and not place.exterior.get("objects") and not place.exterior.get("cells"):
		courtyard(block,ground,lot,edge-side*lot.depth,garden,blooms,planted)
		if not flats and not place.hasGarage and lot.region in ["gb-london","gb-northwest","fr-idf"]:
			front_wall(block,lot,walk,edge)
	elif lot.width>=65. and not place.exterior.get("objects") and not place.exterior.get("cells"):
		windbreak(block,ground,lot,edge)
	block._rng.state=state

# A shoulder between two addresses can descend sharply. Test both ends
# and the midpoint of the footing against the actual walking surface.
static func level_base(block,ground,bounds:Rect2) -> bool:
	if not ground:return true
	for x:float in [bounds.position.x,bounds.get_center().x,bounds.end.x]:
		for z:float in [bounds.position.y,bounds.end.y]:
			var delta:float=ground.height_at(world_at(block,Vector2(x,z)))-block.position.y
			if delta<-.13 or delta>.07:return false
	return true

# A raised bed belongs wholly to one deed. Keep each side of an apartment
# landing accessible, and leave the route to the sign and vehicle bay open.
static func planter(block,ground,lot:Dictionary,walk:float,bay:float,edge:float,garden:float) -> void:
	if block._rng.randf()>.68:return
	var board:=Vector2(lot.sign[0],lot.sign[1]) if lot.has("sign") else Vector2.INF
	var side:=float(lot.facing)
	for direction:float in [garden,-garden]:
		var p:=Vector2(lot.centerX+direction*(lot.width*.5-1.27),edge-side*1.68)
		if absf(p.x-walk)<2.62 or absf(p.x-bay)<3.61:continue
		if board.distance_squared_to(world_at(block,p))<5.76:continue
		var bounds:=Rect2(p-Vector2(.94,.68),Vector2(1.88,1.36))
		var clear:=true
		for solid:Rect2 in block.solids:
			if solid.grow(.74).intersects(bounds):
				clear=false
				break
		if not clear or not level_base(block,ground,bounds):continue
		block.solids.append(bounds)
		block._box(p.x,.146,p.y,1.79,.64,1.265,"958f83"+Tag.PAVING)
		block._box(p.x,.456,p.y,1.819,.069,1.289,SLATE)
		block._box(p.x,.512,p.y,1.873,.085,1.351,STONE)
		block._box(p.x,.554,p.y,1.651,.029,1.134,"604532"+Tag.GRAVEL)
		for s:float in [-1.,1.]:
			block._box(p.x+s*.871,.573,p.y,.116,.057,1.291,STONE)
			block._box(p.x,.573,p.y+s*.608,1.643,.057,.093,STONE)
		Grove.tree(block,p.x,p.y,block._rng.randf_range(.91,1.13),lot.region,.565,Vector2(0.,side))
		for s:float in [-1.,1.]:
			Grove.spray(block,Vector3(p.x+s*.55,.713,p.y),Vector3(.62,.43,1.),s*.18,block._pick(block.LEAVES))
			Grove.spray(block,Vector3(p.x+s*.36,.677,p.y+s*.32),Vector3(.43,.35,.42),s*.53,"9cae45")
		return

# Narrow brick forecourts follow the actual deed edge, including the
# quarter-turned streets. A two-metre gate lines up with the front door.
static func front_wall(block,lot:Dictionary,walk:float,edge:float) -> void:
	var side:float=lot.facing
	var z:=edge-side*.49
	var brick:String=block._pick(["864d38","a46149","894837","af8059"])+Tag.BRICK
	for f:float in [-1.,1.]:
		var start:=walk+f*1.21
		var stop:float=lot.centerX+f*(lot.width*.5-.27)
		var width:=absf(stop-start)
		var center:=(start+stop)*.5
		var bounds:=Rect2(center-width*.5-.2,z-.2,width+.4,.4)
		var clear:=true
		for solid:Rect2 in block.solids:
			if solid.grow(.08).intersects(bounds):clear=false
		if not clear or width<1.1:continue
		block.solids.append(bounds)
		block._box(center,.215,z,width,.43,.214,brick)
		block._box(center,.451,z,width,.071,.275,STONE)
		for post:float in [start,stop]:
			block._box(post,.367,z,.335,.734,.335,brick)
			block._box(post,.76,z,.388,.081,.388,STONE)
		# A clipped planting behind the coping, kept clear of the sale board.
		if f!=Facade.frontage_direction({"x":lot.centerX,"residential":true,"facing":side}):continue
		var count:=ceili(width/.94)
		for i in count:
			var at:=lerpf(start,stop,(i+.5)/count)
			block._crown(at,.43,z-side*.48,1.19,block._rng.randf_range(.78,.98),.75,block._pick(block.LEAVES))

# A broken line of mature trees at a field boundary rather than isolated
# saplings dotted evenly across every acre. The apron and back door stay open.
static func windbreak(block,ground,lot:Dictionary,edge:float) -> void:
	var side:float=lot.facing
	var hand:=1. if block._rng.randf()<.5 else -1.
	for i in 11:
		var along:float=8.+i*5.1+block._rng.randf_range(-1.15,1.15)
		var inset:float=block._rng.randf_range(3.5,6.4)
		var p:=Vector2(lot.centerX+hand*(lot.width*.5-inset),edge-side*along)
		if i>=7:p=Vector2(lot.centerX+hand*(along-38.),edge-side*(lot.depth-inset))
		if hardscape(block,ground,p):continue
		var scale:float=block._rng.randf_range(1.16,1.94)
		Grove.tree(block,p.x,p.y,scale,lot.region)
		block.solids.append(Rect2(p-Vector2.ONE*.21*scale,Vector2.ONE*.42*scale))
		for j in 3:
			var foot:=p+Vector2(hand*(j-.9),side*(j-.9)*2.06)
			block._crown(foot.x,.52,foot.y,3.18,block._rng.randf_range(1.28,2.22),2.98,block._pick(block.LEAVES))

# Work back from the rear edge so the shallowest yards can still have a
# clipped border. Existing house, bay and garden solids own their space.
static func courtyard(block,ground,lot:Dictionary,rear:float,hand:float,blooms:String,planted:bool) -> void:
	var side:float=lot.facing
	var x:float=lot.centerX
	var half:float=lot.width*.5
	var reserve:=2.05 if lot.depth<17. else 2.72
	var canopy:=Vector2(x+hand*(half-reserve),rear+side*reserve)
	var size:float=block._rng.randf_range(.75,1.02)
	var clear:=not planted
	for solid:Rect2 in block.solids:
		if solid.grow(2.05).has_point(canopy):clear=false
	if clear and not hardscape(block,ground,canopy):
		Grove.tree(block,canopy.x,canopy.y,size,lot.region)
		block.solids.append(Rect2(canopy-Vector2.ONE*.18,Vector2.ONE*.36))
	var length:float=block._rng.randf_range(2.78,4.25)
	var at:=Vector2(x-hand*(half-length*.5-1.08),rear+side*1.39)
	var bounds:=Rect2(at-Vector2(length*.5,.37),Vector2(length,.74))
	if not level_base(block,ground,bounds):return
	for sample in [bounds.position,at,bounds.end]:
		if hardscape(block,ground,sample):return
	for solid:Rect2 in block.solids:
		if solid.grow(.47).intersects(bounds):return
	var wood:String=block._pick(["78523c","966144","43655d","6f4941"])+Tag.WOOD
	var screen:bool=block._rng.randf()<.54
	if screen:
		block.solids.append(bounds)
		var z:=at.y-side*.28
		for signum in [-1.,1.]:
			var post:float=at.x+signum*(length*.5-.123)
			block._box(post,.65,z,.164,1.30,.164,wood)
			block._box(post,1.335,z,.224,.083,.224,STONE)
		for i in 4:block._box(at.x,.595+i*.189,z,length-.202,.148,.062,wood)
		block._box(at.x,.061,at.y,length,.462,.69,BRICK)
		block._box(at.x,.301,at.y,length+.035,.064,.717,STONE)
		block._box(at.x,.339,at.y,length-.103,.032,.539,GRAVEL)
	for i in 4:
		var center:=at.x+length*(.25*i-.375)
		var height:float=block._rng.randf_range(.48,.82)
		var y:=height*.39+(.348 if screen else 0.)
		block._crown(center,y,at.y,length*.32,height,.89,block._pick(block.LEAVES))
		if screen:block._crown(center+.14,y+height*.38,at.y+.15*side,.295,.212,.254,blooms)
