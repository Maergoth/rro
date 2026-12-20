extends "res://scripts/preview_surface.gd"
## A single camera and a single static thumbnail atlas share the same
## exterior kit as the street. No interior or character scene is created.
const Art=preload("res://scripts/exterior_art.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const BOUNDS:=Rect2i(0,0,12,5)
const EMPTY:=Vector2i(-10,-10)
const GREEN:=Color("51fa99")
const RED:=Color("ff7864")
# Use the street's actual glass dimensions and interior illustrations for
# every paint preview. Saved residential plans supply their own glazing.
class StudioModel:
	extends Art
	var default_left:=false
	func setup(place:Dictionary) -> void:
		default_left=place.get("flipPlan",false)
		super.setup(place)

	func show_layout(exterior:Dictionary) -> void:
		if address.has("snapshot"):
			# Yard coordinates always start opposite the drive. Turn the
			# whole site to match the street, preserving the interior plan.
			var left:bool=exterior.get("garageSide","left" if default_left else "right")=="left"
			address.flipPlan=left
			transform=Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3(yard_x(12.),0,0)) if left else Transform3D.IDENTITY
		super.show_layout(exterior)
		if panes.is_empty():return
		var windows:=preload("res://scripts/street_windows.gd").new()
		var place:=address.merged({"exterior":exterior},true)
		for i in panes.size():
			var pane:Transform3D=panes[i]
			windows.pane(place,pane*Vector3(0.,0.,.5),pane.basis.z.normalized(),pane.basis.x.length(),pane.basis.y.length(),i)
		windows.bake(self,surface)

var model:=StudioModel.new()
var lens:=Camera3D.new()
var icons:={}
var prop_bounds:={}
var brush_start:=EMPTY
var prop_info:={}
var yaw:=-.28
var zoom:=1.
var ghost:Node3D
var marker:=EMPTY
var tint:=GREEN
var show_grid:=false
var reserved:=false
var home:=false

func setup(place:Dictionary) -> void:
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.transparent_bg=true
	mount(view)
	mouse_filter=MOUSE_FILTER_STOP
	view.add_child(lens)
	view.add_child(model)
	home=place.kind=="home"
	model.setup(place)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	camera()
	make_atlas()

func camera() -> void:
	var focus:=Vector3(6.,2.,-.4).lerp(Vector3(6.,.65,2.15),clampf((zoom-1.)/.53,0.,1.))
	lens.size=(12.9+minf(.83,absf(yaw))*5.)/zoom
	if model.address.has("snapshot"):
		var plot:Rect2=model.get_meta("footprint")
		var wide:=clampf((1.53-zoom)/.53,0.,1.)
		focus.x=model.yard_x(12.)*.5
		focus.z=lerpf(focus.z,plot.get_center().y+2.5,wide)
		lens.size+=2.8*wide
	var from:=Vector3(0,14.5+zoom*3.,22.).rotated(Vector3.UP,yaw)
	lens.look_at_from_position(focus+from,focus)
	queue_redraw()

func spin(amount:float) -> void:
	yaw=wrapf(yaw+amount,-PI,PI) if home and not show_grid else clampf(yaw+amount,-.83,.83)
	camera()

func location(p:Vector2,objects:Array=[]) -> Vector2i:
	var pixel:=p*Vector2(surface.size)/size
	var inverse:=model.transform.affine_inverse()
	var origin:=inverse*lens.project_ray_origin(pixel)
	var dir:=inverse.basis*lens.project_ray_normal(pixel)
	# The finished yard batches all models for rendering. Reuse the bounds
	# from the thumbnail atlas so a click on a tree crown also picks it up.
	var closest:=INF
	var selected:=EMPTY
	for item in objects:
		var bounds:AABB=model.placed_prop(item)*prop_bounds[item.definitionId]
		var hit=bounds.intersects_ray(origin,dir)
		if hit!=null and origin.distance_squared_to(hit)<closest:
			closest=origin.distance_squared_to(hit)
			selected=Vector2i(item.x,item.y)
	if selected!=EMPTY:return selected
	var point:=origin-dir*origin.y/dir.y
	if model.address.has("snapshot") and point.x>=0.:
		for col in 13:
			if col==12 or point.x<model.yard_x(col+1):
				point.x=col
				break
	var tile:=Vector2i(floori(point.x),floori(point.z))
	return tile if BOUNDS.has_point(tile) else EMPTY

