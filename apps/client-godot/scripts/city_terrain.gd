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
var focus:=EMPTY
var lighting:=CityLight.new()

func configure(project:Dictionary,trip:Dictionary,paint:ShaderMaterial) -> void:
	for tile in tiles.values():tile.queue_free()
	tiles.clear()
	pads.clear()
	axes.clear()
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
	ground.set_shader_parameter("ground",true)
	ground.set_shader_parameter("atlas_ground",true)
	ground.set_shader_parameter("atlas_belt",belt)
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
	var uv:=at.clamp(Vector2.ZERO,SIZE)/PITCH
	var cell:=Vector2i(uv).min(CELLS-Vector2i.ONE)
	var f:=uv-Vector2(cell)
	var i:=cell.x+STRIDE*cell.y
	var u:=smoothstep(0.,1.,f.x)
	var v:=smoothstep(0.,1.,f.y)
	var h:=lerpf(lerpf(elevation[i],elevation[i+1],u),lerpf(elevation[i+STRIDE],elevation[i+STRIDE+1],u),v)*.01
	var key:=tile_at(at)
	if pads.has(key):
		for pad:Dictionary in pads[key]:
			var box:Rect2=pad.box
			var distance:=at.distance_to(at.clamp(box.position,box.end))
			if distance<=0.:return pad.y
			if distance<pad.reach:h=lerpf(pad.y,h,smoothstep(0.,pad.reach,distance))
	return h

func vertex_height(p:Vector2) -> float:
	# Neighbours can have different interior cuts. Both trace precisely
	# the same border polyline through the base samples and any pad edges
	# touching the seam. Extra vertices on one side stay on that line.
	if fmod(p.x,10.)==0. and fmod(p.y,10.)==0.:return sample_at(p)
	var axis:=0 if fmod(p.y,PITCH)==0. else 1 if fmod(p.x,PITCH)==0. else -1
	if axis<0:return sample_at(p)
	var low:=floorf(p[axis]/10.)*10.
	var high:=low+10.
	for pad:Dictionary in pads.get(tile_at(p),[]):
		var box:Rect2=pad.box
		if p[1-axis]<box.position[1-axis] or p[1-axis]>box.end[1-axis]:continue
		for x:float in [box.position[axis],box.end[axis]]:
			if x==p[axis]:return sample_at(p)
			if x<p[axis]:low=maxf(low,x)
			else:high=minf(high,x)
	var from:=p
	var to:=p
	from[axis]=low
	to[axis]=high
	return lerpf(sample_at(from),sample_at(to),inverse_lerp(low,high,p[axis]))

# Match the actual mesh triangle, even near a steep shoulder or when a
# player queries the elevation before the streamed tile has been built.
func height_at(at:Vector2) -> float:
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
	if u+v<=1.:return (1.-u-v)*vertex_height(Vector2(xs[i],zs[j]))+u*y1+v*y2
	return (u+v-1.)*vertex_height(Vector2(xs[i+1],zs[j+1]))+(1.-v)*y1+(1.-u)*y2

func refresh(at:Vector2) -> void:
	lighting.update(at)
	var cell:=tile_at(at)
	if cell==focus:return
	focus=cell
	var window:=Rect2i(cell-Vector2i.ONE*RADIUS,Vector2i.ONE*(2*RADIUS+1))
	for key:Vector2i in tiles.keys():
		if not window.has_point(key):
			tiles[key].queue_free()
			tiles.erase(key)
	for z in range(window.position.y,window.end.y):
		for x in range(window.position.x,window.end.x):
			var key:=Vector2i(x,z)
			if not tiles.has(key):tiles[key]=build_tile(key)

func build_tile(key:Vector2i) -> MeshInstance3D:
	var lines:=cuts(key)
	var xs:PackedFloat32Array=lines[0]
	var zs:PackedFloat32Array=lines[1]
	var positions:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var indices:=PackedInt32Array()
	var stride:=xs.size()
	for z in zs:
		for x in xs:positions.append(Vector3(x,vertex_height(Vector2(x,z)),z))
	for j in zs.size():
		for i in stride:
			var k:=i+j*stride
			var p:=positions[k]
			var dx:=positions[k+1 if i+1<stride else k]-positions[k-1 if i else k]
			var dz:=positions[k+stride if j+1<zs.size() else k]-positions[k-stride if j else k]
			if not i or i+1==stride or not j or j+1==zs.size():
				dx=Vector3(2.,sample_at(Vector2(p.x+1.,p.z))-sample_at(Vector2(p.x-1.,p.z)),0.)
				dz=Vector3(0.,sample_at(Vector2(p.x,p.z+1.))-sample_at(Vector2(p.x,p.z-1.)),2.)
			normals.append(dz.cross(dx).normalized())
			if i+1<stride and j+1<zs.size():
				indices.append_array(PackedInt32Array([k,k+1,k+stride,k+1,k+stride+1,k+stride]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var tile:=MeshInstance3D.new()
	tile.mesh=mesh
	tile.material_override=ground
	tile.layers|=Radiance.LAYER
	tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tile)
	return tile
