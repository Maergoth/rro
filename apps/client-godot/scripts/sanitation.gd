extends Button
## Find cleanup jobs calls attention to one nearby, visible problem. It never
## reveals a review, an inspector result, a hidden call or a cleanliness score.
const UI:=preload("res://scripts/atlas_ui.gd")
const RADIUS:=2.5 # metres
const INK:=Color("102b39")
const GOLD:=Color("ffd38a")
const SEA:=Color("087478")
var game
var card: Panel
var pointer: Control
var caption: Label
var status: Label
var swap: Button
var preview: Button
var focus:=""
var ticket:=""
var jobs:={}
var spots:={}
var nearby: Array=[]
var target:=Vector2.ZERO

func setup(owner_game,data: Dictionary) -> void:
	game=owner_game
	name="Sanitation"
	text="Find cleanup jobs"
	tooltip_text="Spot nearby spills, dirty surfaces and broken equipment in view."
	pressed.connect(toggle)
	set_process(false)
	refresh(data)

func toggle() -> void:
	if is_instance_valid(card):
		close()
		return
	if not is_instance_valid(game.current_floor):return
	pointer=Control.new()
	pointer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	game.add_child(pointer)
	pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pointer.draw.connect(_point)
	card=Panel.new()
	UI.place(game,card,Rect2(0,0,343,106))
	card.add_theme_stylebox_override("panel",UI.box(INK,Color("7dc9bf"),22,2))
	caption=UI.text(card,Rect2(18,9,267,37),"",20,GOLD,830)
	status=UI.text(card,Rect2(19,49,179,39),"",16,UI.PAPER,650)
	var dismiss:=UI.button(card,Rect2(294,9,38,38),"",close)
	UI.skin(dismiss,INK,INK,SEA,19)
	UI.mark(dismiss,"close",9,9,20,UI.PAPER)
	preview=UI.button(card,Rect2(190,50,135,39),"View job",_preview,16)
	UI.skin(preview,SEA,SEA,Color("0a918c"),19)
	swap=UI.button(card,Rect2(148,50,35,39),"",_next,17)
	swap.tooltip_text="Another nearby spot"
	UI.skin(swap,INK,Color("397787"),SEA,18)
	UI.mark(swap,"right",8,9,20,UI.PAPER)
	focus=""
	set_process(true)
	_scan()

func close() -> void:
	set_process(false)
	if is_instance_valid(card):card.queue_free()
	if is_instance_valid(pointer):pointer.queue_free()
	card=null
	pointer=null
	nearby=[]
	focus=""
	ticket=""

func _exit_tree() -> void:
	close()

func _input(event: InputEvent) -> void:
	if not is_instance_valid(card):return
	if is_instance_valid(game.get("notebook")):return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if not card.get_global_rect().has_point(event.position) and not (is_visible_in_tree() and get_global_rect().has_point(event.position)):
			close()

func refresh(data: Dictionary) -> void:
	jobs.clear()
	spots.clear()
	for task in data.get("tasks",[]):jobs[task.id]=task
	for spot in data.get("sanitation",{}).get("stations",[]):spots[spot.key]=spot
	if data.get("shift",{}).get("state") not in ["open","closing"]:close()

func _process(_delta: float) -> void:
	if not is_instance_valid(card) or not is_instance_valid(game.current_floor) or game.current_floor.visits_blocked:
		close()
		return
	_scan()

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

func _scan() -> void:
	var floor_view=game.current_floor
	var iso=floor_view.iso
	var actor: Dictionary=floor_view.local_actor
	nearby=[]
	if is_instance_valid(iso) and not actor.is_empty():
		var here:=Vector2(actor.x,actor.y)*.5
		for key in iso.events.props:
			var id: String=iso.events.targets.get(key,"")
			var task: Dictionary=jobs.get(id,{})
			var finding:=_findings(key,task)
			if finding.is_empty():continue
			var obj: Node3D=iso.events.props[key]
			var point:=obj.position
			var distance:=here.distance_to(Vector2(point.x,point.z))
			if distance>RADIUS or iso.lens.is_position_behind(point):continue
			var pixel: Vector2=iso.project_to_floor(point)
			if not Rect2(Vector2.ZERO,iso.size).has_point(pixel):continue
			nearby.append({"key":key,"name":finding[0],"place":finding[1],"distance":distance,
				"point":iso.global_position+pixel,"ticket":id if task else ""})
	nearby.sort_custom(func(a,b):return a.distance<b.distance)
	var selected: Dictionary={}
	for candidate in nearby:
		if candidate.key==focus:selected=candidate
	if selected.is_empty() and not nearby.is_empty():selected=nearby.front()
	_present(selected)

func _next() -> void:
	if nearby.size()<2:return
	var index:=0
	for i in nearby.size():
		if nearby[i].key==focus:index=i
	_present(nearby[(index+1)%nearby.size()])

func _present(selected: Dictionary) -> void:
	focus=selected.get("key","")
	ticket=selected.get("ticket","")
	var found:=not selected.is_empty()
	caption.text=selected.get("name","No mess in sight")
	status.text=selected.get("place","Face a spill, stain or broken fixture.")
	swap.visible=nearby.size()>1
	status.size.x=306 if not found else 125 if swap.visible else 171
	preview.visible=found
	preview.disabled=not ticket or jobs.get(ticket,{}).get("claimedByCharacterId")!=null
	preview.text="View job" if not preview.disabled else "Being handled" if ticket else "In use"
	card.size.y=106 if found else 94
	var pos:=Vector2((game.size.x-card.size.x)*.5,97)
	if found:
		target=selected.point
		pos=target+Vector2(46,-card.size.y-18)
		if pos.x+card.size.x>game.size.x-10:pos.x=target.x-card.size.x-46
		if pos.y<90:pos.y=target.y+24
	card.position=pos.clamp(Vector2(10,10),game.size-card.size-Vector2(10,10)).round()
	pointer.visible=found
	if found:pointer.queue_redraw()

func _point() -> void:
	if not is_instance_valid(card) or not is_instance_valid(pointer):return
	var end:=target.clamp(card.position+Vector2(12,12),card.position+card.size-Vector2(12,12))
	pointer.draw_line(target,end,INK,6,true)
	pointer.draw_line(target,end,GOLD,3,true)
	pointer.draw_circle(target,11,INK,false,6,true)
	pointer.draw_circle(target,11,GOLD,false,3,true)

func _preview() -> void:
	if not ticket or not jobs.has(ticket) or jobs[ticket].get("claimedByCharacterId"):return
	var task: Dictionary=jobs[ticket]
	close()
	var hud=game.current_floor.floor_hud
	if is_instance_valid(hud) and hud.open_ticket(task.id):return
	game.current_task_panel.preview_from_floor(task)
