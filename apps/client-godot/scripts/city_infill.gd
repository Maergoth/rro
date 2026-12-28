extends RefCounted
## Fit the unclaimed parts of dense blocks around existing deeds, roads,
## paths and water. Each 160 m page is independent of streaming order.
const SPAN:=160.
const Survey=preload("res://scripts/city_survey.gd")
const Skyline=preload("res://scripts/city_skyline.gd")
const REACH:=92.
# A row of 53 three-metre squares fits in one integer. A half-metre
# inset on all sides leaves a one-metre alley between adjacent buildings.
const N:=53
const STEP:=3.
const OFFSET:=2. # centre of first square
const MARGIN:=STEP*.5+.05 # cover a whole row, including rounding at the shore

static func footprints(city,key:Vector2i) -> Array[Rect2]:
	if not city.infill_cache.has(key):
		city.infill_cache[key]=_build(city,key)
	return city.infill_cache[key]

static func covered(p:Vector2,city,margin:=0.) -> bool:
	var first:=Vector2i(((p-Vector2.ONE*margin)/SPAN).floor())
	var last:=Vector2i(((p+Vector2.ONE*margin)/SPAN).floor())
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			for box:Rect2 in footprints(city,Vector2i(x,z)):
				if box.grow(margin).has_point(p):return true
	return false

static func _bits(lo:float,hi:float) -> int:
	var start:=clampi(ceili((lo-OFFSET)/STEP),0,N)
	var end:=clampi(floori((hi-OFFSET)/STEP)+1,0,N)
	return (1<<end)-(1<<start)

# Require several higher-density addresses within walking distance.
# An isolated apartment never turns a neighbouring field into a city.
static func _urban(skyline:Skyline,base:Vector2) -> PackedInt64Array:
	var lo:=Vector2i(((base-Vector2.ONE*REACH)/Skyline.PAGE).floor())
	var hi:=Vector2i(((base+Vector2.ONE*(SPAN+REACH))/Skyline.PAGE).floor())
	var once:=PackedInt64Array()
	once.resize(N)
	var twice:=once.duplicate()
	var rows:=once.duplicate()
	var any:=false
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for lot:Dictionary in skyline.cells.get(Vector2i(x,z),[]):
				var p:=Vector2(lot.centerX,lot.centerZ)-base
				var distance:=p.distance_squared_to(p.clamp(Vector2.ZERO,Vector2.ONE*SPAN))
				if distance>REACH*REACH:continue
				var bits:=_bits(p.x-REACH,p.x+REACH)
				for j in range(maxi(0,ceili((p.y-REACH-OFFSET)/STEP)),mini(N,floori((p.y+REACH-OFFSET)/STEP)+1)):
					rows[j]|=twice[j]&bits
					twice[j]|=once[j]&bits
					once[j]|=bits
					if rows[j]:any=true
	if not any:rows.clear()
	return rows

# Intersect each row with the full capsule, including the round ends of
# short roads. Save the intervals too, to reclaim unused strips once all
# the footprints are known, including on a diagonal block.
static func _line(rows:PackedInt64Array,blocks:Array[Rect2],a:Vector2,b:Vector2,radius:float) -> void:
	if a.y>b.y:
		var swap:=a
		a=b
		b=swap
	var r:=radius+MARGIN
	var normal:=a.direction_to(b).orthogonal()*r
	var lo:=maxi(0,ceili((a.y-r-OFFSET)/STEP))
	var hi:=mini(N,floori((b.y+r-OFFSET)/STEP)+1)
	for j in range(lo,hi):
		var y:float=OFFSET+STEP*j
		var dy:float=y-clampf(y,a.y,b.y)
		var dx:=sqrt(maxf(0.,r*r-dy*dy))
		var left:=minf(a.x,b.x)-dx
		var right:=maxf(a.x,b.x)+dx
		if b.y>a.y:
			var t:float=(y+normal.y-a.y)/(b.y-a.y)
			if t<0.:left=a.x-sqrt(maxf(0.,r*r-(y-a.y)*(y-a.y)))
			elif t>1.:left=b.x-sqrt(maxf(0.,r*r-(y-b.y)*(y-b.y)))
			else:left=lerpf(a.x,b.x,t)-normal.x
			t=(y-normal.y-a.y)/(b.y-a.y)
			if t<0.:right=a.x+sqrt(maxf(0.,r*r-(y-a.y)*(y-a.y)))
			elif t>1.:right=b.x+sqrt(maxf(0.,r*r-(y-b.y)*(y-b.y)))
			else:right=lerpf(a.x,b.x,t)+normal.x
		rows[j]&=~_bits(left,right)
		blocks.append(Rect2(left,y-STEP*.5,right-left,STEP))

