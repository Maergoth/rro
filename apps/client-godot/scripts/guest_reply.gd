extends Control
## A short tableside reply belongs to the speaker, never to the POS.
## Keep the seat caption readable if the player turns away mid-sentence.
const UI=preload("res://scripts/atlas_ui.gd")
const Clearance=preload("res://scripts/shift_clearance.gd")
var speaker:=preload("res://scripts/order_speaker.gd").new()
var bubble:Panel
var words:Label
var tag:Label
var game
var remaining:=0.
var connected:=false
var target:=Vector2.ZERO

static func present(host,result:Dictionary) -> void:
	var reply:Dictionary=result.get("guestReply",{})
	var request:Dictionary=result.get("checkInRequest",{})
	if not reply and request:
		# Older servers sent only the actionable request.
		var quote:="Could you have the %s remade?" if request.kind=="remake" else "Could you take the %s off my bill?"
		reply=request.merged({"text":quote%request.dish})
	var room=host.current_floor
	if not reply.get("text") or not is_instance_valid(room) or not is_instance_valid(room.floor_hud) or not is_instance_valid(room.iso):
		host.show_status(result.get("message",reply.get("text","Guests appreciated the check-in.")))
		return
	var hud:Control=room.floor_hud
	var prior:=hud.get_node_or_null("GuestReply")
	if prior:
		hud.remove_child(prior)
		prior.queue_free()
	var response:=new()
	response.name="GuestReply"
	response.mouse_filter=MOUSE_FILTER_IGNORE
	hud.add_child(response)
	response.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	response._start(host,reply,request)

func _start(host,reply:Dictionary,request:Dictionary) -> void:
	game=host
	var seat:=int(reply.seat)
	speaker.setup(host.current_floor,reply.partyId,seat)
	speaker.set_speaking(true)
	remaining=clampf(2.6+str(reply.text).length()*.065,4.2,9.)
	var who:="Seat %d"%seat
	for party in host.latest_snapshot.get("parties",[]):
		if party.get("id")==reply.partyId and party.get("tableLabel"):
			who=str(party.tableLabel)+"   ·   "+who
			break
	if request:who+="   ·   "+("Remake" if request.kind=="remake" else "Credit")+" requested at POS"
	bubble=Panel.new()
	add_child(bubble)
	bubble.mouse_filter=MOUSE_FILTER_IGNORE
	bubble.add_theme_stylebox_override("panel",UI.box(Color("0d2a38f5"),Color("88daca"),16,2))
	tag=UI.text(bubble,Rect2(),who,16,UI.GOLD,790,HORIZONTAL_ALIGNMENT_CENTER)
	words=UI.text(bubble,Rect2(),"“"+str(reply.text)+"”",20,UI.PAPER,640,HORIZONTAL_ALIGNMENT_CENTER)
	for label in [words,tag]:
		label.mouse_filter=MOUSE_FILTER_IGNORE
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	resized.connect(_fit)
	_fit()
	_process(0.)

func _fit() -> void:
	var width:=minf(454.,maxf(120.,size.x-48.))
	var y:=9.
	for label:Label in [tag,words]:
		label.position=Vector2(15,y)
		label.size=Vector2(width-30.,0.)
		label.size.y=label.get_line_height()*label.get_line_count()+6.
		y+=label.size.y
	bubble.size=Vector2(width,y+9.)

func _process(delta:float) -> void:
	remaining-=delta
	if remaining<=0. or not is_instance_valid(speaker.room) or not is_instance_valid(speaker.room.iso):
		queue_free()
		return
	if get_parent().input_blocked():
		if visible:
			speaker.release()
			hide()
			queue_free()
		return
	speaker.set_speaking(remaining>1.)
	var point:=speaker.update(delta,0.,true)
	var limits:=Clearance.band(self,game)
	var at:=Vector2(size.x*.5,limits.x+bubble.size.y+16.)
	connected=false
	if point.is_finite():
		point=get_global_transform_with_canvas().affine_inverse()*speaker.room.get_global_transform_with_canvas()*point
		if Rect2(Vector2.ZERO,size).has_point(point) and point.y>limits.x+bubble.size.y+68. and point.y<limits.y:
			at=point-Vector2(0.,66.)
			connected=true
	var x:=clampf(at.x-bubble.size.x*.5,8.,maxf(8.,size.x-bubble.size.x-8.))
	bubble.position=Vector2(x,at.y-bubble.size.y).round()
	target=at
	modulate.a=smoothstep(0.,.35,remaining)
	queue_redraw()

func _draw() -> void:
	if not connected:return
	var x:=clampf(target.x,bubble.position.x+24.,bubble.position.x+bubble.size.x-24.)
	draw_colored_polygon(PackedVector2Array([Vector2(x-12.,target.y-2.),Vector2(x+12.,target.y-2.),
		Vector2(clampf(target.x,x-24.,x+24.),target.y+14.)]),Color("88daca"))

func _exit_tree() -> void:
	speaker.release()
