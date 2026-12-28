extends RefCounted
## Batch identical floor cells in small patches. Keep the original mesh so
## UVs, relief changes and the half-metre tile seams stay in world space.
const PATCH:=4

# Clustered Forward+ selects lights per fragment. The compatibility and
# mobile paths need the conservative split even for otherwise identical cells.
static func light_bounds(view) -> Array[AABB]:
	var boxes:Array[AABB]=[]
	if DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="forward_plus":return boxes
	for lamp in view.overhead+view.weather.windows:boxes.append(lamp.transform*lamp.get_aabb())
	return boxes

# A staged room owns this cursor. Only the final scene owns nodes across
# slices. A cancellation can discard this object without leaking templates.
var root:Node3D
var bounds:Array[AABB]=[]
var limit:=0
var surfaces:={}
var cursor:=0
var keys:Array=[]
var current:=0
var parts:Array=[]
var patches:Array=[]
var piece:=0
var patch:=0
var cover:Dictionary={}
var district:=false

static func build(view,cells:Array) -> void:
	var build_state:=new()
	build_state.advance(view,cells,0)

static func pieces(view,key:String) -> Array:
	var tile:Node3D=view.finishes.instantiate(view.library,key)
	var result:=[]
	for part:MeshInstance3D in tile.find_children("*","MeshInstance3D",true,false):
		var local:=part.transform
		var parent:=part.get_parent()
		while parent!=tile:
			local=parent.transform*local
			parent=parent.get_parent()
		result.append([part.mesh,local])
	tile.free()
	return result

func advance(view,cells:Array,until:int,preview:Node3D=null) -> bool:
	if not root:
		root=Node3D.new()
		root.name="FloorTiles"
		(preview if preview else view.dressing).add_child(root)
		bounds=light_bounds(view)
		limit=int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object",8))
	while cursor<cells.size():
		var cell:Dictionary=cells[cursor]
		var key:String=view.ids.get(cell.surfaceId,"B001")
		if not surfaces.has(key):
			surfaces[key]={}
			keys.append(key)
		var chunks:Dictionary=surfaces[key]
		var pos:=Vector2i(cell.x,cell.y)
		var at:=pos/PATCH
		var chunk:=Vector3i(at.x,at.y,int(district and not cover.has(pos)))
		if not chunks.has(chunk):chunks[chunk]=[]
		chunks[chunk].append(Vector3(pos.x+.5,0.,pos.y+.5)*.5)
		cursor+=1
		if until and cursor%32==0 and Time.get_ticks_usec()>=until:return false
	while current<keys.size():
		if not patches:
			var key:String=keys[current]
			parts=pieces(view,key)
			patches=surfaces[key].keys()
			if until and Time.get_ticks_usec()>=until:return false
		while piece<parts.size():
			while patch<patches.size():
				var chunk:Vector3i=patches[patch]
				_patch(root,parts[piece][0],parts[piece][1],surfaces[keys[current]][chunk],bounds,limit,chunk.z!=0)
				patch+=1
				if until and Time.get_ticks_usec()>=until:return false
			patch=0
			piece+=1
		piece=0
		patches=[]
		current+=1
	return true

static func _patch(parent:Node3D,mesh:Mesh,local:Transform3D,points:Array,lights:Array[AABB],limit:int,sunlit:=false) -> void:
	if points.size()==1:
		var single:=MeshInstance3D.new()
		if sunlit:single.layers|=preload("res://scripts/street_radiance.gd").LAYER
		single.mesh=mesh
		single.transform=local.translated(points[0])
		parent.add_child(single)
		return
	# Compatibility selects positional lights per object. Split a crowded
	# patch until the whole patch fits or the original cell stands alone.
	if lights.size()>limit:
		var box:=local*mesh.get_aabb()
		var area:=AABB(box.position+points[0],box.size)
		for point:Vector3 in points:area=area.merge(AABB(box.position+point,box.size))
		var nearby:Array[AABB]=[]
		for light in lights:
			if light.intersects(area):nearby.append(light)
		if nearby.size()>limit:
			var axis:=Vector3.AXIS_X if area.size.x>area.size.z else Vector3.AXIS_Z
			var middle:=area.get_center()[axis]
			var left:=[]
			var right:=[]
			for point:Vector3 in points:
				if point[axis]<middle:left.append(point)
				else:right.append(point)
			if left and right:
				_patch(parent,mesh,local,left,nearby,limit,sunlit)
				_patch(parent,mesh,local,right,nearby,limit,sunlit)
				return
	var tiles:=MultiMesh.new()
	tiles.transform_format=MultiMesh.TRANSFORM_3D
	tiles.mesh=mesh
	tiles.instance_count=points.size()
	for i in points.size():tiles.set_instance_transform(i,local.translated(points[i]))
	var batch:=MultiMeshInstance3D.new()
	if sunlit:batch.layers|=preload("res://scripts/street_radiance.gd").LAYER
	batch.multimesh=tiles
	parent.add_child(batch)
