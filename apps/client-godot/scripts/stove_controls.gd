extends "res://scripts/kitchen_games.gd"
signal side_selected(id:String)
## The room owns every mesh. This transparent layer handles gestures, burner
## hit testing and the cook's local cut selection while the camera moves.
var room
var camera
var appliance_id:=""
var anchors:Array[Vector2]=[]
var radius:=0.
var focused_id:=""
var chosen:=0
var preview_id:=""
var _hot:=false
var occupied_by_other:=false
const HIGHLIGHT:=Color("ffd280")
const RING:=Color("8bffdb")

var grill_art

func bind_surface(floor_view,lens,id:String,practice_art=null) -> void:
	grill_art=practice_art if practice_art else floor_view.iso.grill
	room=floor_view
	camera=lens
	appliance_id=id
	size=Vector2(1044,580)
	for i in 3:
		var b:Button=flip_button if i==2 else buttons[i]
		b.position=Vector2([872,559,740][i],521)
		b.size=Vector2([158,170,121][i],48)
		b.add_theme_font_override("font",UI.font(740))
		b.add_theme_font_size_override("font_size",18)
		b.add_theme_color_override("font_disabled_color",Color("99afbd"))
		UI.skin(b,SEA if i==0 else INK,Color("81e5cc") if i==0 else Color("518398"),Color("148b8b"),22)
		b.text=[action_caption(false),Bindings.hint("F   Check Temp"),"Flip"][i]
	for i in PAGE:buttons[i+3].focus_mode=FOCUS_NONE
	project_burners()

func _exit_tree() -> void:
	clear_cut()

func clear_cut() -> void:
	if preview_id and grill_art:grill_art.clear_preview(preview_id)
	preview_id=""

func show_pan(scale_ms:float,heated_ms:=0) -> void:
	super.show_pan(scale_ms,heated_ms)
	_hot=true
	buttons[0].text=action_caption(true)
	buttons[1].show()
	flip_button.text="Flip again" if flips else "Flip"

func _process(delta:float) -> void:
	super._process(delta)
	if _down_at<0:return
	var wait:=ceili((check_ready-Time.get_ticks_msec())*.001)
	buttons[1].text="Check Temp  %ds"%wait if wait>0 else Bindings.hint("F   Check Temp")

func record_flip(count:int) -> void:
	super.record_flip(count)
	flip_button.text="Flip again"
	if is_instance_valid(room):
		grill_art.flip(preview_id if preview_id else focused_id)

func finish_pan() -> void:
	super.finish_pan()
	clear_cut()
	for i in 2:buttons[i].hide()

func burner_status(reason:String) -> void:
	super.burner_status(reason)
	if not _hot:buttons[0].text=reason if reason else action_caption(false)

func sync_grill(kitchen:Dictionary,tasks:Array,worker:String,id:String,_tables:Dictionary) -> void:
	if not live_grill or not is_instance_valid(room):return
	occupied_by_other=GrillQueue.in_use(kitchen,appliance_id,worker)
	var occupied:={}
	var tickets:={}
	for item in tasks:
		if item.get("challengeKind")=="sear":tickets[item.id]=item
	for pan in kitchen.get("burners",[]):
		if pan.applianceId==appliance_id:occupied[int(pan.position)]=pan
	var count:=0
	for item in kitchen.get("appliances",[]):
		if item.id==appliance_id:count=int(item.count)
	if focused_id!=id:
		clear_cut()
		focused_id=id
		chosen=0
	grill.clear()
	grill_focus=-1
	var gap:=0
	for pos in range(1,count+1):
		var slot:={}
		if occupied.has(pos):
			var pan:Dictionary=occupied[pos]
			var ticket:Dictionary=tickets.get(pan.taskId,{})
			if pan.taskId==id:
				chosen=pos
				grill_focus=pos-1
				slot.focus=true
			elif ticket and GrillQueue.can_take(kitchen,pan.taskId,worker):
				slot.ticket=ticket
			slot.owner=pan.workerName
			slot.menu=ticket.get("context",{})
			if pan.get("sideId"):
				slot.side=pan.taskId
				slot.label=pan.label
		elif gap==0:gap=pos
		grill.append(slot)
	if id and grill_focus<0 and not _done:
		# A start receipt can arrive one frame before its matching snapshot.
		if not _hot and (not chosen or chosen>count or occupied.has(chosen)):chosen=gap
		if chosen>0 and chosen<=count and not occupied.has(chosen):
			grill_focus=chosen-1
			grill[grill_focus].focus=true
	if grill_focus>=0 and not occupied.has(chosen) and not _done and not occupied_by_other:
		preview_id="cut/"+str(get_instance_id())
		var recipe:Dictionary=tickets.get(id,{}).get("context",{}).merged(_game.get("recipe",{}),true)
		room.iso.grill.preview(room.iso.placed.get(appliance_id),chosen,preview_id,recipe,0. if _hot else -1.,_phase)
	else:clear_cut()
	arrange_grill()

