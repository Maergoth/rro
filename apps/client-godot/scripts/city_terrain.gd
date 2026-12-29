extends Node3D
## The 160 m subdivision streams terrain meshes and samples relief only.
## Streets, shores, thresholds and deed edges use their own survey coordinates.
const Survey=preload("res://scripts/city_survey.gd")
const Radiance=preload("res://scripts/street_radiance.gd")
const Weather=preload("res://scripts/room_weather.gd")
const CityLight=preload("res://scripts/city_lighting.gd")
const Pier=preload("res://scripts/city_pier.gd")
var piers:Array=[]
const CELLS:=Vector2i(75,56)
const STRIDE:=76
const PITCH:=160.
const SIZE:=Vector2(12000.,8960.)
const RADIUS:=3
const STREET_WIDTH:=10. # From centre line to back of sidewalk.
const EMPTY:=Vector2i(99999,99999)
var ground:ShaderMaterial
var tiles:={}
var elevation:PackedInt32Array
var network:Dictionary
var survey:Survey
var belt:=640.
var start:Vector2
var turn:Vector2
var beach:Vector2
var pads:={}
var axes:={}
# Four wheels sample twelve mesh vertices per car per tick. Keep the
# exact heights of recent vertices, never quantized wheel positions.
const VERTEX_LIMIT:=4096
var vertex_cache:={}
var vertex_order:=PackedVector2Array()
var oldest_vertex:=0
var terrain_revision:=0
var focus:=EMPTY
var waiting:Array[Vector2i]=[]
var jobs:Dictionary={}
const Retirement=preload("res://scripts/worker_retirement.gd")

func _exit_tree() -> void:
	cancel_jobs()

func cancel_jobs() -> void:
	lighting.cancel_jobs()
	for job:Patch in jobs.values():Retirement.submit(job,job.task)
	jobs.clear()
var lighting:=CityLight.new()

func configure(project:Dictionary,trip:Dictionary,paint:ShaderMaterial) -> void:
	cancel_jobs()
	for tile in tiles.values():tile.queue_free()
	tiles.clear()
	waiting.clear()
	pads.clear()
	axes.clear()
	clear_vertices()
	focus=EMPTY
	network=project.network
	survey=Survey.new()
	survey.setup(network,project.belt,project.get("pads",[]))
	elevation=PackedInt32Array(project.terrain.junctionCm)
	belt=float(project.belt.waterBeyondM)
	var route:Array=trip.route
	start=Vector2(route[-3][0],route[-3][1])
	turn=Vector2(route[-2][0],route[-2][1])
	beach=Vector2(route[-1][0],route[-1][1])
	piers=project.get("piers",[])
	for pier:Dictionary in piers:Pier.install(self,pier)
	ground=paint.duplicate() as ShaderMaterial
	preload("res://scripts/outdoor_surfaces.gd").bind(ground)
	ground.set_shader_parameter("ground",true)
	ground.set_shader_parameter("atlas_ground",true)
	ground.set_shader_parameter("atlas_belt",belt)
	ground.set_shader_parameter("guide_tiles",str(project.get("region","")).begins_with("jp-"))
	for lot:Dictionary in project.get("pads",[]):add_pad(lot_rect(lot),lot.padCm*.01)
	for lot:Dictionary in project.ordinary:add_pad(lot_rect(lot),lot.padCm*.01)
	for lot:Dictionary in project.lots:
		var bounds:=lot_rect(lot)
		var gate:=Vector2(lot.entrance[0],lot.entrance[1])
		add_pad(bounds,lot.padCm*.01,55.)
		var drive:=Rect2(bounds.get_center(),Vector2.ZERO).expand(gate)
		drive.position.x-=8.
		drive.size.x+=16.
		add_pad(drive,lot.padCm*.01,12.)
	for lot:Dictionary in project.belt.lots:add_pad(lot_rect(lot),lot.padCm*.01,55.)
	survey.frontage(project,pads,PITCH)
	survey.bind_surface(ground)

func install_sun(paint:ShaderMaterial,daylight:Weather,sun:DirectionalLight3D) -> void:
	lighting.install(paint,ground,daylight,sun)
	if not sun.get_parent():add_child(sun)
	add_to_group("room_lights")

