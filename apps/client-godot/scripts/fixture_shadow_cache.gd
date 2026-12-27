extends RefCounted
## Cache the fixed casters under every lamp in room space. A moving diner
## can invalidate a native shadow map, but never these floor projections.
## The whole floor uses one draw. Each instance owns one R8 atlas tile.
const TILE:=96
const HALF:=TILE*.5
const FLOOR_Y:=.006
const Store=preload("res://scripts/fixture_shadow_store.gd")
const CELL:=4.

# CPU copies live only for the active floor. They never retain mesh or
# light nodes, which may disappear between two slices of a room rebuild.
class Bake:
	var size:Vector2
	var hole:Rect2
	var sources:Array=[]
	var boxes:Dictionary={}
	var hits:=PackedByteArray()
	var pixels:=PackedByteArray()
	var signature:=PackedByteArray()

var _last:Bake
var _next:Bake
var _scope:=""
var _floor:=-1
var _reader:Store
var _changed:Array[AABB]=[]
var _cells:Dictionary={}
var _seen:=PackedInt32Array()
var _seeded:=false
var rebuilt:=0
var restored:=false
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

func _reset() -> void:
	if is_instance_valid(layer):layer.free()
	layer=null
	_reset_build()

func _reset_build() -> void:
	_next=null
	_changed.clear()
	_cells.clear()
	_seen.clear()
	lamps.clear()
	entries.clear()
	moving.clear()
	blockers.clear()
	atlas=null
	layout=-1
	seating=-1
	weather=-1

func clear() -> void:
	_reset()
	_last=null

func _bind(scope:String,level:int) -> void:
	if _scope==scope and _floor==level:return
	clear()
	_reader=null
	_scope=scope
	_floor=level
	if _scope and preload("res://scripts/video_settings.gd").values.get("shadows",2)==3:
		_reader=Store.new()
		_reader.request(_scope,_floor)

# The private path is opt-in. A visitor, roommate, tour or unsigned
# preview can reuse masks while looking around, never across rooms.
func bind_home(owner:String,viewer:String,site:String,level:int) -> void:
	var mine:=not site.is_empty() and not owner.is_empty() and owner==viewer
	var scope:="home/"+owner+"/"+site if mine else ""
	if mine:Store.allow_home(scope)
	_bind(scope,level)

func stage(view,venue:Dictionary) -> void:
	if view.residential:_bind(_scope,view.current_level)
	else:
		var id:=str(venue.get("id",""))
		_bind("restaurant/"+id if view.playable and id else "",0)
	_reset()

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
	_reset_build()
	rebuilt=0
	restored=false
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
	if not tiles or not blockers:
		if is_instance_valid(layer):layer.free()
		layer=null
		_last=null
		return
	var committed:=seating==-1 or seating==hash([])
	if view.residential:
		var draft=view.draft
		committed=not view.moving and draft.level<draft.old_floors.size() and is_same(draft.plan,draft.old_floors[draft.level])
	_prepare(to_room,committed)
	_left.resize(TILE)
	_right.resize(TILE)
	cursor=0

func _prepare(to_room:Transform3D,committed:bool) -> void:
	var side:=tiles*TILE
	_next=Bake.new()
	_next.size=floor_size
	_next.hole=excluded
	for lamp in lamps:
		var spot:=lamp is SpotLight3D
		_next.sources.append([to_room*lamp.global_transform,lamp.spot_range if spot else lamp.omni_range,lamp.spot_angle if spot else -1.])
	for box in blockers:_next.boxes[box]=true
	# Hash precisely the inputs to the floor projection. Changed meshes
	# contribute their new bounds. Brightness and daylight only reweight.
	if _scope and committed and side*side<=Store.MAX_PIXELS:
		_next.signature=Store.digest(var_to_bytes([_scope,_floor,TILE,floor_size,excluded,_next.sources,blockers]))
		if _reader and _reader.available() and _reader.signature==_next.signature and _reader.pixels.size()==side*side and _reader.hits.size()==lamps.size():
			_next.pixels=_reader.pixels
			_next.hits=_reader.hits
			restored=true
	_reader=null
	if not restored and _last and _last.size==floor_size and _last.hole==excluded and _last.sources.size()==lamps.size():
		# Union of the old and new coverage. Identical boxes project the
		# same white silhouette even when several items share that box.
		for box:AABB in _last.boxes:
			if not _next.boxes.has(box):_changed.append(box)
		for box:AABB in _next.boxes:
			if not _last.boxes.has(box):_changed.append(box)
		if _changed.size()<=48:
			_next.pixels=_last.pixels
			_next.hits=_last.hits.duplicate()
	_seeded=not _next.pixels.is_empty()
	if _seeded:atlas=Image.create_from_data(side,side,false,Image.FORMAT_R8,_next.pixels)
	else:
		_next.hits.resize(lamps.size())
		atlas=Image.create_empty(side,side,false,Image.FORMAT_R8)

