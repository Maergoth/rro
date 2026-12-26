extends RefCounted
## Cache the fixed casters under every lamp in room space. A moving diner
## can invalidate a native shadow map, but never these floor projections.
## The whole floor uses one draw. Each instance owns one R8 atlas tile.
const TILE:=96
const HALF:=TILE*.5
const FLOOR_Y:=.006
var opacity:=1.
var layer:MultiMeshInstance3D
var lamps:Array[Light3D]=[]
var entries:Dictionary={}
var moving:Dictionary={}
var blockers:Array[AABB]=[]
var atlas:Image
var tiles:=0
var cursor:=0
var layout:=-1
var seating:=-1
var weather:=-1
var revisions:=0
var writes:=0
var excluded:=Rect2()
var floor_size:=Vector2.ZERO
var _left:=PackedFloat32Array()
var _right:=PackedFloat32Array()

func clear() -> void:
	if is_instance_valid(layer):layer.free()
	layer=null
	lamps.clear()
	entries.clear()
	moving.clear()
	blockers.clear()
	atlas=null
	layout=-1
	seating=-1
	weather=-1

func _box(mesh:MeshInstance3D,to_room:Transform3D) -> void:
	if not mesh.mesh or not mesh.visible or mesh.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:return
	var bounds: AABB=(to_room*mesh.global_transform)*mesh.mesh.get_aabb()
	if bounds.end.y>.07 and bounds.size.length_squared()>.048:blockers.append(bounds)

func _piece(model:Node3D,to_room:Transform3D) -> void:
	if not model.visible or model.has_meta("hanger"):return
	if model is MeshInstance3D:_box(model,to_room)
	var temporary:=model.get_node_or_null("InUse")
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if temporary and (part==temporary or temporary.is_ancestor_of(part)):continue
		_box(part,to_room)

func _begin(view,revision:int) -> void:
	clear()
	layout=revision
	seating=view.diners.positions_key
	weather=view.weather._stamp
	lamps.append_array(view.overhead)
	lamps.append_array(view.weather.windows)
	var to_room:Transform3D=view.room.global_transform.affine_inverse()
	floor_size=view.map_size
	opacity=1. if view.residential else .82
	excluded=Rect2()
	if view.residential:
		for obj in view.draft.plan.objects:
			var model:Node3D=view.furnishings.get_node_or_null(str(obj.id))
			if not model:continue
			_piece(model,to_room)
			var bulb:=model.get_node_or_null("InUse/Bulb") as OmniLight3D
			if bulb:lamps.append(bulb)
		if view.current_level>0:excluded=Rect2(Vector2(view.draft.steps.position)*.5,Vector2(view.draft.steps.size)*.5)
		if is_instance_valid(view.spiral):_box(view.spiral,to_room)
	else:
		for model in view.placed.values():_piece(model,to_room)
		for key in ["WalkIn","Restroom"]:
			var facility:Node3D=view.dressing.get_node_or_null(key)
			if not facility:continue
			for part:MeshInstance3D in facility.find_children("*","MeshInstance3D",true,false):
				if part.mesh is BoxMesh and part.get_parent().name!="Panel":_box(part,to_room)
	# Openings and transparent partitions are absent from these spans.
	for span:Vector4 in view.street_sight.dividers:
		blockers.append(AABB(Vector3(span.x,0.,span.y),Vector3(span.z-span.x,view.WALL_HEIGHT,span.w-span.y)).grow(.034))
	tiles=ceili(sqrt(float(lamps.size())))
	if not tiles or not blockers:return
	atlas=Image.create_empty(tiles*TILE,tiles*TILE,false,Image.FORMAT_R8)
	_left.resize(TILE)
	_right.resize(TILE)
	cursor=0

# Rasterize a perspective projection of the mesh bounds. The convex outline
# has two edges per scanline. Overlapping parts write the same white mask,
# so a tabletop and its chairs cannot multiply the shadow from one lamp.
func _project(box:AABB,p:Vector3,scale:float,offset:Vector2i,clip:Rect2i) -> bool:
	if box.position.y>=p.y or box.has_point(p):return false
	var corners:=PackedVector2Array()
	var center:=Vector2(p.x,p.z)
	var foot:=Vector2(box.position.x,box.position.z)-center
	var far:=Vector2(box.end.x,box.end.z)-center
	for height:float in [maxf(0.,box.position.y),box.end.y]:
		var ratio:=scale*p.y/maxf(.025,p.y-height)
		corners.append(Vector2.ONE*HALF+foot*ratio)
		corners.append(Vector2.ONE*HALF+far*ratio)
		corners.append(Vector2.ONE*HALF+Vector2(foot.x,far.y)*ratio)
		corners.append(Vector2.ONE*HALF+Vector2(far.x,foot.y)*ratio)
	var hull:=Geometry2D.convex_hull(corners)
	_left.fill(TILE)
	_right.fill(0.)
	var start:=clip.end.y
	var end:=clip.position.y
	for i in hull.size()-1:
		var a:=hull[i]
		var b:=hull[i+1]
		if a.y>b.y:
			a=hull[i+1]
			b=hull[i]
		var first:=maxi(clip.position.y,ceili(a.y-.5))
		var last:=mini(clip.end.y,ceili(b.y-.5))
		if first>=last:continue
		start=mini(start,first)
		end=maxi(end,last)
		var step:=(b.x-a.x)/(b.y-a.y)
		var x:=a.x+step*(first+.5-a.y)
		for y in range(first,last):
			_left[y]=minf(x,_left[y])
			_right[y]=maxf(x,_right[y])
			x+=step
	var hit:=false
	for y in range(start,end):
		var a:=maxi(clip.position.x,floori(_left[y]))
		var b:=mini(clip.end.x,ceili(_right[y]))
		if a>=b:continue
		atlas.fill_rect(Rect2i(offset.x+a,offset.y+y,b-a,1),Color.WHITE)
		hit=true
	return hit

