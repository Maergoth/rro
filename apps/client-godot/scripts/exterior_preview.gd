extends "res://scripts/preview_surface.gd"
## The exterior studio owns a camera. The home catalog draws over the
## room's existing viewport and shares its camera, transform and controls.
const Art=preload("res://scripts/exterior_art.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const EMPTY:=Vector2i(-99,-99)
const GREEN:=Color("51fa99")
const RED:=Color("ff7864")
# Use the street's actual glass dimensions and interior illustrations for
# every paint preview. Saved residential plans supply their own glazing.
class StudioModel:
	extends Art
	var default_left:=false
	var attached:=false
	func setup(place:Dictionary) -> void:
		default_left=place.get("flipPlan",false)
		super.setup(place)

	func show_layout(exterior:Dictionary) -> void:
		if address.has("snapshot"):
			# Yard coordinates always start opposite the drive. Turn the
			# whole site to match the street, preserving the interior plan.
			var left:bool=exterior.get("garageSide","left" if default_left else "right")=="left"
			address.flipPlan=left
			if attached:
				address.exterior=exterior
				var span:=Vector2i(address.snapshot.width,address.snapshot.height)
				transform=Facade.plan_frame(address,span).affine_inverse()
			else:transform=Transform3D(Basis.from_scale(Vector3(-1,1,1)),Vector3(15.,0,0)) if left else Transform3D.IDENTITY
		super.show_layout(exterior)
		if panes.is_empty():return
		var windows:=preload("res://scripts/street_windows.gd").new()
		var place:=address.merged({"exterior":exterior},true)
		for i in panes.size():
			var pane:Transform3D=panes[i]
			windows.pane(place,pane*Vector3(0.,0.,.5),pane.basis.z.normalized(),pane.basis.x.length(),pane.basis.y.length(),i)
		windows.bake(self,surface)

var model:=StudioModel.new()
var lens:Camera3D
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
var overhead:=false
var pan:=Vector3.ZERO
var grid_sections:Array[Rect2i]=[]
var grid_lines:=PackedVector2Array()
var passage_marks:=PackedVector2Array()

func setup(place:Dictionary) -> void:
	var view:=SubViewport.new()
	view.own_world_3d=true
	view.transparent_bg=true
	mount(view)
	mouse_filter=MOUSE_FILTER_STOP
	lens=Camera3D.new()
	view.add_child(lens)
	view.add_child(model)
	home=place.kind=="home"
	model.setup(place)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_HEIGHT
	camera()
	make_atlas()

func attach(room,place:Dictionary) -> void:
	mouse_filter=MOUSE_FILTER_IGNORE
	home=true
	model.attached=true
	surface=room.viewport_3d
	lens=room.lens
	room.room.add_child(model)
	model.setup(place)

func camera() -> void:
	if model.attached:
		queue_redraw()
		return
	var focus:=Vector3(6.,2.,-.4).lerp(Vector3(6.,.65,2.15),clampf((zoom-1.)/.53,0.,1.))
	lens.size=(12.9+minf(.83,absf(yaw))*5.)/zoom
	var from:=Vector3(0,14.5+zoom*3.,22.).rotated(Vector3.UP,yaw)
	if model.address.has("snapshot"):
		var center:Vector2=Vector2(model.boundary.get_center())+model.yard_origin
		var extent:=Vector2(model.boundary.size)
		var projected_x:=absf(cos(yaw))*extent.x+absf(sin(yaw))*extent.y
		var projected_y:=absf(sin(yaw))*extent.x+absf(cos(yaw))*extent.y
		var levels:=maxi(model.address.snapshot.levels.size(),int(model.address.get("apartmentStories",1)))
		var height:=levels*Art.Facade.STOREY+1.8
		pan.x=clampf(pan.x,-extent.x*.55,extent.x*.55)
		pan.z=clampf(pan.z,-extent.y*.55,extent.y*.55)
		focus=model.transform*Vector3(center.x,0. if overhead else height*.5,center.y)+pan
		# Even an overhead camera has to clear a 20-storey roof.
		from=Vector3(0.,42.,.01 if overhead else 38.).rotated(Vector3.UP,yaw).normalized()*(56.+height)
		lens.size=maxf(projected_x*.71+1.,projected_y*(1. if overhead else .75)+(2. if overhead else height*.68+2.))/zoom
	lens.look_at_from_position(focus+from,focus)
	queue_redraw()

func on_ground(p:Vector2) -> Vector3:
	var pixel:=p*Vector2(surface.size)/size.max(Vector2.ONE)
	var origin:=lens.project_ray_origin(pixel)
	var ray:=lens.project_ray_normal(pixel)
	return origin-ray*(origin.y/ray.y)

# Match the room camera, including the ground point under the cursor.
func camera_input(event:InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var old:=on_ground(event.position)
		zoom=clampf(zoom/(.87 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.15),.55,4.2)
		camera()
		pan+=old-on_ground(event.position)
		camera()
		return true
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE:
		pan+=on_ground(event.position-event.relative)-on_ground(event.position)
		camera()
		return true
	return false

func spin(amount:float) -> void:
	yaw=wrapf(yaw+amount,-PI,PI) if home else clampf(yaw+amount,-.83,.83)
	camera()

func location(p:Vector2,objects:Array=[]) -> Vector2i:
	var pixel:=p*Vector2(surface.size)/size
	var inverse:=model.global_transform.affine_inverse()
	var origin:=inverse*lens.project_ray_origin(pixel)
	var dir:=inverse.basis*lens.project_ray_normal(pixel)
	# The finished yard batches all models for rendering. Reuse the bounds
	# from the thumbnail atlas so a click on a tree crown also picks it up.
	var closest:=INF
	var selected:=EMPTY
	for item in objects:
		if not model.visible_prop(item):continue
		var bounds:AABB=model.placed_prop(item)*prop_bounds[item.definitionId]
		var hit=bounds.intersects_ray(origin,dir)
		if hit!=null and origin.distance_squared_to(hit)<closest:
			closest=origin.distance_squared_to(hit)
			selected=model.local_cell(Vector2i(item.x,item.y))
	if selected!=EMPTY:return selected
	var point:=origin-dir*(origin.y-.025)/dir.y
	var coord:=Vector2(point.x,point.z)
	if model.address.has("snapshot"):coord-=model.yard_origin
	var tile:=Vector2i(coord.floor())
	return tile if model.can_pave(tile) else EMPTY

func pixel(x:float,y:float) -> Vector2:
	var p:=Vector2(x,y)
	if model.address.has("snapshot"):p+=model.yard_origin
	return lens.unproject_position(model.global_transform*Vector3(p.x,.025,p.y))*size/Vector2(surface.size)

func hold(item:Dictionary) -> void:
	if is_instance_valid(ghost):ghost.free()
	if item:
		prop_info=item
		ghost=model.prop(item.definitionId,0,item.colorId)
		model.get_parent().add_child(ghost)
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
			var coord:=model.saved_cell(tile)
			ghost.transform=model.transform*model.placed_prop(prop_info.merged({"x":coord.x,"y":coord.y},true))
			ghost.show()
	if marker!=tile or color!=tint or grid!=show_grid or brush_start!=start:
		brush_start=start
		marker=tile
		show_grid=grid
		tint=color
		queue_redraw()

# The outdoor editor stays on the same property until it closes. Cache
# its tile geometry across brush motion and camera changes. A driveway
# swap or landscape preset may change the visible sections.
func prepare_grid() -> void:
	if grid_sections==model.sections:return
	grid_sections=model.sections.duplicate()
	grid_lines.clear()
	passage_marks.clear()
	for section in grid_sections:
		for x in range(section.position.x,section.end.x):
			for y in range(section.position.y,section.end.y):
				var tile:=Vector2i(x,y)
				if not model.can_pave(tile):continue
				var p:=Vector2(tile)
				grid_lines.append(p)
				grid_lines.append(p+Vector2.RIGHT)
				grid_lines.append(p)
				grid_lines.append(p+Vector2.DOWN)
				if not model.can_pave(tile+Vector2i.RIGHT):
					grid_lines.append(p+Vector2.RIGHT)
					grid_lines.append(p+Vector2.ONE)
				if not model.can_pave(tile+Vector2i.DOWN):
					grid_lines.append(p+Vector2.DOWN)
					grid_lines.append(p+Vector2.ONE)
				if model.prop_issue(tile):
					passage_marks.append(p+Vector2.ONE*.18)
					passage_marks.append(p+Vector2.ONE*.82)

func _draw() -> void:
	if show_grid:
		prepare_grid()
		# Orthographic projection is affine across the entire lawn.
		var anchor:=pixel(0,0)
		var projection:=Transform2D(pixel(1,0)-anchor,pixel(0,1)-anchor,anchor)
		draw_multiline(projection*grid_lines,Color("efffff71"),1.,true)
		if reserved and not passage_marks.is_empty():draw_multiline(projection*passage_marks,Color("ffe0b185"),1.5,true)
	if marker==EMPTY:return
	var a:=marker.min(brush_start) if brush_start!=EMPTY else marker
	var b:=(marker.max(brush_start) if brush_start!=EMPTY else marker)+Vector2i.ONE
	for y in range(a.y,b.y):
		var start_x:=a.x
		for x in range(a.x,b.x+1):
			if x<b.x and model.can_pave(Vector2i(x,y)):continue
			if x>start_x:
				var points:=PackedVector2Array([pixel(start_x,y),pixel(x,y),pixel(x,y+1),pixel(start_x,y+1)])
				draw_colored_polygon(points,Color(tint,.26))
				points.append(points[0])
				draw_polyline(points,tint,1.6,true)
			start_x=x+1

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