static func _in_range(box:AABB,p:Vector3,limit:float) -> bool:
	var dx:=clampf(p.x,box.position.x,box.end.x)-p.x
	var dz:=clampf(p.z,box.position.z,box.end.z)-p.z
	return dx*dx+dz*dz<=limit

# Gather candidates by cell on dense floors. Long walls can span many
# cells. Stamps prevent duplicate projections without per-lamp dictionaries.
func _index() -> void:
	_seen.resize(blockers.size())
	for i in blockers.size():
		var box:=blockers[i]
		for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
			for z in range(floori(box.position.z/CELL),floori(box.end.z/CELL)+1):
				var key:=Vector2i(x,z)
				if not _cells.has(key):_cells[key]=[]
				_cells[key].append(i)

func _near(source:Vector3,reach:float,slot:int) -> Array[AABB]:
	if blockers.size()<128 or reach>24. or _seeded and _changed.size()<8:return blockers
	if not _cells:_index()
	var list:Array[AABB]=[]
	# A small broad-phase guard keeps boundary contacts even with float
	# rounding. The narrow phase still uses the exact squared distance.
	for x in range(floori((source.x-reach-.001)/CELL),floori((source.x+reach+.001)/CELL)+1):
		for z in range(floori((source.z-reach-.001)/CELL),floori((source.z+reach+.001)/CELL)+1):
			for i:int in _cells.get(Vector2i(x,z),[]):
				if _seen[i]==slot+1:continue
				_seen[i]=slot+1
				list.append(blockers[i])
	return list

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

func _tile(index:int) -> void:
	var shape:Array=_next.sources[index]
	var pose:Transform3D=shape[0]
	var source:=pose.origin
	var radius:float=shape[1]
	var angle:float=shape[2]
	var offset:=Vector2i(index%tiles,floori(index/float(tiles)))*TILE
	var reaches:=source.y>0. and source.y<radius
	var reach:=sqrt(radius*radius-source.y*source.y) if reaches else 0.
	if angle>=0. and pose.basis.z.normalized().y>.999:
		reach=minf(reach,source.y*tan(deg_to_rad(angle)))
	var keep:bool=restored or (_seeded and _last.sources[index]==shape)
	if keep and reaches:
		for box in _changed:
			if _in_range(box,source,reach*reach):
				keep=false
				break
	if not keep:
		rebuilt+=1
		if _seeded:atlas.fill_rect(Rect2i(offset,Vector2i.ONE*TILE),Color.BLACK)
		_next.hits[index]=int(reaches and _draw_tile(source,reach,radius,offset,index))
	if not _next.hits[index]:return
	# The incoming lights can be new scene nodes even for a byte-identical
	# mask. Recreate the exact draw metadata in source order, including gaps.
	var direction:Vector3=-pose.basis.z.normalized()*.5+Vector3.ONE*.5
	var cutoff:=cos(deg_to_rad(angle)) if angle>=0. else -1.
	entries[lamps[index]]={"index":entries.size(),"pose":Transform3D(Basis.from_scale(Vector3(radius,1.,radius)),Vector3(source.x,FLOOR_Y,source.z)),
		"angle":Color(direction.x,direction.y,direction.z,(cutoff+1.)*.5),
		"data":Color(offset.x/float(atlas.get_width()),offset.y/float(atlas.get_height()),-1.,source.y/radius)}

