extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Point, click or press 1–3 to signal. A reply comes only from a present server.
const UI=preload("res://scripts/atlas_ui.gd")
const LABELS:=["Wave","Excuse me","Need help"]
const NOTES:=["When free","Soon","Urgent"]
const COLORS:=[Color("93e3cd"),Color("ffcf7d"),Color("ff937e")]
var trigger:Button
var wheel:=Control.new()
var selected:=0
var state:Dictionary={}
signal requested(level:int)

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter=MOUSE_FILTER_IGNORE
	trigger=UI.button(self,Rect2(0,0,200,37),Bindings.hint("Call server    [R]"),toggle,15)
	trigger.focus_mode=FOCUS_NONE
	trigger.set_anchors_preset(PRESET_BOTTOM_LEFT)
	trigger.offset_left=18
	trigger.offset_top=-103
	trigger.offset_bottom=-64
	trigger.offset_right=212
	UI.skin(trigger,Color("211c19d6"),Color.TRANSPARENT,Color("453524"),16)
	add_child(wheel)
	wheel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	wheel.mouse_filter=MOUSE_FILTER_STOP
	wheel.draw.connect(draw_wheel)
	wheel.gui_input.connect(handle)
	wheel.hide()

func sync(allowed:bool,call:Dictionary) -> void:
	visible=allowed
	if not allowed:
		wheel.hide()
		return
	if state==call:return
	state=call
	var title:=Bindings.hint("Call server    [R]")
	if state:
		title="Here to help" if state.has("answered") else LABELS[int(state.level)-1]+"   ·   Calling"
	trigger.text=title
	trigger.tooltip_text=state.get("by","")
	trigger.disabled=state.has("answered")
	wheel.queue_redraw()

func toggle() -> void:
	if not visible or trigger.disabled:return
	wheel.visible=not wheel.visible
	if wheel.visible:
		selected=0
		wheel.move_to_front()
		wheel.queue_redraw()

func _input(event:InputEvent) -> void:
	if not visible or not wheel.visible or not event is InputEventKey or not event.pressed or event.echo:return
	if Bindings.code(event) in [KEY_ESCAPE,KEY_R]:wheel.hide()
	elif event.keycode in [KEY_1,KEY_2,KEY_3]:send(event.keycode-KEY_1+1)
	elif event.keycode in [KEY_LEFT,KEY_RIGHT]:
		selected=wrapi(selected+(1 if event.keycode==KEY_RIGHT else -1),1,4)
		wheel.queue_redraw()
	elif event.keycode in [KEY_ENTER,KEY_SPACE]:send(selected)
	else:return
	get_viewport().set_input_as_handled()

func send(level:int) -> void:
	wheel.hide()
	if level or state:requested.emit(level)

func handle(event:InputEvent) -> void:
	if not event is InputEventMouse:return
	var p:Vector2=(event.position-size*.5)/scale_for_size()
	var choice:=0
	if p.length()>54. and p.length()<=203.:
		choice=1+int(floor(fposmod(p.angle()+PI*.5+PI/3.,TAU)/(TAU/3.)))
	if choice!=selected:
		selected=choice
		wheel.queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		wheel.accept_event()
		if event.button_index==MOUSE_BUTTON_LEFT and p.length()<=203.:send(choice)
		else:wheel.hide()

func scale_for_size() -> float:
	return maxf(.4,minf(1.,minf(size.x,size.y)/444.))

func label_at(at:Vector2,text:String,pt:int,tint:Color) -> void:
	var font:=UI.font(710)
	wheel.draw_string(font,at+Vector2(-font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x*.5,pt*.34),text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,tint)

func draw_wheel() -> void:
	wheel.draw_rect(Rect2(Vector2.ZERO,size),Color("100f1c61"))
	wheel.draw_set_transform(size*.5,0.,Vector2.ONE*scale_for_size())
	for i in 3:
		var mid:=-PI*.5+i*TAU/3.
		var a:=mid-PI/3.+.018
		var b:=mid+PI/3.-.018
		var tint:Color=COLORS[i]
		var hot:=selected==i+1
		var points:=PackedVector2Array()
		for j in 55:points.append(Vector2.from_angle(lerpf(a,b,j/54.))*(201 if hot else 195))
		for j in 31:points.append(Vector2.from_angle(lerpf(b,a,j/30.))*56.)
		wheel.draw_colored_polygon(points,Color("192733").lerp(tint,.26 if hot else .04))
		wheel.draw_arc(Vector2.ZERO,198. if hot else 192.,a,b,56,tint,6. if hot else 3.,true)
		var center:=Vector2.from_angle(mid)*128.
		for j in i+1:
			wheel.draw_arc(center+Vector2(0,-22),7+j*6,PI*1.12,PI*1.88,21,tint,3.,true)
		label_at(center,LABELS[i],20,Color("fff1db"))
		label_at(center+Vector2(0,23),NOTES[i],15,tint)
	wheel.draw_circle(Vector2.ZERO,51.,Color("211d25"))
	label_at(Vector2.ZERO,"Cancel call" if state else "Close",15,Color("ffd992"))
	wheel.draw_set_transform(Vector2.ZERO)
