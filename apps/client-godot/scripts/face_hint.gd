extends Label
## Non-interactive identification. Follow the animated skull, including seated
## poses and head turns, without changing what can be clicked underneath.
const UI=preload("res://scripts/atlas_ui.gd")
const Layout=preload("res://scripts/ui_layout.gd")
# In the authored head's rest space, +Z faces the viewer. The skull blocks
# the ray from every angle. Only the central oval on its front identifies.
const SKULL:=Vector3(0.,1.629,.009)
const RADII:=Vector3(.09,.122,.117)
const TORSO:=[["Pelvis","Spine",.19],["Spine","Head",.164],["UpperArm_L","UpperArm_R",.09]]
const ARMS:=[["UpperArm_L","Forearm_L",.061],
	["UpperArm_R","Forearm_R",.061],["Forearm_L","Hand_L",.052],["Forearm_R","Hand_R",.052]]

var nearby:Array=[]
var target:Node3D
var hit:Vector3
var chin:Vector3
var caption:=""
var furniture:Array[MeshInstance3D]=[]
var room_key:=-1
var models:=-1
var caption_size:=0

func _init() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	add_theme_font_override("font",UI.font(730))
	add_theme_font_size_override("font_size",16)
	add_theme_color_override("font_color",Color("fff8e9"))
	add_theme_stylebox_override("normal",UI.box(Color("102b39e0"),Color("7dc9bf99"),16))
	hide()

static func head_pose(actor) -> Transform3D:
	var rig:Skeleton3D=actor.rig
	return rig.global_transform*rig.get_bone_global_pose(actor.bind.Head[0])*actor.rests.Head.affine_inverse()

func _consider(actor,who:String,origin:Vector3) -> void:
	if not is_instance_valid(actor) or not actor.is_visible_in_tree():return
	# Discard most of the room before reading bones.
	var bounds:=AABB(actor.global_position-Vector3(.55,.1,.55),Vector3(1.1,1.95,1.1))
	if bounds.intersects_segment(origin,hit)==null:return
	nearby.append(actor)
	var pose:=head_pose(actor)
	var inverse:=pose.affine_inverse()
	var start:=(inverse*origin-SKULL)/RADII
	var end:=(inverse*hit-SKULL)/RADII
	var crossing:=Geometry3D.segment_intersects_sphere(start,end,Vector3.ZERO,1.)
	if crossing.is_empty():return
	var normal:Vector3=crossing[0]
	hit=pose*(SKULL+normal*RADII)
	chin=pose*Vector3(0.,1.498,.054)
	target=actor
	var face:=Vector2(normal.x/.78,(normal.y+.1)/.62)
	caption=who if normal.z>.45 and face.length_squared()<=1. and start.z>1. else ""

func _blocks(actor,origin:Vector3,parts:Array) -> bool:
	var rig:Skeleton3D=actor.rig
	for part in parts:
		var left:=rig.to_global(rig.get_bone_global_pose(actor.bind[part[0]][0]).origin)
		var right:=rig.to_global(rig.get_bone_global_pose(actor.bind[part[1]][0]).origin)
		var pair:=Geometry3D.get_closest_points_between_segments(origin,hit,left,right)
		if pair[0].distance_to(pair[1])<part[2]:return true
	return false

func _covered(origin:Vector3,view,speaker:Node3D=null) -> bool:
	for actor in nearby:
		if actor==speaker:continue
		if actor!=target and _blocks(actor,origin,TORSO):return true
		if _blocks(actor,origin,ARMS):return true
	if view.serving_trays.covers_face(origin,hit,view):return true
	# Keep tables below seated faces clear. Use individual mesh bounds so a
	# chair, moved table or worktop follows its actual rendered transform.
	if room_key!=view.map_hash or models!=view.placed.size():
		room_key=view.map_hash
		models=view.placed.size()
		furniture.clear()
		for model in view.placed.values():
			if model is MeshInstance3D:furniture.append(model)
			for part in model.find_children("*","MeshInstance3D",true,false):furniture.append(part)
	for part in furniture:
		if not is_instance_valid(part) or not part.is_visible_in_tree() or not part.mesh:continue
		if part.get_aabb().intersects_segment(part.to_local(origin),part.to_local(hit))!=null:return true
	return false

