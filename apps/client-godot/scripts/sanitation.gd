extends Control
## Local, passive job labels. Only inspect already published physical messes.
const FaceHint=preload("res://scripts/face_hint.gd")
const RADIUS:=2.5
var room
var jobs:={}
var spots:={}
var walls:Array=[]
var nearby:Array=[]
var _dirty:=true
var _from:=Vector2.INF
var _camera:=Transform3D()
var _size:=Vector2.ZERO

func setup(floor_view,data:Dictionary) -> void:
	room=floor_view
	name="CleanupMarks"
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh(data)

func refresh(data:Dictionary) -> void:
	jobs.clear()
	spots.clear()
	walls=data.get("layout",{}).get("walls",[])
	for task in data.get("tasks",[]):jobs[task.id]=task
	for spot in data.get("sanitation",{}).get("stations",[]):spots[spot.key]=spot
	_dirty=true
	visible=data.get("shift",{}).get("state") in ["open","closing","prep"]
	set_process(visible)

func _findings(key: String,task: Dictionary) -> Array:
	if spots.has(key):return [spots[key].mess,spots[key].name]
	if key.begins_with("spill"):return ["Spilled drink","Wet floor"]
	if key=="wash0":return ["Dirty dishes","Dish station"]
	if key=="trash":return ["Full bin","Dish station"]
	if key=="repair":
		if task.get("context",{}).get("damageReport"):return ["Equipment fault","Needs repair"]
		return ["Blocked drain","Dish station"]
	var ctx: Dictionary=task.get("context",{})
	if ctx.get("surface"):return ["Needs a wipe",ctx.get("surfaceName","")]
	return []

func _process(_dt:float) -> void:
	if not is_instance_valid(room.iso) or room.visits_blocked or not room.local_actor or not is_instance_valid(room.iso.lens):
		if nearby:
			nearby.clear()
			queue_redraw()
		_dirty=true
		return
	var iso=room.iso
	var actor:Dictionary=room.local_actor
	var here:=Vector2(actor.x,actor.y)*.5
	if not _dirty and here==_from and _camera==iso.lens.global_transform and _size==iso.size:return
	_camera=iso.lens.global_transform
	_from=here
	_size=iso.size
	_dirty=false
	var clear_old:=not nearby.is_empty()
	nearby.clear()
	for key in iso.events.props:
		var obj:Node3D=iso.events.props[key]
		if not is_instance_valid(obj) or not obj.is_visible_in_tree():continue
		var point:=obj.position
		var location:=Vector2(point.x,point.z)
		if here.distance_squared_to(location)>RADIUS*RADIUS or iso.lens.is_position_behind(point):continue
		var id:String=iso.events.targets.get(key,"")
		var task:Dictionary=jobs.get(id,{})
		if task.get("claimedByCharacterId") and task.claimedByCharacterId!=room.local_id:continue
		var finding:=_findings(key,task)
		if finding.is_empty() or not FaceHint.clear_line(here*2.,location*2.,walls):continue
		var pixel:Vector2=iso.project_to_floor(point)
		if not Rect2(Vector2.ZERO,iso.size).has_point(pixel):continue
		nearby.append({"key":key,"point":iso.global_position-global_position+pixel,"name":finding[0],"ticket":id if task else ""})
	if nearby or clear_old:queue_redraw()

func _draw() -> void:
	var font:=get_theme_default_font()
	var used:Array[Rect2]=[]
	for mark in nearby:
		var pos:Vector2=mark.point.round()
		var ink:=Color("102b39ed")
		var color:=Color("ffd38a")
		if pos.y<58. or pos.y>size.y-35.:continue
		draw_circle(pos,5.,ink,true,-1.,true)
		draw_circle(pos,3.,color,true,-1.,true)
		var width:=font.get_string_size(mark.name,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+18.
		var rect:=Rect2(pos-Vector2(width*.5,37),Vector2(width,24))
		if rect.position.y<56. or rect.position.x<3. or rect.end.x>size.x-3.:continue
		if used.any(func(box):return rect.intersects(box)):continue
		used.append(rect.grow(4))
		draw_rect(rect,ink)
		draw_string(font,rect.position+Vector2(0,17),mark.name,HORIZONTAL_ALIGNMENT_CENTER,width,14,color)
