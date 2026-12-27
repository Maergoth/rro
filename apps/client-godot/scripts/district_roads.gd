extends RefCounted
## One source of truth for the satnav, road paint, parked cars and traffic.
## Coordinates remain tied to existing deeds. Only the current district
## is decompressed and the satnav and traffic follow the same links.
const GRID=preload("res://scripts/district_grid.gd")
const BLOCK:=40.
const KINDS:=".XYWPA"
const N:=1
const E:=2
const S:=4
const W:=8
const SE:=16
const SW:=32
const DRY:=64
const RADIUS:=4.8
const TURN_COST:=32.
const LOCAL_COST:=1.04
const SAMPLES:int=GRID.SAMPLES
const EXTENT:=Vector2i(75,56)

var cells:=Vector2i.ZERO
var rows:Array=[]
var labels:Array=[]
var protected:={}
var relay_blocks:={}
var relay_canopies:={}
const RELAY_FRONTAGE:=64
const RELAY_SURFACE:=128
var access:={}
var mask:ImageTexture
var terrain:ImageTexture
var chart:ImageTexture
var land_use:PackedByteArray
var zones:=PackedByteArray()
var banks:=PackedByteArray()
var base:=PackedByteArray()
var links:=PackedByteArray()
var arms:=PackedByteArray()
var junctions:=PackedByteArray()
var straight:=PackedByteArray()
var turns:=PackedByteArray()
var captions:Array=[]
var revision:=0
var graph:AStar2D
var navigation:AStar3D
var last_path:=PackedVector2Array()
var stride:=0

func setup(region:String,extent:Vector2,places:Array,trip:Dictionary={}) -> void:
	prepare(region,extent,places,trip)
	install()

func prepare(region:String,extent:Vector2,places:Array,trip:Dictionary={}) -> void:
	cells=Vector2i((extent/BLOCK).round())
	stride=cells.x+1
	rows=[]
	labels=[]
	base.clear()
	banks.clear()
	land_use.clear()
	if cells==EXTENT and GRID.EDGES.has(region):
		rows=GRID.REGIONS[region]
		var data:=Marshalls.base64_to_raw(GRID.LABELS[region]).decompress_dynamic(512*1024,FileAccess.COMPRESSION_DEFLATE)
		labels=JSON.parse_string(data.get_string_from_utf8())
		base=Marshalls.base64_to_raw(GRID.EDGES[region]).decompress(stride*(cells.y+1),FileAccess.COMPRESSION_DEFLATE)
		banks=Marshalls.base64_to_raw(GRID.BANKS[region]).decompress(cells.x*cells.y*SAMPLES*SAMPLES,FileAccess.COMPRESSION_DEFLATE)
		land_use=Marshalls.base64_to_raw(GRID.LAND_USE[region]).decompress(3*banks.size(),FileAccess.COMPRESSION_DEFLATE)
	# A stored street stop from the earlier map remains driveable. Preserve
	# that one curb and the short connection back to the main network.
	access.clear()
	if base:
		for item:Dictionary in [trip.get("parking",{}),trip.get("resume",{}),trip.get("origin",{})]:
			if not item.has("x") or item.get("kind","") not in ["street","start",""]:continue
			if not item.get("kind","") and not item.get("vehicle",""):continue
			var p:=Vector2(item.x,item.z)
			var anchor:=(p/BLOCK).round()
			var d:=(anchor*BLOCK-p).abs()
			# A free stop in a yard or on a forecourt must not generate a
			# new strip of road across it when rejoining the district.
			if minf(d.x,d.y)>4.01:continue
			var k:=Vector2i((p/BLOCK).floor()).clamp(Vector2i.ZERO,cells-Vector2i.ONE)
			var i:=k.x+k.y*stride
			if item.get("vehicle","") and (base[i]&4 or base[i+1]&8):
				var uv:=p-Vector2(k)*BLOCK
				if absf(uv.x-uv.y if base[i]&4 else uv.x+uv.y-BLOCK)<5.657:continue
			var horizontal:bool=item.get("kind")=="start" or d.y<=d.x
			if horizontal:k.y=clampi(int(anchor.y),0,cells.y)
			else:k.x=clampi(int(anchor.x),0,cells.x)
			access[k]=int(access.get(k,0))|(1 if horizontal else 2)
	mask=null
	terrain=null
	chart=null
	resolve_cells(places)