func refresh_lighting() -> void:
	# The graphics panel pauses district streaming. Preview the new shadows
	# and bounce on the current sky without advancing weather or simulation.
	if is_instance_valid(lighting.light.key):lighting.sync_sun()

func register_block(block:Node3D) -> void:
	lighting.register(block)

static func lot_rect(lot:Dictionary) -> Rect2:
	return Rect2(lot.x,lot.z,lot.width,lot.depth)

static func tile_at(at:Vector2) -> Vector2i:
	return Vector2i((at/PITCH).floor())

# Level a restaurant, parking lot or other footprint. Insert its boundaries
# into both adjacent tiles' tessellation, including non-grid-aligned gates.
func add_pad(bounds:Rect2,level_m:float,shoulder_m:=8.) -> void:
	var shape:=bounds.grow(shoulder_m)
	var first:=tile_at(shape.position)
	var last:=tile_at(shape.end)
	var pad:={"box":bounds,"y":level_m,"reach":shoulder_m}
	if pads.get(first,[]).has(pad):return
	if vertex_cache:clear_vertices()
	else:terrain_revision+=1
	if jobs:
		cancel_jobs()
		focus=EMPTY
	for z in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var key:=Vector2i(x,z)
			if not pads.has(key):pads[key]=[]
			pads[key].append(pad)
			axes.erase(key)
			if tiles.has(key):
				tiles[key].queue_free()
				tiles.erase(key)
				focus=EMPTY

func cuts(key:Vector2i) -> Array:
	if not axes.has(key):
		# Only this tile needs its intersecting deed edges. Extending every
		# address cut along the full region would multiply unrelated streets.
		var lines:=[]
		for axis in 2:
			var lo:=key[axis]*PITCH
			var values:={}
			for i in 17:values[lo+10.*i]=true
			for pad:Dictionary in pads.get(key,[]):
				var rect:Rect2=pad.box
				for x:float in [rect.position[axis],rect.end[axis]]:
					if x>lo and x<lo+PITCH:values[x]=true
			var line:=PackedFloat32Array(values.keys())
			line.sort()
			lines.append(line)
		axes[key]=lines
	return axes[key]

func nearest_road(at:Vector2) -> Dictionary:
	return survey.nearest_road(at)

func road_distance(at:Vector2) -> float:
	return nearest_road(at).distance

func water_at(at:Vector2) -> bool:
	return survey.water_at(at)

func sample_at(at:Vector2) -> float:
	return Patch.sample_at(at,pads,elevation)

func clear_vertices() -> void:
	terrain_revision+=1
	vertex_cache.clear()
	vertex_order.clear()
	oldest_vertex=0

func vertex_height(p:Vector2) -> float:
	# Only the main-thread height_at sampler uses this ring. Patch workers
	# continue to read their own immutable snapshot, including seam rules.
	var cached:Variant=vertex_cache.get(p)
	if cached!=null:return cached
	var h:=Patch.vertex_height(p,pads,elevation)
	if vertex_order.size()<VERTEX_LIMIT:
		vertex_order.append(p)
	else:
		vertex_cache.erase(vertex_order[oldest_vertex])
		vertex_order[oldest_vertex]=p
		oldest_vertex=(oldest_vertex+1)%VERTEX_LIMIT
	vertex_cache[p]=h
	return h

# Match the actual mesh triangle, even near a steep shoulder or when a
# player queries the elevation before the streamed tile has been built.
class Contact:
	var revision:=-1
	var lo:Vector2
	var hi:Vector2
	var h00:float
	var h10:float
	var h01:float
	var h11:float

	# Keep the four exact corner heights under a rolling tyre. At a
	# seam let the normal tile lookup decide which cut owns the point.
	func sample(ground,at:Vector2) -> float:
		if at.x<=lo.x or at.x>=hi.x or at.y<=lo.y or at.y>=hi.y or revision!=ground.terrain_revision:
			return ground.height_at(at,self)
		var u:=inverse_lerp(lo.x,hi.x,at.x)
		var v:=inverse_lerp(lo.y,hi.y,at.y)
		if u+v<=1.:return (1.-u-v)*h00+u*h10+v*h01
		return (u+v-1.)*h11+(1.-v)*h10+(1.-u)*h01