func project_burners() -> void:
	if not camera or not camera.active or not is_instance_valid(room):return
	var transform_to_ui:Transform2D=get_global_transform_with_canvas().affine_inverse()*room.get_global_transform_with_canvas()
	var points:Array[Vector2]=[]
	var gap:=234.
	for i in grill.size():
		var p:Vector2=transform_to_ui*camera.point(int(grill[i].get("position",i+1)))
		for prior in points:gap=minf(gap,prior.distance_to(p))
		points.append(p)
	if not camera.settled:points.clear()
	if points!=anchors:
		anchors=points
		radius=gap*.46
		arrange_grill()
	if (focused_id or preview_id) and not _done:
		var id:=preview_id if preview_id else focused_id
		if crosshatch or technique=="onion":grill_art.turn(id,turn_degrees)
		if flips:
			var pattern:="parallel" if crosshatch and not crosshatched() else grill_marks()
			grill_art.show_marks(id,pattern if flips%2==1 else "none")
	if _down_at>=0 or turning:queue_redraw()

func grill_rect(i:int) -> Rect2:
	if i<0 or i>=anchors.size():return Rect2()
	return Rect2(anchors[i]-Vector2.ONE*radius,Vector2.ONE*radius*2.)

func arrange_grill() -> void:
	grill_next.hide()
	for i in PAGE:
		var button:Button=buttons[3+i]
		button.visible=i<grill.size() and i<anchors.size()
		if not button.visible:continue
		var slot:Dictionary=grill[i]
		var rect:=grill_rect(i)
		button.position=rect.position
		button.size=rect.size
		button.disabled=occupied_by_other or not (slot.get("focus") or slot.get("ticket") or slot.get("offer") or slot.get("side") or _can_place(slot))
		button.tooltip_text="Grill in use" if occupied_by_other else "Take over pan" if slot.get("ticket") else ""
		if slot.has("side") and not occupied_by_other:button.tooltip_text=slot.label
	queue_redraw()

func _can_place(slot:Dictionary) -> bool:
	return live_grill and not _done and not _hot and focused_id!="" and not slot.has("owner")

func select_food(index:int) -> void:
	if occupied_by_other or index>=grill.size():return
	var slot:Dictionary=grill[index]
	if slot.has("side"):
		side_selected.emit(slot.side)
		return
	if _can_place(slot) and not slot.get("focus"):
		if grill_focus>=0:grill[grill_focus].focus=false
		grill_focus=index
		chosen=index+1
		slot.focus=true
		if preview_id:room.iso.grill.preview(room.iso.placed[appliance_id],chosen,preview_id,_game.get("recipe",{}),-1.,_phase)
		arrange_grill()
		return
	if not slot.has("focus"):slot.focus=false
	if not slot.focus or not buttons[0].disabled:super.select_food(index)

func _draw() -> void:
	if not camera or not camera.settled:return
	for i in mini(anchors.size(),grill.size()):
		var selected:=i==grill_focus and not _done
		var button:Button=buttons[i+3]
		if not selected and (button.disabled or not button.is_hovered()):continue
		var p:=anchors[i]
		var r:=radius*.93
		var tint:=HIGHLIGHT if selected else RING
		for j in 4:
			var a:float=j*PI*.5
			draw_arc(p,r,a-.32,a+.32,14,Color("0a2537ba"),6,true)
			draw_arc(p,r,a-.32,a+.32,14,tint,3,true)
		if not selected or _down_at<0:continue
		if technique=="baste":
			for side in [-1,1]:
				draw_circle(p+Vector2(side*(radius-34.)*.81,0),6.,RING if side==butter_side else HIGHLIGHT,true,-1,true)
		elif technique=="onion" and (turning or absf(turn_degrees)>1.):
			draw_arc(p,r,-PI*.5,deg_to_rad(turn_degrees)-PI*.5,50,RING,4,true)
		elif crosshatch:_guide(p,r,.85,HIGHLIGHT)
		var reading:String=_last_check if Time.get_ticks_msec()<_check_until else pan_cue
		if not reading:
			if technique=="baste":reading="Baste   %d / 3"%int(turn_degrees)
			elif technique=="onion":reading="Stirred" if absf(turn_degrees)>=164. else "Stir onions"
			elif crosshatch:reading="Crosshatched" if crosshatched() else "Turn to the dot"
			elif flip_required:reading="1 flip" if flips==1 else "%d flips"%flips
		if reading:
			var width:=minf(274.,maxf(104.,button.get_theme_font("font").get_string_size(reading,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+30.))
			var rect:=Rect2(clampf(p.x-width*.5,0.,size.x-width),p.y+r-36,width,34)
			_box(rect,INK,16)
			_text(rect,reading,16,HIGHLIGHT)