func refresh(places:Array) -> bool:
	if not resolve_cells(places):return false
	install()
	return true

func terrain_field() -> Image:
	var field:=Image.create_from_data(cells.x*SAMPLES,cells.y*SAMPLES,false,Image.FORMAT_R8,banks)
	for k:Vector2i in protected:
		field.fill_rect(Rect2i(k*SAMPLES,Vector2i.ONE*SAMPLES),Color.BLACK)
	return field

func install() -> void:
	if cells.x<=0 or cells.y<=0:return
	var image:=Image.create_from_data(cells.x,cells.y,false,Image.FORMAT_RGBA8,zones)
	if mask:mask.update(image)
	else:mask=ImageTexture.create_from_image(image)
	# Mask occupied land *before* filtering. Erasing an entire 40 m cell
	# after sampling produced razor-straight cuts through small ponds.
	if banks:
		var field:=terrain_field()
		if terrain:terrain.update(field)
		else:terrain=ImageTexture.create_from_image(field)
	elif not terrain:
		terrain=ImageTexture.create_from_image(Image.create(1,1,false,Image.FORMAT_R8))
	if land_use:
		chart=ImageTexture.create_from_image(Image.create_from_data(cells.x*SAMPLES,cells.y*SAMPLES,false,Image.FORMAT_RGB8,land_use))
		land_use.clear()

func city(point:Vector2) -> bool:
	var k:=Vector2i((point/BLOCK).floor())
	return cells==EXTENT and ((Vector2(k)+Vector2(.5,.5))/Vector2(cells)).distance_to(Vector2(.5,.5))<.21

func widened(k:Vector2i) -> bool:
	return bool(int(protected.get(k,0))&32) or city(Vector2(k)*BLOCK)