func _draw_tile(source:Vector3,reach:float,radius:float,offset:Vector2i,index:int) -> bool:
	var center:=Vector2(source.x,source.z)
	var scale:=HALF/radius
	var start:=Vector2.ONE*HALF-center*scale
	var clip:=Rect2i(Vector2i(start.ceil()),Vector2i((start+floor_size*scale).floor()-start.ceil()))
	clip=clip.intersection(Rect2i(2,2,TILE-4,TILE-4))
	if not clip.has_area():return false
	var hit:=false
	for box in _near(source,reach,index):
		var dx:=clampf(source.x,box.position.x,box.end.x)-source.x
		var dz:=clampf(source.z,box.position.z,box.end.z)-source.z
		if dx*dx+dz*dz>reach*reach:continue
		if _project(box,source,scale,offset,clip):hit=true
	if not hit:return false
	if excluded.has_area():
		var hole:=Rect2i(Vector2i((start+excluded.position*scale).floor()),Vector2i((excluded.size*scale).ceil())+Vector2i.ONE)
		hole=hole.intersection(clip)
		if hole.has_area():atlas.fill_rect(Rect2i(offset+hole.position,hole.size),Color.BLACK)
	return true

func _finish(view) -> void:
	revisions+=1
	blockers.clear()
	_cells.clear()
	_seen.clear()
	_changed.clear()
	var changed:=bool(rebuilt) or restored or not is_instance_valid(layer)
	if atlas.get_data_size()<=Store.MAX_PIXELS:
		if rebuilt:_next.pixels=atlas.get_data()
		if _next.signature and not restored and (not _last or _last.signature!=_next.signature):
			Store.new().request(_scope,_floor,_next.signature,_next.pixels,_next.hits)
		_last=_next
	else:_last=null
	_next=null
	if entries:
		if not is_instance_valid(layer):
			var material:=ShaderMaterial.new()
			material.shader=preload("res://scripts/fixture_shadow_cache.gdshader")
			layer=MultiMeshInstance3D.new()
			layer.name="FixedShadows"
			layer.material_override=material
			layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			layer.multimesh=MultiMesh.new()
			layer.multimesh.transform_format=MultiMesh.TRANSFORM_3D
			layer.multimesh.use_custom_data=true
			layer.multimesh.use_colors=true
			layer.multimesh.mesh=PlaneMesh.new()
			view.dressing.add_child(layer)
		if changed:
			atlas.generate_mipmaps()
			var mat:=layer.material_override as ShaderMaterial
			var image:=mat.get_shader_parameter("mask_atlas") as ImageTexture
			if image and image.get_size()==Vector2(atlas.get_size()):image.update(atlas)
			else:mat.set_shader_parameter("mask_atlas",ImageTexture.create_from_image(atlas))
			mat.set_shader_parameter("tile_scale",1./tiles)
		var batch:=layer.multimesh
		if batch.instance_count!=entries.size():batch.instance_count=entries.size()
		for entry in entries.values():
			batch.set_instance_transform(entry.index,entry.pose)
			batch.set_instance_color(entry.index,entry.angle)
	elif is_instance_valid(layer):
		layer.free()
		layer=null
	atlas=null
	refresh()

func ensure(view,until:=0) -> bool:
	if view.residential and _floor!=view.current_level:_bind(_scope,view.current_level)
	var revision:int=view.ray_layout if view.residential else view.map_hash
	if layout!=revision or seating!=view.diners.positions_key:_begin(view,revision)
	if atlas:
		while cursor<lamps.size():
			_tile(cursor)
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
	if atlas or not is_instance_valid(layer):return
	for lamp in entries:_strength(lamp)

func follow(active:Array) -> void:
	if atlas or not is_instance_valid(layer):return
	for lamp in moving.keys():
		if not lamp.shadow_enabled:
			_strength(lamp)
			moving.erase(lamp)
	for lamp in active:
		if not entries.has(lamp):continue
		moving[lamp]=true
		_strength(lamp)
