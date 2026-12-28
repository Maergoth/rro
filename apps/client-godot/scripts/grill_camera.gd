extends RefCounted
## Moves the live lens above an appliance. The grid and handles use the
## projected world anchors throughout the transition, including on resize.

const DURATION:=.36
const FOV:=49.
const OFFSCREEN:=Vector2(-10000.,-10000.)

var active:=false
var settled:=false
var _view
var _id:=""
var _frame:=Rect2()
var _home:={}
var _from:=Transform3D.IDENTITY
var _start_fov:=73.
var _elapsed:=0.
var _hidden:Array[Node3D]=[]

func begin(room,appliance_id:String,frame:Rect2) -> bool:
	if not is_instance_valid(room) or not is_instance_valid(room.iso) or not frame.has_area():return false
	var view=room.iso
	if not is_instance_valid(view.placed.get(appliance_id)) or not is_instance_valid(view.get("grill")):return false
	if not view.lens.is_inside_tree() or view.size.x<=0. or view.size.y<=0.:return false
	if active and _view!=view:finish()
	_frame=frame
	if active and _id==appliance_id:
		update(0.)
		return true
	var lens:Camera3D=view.lens
	if not active:
		_home={"transform":lens.global_transform,"projection":lens.projection,
			"aspect":lens.keep_aspect,"near":lens.near,"fov":lens.fov}
	_view=view
	_id=appliance_id
	_elapsed=0.
	_from=lens.global_transform
	_start_fov=lens.fov
	active=true
	settled=false
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	update(0.)
	return active

func _hide(node:Node3D) -> void:
	if not is_instance_valid(node) or not node.visible:return
	if not _hidden.has(node):_hidden.append(node)
	node.hide()

# Return the wall spans on this floor only. World-space points include the
# district transform, while the deck and actor heights are room-local.
static func clear_overhead(view,global_point:Vector3,hide:Callable) -> Array:
	hide.call(view.interiors.high)
	# A retained street has an exterior roof and a combined occluder.
	hide.call(view.get("wall_occluder"))
	hide.call(view.get("street_canopy"))
	var structure=view.get("commercial")
	if structure:
		if structure is Dictionary or not structure.upper:
			hide.call(structure.high)
		else:
			var point:Vector3=view.room.to_local(global_point)
			var index:=maxi(0,floori(point.y/structure.RISE))
			var spans:Array=structure.expose_floor(index,hide)
			for group:Dictionary in [view.actors,view.coworkers.crew,view.diners.guests]:
				for key in group:
					var body:Node3D=group[key].actor
					if is_instance_valid(body) and body.position.y>=(index+1)*structure.RISE-.01:
						hide.call(body)
			if index:return spans
	return view.walls

func _clear_counter(model:Node3D) -> void:
	var walls:=clear_overhead(_view,model.global_position,_hide)
	# Only transverse panels on the operator's side can obscure this oblique
	# view. Test the plane, not its pivot, since a whole row can be batched.
	var facing:=model.global_basis.z.normalized()
	for span in walls:
		var wall:Node3D=span[0]
		if absf(wall.global_basis.z.normalized().dot(facing))<.9:continue
		var at:float=(wall.global_position-model.global_position).dot(facing)
		if at>0. and at<3.:_hide(wall)

func _clear_sightline(center:Vector3) -> void:
	# The ceiling, walls, and staff are regenerated as room snapshots arrive.
	# Only restore things which were visible before this camera hid them.
	var walls:=clear_overhead(_view,center,_hide)
	for span in walls:_hide(span[0])
	_clear_nearby(center)

func _clear_nearby(center:Vector3) -> void:
	for group:Dictionary in [_view.actors,_view.coworkers.crew,_view.diners.guests]:
		for key in group:
			var body:Node3D=group[key].actor
			if is_instance_valid(body) and body.global_position.distance_squared_to(center)<5.:
				_hide(body)

func _light(lens:Camera3D) -> void:
	if is_instance_valid(_view.renderer) and is_instance_valid(_view.sunlight):
		_view.renderer.strokes.set_shader_parameter("key_direction",lens.basis.inverse()*_view.sunlight.basis.z)

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):
		finish()
		return
	var model:Node3D=_view.placed[_id]
	var lens:Camera3D=_view.lens
	var center:Vector3=_view.grill.center(model,0)
	var cells:Array=_view.library.index[model.get_meta("model_key")].footprint
	var footprint:=Vector2(cells[0],cells[1])*.5
	var pixels:=Vector2(_view.viewport_3d.size).max(Vector2.ONE)
	var aspect:=pixels.x/pixels.y
	var screen:Vector2=_view.size.max(Vector2.ONE)
	# The viewport may be supersampled or stretched to a UI rectangle.
	# Fit the full counter and a border in both axes of the usable frame.
	var span:=1.10*maxf(footprint.x*screen.x/(_frame.size.x*aspect),footprint.y*screen.y/_frame.size.y)
	var distance:=span/(2.*tan(deg_to_rad(FOV*.5)))
	var offset:Vector2=(_frame.get_center()-_view.position-screen*.5)/screen*span
	var right:=model.global_basis.x.slide(Vector3.UP).normalized()
	var axes:=Basis(right,Vector3.UP.cross(right),Vector3.UP)
	var target:=Transform3D(axes,center+axes*Vector3(-offset.x*aspect,offset.y,distance))
	_elapsed=minf(DURATION,_elapsed+maxf(delta,0.))
	settled=_elapsed>=DURATION
	var t:=smoothstep(0.,DURATION,_elapsed)
	_clear_sightline(center)
	lens.fov=lerpf(_start_fov,FOV,t)
	lens.global_transform=target if settled else _from.interpolate_with(target,t)
	# Trim overhead fixtures only once we're looking down, leaving room
	# above the cooking surface for food, handles, and the flipping arc.
	lens.near=lerpf(.035,maxf(.035,distance-.5),smoothstep(.85,1.,t))
	_light(lens)

func point(burner:int) -> Vector2:
	if not active or not is_instance_valid(_view) or not is_instance_valid(_view.placed.get(_id)):return OFFSCREEN
	var anchor:Vector3=_view.grill.center(_view.placed[_id],burner)
	if _view.lens.is_position_behind(anchor):return OFFSCREEN
	return _view.position+_view.project_to_floor(anchor)

func finish() -> void:
	if not active:return
	active=false
	settled=false
	for node in _hidden:
		if is_instance_valid(node):node.show()
	_hidden.clear()
	if is_instance_valid(_view) and is_instance_valid(_view.lens) and _view.lens.is_inside_tree():
		var lens:Camera3D=_view.lens
		lens.projection=_home.projection
		lens.keep_aspect=_home.aspect
		lens.fov=_home.fov
		lens.near=_home.near
		lens.global_transform=_home.transform
		_light(lens)
	_view=null
	_id=""
	_home.clear()
