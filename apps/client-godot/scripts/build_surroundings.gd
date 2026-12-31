extends RefCounted
## The plan and the street share a projection but keep separate depth
## buffers. Only the walkthrough should let a neighbour occlude the draft.
const Venue=preload("res://scripts/city_venue.gd")
var scene
var street_view:SubViewport
var update_mode:int
var previous:World3D
var street_camera:Camera3D
var overview:Camera3D
var backdrop:TextureRect
var last_update:=0
var hidden:Array[Node3D]=[]
var anchor:Transform3D
var local_player:Vector3
var road:Vector3
var label:String
var rise:float
var box:=StyleBoxFlat.new()

func suppress(node) -> void:
	if is_instance_valid(node) and node is Node3D and node.visible:
		node.hide()
		hidden.append(node)

func attach(city,editor,frame:Transform3D,street:Vector2,title:String,storey:float) -> void:
	scene=editor
	scene.plan_in_street=true
	box.bg_color=Color("102939ed")
	box.set_corner_radius_all(15)
	anchor=frame
	rise=storey
	local_player=frame.affine_inverse()*Vector3(city.player.x,frame.origin.y,city.player.y)
	road=frame.affine_inverse()*Vector3(street.x,frame.origin.y,street.y)
	label=title
	street_view=city.view
	update_mode=street_view.render_target_update_mode
	previous=scene.viewport_3d.find_world_3d()
	street_camera=street_view.get_camera_3d()
	# Reuse the hidden street's target, district and lights. Do not duplicate
	# the neighbourhood or resize the player's full-screen buffer on entry.
	overview=Camera3D.new()
	overview.environment=city.district.exterior
	overview.keep_aspect=Camera3D.KEEP_WIDTH
	overview.cull_mask=scene.lens.cull_mask
	street_view.add_child(overview)
	backdrop=TextureRect.new()
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.show_behind_parent=true
	backdrop.texture=street_view.get_texture()
	scene.add_child(backdrop)
	scene.eye_changed.connect(perspective)
	# Garden framing and the studio toolbar can both change the lens after
	# camera_changed. Copy its final projection before the two views draw.
	RenderingServer.frame_pre_draw.connect(sync_plan)
	perspective(scene.eye_view)

func perspective(first:bool) -> void:
	backdrop.visible=not first
	scene.viewport_3d.transparent_bg=not first
	street_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if first:
		street_camera.make_current()
		scene.viewport_3d.own_world_3d=false
		scene.viewport_3d.world_3d=street_view.find_world_3d()
	else:
		if scene.viewport_3d.find_world_3d()!=previous:scene.viewport_3d.world_3d=previous
		overview.make_current()
		last_update=0
		sync_plan()
	scene.refresh_quality()

func sync_plan() -> void:
	if not is_instance_valid(backdrop) or not backdrop.is_visible_in_tree() or not is_instance_valid(overview):return
	var lens:Camera3D=scene.lens
	if lens.projection!=Camera3D.PROJECTION_ORTHOGONAL or scene.size.x<1 or scene.size.y<1:return
	# Cover the plan with a centred crop. Match the actual rounded render
	# targets before stretching both layers to the UI rectangle.
	var draft:=Vector2(scene.viewport_3d.size).max(Vector2.ONE)
	var street:=Vector2(street_view.size).max(Vector2.ONE)
	var scale:=street.aspect()/draft.aspect()
	backdrop.size=scene.size*Vector2(maxf(1.,scale),maxf(1.,1./scale))
	backdrop.position=(scene.size-backdrop.size)*.5
	var width:=lens.size*maxf(1.,scale)
	var now:=Time.get_ticks_msec()
	# Track camera input every frame. Between edits keep walkers and traffic
	# moving without rendering a second full city at the display refresh rate.
	if last_update and now-last_update<33 and overview.global_transform==lens.global_transform \
			and is_equal_approx(overview.size,width) and overview.far==lens.far:return
	overview.global_transform=lens.global_transform
	overview.set_orthogonal(width,lens.near,lens.far)
	street_view.render_target_update_mode=SubViewport.UPDATE_ONCE
	last_update=now