func resolve_cells(places:Array) -> bool:
	var lots:={}
	for place in places:
		var k:=Vector2i((Vector2(place.x,place.z)/BLOCK).floor())
		if k.x<0 or k.y<0 or k.x>=cells.x or k.y>=cells.y:continue
		if place.has("parkingLot"):
			var lot:Dictionary=place.parkingLot
			var approach:=Vector2i((Vector2(lot.x,lot.z)/BLOCK).floor())
			var sides:=(1 if lot.facing<0 else 2)|(8 if fposmod(lot.x,BLOCK)<20. else 16)
			lots[approach]=int(lots.get(approach,0))|sides
		var front:=1 if place.get("facing",-1)<0 else 2
		if place.get("kind")=="fishing":front|=4
		if place.get("kind")=="restaurant":front|=32
		if place.get("kind") in ["fuel","clinic"]:front|=8|16
		if place.get("kind")=="fuel":front|=RELAY_FRONTAGE
		# The lot behind each restaurant and the east quay require the
		# same connected approach on a legacy street and a surveyed one.
		if place.get("kind") in ["restaurant","fishing","parking"]:
			front|=16 if place.kind=="fishing" or fposmod(place.x,BLOCK)>20. else 8
			if place.get("shopShape","") in ["block","wide"]:front|=8|16
		lots[k]=int(lots.get(k,0))|front
	if mask and lots==protected:return false
	protected=lots
	graph=null
	navigation=null
	last_path.clear()
	if cells.x<=0 or cells.y<=0:return false
	links=base.duplicate()
	var count:=stride*(cells.y+1)
	if not links:
		# Small standalone training lots have no regional survey.
		links.resize(count)
		for y in cells.y+1:
			for x in cells.x+1:
				var i:=y*stride+x
				links[i]|=(1 if x<cells.x else 0)|(2 if y<cells.y else 0)
				var k:=Vector2i(x,y)
				if protected.has(k) or y>=rows.size() or x>=rows[y].length():continue
				match rows[y][x]:
					"X":links[i]|=4
					"Y":links[i+1]|=8
	else:
		for k:Vector2i in protected:
			if protected[k]&1:_frontage(k,1)
			if protected[k]&2:_frontage(k+Vector2i.DOWN,1)
			if protected[k]&8:_frontage(k,2)
			if protected[k]&16:_frontage(k+Vector2i.RIGHT,2)
		for k:Vector2i in access:
			if access[k]&1:_frontage(k,1)
			if access[k]&2:_frontage(k,2)
		_resolve_frontages()
	var degree:=PackedByteArray()
	degree.resize(count)
	for i in count:
		var edge:=links[i]
		if edge&1:
			degree[i]+=1
			degree[i+1]+=1
		if edge&2:
			degree[i]+=1
			degree[i+stride]+=1
		if edge&4:
			degree[i]+=1
			degree[i+stride+1]+=1
		if edge&8:
			degree[i]+=1
			degree[i+stride-1]+=1
	zones.resize(cells.x*cells.y*4)
	straight.resize(count)
	turns.resize(count)
	for i in count:
		straight[i]=0
		turns[i]=0
		if degree[i]!=2:continue
		if (links[i]&1 and i%stride and links[i-1]&1) or (i>=stride and links[i]&2 and links[i-stride]&2):
			straight[i]=1
		elif i%stride<cells.x and i<cells.y*stride:
			var row:=E if links[i]&1 else W if i%stride and links[i-1]&1 else 0
			var col:=S if links[i]&2 else N if i>=stride and links[i-stride]&2 else 0
			if row and col:turns[i]=row|col
	arms.resize(cells.x*cells.y)
	junctions.resize(arms.size())
	for y in cells.y:
		for x in cells.x:
			var j:=y*cells.x+x
			var i:=y*stride+x
			var a:=links[i]
			var b:=links[i+1]
			var c:=links[i+stride]
			var sides:=(a&1)|(b&2)|((c&1)<<2)|((a&2)<<2)
			if a&4:sides|=SE
			elif b&8:sides|=SW
			var major:=((a&16)>>4)|((b&32)>>4)|((c&16)>>2)|((a&32)>>2)
			if a&64:major|=SE
			if b&128:major|=SW
			var k:=Vector2i(x,y)
			var zone:=_classify(k,sides)
			if protected.has(k):major|=DRY
			if widened(k):major|=128
			var corners:=0
			for t in 4:
				var n:=i+(1 if t==1 or t==2 else 0)+(stride if t>=2 else 0)
				var d:=degree[n]
				if d and not straight[n]:corners|=1<<t
				if d>=3:corners|=16<<t
			arms[j]=sides
			junctions[j]=corners
			zones[4*j]=KINDS.find(zone)|(turns[i]<<3)
			zones[4*j+1]=sides
			zones[4*j+2]=major
			zones[4*j+3]=corners
	# Red packs terrain in bits 0–2, junction arms in 3–6 and the
	# neighborhood finish in bit 7. Navigation still uses the full arms.
	relay_blocks={}
	relay_canopies={}
	for station:Vector2i in protected:
		if not (int(protected[station])&RELAY_FRONTAGE):continue
		for x in range(-2,3):
			for z in range(-2,3):
				var neighbor:=station+Vector2i(x,z)
				if neighbor.x<0 or neighbor.y<0 or neighbor.x>=cells.x or neighbor.y>=cells.y:continue
				var distance_sq:int=x*x+z*z
				if distance_sq<=2:
					relay_blocks[neighbor]=true
					zones[(neighbor.x+neighbor.y*cells.x)*4]|=RELAY_SURFACE
				# Keep the crowns recognizable through the next intersection.
				if distance_sq<=5:relay_canopies[neighbor]=true
	captions.clear()
	for label:Array in labels:
		for id in label[7]:
			var n:=absi(int(id))-1
			var x:=(n%stride)*BLOCK
			var y:=floorf(float(n)/stride)*BLOCK
			if id>0:captions.append([x+20.,y,0.,label[3],label[4]])
			else:captions.append([x,y+20.,-PI*.5,label[3],label[4]])
	revision+=1
	return true

