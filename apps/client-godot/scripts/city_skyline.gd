extends RefCounted
## Keep the same roofline to the haze line. A page has one draw call
## and no interiors, lights, collision, or per-building scene nodes.
const Tower=preload("res://scripts/city_tower.gd")
const Roof=preload("res://scripts/city_tower_roof.gd")
const PAGE:=320.
const STEP:=64.
const RANGE:=650.
const REACH:=RANGE+45.+STEP+10. # Shader cutoff, refresh interval and footprint.
const NEAR:=185.+42.+STEP+10. # Include the shell streamer's retirement margin.
var cells:={}
var live:={}
var pending:Array[Vector2i]=[]
var focus:=Vector2.INF
var synced_revision:=-1
var shell:=BoxMesh.new()
var material:=ShaderMaterial.new()
var sun:=Vector3.INF
var weather:=Vector3.INF

class Page:
	var batch:=MultiMeshInstance3D.new()
	var near:=true
	var ids:Array[String]=[]
	var poses:Array[Transform3D]=[]
	var roofs:Array[Transform3D]=[]
	var colors:Array[Color]=[]
	var order:=PackedInt32Array()
	var shown:=0
	var stride:=1

	func _init(lots:Array,shell:BoxMesh,material:ShaderMaterial) -> void:
		var bounds:=AABB()
		# A page belongs to one region. Keep one occupancy check per deed
		# and one draw per page, including the Japanese roof silhouettes.
		var japanese:bool=not lots.is_empty() and lots[0].get("region","").begins_with("jp-")
		for lot:Dictionary in lots:
			var lateral:bool=lot.get("lateral",false)
			var levels:=float(lot.stories)
			var height:=levels*Tower.H+Tower.Facade.FLOOR+.78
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
			if japanese:
				# Keep the storey count in the integer part. The six fraction
				# bits preserve the frontage, street axis and offset stair.
				var flags:int=(Tower.Street.design(lot.id)+1)*4+2*int(lateral)+int(lot.facing<0)
				var local_x:float=-lot.centerZ if lateral else lot.centerX
				if (fposmod(local_x,40.)<20.)==(lot.facing>0):flags|=32
				levels+=flags/64.
				var roof:=Roof.volume(Roof.design(lot.id),width*.5)
				var p:=roof.get_center()
				var extent:=roof.size
				# Match the physical stair frame, including lateral streets
				# whose local +X points down world -Z.
				var x:=p.x*float(lot.facing)
				var z:=(Tower.Facade.FRONT+p.z)*float(lot.facing)
				var anchor:=Vector3(lot.centerX,float(lot.padCm)*.01+height-.78+p.y,lot.centerZ)
				if lateral:
					anchor+=Vector3(z,0.,-x)
					extent=Vector3(extent.z,extent.y,extent.x)
				else:anchor+=Vector3(x,0.,z)
				roofs.append(Transform3D(Basis.from_scale(extent),anchor))
				bounds=bounds.merge(AABB(anchor-extent*.5,extent))
			colors.append(Color(tone,levels))
		if japanese:stride=2
		order=PackedInt32Array(range(ids.size()))
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.use_custom_data=true
		mesh.mesh=shell
		mesh.instance_count=ids.size()*stride
		batch.multimesh=mesh
		batch.custom_aabb=bounds.grow(.01)
		batch.material_override=material
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.gi_mode=GeometryInstance3D.GI_MODE_DISABLED

	func show_at(mesh:MultiMesh,source:int,target:int) -> void:
		var i:int=order[source]
		order[source]=order[target]
		order[target]=i
		var slot:int=target*stride
		mesh.set_instance_transform(slot,poses[i])
		mesh.set_instance_custom_data(slot,colors[i])
		if stride==2:
			mesh.set_instance_transform(slot+1,roofs[i])
			mesh.set_instance_custom_data(slot+1,Color(colors[i],.5))

	func sync(active:Dictionary) -> void:
		if not near and shown==ids.size():return
		# The visible prefix is dense. Fill holes from its tail instead of
		# uploading every subsequent tower when one shell arrives. Walk
		# backwards so the replacement was already checked this frame.
		var mesh:MultiMesh=batch.multimesh
		var previous:int=shown
		for slot in range(previous-1,-1,-1):
			if not active.has(ids[order[slot]]):continue
			shown-=1
			if slot!=shown:show_at(mesh,shown,slot)
		# Restore only the addresses whose detailed shells retired.
		for slot in range(previous,ids.size()):
			if active.has(ids[order[slot]]):continue
			show_at(mesh,slot,shown)
			shown+=1
		if mesh.visible_instance_count!=shown*stride:
			mesh.visible_instance_count=shown*stride
			batch.visible=shown>0

func index(lot:Dictionary) -> void:
	var key:=Vector2i((Vector2(lot.centerX,lot.centerZ)/PAGE).floor())
	if not cells.has(key):cells[key]=[]
	cells[key].append(lot)

func gap(key:Vector2i) -> float:
	var origin:=Vector2(key)*PAGE
	return focus.distance_squared_to(focus.clamp(origin,origin+Vector2.ONE*PAGE))

func stream(city,at:Vector2,incremental:bool,shell_revision:=-1) -> void:
	if cells.is_empty():return
	if not material.shader:material.shader=preload("res://scripts/district_horizon.gdshader")
	var lighting=city.ground.lighting
	if weather!=lighting.last_weather or sun!=lighting.last_sun:
		sun=lighting.last_sun
		weather=lighting.last_weather
		lighting.light.set_weather(material,true)
		material.set_shader_parameter("visibility_km",minf(RANGE*.001,lerpf(1.03,.53,weather.z)))
	var moved:=focus.distance_squared_to(at)
	# Light, weather and queued pages still advance on a stationary
	# frame. A raw survey without a revision always checks occupancy.
	if moved<STEP*STEP and pending.is_empty() and shell_revision>=0 and synced_revision==shell_revision:return
	synced_revision=shell_revision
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
		# On a tow or reconnect, nearby physical shells are already
		# available. Never upload the entire distant ring in one frame.
		if incremental:break
	for page:Page in live.values():page.sync(city.active)
