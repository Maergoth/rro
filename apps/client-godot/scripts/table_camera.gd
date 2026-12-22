extends "res://scripts/grill_camera.gd"
## One live lens for the tray, tabletop and surrounding restaurant.
## The tray stays close to the lens so a full load is still easy to pick
## when several joined tables have to fit in the same shot.
var axes:=Basis.IDENTITY
var center:=Vector3.ZERO
var bounds:=Vector2.ZERO
var tray_depth:=0.
var tray_radius:=.239
var worker:=""

func focus(view,who:String,settings:Dictionary) -> void:
	_view=view
	worker=who
	var lens:Camera3D=view.lens
	_home={"transform":lens.global_transform,"projection":lens.projection,
		"aspect":lens.keep_aspect,"near":lens.near,"fov":lens.fov}
	_from=lens.global_transform
	_start_fov=lens.fov
	lens.projection=Camera3D.PROJECTION_PERSPECTIVE
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	var area:=AABB()
	var first:=true
	for s in settings.values():
		if first:
			area.position=s.plate.origin
			first=false
		for point in [s.plate.origin,s.drink.origin,s.face]:area=area.expand(point)
	center=area.get_center()
	center.y=settings.values()[0].plate.origin.y
	# Put long parties along the wide axis, keeping the approaching
	# server's left and right when there is room for either orientation.
	var x_axis:=area.size.x>=area.size.z
	if absf(area.size.x-area.size.z)<.42:x_axis=absf(_from.basis.x.x)>=absf(_from.basis.x.z)
	var right:=Vector3.RIGHT if x_axis else Vector3.BACK
	if right.dot(_from.basis.x)<0.:right=-right
	axes=Basis(right,Vector3.UP.cross(right),Vector3.UP)
	bounds=(Vector2(area.size.x,area.size.z) if x_axis else Vector2(area.size.z,area.size.x))+Vector2(.7,.76)
	active=true
	settled=false
	_elapsed=0.
	update(0.)

func update(delta:float) -> void:
	if not active:return
	if not is_instance_valid(_view) or not is_instance_valid(_view.lens) or not _view.lens.is_inside_tree():
		finish()
		return
	var lens:Camera3D=_view.lens
	var pixels:=Vector2(_view.viewport_3d.size).max(Vector2.ONE)
	var aspect:=pixels.x/pixels.y
	var span:=maxf(bounds.x/(.61*aspect),bounds.y/.72)
	var aperture:=2.*tan(deg_to_rad(FOV*.5))
	var distance:=span/aperture+.58
	# Reserve the left quarter for the load and leave the lower edge
	# clear for feedback. Fit at head height as well as at table level.
	var target:=Transform3D(axes,center+axes*Vector3(-.13*span*aspect,-.03*span,distance))
	tray_depth=tray_radius/(aperture*minf(.166,.117*aspect))
	_elapsed=minf(DURATION,_elapsed+delta)
	settled=_elapsed>=DURATION
	var t:=smoothstep(0.,DURATION,_elapsed)
	lens.global_transform=target if settled else _from.interpolate_with(target,t)
	lens.fov=lerpf(_start_fov,FOV,t)
	lens.near=lerpf(_home.near,maxf(.03,minf(distance-1.05,tray_depth-.48)),t)
	_hide(_view.interiors.high)
	for wall in _view.walls:_hide(wall[0])
	# A partial handoff can replace the first-person tray on a snapshot.
	# Leave the guests and their animations in the scene throughout.
	var me:Dictionary=_view.actors.get(worker,{})
	_hide(me.get("actor"))
	_hide(me.get("serving"))
	_light(lens)

func tray_pose() -> Transform3D:
	var pixel:=Vector2(_view.viewport_3d.size)*Vector2(.158,.52)
	var point:Vector3=_view.lens.project_position(pixel,tray_depth)
	return Transform3D(Basis(axes.x,Vector3.UP,-axes.y),point)
