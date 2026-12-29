extends Node3D
## Wall plates share two baked rocker poses. A finish is one circuit across
## the current storey, including separated patches and tiles under rugs.
const Props=preload("res://scripts/service_props.gd")
const Finishes=preload("res://scripts/finish_catalog.gd")
const INWARD:={"north":Vector3.BACK,"east":Vector3.LEFT,"south":Vector3.FORWARD,"west":Vector3.RIGHT}
const HEIGHT:=1.23
static var _poses:={}
static var _material:ShaderMaterial
static var _diffuser:ArrayMesh
static var _unlit:ShaderMaterial
var circuits:={}
var controls:={}
var placements:Array[Dictionary]=[]
var _plates:Array[MeshInstance3D]=[]
var _off:={}

static func _pose(on:bool) -> Mesh:
	if _poses.has(on):return _poses[on]
	var art:=Props.new()
	art._start()
	# Bed the gasket in the 44 mm wall face. The switch pivots inside the
	# dark reveal with a small indicator at the end that is depressed.
	art._part("box",Vector3(0,0,.042),Vector3(.065,.095,.008),"354450")
	art._part("box",Vector3(0,0,.051),Vector3(.063,.093,.006),"c2c9c4")
	art._part("box",Vector3(0,0,.057),Vector3(.059,.089,.003),"fffaee")
	art._part("box",Vector3(0,0,.061),Vector3(.042,.057,.003),"778586")
	art._part("box",Vector3(0,0,.064),Vector3(.039,.054,.002),"233238")
	var tilt:=Vector3(-.17 if on else .17,0,0)
	art._part("box",Vector3(0,0,.069),Vector3(.035,.05,.011),"eff8f4" if on else "ced4ce",tilt)
	var led:=Vector3(0,0,.069)+Basis.from_euler(tilt)*Vector3(0,.033 if on else -.033,.012)
	art._part("box",led,Vector3(.016,.004,.002),"00c69200" if on else "ff924900",tilt)
	for y:float in [-.074,.074]:
		art._part("button",Vector3(0,y,.061),Vector3(.005,.0016,.005),"a2aca7",Vector3(PI*.5,0,0))
		art._part("box",Vector3(0,y,.063),Vector3(.004,.0009,.0006),"525e62",Vector3(0,0,y*6.))
	# The locator stays visible in a dark room. Vertex alpha marks just
	# the indicator so both poses can share one opaque surface and shader.
	var mesh:=art._finish("rocker")
	mesh.surface_set_material(0,_paint())
	_poses[on]=mesh
	return mesh

static func _paint() -> ShaderMaterial:
	if _material:return _material
	_material=ShaderMaterial.new()
	_material.shader=Shader.new()
	_material.shader.code="""
shader_type spatial;
uniform vec4 diffuser_glow : source_color = vec4(0.);
void fragment() {
	vec3 tint=COLOR.rgb;
	if (!OUTPUT_IS_SRGB) tint=mix(tint/12.92,pow((tint+.055)/1.055,vec3(2.4)),step(vec3(.04045),tint));
	ALBEDO=tint;
	bool lens=diffuser_glow.a>0.;
	bool housing=lens&&COLOR.a<.5;
	METALLIC=housing?.48:0.;
	ROUGHNESS=housing?.38:(lens?.84:.63);
	EMISSION=lens?diffuser_glow.rgb*COLOR.a*.74:tint*(1.-COLOR.a)*.78;
}
"""
	return _material

# The warm ceiling lens and its wall locator are both opaque emitters.
# Match the rocker's vertex format so an entire apartment stack uses
# one pipeline. The individual ceiling instance still owns the off state.
static func diffuser() -> ArrayMesh:
	if _diffuser:return _diffuser
	var lens:=CylinderMesh.new()
	lens.top_radius=.183
	lens.bottom_radius=.152
	lens.height=.038
	lens.rings=4
	var arrays:=lens.get_mesh_arrays()
	arrays[Mesh.ARRAY_TEX_UV]=null
	arrays[Mesh.ARRAY_TANGENT]=null
	var tints:=PackedColorArray()
	# The rolled brass lip and bronze housing are opaque. A separate cap
	# shares the same rim positions so only the frosted face emits light.
	var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		var p:=points[i]
		if normals[i].y<-.99:
			tints.append(Color(Color("c8c4be"),1. if p.length_squared()<.01 else .83))
		elif p.y<-.015:tints.append(Color("b38e5e00"))
		elif p.y<-.01:tints.append(Color("64504000"))
		else:tints.append(Color("41393700"))
	arrays[Mesh.ARRAY_COLOR]=tints
	_diffuser=ArrayMesh.new()
	_diffuser.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var glow:=_paint().duplicate() as ShaderMaterial
	glow.set_shader_parameter("diffuser_glow",Color("ffe5ba"))
	_diffuser.surface_set_material(0,glow)
	return _diffuser

static func unlit() -> ShaderMaterial:
	if not _unlit:
		_unlit=_paint().duplicate() as ShaderMaterial
		_unlit.set_shader_parameter("diffuser_glow",Color.BLACK)
	return _unlit