func height_at(at:Vector2,contact:Contact=null) -> float:
	var key:=tile_at(at)
	var lines:=cuts(key)
	var xs:PackedFloat32Array=lines[0]
	var zs:PackedFloat32Array=lines[1]
	var i:=maxi(0,xs.bsearch(at.x)-1)
	var j:=maxi(0,zs.bsearch(at.y)-1)
	var u:=inverse_lerp(xs[i],xs[i+1],at.x)
	var v:=inverse_lerp(zs[j],zs[j+1],at.y)
	var y1:=vertex_height(Vector2(xs[i+1],zs[j]))
	var y2:=vertex_height(Vector2(xs[i],zs[j+1]))
	if contact:
		contact.revision=terrain_revision
		contact.lo=Vector2(xs[i],zs[j])
		contact.hi=Vector2(xs[i+1],zs[j+1])
		contact.h00=vertex_height(contact.lo)
		contact.h10=y1
		contact.h01=y2
		contact.h11=vertex_height(contact.hi)
	if u+v<=1.:
		var y0:=contact.h00 if contact else vertex_height(Vector2(xs[i],zs[j]))
		return (1.-u-v)*y0+u*y1+v*y2
	var y3:=contact.h11 if contact else vertex_height(Vector2(xs[i+1],zs[j+1]))
	return (u+v-1.)*y3+(1.-v)*y1+(1.-u)*y2

func paved_around(at:Vector2) -> bool:
	var cell:=tile_at(at)
	for z in range(cell.y-1,cell.y+2):
		for x in range(cell.x-1,cell.x+2):
			if not tiles.has(Vector2i(x,z)):return false
	return true

func refresh(at:Vector2,rolling:=false) -> void:
	lighting.update(at,rolling)
	var cell:=tile_at(at)
	if cell!=focus:
		# Only the outer edge moves on a normal crossing. Leave physics on
		# the exact same height sampler and add the distant meshes over time.
		focus=cell
		waiting.clear()
		var window:=Rect2i(cell-Vector2i.ONE*RADIUS,Vector2i.ONE*(2*RADIUS+1))
		for key:Vector2i in tiles.keys():
			if not window.has_point(key):
				tiles[key].queue_free()
				tiles.erase(key)
		for z in range(window.position.y,window.end.y):
			for x in range(window.position.x,window.end.x):
				var key:=Vector2i(x,z)
				if not tiles.has(key):waiting.append(key)
		waiting.sort_custom(func(a:Vector2i,b:Vector2i):return a.distance_squared_to(cell)>b.distance_squared_to(cell))
		for key:Vector2i in jobs.keys():
			if window.has_point(key):
				waiting.erase(key)
			else:
				Retirement.submit(jobs[key],jobs[key].task)
				jobs.erase(key)
	if not rolling:
		# Cold spawns and direct survey tools need a complete first frame.
		for key:Vector2i in jobs.keys():
			WorkerThreadPool.wait_for_task_completion(jobs[key].task)
			tiles[key]=install(jobs[key].arrays)
		jobs.clear()
		while waiting:
			var key:Vector2i=waiting.pop_back()
			tiles[key]=build_tile(key)
		return
	for key:Vector2i in jobs.keys():
		var job:Patch=jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task):continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		jobs.erase(key)
		tiles[key]=install(job.arrays)
		break
	while waiting and jobs.size()<2:
		var key:Vector2i=waiting.pop_back()
		var job:=Patch.new()
		jobs[key]=job
		# Copy the small pad index that can affect this patch and its normal
		# samples. The worker never reads a live node or a mutable dictionary.
		var local:={}
		for z in range(key.y-1,key.y+2):
			for x in range(key.x-1,key.x+2):
				var idx:=Vector2i(x,z)
				if pads.has(idx):local[idx]=pads[idx].duplicate()
		job.task=WorkerThreadPool.add_task(job.generate.bind(cuts(key),local,elevation),false,"Street relief")

func build_tile(key:Vector2i) -> MeshInstance3D:
	var job:=Patch.new()
	job.generate(cuts(key),pads,elevation)
	return install(job.arrays)