# An old door or saved stop can require a new curb next to a surveyed
# bend. Route the bend around that block, sharing the new curb. Check only
# the remaining bends if an adjoining approach needs the same treatment.
func _resolve_frontages() -> void:
	var bends:=PackedInt32Array()
	for i in links.size():
		if links[i]&4:bends.append(i)
		if links[i]&8:bends.append(-i)
	var changed:=true
	while changed:
		changed=false
		for id in bends:
			var a:=absi(id)
			var right:=id>=0
			if not links[a]&(4 if right else 8):continue
			var i:=a if right else a-1
			var top:=i+1 if right else i
			var bottom:=i if right else i+1
			var above:=bool((links[i]&1) or (links[top]&2))
			if not above and not (links[i+stride]&1 or links[bottom]&2):continue
			links[a]&=~68 if right else ~136
			links[i if above else i+stride]|=1
			links[top if above else bottom]|=2
			changed=true

func _directions(i:int) -> int:
	# Include the incoming half of each street and its road class.
	var flags:=links[i]
	var west:=i%stride>0
	if west:flags|=links[i-1]&17
	if i>=stride:
		flags|=links[i-stride]&34
		if west:flags|=links[i-stride-1]&68
		if i%stride<cells.x:flags|=links[i-stride+1]&136
	return flags

func _frontage(k:Vector2i,flag:int) -> void:
	var i:=k.y*stride+k.x
	if links[i]&flag:return
	var other:=i+(1 if flag==1 else stride)
	if not _directions(i) and not _directions(other):
		# A legacy site can be inland from a street. Find the nearest
		# connected node before adding its approach, without touching A*.
		var nearest:=Vector2i.ZERO
		var best:=INF
		for r in maxi(cells.x,cells.y)+1:
			if r*r>best:break
			for y in range(maxi(0,k.y-r),mini(cells.y,k.y+r)+1):
				for x in range(maxi(0,k.x-r),mini(cells.x,k.x+r)+1):
					if maxi(absi(x-k.x),absi(y-k.y))!=r or not _directions(y*stride+x):continue
					var d:int=(x-k.x)*(x-k.x)+(y-k.y)*(y-k.y)
					if d<best:
						best=d
						nearest=Vector2i(x,y)
		for x in range(mini(k.x,nearest.x),maxi(k.x,nearest.x)):links[nearest.y*stride+x]|=1
		for y in range(mini(k.y,nearest.y),maxi(k.y,nearest.y)):links[y*stride+k.x]|=2
	links[i]|=flag

func _classify(k:Vector2i,sides:int) -> String:
	if protected.has(k):return "W" if protected[k]&4 else "."
	if sides&SE:return "X"
	if sides&SW:return "Y"
	if k.y<rows.size() and k.x<rows[k.y].length():return rows[k.y][k.x]
	return "."

func at(k:Vector2i) -> String:
	if k.x<0 or k.y<0 or k.x>=cells.x or k.y>=cells.y:return "."
	return KINDS[zones[(k.x+k.y*cells.x)*4]&7]

func sides_at(k:Vector2i) -> int:
	if k.x<0 or k.y<0 or k.x>=cells.x or k.y>=cells.y:return 0
	return arms[k.x+k.y*cells.x]

func through(point:Vector2) -> bool:
	var k:=Vector2i((point/BLOCK).round())
	return straight[k.x+k.y*stride]==1

func diagonal(p:Vector2) -> bool:
	var k:=Vector2i((p/BLOCK).floor())
	var local:=p-Vector2(k)*BLOCK
	var sides:=sides_at(k)
	return (sides&SE and absf(local.x-local.y)<5.657) or (sides&SW and absf(local.x+local.y-BLOCK)<5.657)

