extends RefCounted
## Batch identical floor cells in small patches. Keep the original mesh so
## UVs, relief changes and the half-metre tile seams stay in world space.
## Forward+ selects lights per fragment, so only cover splits a patch of like tiles.
const PATCH:=4

# A staged room owns this cursor. Only the final scene owns nodes across
# slices. A cancellation can discard this object without leaking templates.
var root:Node3D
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
				_patch(root,parts[piece][0],parts[piece][1],surfaces[keys[current]][chunk],chunk.z!=0)
				patch+=1
				if until and Time.get_ticks_usec()>=until:return false
			patch=0
			piece+=1
		piece=0
		patches=[]
		current+=1
	return true

static func _patch(parent:Node3D,mesh:Mesh,local:Transform3D,points:Array,sunlit:=false) -> void:
	if points.size()==1:
		var single:=MeshInstance3D.new()
		if sunlit:single.layers|=preload("res://scripts/street_radiance.gd").LAYER
		single.mesh=mesh
		single.transform=local.translated(points[0])
		parent.add_child(single)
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