static func _reserve(rows:PackedInt64Array,blocks:Array[Rect2],survey:Survey,base:Vector2) -> void:
	var first:=survey.page(base-Vector2.ONE*2.)
	var last:=survey.page(base+Vector2.ONE*(SPAN+2.))
	var streets:={}
	var aprons:={}
	var banks:={}
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var key:=Vector2i(x,z)
			for i:int in survey.streets.get(key,[]):streets[i]=true
			for i:int in survey.aprons.get(key,[]):aprons[i]=true
			for i:int in survey.banks.get(key,[]):banks[i]=true
	for i:int in streets:
		var edge:Array=survey.edges[i]
		_line(rows,blocks,survey.nodes[edge[0]]-base,survey.nodes[edge[1]]-base,10.05)
	for i:int in aprons:
		var line:=survey.paving[i]
		var tag:=survey.paving[i+1]
		if tag.y<0.:continue # turf and forecourts already reserved as deeds
		_line(rows,blocks,Vector2(line.x,line.y)-base,Vector2(line.z,line.w)-base,absf(tag.x)+.5)
	for i:int in banks:
		var line:=survey.shore[i]
		_line(rows,blocks,Vector2(line.x,line.y)-base,Vector2(line.z,line.w)-base,2.)

static func _build(city,key:Vector2i) -> Array[Rect2]:
	var result:Array[Rect2]=[]
	var base:=Vector2(key)*SPAN
	if base.x<0. or base.y<0. or base.x>=Survey.SIZE.x or base.y>=Survey.SIZE.y:return result
	var rows:=_urban(city.skyline,base)
	if rows.is_empty():return result
	var blocks:Array[Rect2]=[]
	for pad:Dictionary in city.ground.pads.get(key,[]):
		var box:Rect2=pad.box.grow(1.2)
		box.position-=base
		var mask:=~_bits(box.position.x,box.end.x)
		for j in range(maxi(0,ceili((box.position.y-OFFSET)/STEP)),mini(N,floori((box.end.y-OFFSET)/STEP)+1)):
			rows[j]&=mask
		blocks.append(box.grow(-1.))
	var survey:Survey=city.ground.survey
	_reserve(rows,blocks,survey,base)
	# At the first unclaimed 3x3 position, extend the contiguous run
	# one row at a time, keeping the largest rectangle that still fits.
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash([city.region,key,"infill"])
	for j in N-2:
		var free:=rows[j]&rows[j+1]&rows[j+2]
		while free&(free>>1)&(free>>2):
			var starts:=free&(free>>1)&(free>>2)
			var first:=starts&-starts
			var x:=roundi(log(first)/log(2.))
			var width:=0
			var depth:=0
			var span:=free>>x
			var cap:=rng.randi_range(6,9)
			for d in range(3,mini(12,N-j)+1):
				span&=rows[j+d-1]>>x
				if (span&7)!=7:break
				var run:=roundi(log((span+1)&~span)/log(2.))
				var w:=run if run<=9 else mini(cap,run-3)
				if w*d>width*depth:
					width=w
					depth=d
			var chosen:=Rect2(base+Vector2(x,j)*STEP+Vector2.ONE,Vector2(width,depth)*STEP-Vector2.ONE)
			# Shore segments cannot cross the box, so one point tests
			# the whole footprint including islands in a larger water body.
			if not survey.water_at(chosen.get_center()):result.append(chosen)
			var keep:=~(((1<<width)-1)<<x)
			for row in range(j,j+depth):rows[row]&=keep
			free&=keep
	_expand(result,blocks,base)
	return result

# Take up to four more metres of unused ground on each side. After
# widening, test the full new width before moving either end wall.
static func _expand(result:Array[Rect2],blocks:Array[Rect2],base:Vector2) -> void:
	for i in result.size():
		var building:=result[i]
		building.position-=base
		var close:Array[Rect2]=[]
		var reach:=building.grow(4.)
		for b:Rect2 in blocks:
			if b.intersects(reach):close.append(b)
		for n in result.size():
			if i==n:continue
			var other:=result[n].grow(1.)
			other.position-=base
			if other.intersects(reach):close.append(other)
		for axis in 2:
			var cross:=1-axis
			var a:=building.position[axis]
			var b:=building.end[axis]
			var left:=maxf(.5,a-4.)
			var right:=minf(SPAN-.5,b+4.)
			for obstacle:Rect2 in close:
				if obstacle.position[cross]>=building.end[cross] or obstacle.end[cross]<=building.position[cross]:continue
				if obstacle.end[axis]<=a+1.:
					left=maxf(left,minf(a,obstacle.end[axis]))
				elif obstacle.position[axis]>=b-1.:
					right=minf(right,maxf(b,obstacle.position[axis]))
				else:
					left=a
					right=b
					break
			var length:=28. if axis==0 else 35.
			left=maxf(left,b-length)
			right=minf(right,left+length)
			building.position[axis]=left
			building.size[axis]=right-left
		building.position+=base
		result[i]=building