class Patch:
	var task: int
	var arrays: Array

	static func sample_at(at:Vector2,pads:Dictionary,elevation:PackedInt32Array) -> float:
		var uv:=at.clamp(Vector2.ZERO,SIZE)/PITCH
		var cell:=Vector2i(uv).min(CELLS-Vector2i.ONE)
		var f:=uv-Vector2(cell)
		var i:=cell.x+STRIDE*cell.y
		var u:=smoothstep(0.,1.,f.x)
		var v:=smoothstep(0.,1.,f.y)
		var h:=lerpf(lerpf(elevation[i],elevation[i+1],u),lerpf(elevation[i+STRIDE],elevation[i+STRIDE+1],u),v)*.01
		var key:=Vector2i((at/PITCH).floor())
		if pads.has(key):
			# Accumulate smoothstep weights relative to the terrain. A single
			# shoulder keeps its original profile. Where shoulders overlap,
			# each tends to its own deed height regardless of insertion order.
			var total:=1.
			for pad:Dictionary in pads[key]:
				var box:Rect2=pad.box
				var distance:=at.distance_to(at.clamp(box.position,box.end))
				if distance<=0.:return pad.y
				if distance<pad.reach:
					var t:=smoothstep(0.,pad.reach,distance)
					var weight:=(1.-t)/maxf(t,1.e-12)
					h+=pad.y*weight
					total+=weight
			return h/total
		return h

	static func vertex_height(p:Vector2,pads:Dictionary,elevation:PackedInt32Array) -> float:
		# Neighbours can have different interior cuts. Both trace precisely
		# the same border polyline through the base samples and any pad edges
		# touching the seam. Extra vertices on one side stay on that line.
		if fmod(p.x,10.)==0. and fmod(p.y,10.)==0.:return sample_at(p,pads,elevation)
		var axis:=0 if fmod(p.y,PITCH)==0. else 1 if fmod(p.x,PITCH)==0. else -1
		if axis<0:return sample_at(p,pads,elevation)
		var low:=floorf(p[axis]/10.)*10.
		var high:=low+10.
		for pad:Dictionary in pads.get(Vector2i((p/PITCH).floor()),[]):
			var box:Rect2=pad.box
			if p[1-axis]<box.position[1-axis] or p[1-axis]>box.end[1-axis]:continue
			for x:float in [box.position[axis],box.end[axis]]:
				if x==p[axis]:return sample_at(p,pads,elevation)
				if x<p[axis]:low=maxf(low,x)
				else:high=minf(high,x)
		var from:=p
		var to:=p
		from[axis]=low
		to[axis]=high
		return lerpf(sample_at(from,pads,elevation),sample_at(to,pads,elevation),inverse_lerp(low,high,p[axis]))

	func generate(lines:Array,pads:Dictionary,elevation:PackedInt32Array) -> void:
		var xs:PackedFloat32Array=lines[0]
		var zs:PackedFloat32Array=lines[1]
		var positions:=PackedVector3Array()
		var normals:=PackedVector3Array()
		var indices:=PackedInt32Array()
		var stride:=xs.size()
		for z in zs:
			for x in xs:positions.append(Vector3(x,vertex_height(Vector2(x,z),pads,elevation),z))
		for j in zs.size():
			for i in stride:
				var k:=i+j*stride
				var p:=positions[k]
				var dx:Vector3
				var dz:Vector3
				if not i or i+1==stride or not j or j+1==zs.size():
					dx=Vector3(2.,sample_at(Vector2(p.x+1.,p.z),pads,elevation)-sample_at(Vector2(p.x-1.,p.z),pads,elevation),0.)
					dz=Vector3(0.,sample_at(Vector2(p.x,p.z+1.),pads,elevation)-sample_at(Vector2(p.x,p.z-1.),pads,elevation),2.)
				else:
					# Cuts from other lots can leave slabs just centimetres wide.
					# Bisect the two slopes, so widths don't bias the lighting.
					dx=(positions[k+1]-p).normalized()+(p-positions[k-1]).normalized()
					dz=(positions[k+stride]-p).normalized()+(p-positions[k-stride]).normalized()
				normals.append(dz.cross(dx).normalized())
				if i+1<stride and j+1<zs.size():
					indices.append_array(PackedInt32Array([k,k+1,k+stride,k+1,k+stride+1,k+stride]))
		arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=positions
		arrays[Mesh.ARRAY_NORMAL]=normals
		arrays[Mesh.ARRAY_INDEX]=indices

func install(arrays:Array) -> MeshInstance3D:
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var tile:=MeshInstance3D.new()
	tile.mesh=mesh
	tile.material_override=ground
	tile.layers|=Radiance.LAYER
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tile)
	return tile
