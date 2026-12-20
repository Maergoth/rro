extends RefCounted
## Condensed district features from the same vector tiles as the regional map.
## Existing curb addresses always win over decorative blocks.
const GRID=preload("res://scripts/district_grid.gd")
const BLOCK:=40.
const KINDS:=".XYWPA"
var cells:=Vector2i.ZERO
var rows:Array=[]
var protected:={}
var mask:ImageTexture
var zones:=PackedByteArray()
var graph:AStar2D
var stride:=0

func setup(region:String,extent:Vector2,places:Array) -> void:
	prepare(region,extent,places)
	install()

# Resolve the whole CPU mask on a detached road map. The caller attaches
# the texture once, on the same thread as the street shader.
func prepare(region:String,extent:Vector2,places:Array) -> void:
	rows=GRID.REGIONS.get(region,[])
	cells=Vector2i((extent/BLOCK).round())
	stride=cells.x+1
	mask=null
	resolve_cells(places)

func refresh(places:Array) -> bool:
	if not resolve_cells(places):return false
	install()
	return true

func resolve_cells(places:Array) -> bool:
	var lots:={}
	for place in places:
		lots[Vector2i((Vector2(place.x,place.z)/BLOCK).floor())]=place.get("kind")=="fishing"
	if mask and lots==protected:return false
	protected=lots
	graph=null
	if cells.x<=0 or cells.y<=0:return false
	zones.resize(cells.x*cells.y)
	for y in cells.y:
		for x in cells.x:
			zones[y*cells.x+x]=maxi(0,KINDS.find(at(Vector2i(x,y))))
	return true

func install() -> void:
	if cells.x<=0 or cells.y<=0:return
	var image:=Image.create_from_data(cells.x,cells.y,false,Image.FORMAT_R8,zones)
	if mask:mask.update(image)
	else:mask=ImageTexture.create_from_image(image)

func at(k:Vector2i) -> String:
	if protected.get(k,false):return "W"
	if k.x<0 or k.y<0 or k.x>=cells.x or k.y>=cells.y or k.y>=rows.size() or k.x>=rows[k.y].length():return "."
	var code:String=rows[k.y][k.x]
	if code!="A" and protected.has(k):return "."
	return code

func diagonal(p:Vector2) -> bool:
	var k:=Vector2i((p/BLOCK).floor())
	var local:=p-Vector2(k)*BLOCK
	match at(k):
		"X":return absf(local.x-local.y)<5.657
		"Y":return absf(local.x+local.y-BLOCK)<5.657
	return false

func _build() -> void:
	graph=AStar2D.new()
	graph.reserve_space(stride*(cells.y+1)+2)
	# Reuse the protected cells already resolved for the ground shader.
	# Adjacent junctions share two quadrants, including at the outer edge.
	var arterial:=KINDS.find("A")
	var water:=KINDS.find("W")
	var falling:=KINDS.find("X")
	var rising:=KINDS.find("Y")
	for y in cells.y+1:
		var nw:=0
		var sw:=0
		for x in cells.x+1:
			var i:=y*stride+x
			var offset:=y*cells.x+x
			var ne:=zones[offset-cells.x] if x<cells.x and y>0 else 0
			var se:=zones[offset] if x<cells.x and y<cells.y else 0
			var cost:=1.17
			if se==arterial or sw==arterial or ne==arterial or nw==arterial:cost=1.
			elif se==water or sw==water or ne==water or nw==water:cost=1.38
			graph.add_point(i,Vector2(x,y)*BLOCK,cost)
			if x:graph.connect_points(i,i-1)
			if y:graph.connect_points(i,i-stride)
			if nw==falling:graph.connect_points(i,i-stride-1)
			elif nw==rising:graph.connect_points(i-1,i-stride)
			nw=ne
			sw=se

# Insert the exact entrance on its road segment, including a car changing
# destination partway along a diagonal. Never round through a building.
func _project(p:Vector2) -> Array:
	var k:=Vector2i((p/BLOCK).floor()).clamp(Vector2i.ZERO,cells-Vector2i.ONE)
	var i:=k.y*stride+k.x
	var edges:=[[i,i+1],[i,i+stride],[i+1,i+1+stride],[i+stride,i+stride+1]]
	match at(k):
		"X":edges.append([i,i+stride+1])
		"Y":edges.append([i+1,i+stride])
	var distance:=INF
	var best:Array=[]
	for pair in edges:
		var pos:=Geometry2D.get_closest_point_to_segment(p,graph.get_point_position(pair[0]),graph.get_point_position(pair[1]))
		var score:=pos.distance_squared_to(p)
		if score<distance:
			distance=score
			best=[pos,pair]
	return best

func path(start:Vector2,end:Vector2) -> PackedVector2Array:
	if cells.x<=0 or cells.y<=0:return PackedVector2Array([start,end])
	if not graph:_build()
	var a:=_project(start)
	var b:=_project(end)
	if a[1]==b[1]:return PackedVector2Array([a[0],b[0]])
	var n:=stride*(cells.y+1)
	graph.add_point(n,a[0])
	graph.add_point(n+1,b[0])
	for i in a[1]:graph.connect_points(n,i)
	for i in b[1]:graph.connect_points(n+1,i)
	var result:=PackedVector2Array()
	for p in graph.get_point_path(n,n+1):
		if result and p.distance_squared_to(result[-1])<.01:continue
		if result.size()>1 and (result[-1]-result[-2]).normalized().dot((p-result[-1]).normalized())>.999:
			result[-1]=p
		else:result.append(p)
	graph.remove_point(n)
	graph.remove_point(n+1)
	if result.size()<2:return PackedVector2Array([a[0],b[0]])
	return result