func pixel(x:float,y:float) -> Vector2:
	return lens.unproject_position(model.transform*Vector3(model.yard_x(x),.036,y))*size/Vector2(surface.size)

func hold(item:Dictionary) -> void:
	if is_instance_valid(ghost):ghost.free()
	if item:
		prop_info=item
		ghost=model.prop(item.definitionId,0,item.colorId)
		surface.add_child(ghost)
		ghost.hide()

func point(tile:Vector2i,valid:bool,grid:bool,start:=EMPTY) -> void:
	var color:=GREEN if valid else RED
	if ghost and is_instance_valid(ghost):
		if tile==EMPTY:ghost.hide()
		else:
			if not ghost.visible or color!=tint:
				var paint:=StandardMaterial3D.new()
				paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
				paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				paint.albedo_color=Color(color,.54)
				if ghost is GeometryInstance3D:ghost.material_overlay=paint
				for part in ghost.find_children("*","GeometryInstance3D",true,false):part.material_overlay=paint
			ghost.transform=model.transform*model.placed_prop(prop_info.merged({"x":tile.x,"y":tile.y},true))
			ghost.show()
	if marker!=tile or color!=tint or grid!=show_grid or brush_start!=start:
		brush_start=start
		marker=tile
		show_grid=grid
		if show_grid and absf(yaw)>.83:spin(0.)
		tint=color
		queue_redraw()

func _draw() -> void:
	if show_grid:
		var stroke:=Color("efffff71")
		for x in 13:draw_line(pixel(x,0),pixel(x,5),stroke,1.,true)
		for y in 6:draw_line(pixel(0,y),pixel(12,y),stroke,1.,true)
		if reserved:
			for x in ([5,6,9,10,11] if home else [5,6]):
				for y in 5:draw_line(pixel(x+.18,y+.18),pixel(x+.82,y+.82),Color("ffe0b185"),1.5,true)
	if marker==EMPTY:return
	var a:=marker.min(brush_start) if brush_start!=EMPTY else marker
	var b:=(marker.max(brush_start) if brush_start!=EMPTY else marker)+Vector2i.ONE
	var points:=PackedVector2Array([pixel(a.x,a.y),pixel(b.x,a.y),pixel(b.x,b.y),pixel(a.x,b.y)])
	draw_colored_polygon(points,Color(tint,.26))
	points.append(points[0])
	draw_polyline(points,tint,2.6,true)

func make_atlas() -> void:
	var atlas:=SubViewport.new()
	atlas.own_world_3d=true
	atlas.transparent_bg=true
	atlas.render_target_update_mode=SubViewport.UPDATE_ONCE
	atlas.gui_disable_input=true
	atlas.msaa_3d=Viewport.MSAA_2X
	const COLS:=6
	const SIZE:=140
	var rows:=ceili(Art.PROPS.size()/float(COLS))
	atlas.size=Vector2i(COLS,rows)*SIZE
	add_child(atlas)
	var cam:=Camera3D.new()
	atlas.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=rows
	cam.position=Vector3(COLS*.5,-rows*.5,9)
	var i:=0
	for id in Art.PROPS:
		var tile:=Vector2(i%COLS,floori(i/float(COLS)))
		var pivot:=Node3D.new()
		atlas.add_child(pivot)
		var item:Node3D=model.prop(id,0,"chestnut")
		pivot.add_child(item)
		pivot.rotation=Vector3(.35,-.4,0)
		prop_bounds[id]=item.get_meta("bounds")
		var bounds:AABB=pivot.transform*prop_bounds[id]
		var k:=.91/maxf(.1,maxf(bounds.size.x,bounds.size.y))
		pivot.scale=Vector3.ONE*k
		pivot.position=Vector3(tile.x+.5,-tile.y-.5,0)-bounds.get_center()*k
		var icon:=AtlasTexture.new()
		icon.atlas=atlas.get_texture()
		icon.region=Rect2(tile*SIZE,Vector2.ONE*SIZE)
		icons[id]=icon
		i+=1