# Test straight sections, then the circular caps where roads end or turn.
# Sampling the same arms as the shader keeps the gaps between streets solid.
func contains(p:Vector2,r:float) -> bool:
	var x:=clampi(floori(p.x/BLOCK),0,cells.x-1)
	var y:=clampi(floori(p.y/BLOCK),0,cells.y-1)
	var j:=y*cells.x+x
	var a:=arms[j]
	var u:=p.x-x*BLOCK
	var v:=p.y-y*BLOCK
	if minf(u,40.-u)<RADIUS and minf(v,40.-v)<RADIUS:
		var i:=y*stride+x+(1 if u>20. else 0)+(stride if v>20. else 0)
		var turn:=turns[i]
		if turn:
			var relative:=Vector2(u if u<20. else u-40.,v if v<20. else v-40.)
			var center:=Vector2(RADIUS if turn&E else -RADIUS,RADIUS if turn&S else -RADIUS)
			# Widen the outside of the curve for a vehicle's front overhang.
			var edge:=absf(relative.distance_to(center)-RADIUS)
			return minf(edge,maxf(2.5,relative.length()-1.1))<=r
	if (a&N and absf(v)<=r) or (a&S and absf(v-BLOCK)<=r) or (a&W and absf(u)<=r) or (a&E and absf(u-BLOCK)<=r):return true
	if (a&SE and absf(u-v)<=r*1.414214) or (a&SW and absf(u+v-BLOCK)<=r*1.414214):return true
	var corner:=1 if u<20. and v<20. else 2 if v<20. else 8 if u<20. else 4
	return bool(junctions[j]&corner) and Vector2(minf(u,40.-u),minf(v,40.-v)).length_squared()<=(r+1.1)*(r+1.1)

func water(p:Vector2) -> bool:
	if cells.x>0:
		var edge:=maxf(maxf(-p.x,-p.y),maxf(p.x-cells.x*BLOCK,p.y-cells.y*BLOCK))
		if edge>0.:return edge>6.36
	if not banks:return false
	var k:=Vector2i((p/BLOCK).floor())
	if protected.has(k):return false
	var n:=Vector2i((p*(SAMPLES/BLOCK)).floor()).clamp(Vector2i.ZERO,cells*SAMPLES-Vector2i.ONE)
	return banks[n.x+n.y*cells.x*SAMPLES]==255 and not contains(p,6.36)

# The atlas also contains water hidden beneath bridges and buildings.
# Match nearShore() on the server and aim casts toward exposed water.
const SHORE_DIAGONAL:=.70710678
const SHORE_PROBES:=[Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP,
	Vector2(SHORE_DIAGONAL,SHORE_DIAGONAL),Vector2(-SHORE_DIAGONAL,SHORE_DIAGONAL),
	Vector2(SHORE_DIAGONAL,-SHORE_DIAGONAL),Vector2(-SHORE_DIAGONAL,-SHORE_DIAGONAL)]

func shore_point(p:Vector2) -> Vector2:
	if not banks or protected.has(Vector2i((p/BLOCK).floor())) or water(p):return Vector2.INF
	for offset:Vector2 in SHORE_PROBES:
		if water(p+offset):return p+offset
	return Vector2.INF

func shore(p:Vector2) -> bool:
	return shore_point(p).is_finite()

func _build() -> void:
	var n:=links.size()
	graph=AStar2D.new()
	graph.reserve_space(n)
	# Traffic needs the ordinary intersections. For GPS, the third
	# coordinate measures the cost of changing direction at the same
	# intersection. Staying on a street costs only the distance covered.
	# This keeps the whole search native, including the turn penalties.
	navigation=AStar3D.new()
	navigation.reserve_space(n*2+2)
	for i in n:
		var flags:=_directions(i)
		if not flags:continue
		var p:=Vector2(i%stride,floori(float(i)/stride))*BLOCK
		graph.add_point(i,p)
		if flags&1:
			navigation.add_point(i,Vector3(p.x,p.y,0.),1. if flags&16 else LOCAL_COST)
		if flags&2:
			navigation.add_point(n+i,Vector3(p.x,p.y,TURN_COST),1. if flags&32 else LOCAL_COST)
			if flags&1:navigation.connect_points(i,n+i)
		if flags&12:
			navigation.add_point(2*n+i,Vector3(p.x,p.y,TURN_COST*.5),1. if flags&192 else LOCAL_COST)
			if flags&1:navigation.connect_points(i,2*n+i)
			if flags&2:navigation.connect_points(n+i,2*n+i)
	for i in n:
		var arms_here:=links[i]
		if arms_here&1:
			graph.connect_points(i,i+1)
			navigation.connect_points(i,i+1)
		if arms_here&2:
			graph.connect_points(i,i+stride)
			navigation.connect_points(n+i,n+i+stride)
		if arms_here&4:
			graph.connect_points(i,i+stride+1)
			navigation.connect_points(2*n+i,2*n+i+stride+1)
		if arms_here&8:
			graph.connect_points(i,i+stride-1)
			navigation.connect_points(2*n+i,2*n+i+stride-1)

