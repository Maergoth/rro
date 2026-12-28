extends SceneTree
## Headless A/B for projected far trees. Simulate a two-triangle, view-facing
## card with an ideal continuous atlas. Reproject its source triangles at the
## nearest azimuth. Give it full-float depth, smooth normals, the exact
## silhouette and perfect sample placement, with no atlas size or filtering error.
## This isolates only the cost in image quality of selecting discrete views.
const Horizon=preload("res://scripts/district_horizon.gd")
const SCALE:=Vector3(.9,1.,.84)
const SIZE:=5.984
const FOV:=75.
const SAMPLES:=160
var vertices:PackedVector3Array
var normals:PackedVector3Array
var indices:PackedInt32Array
var sun:=Vector3(.5,.7,.4).normalized()

func _initialize() -> void:
	var profile:=Horizon.Trees.Arbor.new()
	var arrays:=profile.silhouette().surface_get_arrays(0)
	vertices=arrays[Mesh.ARRAY_VERTEX]
	normals=arrays[Mesh.ARRAY_NORMAL]
	indices=profile.distant
	for i in normals.size():normals[i]*=SCALE
	for height in [1080,2160]:
		for distance in [600.,900.]:
			compare(height,distance)
	quit()

func compare(height:int,distance:float) -> void:
	# Each run uses identical views and fractional sample offsets. Camera
	# and tree centres are level, so we also give the card perfect elevation.
	var rng:=RandomNumberGenerator.new()
	rng.seed=1776
	var pixels:=SIZE*height/(2.*distance*tan(deg_to_rad(FOV*.5)))
	var classes:=[16,64,256]
	var failures:=[0,0,0]
	var coverage:=[0,0,0]
	var overlap:=[0,0,0]
	var normals_changed:=[0,0,0]
	var depth_error:=[0.,0.,0.]
	for sample in SAMPLES:
		var yaw:=rng.randf_range(0.,TAU)
		var form:=-sample%4
		var offset:=Vector2(rng.randf(),rng.randf())
		var exact:=project(yaw,form,distance,pixels,offset)
		if exact.is_empty():
			printerr("Empty source silhouette")
			quit(1)
			return
		for i in classes.size():
			var step:float=TAU/classes[i]
			var card:=project(roundf(yaw/step)*step,form,distance,pixels,offset)
			var common:=0
			for p in exact:
				if not card.has(p):continue
				common+=1
				var error:Vector2=(exact[p]-card[p]).abs()
				depth_error[i]=maxf(depth_error[i],error.x)
				if error.y>1./255.:normals_changed[i]+=1
			var changed:=exact.size()+card.size()-2*common
			if changed:failures[i]+=1
			coverage[i]+=changed
			overlap[i]+=common
	for i in classes.size():
		print("%dp %dm %.2fpx, %d views: %d/%d changed silhouettes, %d different samples, %d/%d shade changes >1/255, peak depth %.2fm"%[
			height,distance,pixels,classes[i],failures[i],SAMPLES,coverage[i],normals_changed[i],overlap[i],depth_error[i]])

# Project the exact street shader's deformation and smooth normals. The
# raster keeps the frontmost triangle per pixel using perspective correction.
func project(yaw:float,form:int,distance:float,pixels:float,offset:Vector2) -> Dictionary:
	var front:=Vector3(sin(yaw),0.,cos(yaw))
	var right:=Vector3(front.z,0.,-front.x)
	var points:=PackedVector2Array()
	var reciprocal:=PackedFloat64Array()
	for vertex in vertices:
		var v:=vertex
		if form==-1:
			var taper:=1.-.67*smoothstep(.0,.5,v.y)
			v.x*=taper
			v.z*=taper
		elif form<=-2:
			v.x+=(-1. if form==-2 else 1.)*.167*smoothstep(-.27,.15,v.y)
		v*=SCALE
		var inv:=1./(distance-SIZE*v.dot(front))
		points.append(Vector2(v.dot(right),v.y)*pixels*distance*inv+offset)
		reciprocal.append(inv)
	var samples:={}
	for i in range(0,indices.size(),3):
		var a:=indices[i]
		var b:=indices[i+1]
		var c:=indices[i+2]
		var origin:=points[a]
		var left:=points[b]-origin
		var right_edge:=points[c]-origin
		var area:=left.cross(right_edge)
		if absf(area)<.0000001:continue
		var start:=origin.min(points[b]).min(points[c]).ceil()
		var end:=origin.max(points[b]).max(points[c]).floor()
		for y in range(int(start.y),int(end.y)+1):
			for x in range(int(start.x),int(end.x)+1):
				var point:=Vector2i(x,y)
				var delta:=Vector2(point)-origin
				var v:=delta.cross(right_edge)/area
				var w:=left.cross(delta)/area
				var u:=1.-v-w
				if minf(minf(v,w),u)<0.:continue
				u*=reciprocal[a]
				v*=reciprocal[b]
				w*=reciprocal[c]
				var depth:=1./(u+v+w)
				if samples.has(point) and samples[point].x<=depth:continue
				var n:=(normals[a]*u+normals[b]*v+normals[c]*w).normalized()
				var relative_y:=(vertices[a].y*u+vertices[b].y*v+vertices[c].y*w)*depth
				var shade:=(.68+.38*maxf(0.,n.dot(sun)))*(.8+.32*relative_y)
				samples[point]=Vector2(depth,shade)
	return samples
