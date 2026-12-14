extends Control
## One kitchen clock, independent of any recipe. Only a mouse gesture can set it.
const UI=preload("res://scripts/atlas_ui.gd")
const GOLD:=Color("ffd483")
const MINT:=Color("92f1cb")
const WIND_MS:=2000
const FACE:=Color("10293a")
var game
var venue: String
var worker: String
var source: String
var manager:=false
var alarm: Dictionary={}
var offset:=0
var grip:=""
var command:=""
var from_y:=0.
var began:=-1
var seconds:=0
var ringing:=""
var hint_until:=0
var next_due:=0
var stop: Button
var time_font=UI.font(840)
var body_font=UI.font(720)
var idle:=true
var short:=false
var blocked:=false

func setup(host) -> void:
	game=host
	venue=game.current_shift_id
	worker=game.bootstrap.character.id
	mouse_filter=MOUSE_FILTER_STOP
	position=Vector2(18,460)
	size=Vector2(219,56)
	stop=UI.button(self,Rect2(151,10,57,28),"Stop",clear_timer,14)
	stop.hide()
	tooltip_text="One timer for the kitchen. Hold for two seconds and drag up to add time or down to reduce it. Release to start."
	game.realtime.command_rejected.connect(rejected)
	game.realtime.command_acknowledged.connect(accepted)
	refresh(game.latest_snapshot)

func refresh(snapshot: Dictionary) -> void:
	if snapshot.shift.id!=venue:return
	source=str(snapshot.kitchen.timerSource) if snapshot.get("kitchen",{}).get("timerSource") else ""
	manager=game.current_role_id=="manager" or snapshot.restaurant.get("ownerCharacterId")==worker
	offset=game.realtime.clock_offset if game.realtime.authenticated else int(snapshot.serverTime)-Time.get_ticks_msec()
	blocked=snapshot.shift.state!="open" or source.is_empty()
	if blocked:began=-1
	if command=="":alarm=snapshot.get("eggTimer") if snapshot.get("eggTimer") else {}

func rejected(id: String,_message: String) -> void:
	if id==command:
		command=""
		began=-1
		refresh(game.latest_snapshot)

func accepted(id: String,result: Dictionary) -> void:
	if id==command:
		command=""
		alarm=result.eggTimer if result.get("eggTimer") else {}

func send(operation: String,body: Dictionary) -> void:
	command=game.realtime.send_command(operation,venue,body)

func clear_timer() -> void:
	if command=="" and alarm:send("timer.clear",{"grip":alarm.grip})

# Two logical pixels per detent. Keep five-second adjustments across the
# whole normal grill range. The full hour fits above the idle floor timer.
static func wind(distance: float) -> int:
	var tick:=clampi(roundi(distance/2.),0,218)
	if tick<=60:return tick
	if tick<=168:return 60+(tick-60)*5
	return 600+(tick-168)*60

func _gui_input(event: InputEvent) -> void:
	if blocked:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and idle and command=="":
			grip=Crypto.new().generate_random_bytes(12).hex_encode()
			began=Time.get_ticks_msec()
			seconds=0
			from_y=event.position.y
			send("timer.wind",{"grip":grip})
		elif not event.pressed and began>=0:
			var wound:=Time.get_ticks_msec()-began>=WIND_MS and seconds>0
			began=-1
			if not wound:hint_until=Time.get_ticks_msec()+1700
			send("timer.set" if wound else "timer.clear",{"grip":grip,"seconds":seconds})
		accept_event()
	elif event is InputEventMouseMotion and began>=0:
		var next:=wind(from_y-event.position.y)
		if next!=seconds:game.sound.play_effect("wind")
		seconds=next
		accept_event()

func _process(_dt: float) -> void:
	if not is_instance_valid(game) or venue!=game.current_shift_id or blocked:
		hide()
		return
	var now:=Time.get_ticks_msec()
	var epoch:=now+offset
	if began>=0 and now-began>=29500:began=-1
	next_due=int(alarm.dueAt) if alarm.get("dueAt") else 0
	if alarm:
		if next_due>0 and epoch>=next_due:
			if epoch>next_due+5000:alarm={}
			elif ringing!=alarm.grip:
				ringing=alarm.grip
				game.sound.play_effect("timer")
		elif next_due==0 and epoch-int(alarm.windingAt)>30000:alarm={}
	idle=not alarm and began<0
	var grill: bool=is_instance_valid(game.activity_window) and is_instance_valid(game.activity_window.workspace) and game.activity_window.workspace.has_method("sync_grill") and game.activity_window.workspace._game.get("kind")=="sear"
	if began<0:position=Vector2(30,674) if grill else Vector2(18,460)
	if is_instance_valid(game.staff_hub):
		var drill=game.staff_hub.drills
		grill=is_instance_valid(drill) and drill.kind=="sear"
	var modal:=is_instance_valid(game.staff_hub) or is_instance_valid(game.menu_window) or is_instance_valid(game.care_window) or is_instance_valid(game.activity_window)
	visible=grill or (not modal and not is_instance_valid(game.portion_board)) or not idle
	if not visible:return
	short=idle and not grill and now>=hint_until
	size.y=54 if short else 149
	stop.visible=not idle and began<0 and next_due>epoch and (manager or alarm.get("worker")==worker)
	mouse_default_cursor_shape=CURSOR_VSIZE if idle or began>=0 else CURSOR_ARROW
	queue_redraw()

func line_text(caption: String,y: int,pt: int,color: Color,left:=6,width:=207) -> void:
	draw_string(time_font if pt>20 else body_font,Vector2(left,y),caption,HORIZONTAL_ALIGNMENT_CENTER,width,pt,color)

func _draw() -> void:
	var now:=Time.get_ticks_msec()
	var left:=maxi(0,ceili((next_due-now-offset)/1000.))
	var finished:=not alarm.is_empty() and next_due>0 and left==0
	var accent:=GOLD if finished or began>=0 else MINT
	draw_style_box(UI.box(Color("10374b"),accent,20,2),Rect2(Vector2.ZERO,size))
	draw_arc(Vector2(25,26),10,0,TAU,24,accent,2,true)
	draw_line(Vector2(25,19),Vector2(25,26),accent,2)
	draw_line(Vector2(25,26),Vector2(30,28),accent,2)
	draw_line(Vector2(21,12),Vector2(29,12),accent,3)
	line_text("Egg timer",32,17,Color.WHITE,41,100)
	if short:
		line_text("↕",35,23,accent,164,34)
		return
	draw_style_box(UI.box(FACE,FACE,10),Rect2(12,45,195,55))
	var value:=seconds if began>=0 else left
	line_text("%02d:%02d"%[floori(value/60.),value%60],87,42,accent)
	var hint:="Hold and drag ↑   ·   2s"
	if began>=0:
		var fraction:=clampf((now-began)/float(WIND_MS),0.,1.)
		draw_rect(Rect2(19,104,181*fraction,4),GOLD)
		hint="Drag up to add time" if seconds==0 else "Release to start" if fraction>=1 else "Keep holding…"
	elif finished:hint="Time’s up!"
	elif alarm:hint=("Set by " if next_due else "Winding…  ")+str(alarm.name).left(15)
	elif command:hint="Setting timer…"
	line_text(hint,132,15,accent)