# A conversation can start at a coworker's shoulder even if they just
# turned away. Keep the stricter, front-facing test for name labels.
func aimed_at(actor:Node3D,room) -> bool:
	if actor not in nearby:return false
	if visible:return target==actor
	var view=room.iso
	var origin:Vector3=view.lens.global_position
	if target!=actor and not _blocks(actor,origin,TORSO):return false
	var saved:=hit
	hit=origin+origin.direction_to(hit)*minf(origin.distance_to(hit),origin.distance_to(actor.global_position+Vector3.UP*1.35))
	var clear:=_line_of_sight(origin,room) and not _covered(origin,view,actor)
	hit=saved
	return clear

func _line_of_sight(origin:Vector3,room) -> bool:
	return clear_line(Vector2(origin.x,origin.z)*2.,Vector2(hit.x,hit.z)*2.,room.snapshot.layout.get("walls",[]))

func identify(room,pixel:Vector2) -> String:
	var view=room.iso
	var lens:Camera3D=view.lens
	var viewport_pixel:Vector2=pixel*Vector2(view.viewport_3d.size)/view.size.max(Vector2.ONE)
	var origin:=lens.project_ray_origin(viewport_pixel)
	hit=origin+lens.project_ray_normal(viewport_pixel)*lens.far
	target=null
	caption=""
	nearby.clear()
	for worker in view.coworkers.crew.values():_consider(worker.actor,worker.display_name,origin)
	for diner in view.diners.guests.values():_consider(diner.actor,diner.get("display_name","Customer"),origin)
	for trainer in view.diners.training.values():_consider(trainer.actor,trainer.name_tag.text,origin)
	if view.diners.inspector:_consider(view.diners.inspector.actor,"Inspector",origin)
	for person in room.snapshot.get("presences",[]):
		if person.characterId==room.local_id or not view.actors.has(person.characterId):continue
		_consider(view.actors[person.characterId].actor,person.get("name","Customer" if person.kind=="guest" else ""),origin)
	if not caption:return ""
	if not _line_of_sight(origin,room):return ""
	return "" if _covered(origin,view) else caption

func track(room,pixel:Vector2) -> void:
	var who:=identify(room,pixel)
	visible=not who.is_empty()
	if not visible:return
	# Use the HUD canvas, since a high-resolution window can already be
	# scaled. Recompute even if the same face stays under the reticle.
	var density:=clampf(minf(room.size.x/1920.,room.size.y/1080.),1.,2.)
	var pt:=roundi(16.*density*Layout.factor())
	if text!=who or caption_size!=pt:
		text=who
		if caption_size!=pt:
			caption_size=pt
			add_theme_font_size_override("font_size",pt)
			add_theme_stylebox_override("normal",UI.box(Color("102b39e0"),Color("7dc9bf99"),pt))
		var width:=get_theme_font("font").get_string_size(who,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
		size=Vector2(minf(room.size.x,width+roundf(pt*1.625)),2*pt+1)
	var top:=maxf(pixel.y+1.5*pt,room.iso.project_to_floor(chin).y+.5625*pt)
	position=Vector2(pixel.x-size.x*.5,top).clamp(Vector2.ZERO,(room.size-size).max(Vector2.ZERO)).round()

static func clear_line(origin:Vector2,target_point:Vector2,walls:Array) -> bool:
	var offset:=target_point-origin
	for wall in walls:
		if wall.openingType in ["door","service-door","arch"]:continue
		var vertical:bool=wall.edge in ["west","east"]
		var distance:=offset.x if vertical else offset.y
		if is_zero_approx(distance):continue
		var edge:=float(wall.x if vertical else wall.y)+float(wall.edge in ["east","south"])
		var t:float=(edge-(origin.x if vertical else origin.y))/distance
		if t<=0. or t>=1.:continue
		var along:float=origin.y+offset.y*t-wall.y if vertical else origin.x+offset.x*t-wall.x
		if along>=0. and along<=1.:return false
	return true
