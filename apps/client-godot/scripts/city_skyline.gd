extends RefCounted
## Keep the same roofline to the haze line. A page has one draw call
## and no interiors, lights, collision, or per-building scene nodes.
const Tower=preload("res://scripts/city_tower.gd")
const PAGE:=320.
const STEP:=64.
const RANGE:=650.
const REACH:=RANGE+45.+STEP+10. # Shader cutoff, refresh interval and footprint.
const NEAR:=185.+42.+STEP+10. # Include the shell streamer's retirement margin.
var cells:={}
var live:={}
var pending:Array[Vector2i]=[]
var focus:=Vector2.INF
var shell:=BoxMesh.new()
var material:=ShaderMaterial.new()
var sun:=Vector3.INF
var weather:=Vector3.INF

class Page:
	var batch:=MultiMeshInstance3D.new()
	var near:=true
	var ids:Array[String]=[]
	var poses:Array[Transform3D]=[]
	var colors:Array[Color]=[]
	var order:=PackedInt32Array()

	func _init(lots:Array,shell:BoxMesh,material:ShaderMaterial) -> void:
		var bounds:=AABB()
		for lot:Dictionary in lots:
			var lateral:bool=lot.get("lateral",false)
			var levels:=float(lot.stories)
			var height:=levels*Tower.H+.78
			var width:=float(lot.depth if lateral else lot.width)-.32
			var rear:=-minf(float(lot.width if lateral else lot.depth)-6.22,10.)
			var depth:=Tower.FACE-rear
			var span:=Vector3(depth,height,width) if lateral else Vector3(width,height,depth)
			var center:=Vector3(lot.centerX,float(lot.padCm)*.01+height*.5,lot.centerZ)
			var offset:=float(lot.facing)*(Tower.Facade.FRONT+(Tower.FACE+rear)*.5)
			if lateral:center.x+=offset
			else:center.z+=offset
			var box:=AABB(center-span*.5,span)
			bounds=box if ids.is_empty() else bounds.merge(box)
			var scheme:Array=Tower.KEY[posmod(hash(lot.id),Tower.KEY.size())]
			var tone:=Color(scheme[0]).lerp(Color(scheme[1]),.35)
			ids.append(lot.id)
			poses.append(Transform3D(Basis.from_scale(span),center))
			colors.append(Color(tone,levels))
		order.resize(ids.size())
		order.fill(-1)
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.use_custom_data=true
		mesh.mesh=shell
		mesh.instance_count=ids.size()
		batch.multimesh=mesh
		batch.custom_aabb=bounds.grow(.01)
		batch.material_override=material
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.gi_mode=GeometryInstance3D.GI_MODE_DISABLED

	func sync(active:Dictionary) -> void:
		# Staged shells do not cover their distant counterpart until the
		# exact frame they become visible. Reuse GPU slots on retirement.
		var mesh:MultiMesh=batch.multimesh
		if not near and mesh.visible_instance_count==ids.size():return
		var n:=0
		for i in ids.size():
			if active.has(ids[i]):continue
			if order[n]!=i:
				mesh.set_instance_transform(n,poses[i])
				mesh.set_instance_custom_data(n,colors[i])
				order[n]=i
			n+=1
		if mesh.visible_instance_count!=n:
			mesh.visible_instance_count=n
			batch.visible=n>0

func index(lot:Dictionary) -> void:
	var key:=Vector2i((Vector2(lot.centerX,lot.centerZ)/PAGE).floor())
	if not cells.has(key):cells[key]=[]
	cells[key].append(lot)

func gap(key:Vector2i) -> float:
	var origin:=Vector2(key)*PAGE
	return focus.distance_squared_to(focus.clamp(origin,origin+Vector2.ONE*PAGE))

func stream(city,at:Vector2,incremental:bool) -> void:
	if cells.is_empty():return
	if not material.shader:material.shader=preload("res://scripts/district_horizon.gdshader")
	var lighting=city.ground.lighting
	if weather!=lighting.last_weather or sun!=lighting.last_sun:
		sun=lighting.last_sun
		weather=lighting.last_weather
		lighting.light.set_weather(material,true)
		material.set_shader_parameter("visibility_km",minf(RANGE*.001,lerpf(1.03,.53,weather.z)))
	var moved:=focus.distance_squared_to(at)
	if moved>=STEP*STEP:
		focus=at
		pending.clear()
		for key:Vector2i in live.keys():
			var d:=gap(key)
			if d>REACH*REACH:
				live[key].batch.queue_free()
				live.erase(key)
			else:live[key].near=d<=NEAR*NEAR
		var lo:=Vector2i(((at-Vector2.ONE*REACH)/PAGE).floor())
		var hi:=Vector2i(((at+Vector2.ONE*REACH)/PAGE).floor())
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,z)
				if cells.has(key) and not live.has(key) and gap(key)<=REACH*REACH:pending.append(key)
		pending.sort_custom(func(a,b):return gap(a)>gap(b))
	while not pending.is_empty():
		var key:Vector2i=pending.pop_back()
		var page:=Page.new(cells[key],shell,material)
		page.near=gap(key)<=NEAR*NEAR
		city.add_child(page.batch)
		live[key]=page
		if incremental and moved<100.*100.:break
	for page:Page in live.values():page.sync(city.active)