# Use exactly the same ceiling positions for the playable room and its
# street window. The latter needs only tile finishes and switched circuits.
static func ceiling_layout(size:Vector2i,steps:Rect2i,finish_by_tile:Dictionary,switched:Dictionary) -> Dictionary:
	# Keep a regular grid, centred on actual tiles so a fixture on a seam
	# has an unambiguous switch. Small switched finishes get a task light if
	# the main grid missed them, even if the finish appears in several rooms.
	var grid:=Vector2i((Vector2(size)*.5/3.65).ceil())
	var points:Array[Vector2i]=[]
	var missed:Dictionary=switched.duplicate()
	for x in grid.x:
		for y in grid.y:
			var tile:=Vector2i((x+.5)*size.x/grid.x,(y+.5)*size.y/grid.y)
			if steps.has_point(tile) or not finish_by_tile.has(tile):continue
			points.append(tile)
			missed.erase(finish_by_tile.get(tile))
	var regular:=points.size()
	if missed:
		var candidates:={}
		for tile:Vector2i in finish_by_tile:
			var finish:String=finish_by_tile[tile]
			if steps.has_point(tile) or not missed.has(finish):continue
			if not candidates.has(finish):candidates[finish]=[]
			candidates[finish].append(tile)
		for tiles:Array in candidates.values():
			var centre:=Vector2.ZERO
			for tile:Vector2i in tiles:centre+=Vector2(tile)
			centre/=tiles.size()
			var best:Vector2i=tiles.front()
			for tile:Vector2i in tiles:
				if centre.distance_squared_to(tile)<centre.distance_squared_to(best):best=tile
			points.append(best)
	return {"points":points,"regular":regular}

func clear() -> void:
	for plate in _plates:plate.free()
	_plates.clear()
	placements.clear()
	circuits.clear()
	controls.clear()
	_off.clear()

static func _edge(wall:Dictionary) -> Vector2i:
	var normal:Vector3=INWARD[wall.edge]
	return Vector2i(wall.x*2+1-normal.x,wall.y*2+1-normal.z)

func build(layout:Dictionary) -> void:
	clear()
	for tile in layout.cells:
		circuits[Vector2i(tile.x,tile.y)]=tile.surfaceId
	var doors:={}
	for edge in layout.get("walls",[]):
		if edge.openingType=="door":doors[_edge(edge)]=true
	# HomeDraft supplies defaults for old layouts and preserves an explicit
	# empty list. The room may omit the cells above a stair opening.
	for wall in layout.get("switches",[]):
		var tile:=Vector2i(wall.x,wall.y)
		if not circuits.has(tile):continue
		var normal:Vector3=INWARD[wall.edge]
		var plate:=MeshInstance3D.new()
		plate.mesh=_pose(true)
		# IsoRoom widens a door by 30 cm into the neighbouring panel.
		# Centre on the remaining plaster, or fit the 10 cm pier between doors.
		var at:=_edge(wall)
		var step:=Vector2i(2,0) if normal.x==0. else Vector2i(0,2)
		var left:=doors.has(at-step)
		var right:=doors.has(at+step)
		plate.position=Vector3(at.x*.25,HEIGHT,at.y*.25)+Vector3(step.x,0,step.y)*.075*(int(left)-int(right))
		plate.rotation.y=atan2(normal.x,normal.z)
		if left and right:plate.scale=Vector3(.64,.78,1.)
		add_child(plate)
		_plates.append(plate)
		placements.append(wall)
		controls[circuits[tile]]=true

func is_on(tile:Vector2i) -> bool:
	return not _off.has(circuits.get(tile))

func set_on(tile:Vector2i,on:bool) -> void:
	if not circuits.has(tile) or is_on(tile)==on:return
	var finish:String=circuits[tile]
	if on:_off.erase(finish)
	else:_off[finish]=true
	for i in placements.size():
		var wall:Dictionary=placements[i]
		if circuits[Vector2i(wall.x,wall.y)]==finish:_plates[i].mesh=_pose(on)

func set_all(on:bool) -> void:
	_off.clear()
	if not on:
		for finish in circuits.values():_off[finish]=true
	for plate in _plates:plate.mesh=_pose(on)

# The shell or nearest intervening object supplies the reach limit. Intersect
# the front of the rocker with a little extra room around the trim for aiming.
func hit(origin:Vector3,direction:Vector3,distance:float) -> Dictionary:
	var ray:=direction.normalized()
	var result:={}
	for i in _plates.size():
		var plate:=_plates[i]
		var normal:=plate.basis.z
		var dot:=normal.dot(ray)
		if dot>=-.001:continue
		var delta:=origin-plate.position
		var t:=(.08-normal.dot(delta))/dot
		if t<0. or t>distance:continue
		var at:=delta+t*ray
		if absf(at.y)>.14*plate.scale.y or absf(at.dot(plate.basis.x))>.11*plate.basis.x.length_squared():continue
		var wall:Dictionary=placements[i]
		var tile:=Vector2i(wall.x,wall.y)
		var finish:String=circuits[tile]
		distance=t
		result={"kind":"switch","tile":tile,"x":tile.x,"y":tile.y,"edge":wall.edge,
			"surfaceId":finish,"distance":t,"prompt":"Turn %s lights %s"%[
				Finishes.FLOORS.get(finish,"ceiling"),"off" if is_on(tile) else "on"]}
	return result