func home(city,editor,draft) -> void:
	var lot:Dictionary=city.owned
	var district=city.district
	var across:=Vector2.RIGHT if lot.get("lateral",false) else Vector2.DOWN
	var middle:=Vector2(lot.x+lot.width*.5,lot.z+lot.depth*.5)
	var frame:=Venue.mount(Vector2(draft.limit.size)*.25,across*float(lot.facing),middle,Rect2())
	frame.origin.y=float(lot.get("padCm",0))*.01+.055
	suppress(district.active.get(lot.id))
	suppress(district.parcels.boards.get(lot.id))
	for key in district.parcels.tours.get(lot.id,[]):
		var tour=district.tours.get(key)
		if not tour:continue
		if not draft.plan.get("sparse",false) and tour.occupied_site==draft.state.home.get("siteId",""):
			frame=tour.frame
		for floor_view in tour.rooms:
			if is_instance_valid(floor_view):suppress(floor_view.room)
	attach(city,editor,frame,Venue.point(lot.entrance),lot.get("address","Street"),preload("res://scripts/home_facade.gd").STOREY)

func restaurant(city,editor,title:String,span:Vector2) -> void:
	var district=city.district
	for walk:Dictionary in district.project.walks:
		if walk.restaurantId!=city.studio_site:continue
		var normal:=Venue.point(walk.access.doorNormal)
		var doorstep:Vector2=Venue.point(walk.access.path[-1])-normal*Venue.DOOR_INSET
		var frame:=Venue.mount(Vector2(span.x*.5,span.y),normal,doorstep,Rect2())
		frame.origin.y=city.service.sites[city.studio_site].level+.045
		if district.trip.restaurantId==city.studio_site:
			if is_instance_valid(district.dining):
				frame=district.dining.room.transform
				suppress(district.dining.room)
			suppress(district.cafe)
		attach(city,editor,frame,Venue.point(walk.access.entrance),walk.get("address",title),preload("res://scripts/local_walk.gd").STOREY)
		return

func set_level(level:int) -> void:
	if not scene:return
	scene.room.transform=anchor.translated(Vector3.UP*level*rise)
	scene.refresh_camera()

func release() -> void:
	if RenderingServer.frame_pre_draw.is_connected(sync_plan):RenderingServer.frame_pre_draw.disconnect(sync_plan)
	for node in hidden:
		if is_instance_valid(node):node.show()
	hidden.clear()
	if is_instance_valid(street_camera) and street_camera.is_inside_tree():street_camera.make_current()
	if is_instance_valid(overview):overview.queue_free()
	if is_instance_valid(backdrop):backdrop.queue_free()
	if is_instance_valid(street_view):street_view.render_target_update_mode=update_mode
	if is_instance_valid(scene) and is_instance_valid(scene.viewport_3d):
		scene.eye_changed.disconnect(perspective)
		scene.plan_in_street=false
		scene.viewport_3d.transparent_bg=false
		if scene.eye_view:scene.viewport_3d.world_3d=previous
	previous=null
	scene=null

func draw_on(host:Control) -> void:
	if not scene or scene.eye_view or not scene.lens.is_inside_tree():return
	var at:Vector2=scene.project_to_floor(local_player)
	var direction:Vector2=at.direction_to(scene.project_to_floor(road))
	var font:=ThemeDB.fallback_font
	var point:=at.clamp(Vector2(14,15),host.size-Vector2(48,16))
	var paper:=Color("fff6e2")
	var ink:=Color("102939")
	var mint:=Color("6df7cf")
	host.draw_circle(point,9,ink,true,-1,true)
	host.draw_circle(point,5,mint,true,-1,true)
	host.draw_string_outline(font,point+Vector2(11,5),"You",HORIZONTAL_ALIGNMENT_LEFT,-1,15,5,ink)
	host.draw_string(font,point+Vector2(11,5),"You",HORIZONTAL_ALIGNMENT_LEFT,-1,15,paper)
	var width:=minf(font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+56.,host.size.x*.5)
	var plate:=Rect2((host.size.x-width)*.5,12,width,34.)
	host.draw_style_box(box,plate)
	var arrow:=plate.position+Vector2(20,17)
	host.draw_line(arrow-direction*9.,arrow+direction*9.,mint,2.4,true)
	for side in [-1,1]:
		host.draw_line(arrow+direction*9.,arrow+direction.rotated(side*PI*.5)*6.,mint,2.4,true)
	host.draw_string(font,plate.position+Vector2(38,23),label,HORIZONTAL_ALIGNMENT_LEFT,width-45.,16,paper)
