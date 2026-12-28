extends RefCounted
## Flood the yard through openings in the structure. Doors, windows and
## the garage opening are boundaries even when a player can walk through.

# Perimeter doors use the tile along the edge. A door inside the deed
# needs both coordinates as well as the side facing out into the yard.
static func inset_key(width:int,inside:Vector2i,outward:Vector2i) -> Vector2i:
	var side:=1 if outward.x>0 else 3 if outward.x<0 else 2 if outward.y>0 else 0
	return Vector2i(side,-1-inside.y*width-inside.x)

# Compress long unbroken stretches of yard to one cell while flooding.
# Every wall tile and its neighbours stay distinct. Expand enclosed runs
# only, even if buildings are hundreds of metres apart.
class Grid:
	var xs:Array[int]=[]
	var ys:Array[int]=[]
	var columns:=PackedInt32Array()
	var rows:=PackedInt32Array()

	func _init(size:Vector2i,walls:Array,obstacles:Array=[],garage:Dictionary={}) -> void:
		columns.resize(size.x)
		rows.resize(size.y)
		for wall in walls:
			columns[int(wall.x)]=1
			rows[int(wall.y)]=1
		if garage:
			mark(columns,int(garage.x),int(garage.get("width",8)))
			rows[mini(size.y-1,int(garage.y))]=1
		for box:Rect2 in obstacles:
			mark(columns,floori(box.position.x),ceili(box.end.x)-floori(box.position.x))
			mark(rows,floori(box.position.y),ceili(box.end.y)-floori(box.position.y))
		compress(columns,xs)
		compress(rows,ys)

	func mark(axis:PackedInt32Array,start:int,count:int) -> void:
		for i in range(maxi(start,0),mini(axis.size(),start+count)):axis[i]=1

	func compress(axis:PackedInt32Array,starts:Array[int]) -> void:
		var last:=false
		for i in axis.size():
			var keep:=axis[i]==1
			if i==0 or last or keep:starts.append(i)
			axis[i]=starts.size()-1
			last=keep
		starts.append(axis.size())

	func point(tile:Vector2i) -> Vector2i:
		return Vector2i(columns[tile.x],rows[tile.y])

	func wall(w:Dictionary) -> Dictionary:
		return w.merged({"x":columns[int(w.x)],"y":rows[int(w.y)]},true)

	func span() -> Vector2i:
		return Vector2i(xs.size()-1,ys.size()-1)

static func covered(plan:Dictionary) -> Dictionary:
	if not plan.walls:return {}
	if not plan.get("sparse",false):return flood(plan)
	var gate:Dictionary=plan.get("garage",{})
	var grid:=Grid.new(Vector2i(plan.width,plan.height),plan.walls,[],gate)
	var small:={"walls":plan.walls.map(grid.wall),"width":grid.span().x,"height":grid.span().y}
	if gate:
		small.garage=gate.merged({"x":grid.columns[int(gate.x)],"y":grid.span().y if gate.y==plan.height else grid.rows[int(gate.y)]},true)
	var result:={}
	for cell:Vector2i in flood(small):
		for y in range(grid.ys[cell.y],grid.ys[cell.y+1]):
			for x in range(grid.xs[cell.x],grid.xs[cell.x+1]):result[Vector2i(x,y)]=true
	return result

static func flood(plan:Dictionary) -> Dictionary:
	var size:=Vector2i(plan.width,plan.height)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	var edges:={}
	var dirs:={"east":Vector2i.RIGHT,"south":Vector2i.DOWN,"north":Vector2i.UP,"west":Vector2i.LEFT}
	for w in plan.walls:
		edges[2*Vector2i(w.x,w.y)+dirs[w.edge]]=true
	if plan.get("garage"):
		for i in int(plan.garage.get("width",8)):edges[Vector2i((int(plan.garage.x)+i)*2,int(plan.garage.y)*2-1)]=true
	var roof:={}
	var yard:Array[Vector2i]=[]
	for y in size.y:
		for x in size.x:
			var cell:=Vector2i(x,y)
			roof[cell]=true
			if x>0 and x<size.x-1 and y>0 and y<size.y-1:continue
			for d:Vector2i in dirs.values():
				if bounds.has_point(cell+d) or edges.has(cell*2+d):continue
				yard.append(cell)
				roof.erase(cell)
				break
	while yard:
		var here:Vector2i=yard.pop_back()
		for d:Vector2i in dirs.values():
			if not edges.has(here*2+d) and roof.erase(here+d):yard.append(here+d)
	return roof

static func strips(tiles:Dictionary,size:Vector2i) -> Array:
	var rectangles:=[]
	var last:={}
	var lines:={}
	for tile:Vector2i in tiles:
		if not lines.has(tile.y):lines[tile.y]=[]
		lines[tile.y].append(tile.x)
	lines.sort()
	for y:int in lines:
		var columns:Array=lines[y]
		columns.sort()
		var start:int=columns.front()
		var end:=start
		columns.append(size.x+1)
		for x:int in columns:
			if x!=end:
				var prev:Array=last.get(start,[])
				if prev and prev[2]==end-start and prev[1]+prev[3]==y:prev[3]+=1
				else:
					last[start]=[start,y,end-start,1]
					rectangles.append(last[start])
				start=x
			end=x+1
	return rectangles

static func ceiling(tiles:Dictionary,size:Vector2i,height:float) -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cube:=BoxMesh.new().get_mesh_arrays()
	for rect in strips(tiles,size):
		var center:=Vector3((rect[0]+rect[2]*.5)*.5,height,(rect[1]+rect[3]*.5)*.5)
		var extent:=Vector3(rect[2]*.5,.06,rect[3]*.5)
		for i in cube[Mesh.ARRAY_INDEX]:
			tool.set_normal(cube[Mesh.ARRAY_NORMAL][i])
			tool.add_vertex(center+cube[Mesh.ARRAY_VERTEX][i]*extent)
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("e2d6bf")
	mat.roughness=.94
	tool.set_material(mat)
	return tool.commit()