func _tile(light:Light3D,to_room:Transform3D,index:int) -> void:
	var pose:=to_room*light.global_transform
	var source:=pose.origin
	var radius:float=light.spot_range if light is SpotLight3D else light.omni_range
	if source.y<=0. or source.y>=radius:return
	var center:=Vector2(source.x,source.z)
	var reach:=sqrt(radius*radius-source.y*source.y)
	if light is SpotLight3D and pose.basis.z.normalized().y>.999:
		reach=minf(reach,source.y*tan(deg_to_rad(light.spot_angle)))
	var scale:=HALF/radius
	var start:=Vector2.ONE*HALF-center*scale
	var clip:=Rect2i(Vector2i(start.ceil()),Vector2i((start+floor_size*scale).floor()-start.ceil()))
	clip=clip.intersection(Rect2i(2,2,TILE-4,TILE-4))
	if not clip.has_area():return
	var offset:=Vector2i(index%tiles,floori(index/float(tiles)))*TILE
	var hit:=false
	for box in blockers:
		var dx:=clampf(source.x,box.position.x,box.end.x)-source.x
		var dz:=clampf(source.z,box.position.z,box.end.z)-source.z
		if dx*dx+dz*dz>reach*reach:continue
		if _project(box,source,scale,offset,clip):hit=true
	if not hit:return
	if excluded.has_area():
		var hole:=Rect2i(Vector2i((start+excluded.position*scale).floor()),Vector2i((excluded.size*scale).ceil())+Vector2i.ONE)
		hole=hole.intersection(clip)
		if hole.has_area():atlas.fill_rect(Rect2i(offset+hole.position,hole.size),Color.BLACK)
	var direction:Vector3=-pose.basis.z.normalized()*.5+Vector3.ONE*.5
	var cutoff:=cos(deg_to_rad(light.spot_angle)) if light is SpotLight3D else -1.
	entries[light]={"index":entries.size(),"pose":Transform3D(Basis.from_scale(Vector3(radius,1.,radius)),Vector3(source.x,FLOOR_Y,source.z)),
		"angle":Color(direction.x,direction.y,direction.z,(cutoff+1.)*.5),
		"data":Color(offset.x/float(atlas.get_width()),offset.y/float(atlas.get_height()),-1.,source.y/radius)}

func _finish(view) -> void:
	revisions+=1
	blockers.clear()
	if entries:
		atlas.generate_mipmaps()
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://scripts/fixture_shadow_cache.gdshader")
		mat.set_shader_parameter("mask_atlas",ImageTexture.create_from_image(atlas))
		mat.set_shader_parameter("tile_scale",1./tiles)
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_custom_data=true
		batch.use_colors=true
		batch.mesh=PlaneMesh.new()
		batch.instance_count=entries.size()
		for entry in entries.values():
			batch.set_instance_transform(entry.index,entry.pose)
			batch.set_instance_color(entry.index,entry.angle)
		layer=MultiMeshInstance3D.new()
		layer.name="FixedShadows"
		layer.multimesh=batch
		layer.material_override=mat
		layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.dressing.add_child(layer)
		refresh()
	atlas=null

func ensure(view,until:=0) -> bool:
	var revision:int=view.ray_layout if view.residential else view.map_hash
	if layout!=revision or seating!=view.diners.positions_key:_begin(view,revision)
	if atlas:
		var to_room:Transform3D=view.room.global_transform.affine_inverse()
		while cursor<lamps.size():
			_tile(lamps[cursor],to_room,cursor)
			cursor+=1
			if until and Time.get_ticks_usec()>=until:return false
		_finish(view)
	if weather!=view.weather._stamp:
		weather=view.weather._stamp
		refresh()
	return true

func _strength(light:Light3D) -> void:
	var entry:Dictionary=entries.get(light,{})
	if not entry:return
	var data:Color=entry.data
	var gain:=minf(.36,light.light_energy*.14) if light.visible else 0.
	# A near-field map replaces its own bake throughout the blend, including
	# the two outgoing maps. Other fixed lights keep their own contribution.
	if light.shadow_enabled:gain*=1.-clampf(light.shadow_opacity/opacity,0.,1.)
	if is_equal_approx(data.b,gain):return
	data.b=gain
	entry.data=data
	layer.multimesh.set_instance_custom_data(entry.index,data)
	writes+=1

func refresh() -> void:
	if not is_instance_valid(layer):return
	for lamp in entries:_strength(lamp)

func follow(active:Array) -> void:
	if not is_instance_valid(layer):return
	for lamp in moving.keys():
		if not lamp.shadow_enabled:
			_strength(lamp)
			moving.erase(lamp)
	for lamp in active:
		if not entries.has(lamp):continue
		moving[lamp]=true
		_strength(lamp)
