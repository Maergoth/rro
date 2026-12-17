extends RefCounted
## Batch identical floor cells in small patches. Keep the original mesh so
## UVs, relief changes and the half-metre tile seams stay in world space.
const PATCH:=4

static func build(view,cells:Array) -> void:
	var floor_root:=Node3D.new()
	floor_root.name="FloorTiles"
	view.dressing.add_child(floor_root)
	var bounds:Array[AABB]=[]
	for lamp in view.overhead+view.weather.windows:bounds.append(lamp.transform*lamp.get_aabb())
	var limit:=int(ProjectSettings.get_setting("rendering/limits/opengl/max_lights_per_object",8))
	var surfaces:={}
	for cell in cells:
		var key:String=view.ids.get(cell.surfaceId,"B001")
		if not surfaces.has(key):surfaces[key]={}
		var chunks:Dictionary=surfaces[key]
		var pos:=Vector2i(cell.x,cell.y)
		var chunk:=pos/PATCH
		if not chunks.has(chunk):chunks[chunk]=[]
		chunks[chunk].append(Vector3(pos.x+.5,0.,pos.y+.5)*.5)
	for key in surfaces:
		var tile:Node3D=view.finishes.instantiate(view.library,key)
		for part:MeshInstance3D in tile.find_children("*","MeshInstance3D",true,false):
			var local:=part.transform
			var parent:=part.get_parent()
			while parent!=tile:
				local=parent.transform*local
				parent=parent.get_parent()
			for points in surfaces[key].values():
				_patch(floor_root,part.mesh,local,points,bounds,limit)
		tile.free()

static func _patch(parent:Node3D,mesh:Mesh,local:Transform3D,points:Array,lights:Array[AABB],limit:int) -> void:
	if points.size()==1:
		var single:=MeshInstance3D.new()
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
				_patch(parent,mesh,local,left,nearby,limit)
				_patch(parent,mesh,local,right,nearby,limit)
				return
	var tiles:=MultiMesh.new()
	tiles.transform_format=MultiMesh.TRANSFORM_3D
	tiles.mesh=mesh
	tiles.instance_count=points.size()
	for i in points.size():tiles.set_instance_transform(i,local.translated(points[i]))
	var batch:=MultiMeshInstance3D.new()
	batch.multimesh=tiles
	parent.add_child(batch)
