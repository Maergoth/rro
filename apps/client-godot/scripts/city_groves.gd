extends RefCounted
## Small groups of trees on residual land. Never assign an address or
## reclaim a vacant property. Pad and road tests use the actual survey.
const Grove=preload("res://scripts/street_grove.gd")
const Infill=preload("res://scripts/city_infill.gd")
const SPAN:=80.
const RANGE:=3
var focus:=Vector2i(99999,99999)
var live:={}
var pending:Array[Vector2i]=[]

func stream(city,at:Vector2,incremental:bool) -> void:
	var key:=Vector2i((at/SPAN).floor())
	if focus!=key:
		focus=key
		pending.clear()
		var area:=Rect2i(key-Vector2i.ONE*RANGE,Vector2i.ONE*(2*RANGE+1))
		for old:Vector2i in live.keys():
			if area.has_point(old):continue
			if live[old]:
				city.buildings.erase(live[old])
				city.retire_visual(live[old])
			live.erase(old)
		for z in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var p:=Vector2i(x,z)
				if not live.has(p):pending.append(p)
		pending.sort_custom(func(a:Vector2i,b:Vector2i):return key.distance_squared_to(a)>key.distance_squared_to(b))
	while pending:
		var cell:Vector2i=pending.pop_back()
		live[cell]=plant(city,cell)
		if incremental:break

static func clear_ground(ground,p:Vector2) -> bool:
	for pad:Dictionary in ground.pads.get(ground.tile_at(p),[]):
		if pad.box.grow(4.).has_point(p):return false
	var survey=ground.survey
	if survey.hardscape(p) or survey.inside_road(p,12.) or survey.water_at(p):return false
	# The last section of an angled walk can run beyond the deed.
	for i:int in survey.aprons.get(survey.page(p),[]):
		var line:Vector4=survey.paving[i]
		var q:=Geometry2D.get_closest_point_to_segment(p,Vector2(line.x,line.y),Vector2(line.z,line.w))
		if p.distance_to(q)<3.+absf(survey.paving[i+1].x):return false
	return true

func plant(city,key:Vector2i):
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([city.region,"copse",key])
	var base:=Vector2(key)*SPAN
	var block=null
	# Give dense blocks several chances to find their inner green space.
	# Limit the number of actual plantings on wide-open land.
	var centers:=PackedVector2Array()
	for attempt in 8:
		var center:=base+Vector2(rng.randf_range(13.,67.),rng.randf_range(13.,67.))
		if not clear_ground(city.ground,center) or Infill.covered(center,city,4.):continue
		var separate:=true
		for other in centers:
			if center.distance_squared_to(other)<18.*18.:separate=false
		if not separate:continue
		centers.append(center)
		var angle:=rng.randf()*TAU
		for i in 6:
			var size:=rng.randf_range(1.19,2.23)
			var p:=center+Vector2.from_angle(angle+i*2.4)*sqrt(float(i))*4.42
			if i and (not clear_ground(city.ground,p) or Infill.covered(p,city,4.)):continue
			if not block:
				block=city.make_block(0.,"trees/"+str(key))
				block.city_bounds=Rect2(base,Vector2.ONE*SPAN)
			var y:float=city.ground.height_at(p)
			Grove.tree(block,p.x,p.y,size,city.region,0.,Vector2.ZERO,0.,y-.07)
			block.solids.append(Rect2(p-Vector2.ONE*.16*size,Vector2.ONE*.32*size))
			for j in 3:
				var q:=p+Vector2.from_angle(angle+i+j*1.93)*(1.+.37*j)
				var h:float=block._rng.randf_range(.77,1.78)
				block._crown(q.x,y+h*.36,q.y,2.37,h,2.23,block._pick(block.LEAVES))
		if centers.size()==3:break
	if block:
		block._bake(block)
		city.ground.register_block(block)
	return block
