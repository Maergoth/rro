extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## The guest previews each line with their expression. Send both choices
## together so stepping away halfway through never claims the tip.
signal line_chosen(count:int)
signal completed(picks:Array)
const UI=preload("res://scripts/atlas_ui.gd")
const Voice=preload("res://scripts/guest_voice.gd")
const INK:=Color("103e5d")
const SEA:=Color("007d7f")
const LINES:={
	"warm":"“I’m glad you’re here!”",
	"playful":"“Dessert first today?”",
	"direct":"“I’ll bring some water.”",
	"formal":"“May I take your coats?”"}
var pad
var approaches:Array
var choices:Array[Button]=[]
var picks:Array=[]
var rapport:=50
var preview:=-1
var last:=-1
var face:ShaderMaterial
var expression:Tween
var hint:Label

func _exit_tree() -> void:
	if expression:expression.kill()
	if hint and face:face.set_shader_parameter("displeasure",0.)

func _align() -> void:
	var fit:=minf(1.,minf((pad.size.x-24.)/788.,pad.size.y*.30/188.))
	scale=Vector2.ONE*fit
	position=Vector2((pad.size.x-788.*fit)*.5,pad.size.y-188.*fit-24.).round()

func setup(owner_pad,data:Dictionary) -> void:
	pad=owner_pad
	approaches=data.approaches
	if pad.tableside:
		face=pad.tableside.activity.greeting_face
		face.set_shader_parameter("displeasure",0.)
		size=Vector2(788,188)
		hint=UI.text(self,Rect2(151,0,486,38),"Choose two lines   ·   Hover or use the arrow keys",18,UI.PAPER,730,HORIZONTAL_ALIGNMENT_CENTER)
		hint.add_theme_stylebox_override("normal",UI.box(Color("0e3042ef"),Color.TRANSPARENT,15))
		pad.resized.connect(_align)
		_align()
	else:
		for paint in pad.diner.renderer.contours:
			if paint.get_shader_parameter("portrait"):
				face=paint
				face.set_shader_parameter("displeasure",0.)
				break
	for i in approaches.size():
		var rect:=Rect2((i%2)*400,48+floori(i*.5)*74,388,64) if hint else Rect2(0,13+i*113,551,96)
		var b:=UI.button(self,rect,"",pick.bind(i))
		b.focus_mode=FOCUS_NONE
		b.mouse_entered.connect(_preview.bind(i))
		b.mouse_exited.connect(_leave.bind(i))
		choices.append(b)
		var key:Panel=pad.panel(b,Rect2(10,10,44,44) if hint else Rect2(23,26,44,44),INK,15)
		var num:=UI.text(key,Rect2(0,0,44,44),str(i+1),20,Color.WHITE,820,HORIZONTAL_ALIGNMENT_CENTER)
		b.set_meta("number",num)
		UI.text(b,Rect2(64,0,316,64) if hint else Rect2(89,12,452,72),LINES[approaches[i].id],21 if hint else 23,INK,740)
	_refresh()

func _expression(mood:int) -> void:
	if expression:expression.kill()
	if face:
		expression=create_tween()
		expression.tween_property(face,"shader_parameter/displeasure",-signi(mood)*.95,.12)
	if pad.diner:pad.diner.wary=mood<0
	elif pad.tableside.focus.address:pad.tableside.focus.address.reaction=signi(mood)

func _preview(i:int) -> void:
	if choices[i].disabled or preview==i or pad.finished:return
	preview=i
	_expression(int(approaches[i].preference))
	_refresh()

func _leave(i:int) -> void:
	if preview!=i or pad.finished:return
	preview=-1
	_expression(int(approaches[last].preference) if last>=0 else 0)
	_refresh()

func _refresh() -> void:
	for i in choices.size():
		var b:=choices[i]
		if not b.disabled:
			var bg:=Color("dcf6ef") if i==preview else Color("e3f2f6")
			UI.skin(b,bg,SEA if i==preview else Color.TRANSPARENT,bg,20)
		elif approaches[i].id in picks:
			b.get_meta("number").text="✓"
			b.add_theme_stylebox_override("disabled",UI.box(Color("c8ede9"),SEA,20,2))
		else:
			b.modulate.a=.48

func pick(i:int) -> void:
	if pad.finished or choices[i].disabled:return
	var choice:Dictionary=approaches[i]
	picks.append(choice.id)
	line_chosen.emit(picks.size())
	rapport+=signi(int(choice.preference))*12
	last=i
	preview=-1
	choices[i].disabled=true
	if picks.size()==1:
		_expression(int(choice.preference))
		if hint:hint.text="Choose one more line"
		else:pad.diner.react("nod" if choice.preference>0 else "turn")
		_refresh()
		return
	for b in choices:b.disabled=true
	_refresh()
	show_result(rapport)
	_reply()
	completed.emit(picks.duplicate())

func show_result(total:int) -> void:
	rapport=total
	var mood:=signi(total-50)
	_expression(mood)
	if hint:hint.hide()
	else:pad.diner.react("proud" if mood>0 else "turn" if mood<0 else "nod")

func _reply() -> void:
	var voice:=Voice.new()
	add_child(voice)
	var line:="Thanks." if rapport>=65 else "Um…" if rapport<=35 else "Let me see…"
	if voice.prepare({"voice":pad.order.get("voice",""),"stockVoice":pad.order.get("stockVoice",""),"line":line}):
		voice.finished.connect(voice.queue_free)
		voice.at_time(0)
	else:voice.queue_free()

func _input(event:InputEvent) -> void:
	if pad.finished or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:return
	if event.keycode>=KEY_1 and event.keycode<=KEY_4:
		pick(event.keycode-KEY_1)
	elif event.keycode in [KEY_LEFT,KEY_UP,KEY_RIGHT,KEY_DOWN]:
		var direction:=1 if event.keycode in [KEY_RIGHT,KEY_DOWN] else -1
		var i:=preview if preview>=0 else (-1 if direction==1 else 0)
		for step in choices.size():
			i=posmod(i+direction,choices.size())
			if not choices[i].disabled:
				_preview(i)
				break
	elif Bindings.code(event) in [KEY_E,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE] and preview>=0:pick(preview)
	else:return
	get_viewport().set_input_as_handled()
