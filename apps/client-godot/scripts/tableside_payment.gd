extends "res://scripts/table_service.gd"
## The same split rules and receipt input as training. In a live room the
## guest stays in view, with the check below their line of sight.
const NAVY:=Color("0b2a3bee")
const MINT:=Color("9af1d2")
var activity
var room
var original:Vector2
var speaker:=preload("res://scripts/order_speaker.gd").new()
var bubble:Label
var tail:Polygon2D
var words:String
var voice_seed:int
var seat:int
var started:=false
var elapsed:=0.
var speaking_until:=0.
var table_label:=""

static func can_open(game,task:Dictionary) -> bool:
	var ctx:Dictionary=task.context
	if not task.get("partyId") or not ctx.has("checkCents") or ctx.get("practice") or ctx.get("guestChallenge"):return false
	if not game.latest_snapshot.get("layout",{}).get("walkToWork") or not is_instance_valid(game.current_floor):return false
	var scene=game.current_floor.get("iso")
	return is_instance_valid(scene) and is_instance_valid(scene.lens) and scene.lens.is_inside_tree()

func _payment_request(spoken:String,seed_value:int,diner:int) -> void:
	words=spoken
	voice_seed=seed_value
	seat=diner

func setup(challenge:Dictionary,phase:int) -> void:
	super.setup(challenge,phase)
	room=activity.game.current_floor
	original=Vector2(room.look_yaw,room.look_pitch)
	var party:String=activity.last_seen.partyId
	speaker.setup(room,party,seat)
	table_label=activity.game.current_task_panel.table_names.get(party,"Guest check")
	size=Vector2(1600,900)
	mouse_default_cursor_shape=CURSOR_ARROW
	var columns:=mini(8,sources.size())
	var pitch:=minf(128.,544./columns)
	for i in sources.size():
		var y:=702.+52.*floori(i/8.) if sources.size()>8 else 725.
		sources[i]=Rect2(804.-columns*pitch*.5+(i%8)*pitch+3.,y,pitch-6.,46. if sources.size()>8 else 54.)
	for i in 2:targets[i]=Rect2(1106,702+i*68,189,58)
	tail=Polygon2D.new()
	tail.color=PAPER
	tail.polygon=PackedVector2Array([Vector2(-14,-2),Vector2(0,15),Vector2(14,-2)])
	add_child(tail)
	tail.hide()
	var width:=clampf(UI.font(740).get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x+56.,320.,760.)
	bubble=UI.text(self,Rect2(0,0,width,94 if width>=760. else 68),message,23,INK,740,HORIZONTAL_ALIGNMENT_CENTER)
	bubble.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var paper:=UI.box(PAPER,Color.TRANSPARENT,22)
	paper.content_margin_left=18.
	paper.content_margin_right=18.
	bubble.add_theme_stylebox_override("normal",paper)
	bubble.hide()
	set_process(true)

func _get_tooltip(_at_position:Vector2) -> String:
	return ""

func _process(delta:float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(room):return
	elapsed+=delta
	var point:=speaker.update(delta)
	if not started and not speaker.framed and elapsed<.65:return
	var anchored:=point.is_finite() and speaker.framed
	if anchored:point=get_global_transform_with_canvas().affine_inverse()*room.get_global_transform_with_canvas()*point
	else:point=Vector2(800,372)
	if not started:
		started=true
		bubble.show()
		speaking_until=elapsed+Voice.request(self,words,voice_seed,seat)*.001
	speaker.set_speaking(not _done and elapsed<speaking_until)
	bubble.position=Vector2(clampf(point.x-bubble.size.x*.5,20.,1580.-bubble.size.x),clampf(point.y-bubble.size.y-92.,140.,500.)).round()
	tail.visible=anchored
	tail.position=Vector2(clampf(point.x,bubble.position.x+35.,bubble.position.x+bubble.size.x-35.),bubble.position.y+bubble.size.y)

func _exit_tree() -> void:
	speaker.release()
	if not is_instance_valid(room):return
	room.look_yaw=original.x
	room.look_pitch=original.y
	if is_instance_valid(room.floor_hud) and room.is_inside_tree():room.floor_hud._eye()

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over:bool=sources.any(func(r):return r.has_point(event.position)) or (split>0 and targets.any(func(r):return r.has_point(event.position)))
		mouse_default_cursor_shape=CURSOR_POINTING_HAND if over and started and not _done else CURSOR_ARROW
	if started:super._gui_input(event)

func _draw() -> void:
	if not service:return
	var grouped:=service.has("checks")
	_box(Rect2(278,640,1044,222),NAVY,28,Color("476e77"))
	_box(Rect2(297,658,215,186),Color("fff8e7"),18)
	_text(Rect2(304,673,201,31),table_label,19,SEA)
	_text(Rect2(304,706,201,47),_money(int(service.checkCents)),32)
	_text(Rect2(304,751,201,28),"Before tip",16,MUTED)
	_line(Vector2(319,791),Vector2(489,791),Color("e7d5b1"),2)
	_text(Rect2(304,798,201,32),"Guest %d of %d"%[seat,service.guests],17)
	_text(Rect2(534,652,540,42),"Split after seat" if grouped else "How many checks?",21,PAPER)
	for i in sources.size():
		var chosen:=i+1 in check_breaks if grouped else split==i+1
		_box(sources[i],GOLD if chosen else PAPER,14)
		_text(sources[i],str(i+1),22)
	var preview:=_payment_preview()
	if grouped and not split:preview="Select the last seat of each group except the final group."
	var pt:=18
	while pt>13 and _bold.get_string_size(preview,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>538.:pt-=1
	_text(Rect2(534,805,540,42),preview,pt,GOLD)
	_text(Rect2(1106,652,189,42),"Receipt",19,MINT)
	for i in 2:
		_box(targets[i],SEA if split else MUTED,16)
		_text(targets[i],"Send digital" if i else "Hand over paper",18,PAPER)