# Insert the exact stop on its segment. For a dropped pin far from a street,
# search only as many rings as needed. Parking avoids junctions and bends.
func _project(p:Vector2,curb:=false) -> Array:
	var k:=Vector2i((p/BLOCK).floor()).clamp(Vector2i.ZERO,cells-Vector2i.ONE)
	var distance:=INF
	var best:Array=[]
	for r in maxi(cells.x,cells.y)+1:
		if r*r*BLOCK*BLOCK>distance:break
		for x in range(maxi(0,k.x-r),mini(cells.x-1,k.x+r)+1):
			for y in range(maxi(0,k.y-r),mini(cells.y-1,k.y+r)+1):
				if maxi(absi(x-k.x),absi(y-k.y))!=r:continue
				var j:int=y*cells.x+x
				var i:int=y*stride+x
				var sides:=arms[j]
				var start:=Vector2(x,y)*BLOCK
				for flag in [N,S,W,E,SE,SW]:
					if not sides&flag or (curb and flag>=SE):continue
					var a:=start+Vector2(0.,BLOCK if flag==S else 0.)
					var dir:=Vector2.RIGHT
					var left:int=i+(stride if flag==S else 0)
					var right:int=left+1
					match flag:
						W,E:
							if flag==E:
								a.x+=BLOCK
								left+=1
							right=left+stride
							dir=Vector2.DOWN
						SE:
							dir=Vector2.ONE
							right+=stride
						SW:
							a.x+=BLOCK
							dir=Vector2(-1.,1.)
							left+=1
							right=i+stride
					var pos:=Geometry2D.get_closest_point_to_segment(p,a+dir*(8. if curb else 0.),a+dir*(32. if curb else BLOCK))
					var score:=pos.distance_squared_to(p)
					if score<distance:
						distance=score
						best=[pos,[left,right]]
	return best

func curb_point(p:Vector2) -> Vector2:
	return _project(p,true)[0]

func street_name(p:Vector2) -> String:
	var best:=55.
	var road:=""
	for tag in captions:
		var d:=(p-Vector2(tag[0],tag[1])).rotated(-float(tag[2])).abs()
		if d.y>5. or d.x>=best:continue
		best=d.x
		road=tag[4]
	return "Route "+road if road.is_valid_int() else road

func _insert_stop(id:int,stop:Array) -> void:
	var p:Vector2=stop[0]
	var pair:Array=stop[1]
	var span:int=pair[1]-pair[0]
	var layer:=(0 if span==1 else 1 if span==stride else 2)*links.size()
	var cost:=navigation.get_point_position(layer+pair[0]).z
	navigation.add_point(id,Vector3(p.x,p.y,cost))
	for i in pair:navigation.connect_points(id,layer+i)

func path(start:Vector2,end:Vector2) -> PackedVector2Array:
	if cells.x<=0 or cells.y<=0:return PackedVector2Array([start,end])
	if not graph:_build()
	var a:=_project(start)
	var b:=_project(end)
	if a[1]==b[1]:return PackedVector2Array([a[0],b[0]])
	# On a moving radar the start changes every frame. A driver still on
	# the first leg of this route only needs an updated start point.
	if last_path.size()>1 and last_path[-1]==b[0] and last_path[1]!=a[0]:
		var nearest:=Geometry2D.get_closest_point_to_segment(a[0],last_path[0],last_path[1])
		if nearest.distance_squared_to(a[0])<.0001:
			var remaining:=last_path.duplicate()
			remaining[0]=a[0]
			return remaining
	var n:=3*links.size()
	_insert_stop(n,a)
	_insert_stop(n+1,b)
	var result:=PackedVector2Array()
	for node in navigation.get_point_path(n,n+1):
		var p:=Vector2(node.x,node.y)
		if result and p.distance_squared_to(result[-1])<.01:continue
		if result.size()>1 and (result[-1]-result[-2]).normalized().dot((p-result[-1]).normalized())>.999:
			result[-1]=p
		else:result.append(p)
	navigation.remove_point(n)
	navigation.remove_point(n+1)
	if result.size()<2:return PackedVector2Array([a[0],b[0]])
	last_path=result
	return result
