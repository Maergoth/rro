extends RefCounted
## Flood the yard through openings in the structure. Doors, windows and
## the garage opening are boundaries even when a player can walk through.
static func covered(plan:Dictionary) -> Dictionary:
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
	for y in size.y:
		var start:=0
		for x in size.x+1:
			if tiles.has(Vector2i(x,y)):continue
			if start<x:
				var prev:Array=last.get(start,[])
				if prev and prev[2]==x-start and prev[1]+prev[3]==y:prev[3]+=1
				else:
					last[start]=[start,y,x-start,1]
					rectangles.append(last[start])
			start=x+1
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
