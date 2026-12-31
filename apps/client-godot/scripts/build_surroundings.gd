extends RefCounted
## Borrow the loaded street's scenario. Keep the draft in local metres so
## rotation, picking, undo and saving never depend on a world coordinate.
const Venue=preload("res://scripts/city_venue.gd")
var scene
var street_view:SubViewport
var update_mode:int
var previous:World3D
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
	street_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	previous=scene.viewport_3d.find_world_3d()
	scene.viewport_3d.own_world_3d=false
	scene.viewport_3d.world_3d=city.district.get_world_3d()
	suppress(city.district.sun)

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

func restaurant(city,editor,title:String) -> void:
	var district=city.district
	for walk:Dictionary in district.project.walks:
		if walk.restaurantId!=city.studio_site:continue
		var normal:=Venue.point(walk.access.doorNormal)
		var doorstep:Vector2=Venue.point(walk.access.path[-1])-normal*Venue.DOOR_INSET
		var frame:=Venue.mount(Vector2(editor.map_size.x*.5,editor.map_size.y),normal,doorstep,Rect2())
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
	for node in hidden:
		if is_instance_valid(node):node.show()
	hidden.clear()
	if is_instance_valid(street_view):street_view.render_target_update_mode=update_mode
	if is_instance_valid(scene) and is_instance_valid(scene.viewport_3d):
		scene.plan_in_street=false
		scene.viewport_3d.world_3d=previous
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
