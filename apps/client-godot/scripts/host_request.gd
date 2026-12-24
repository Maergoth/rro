extends Panel
## A guest’s question and any table change stay inside the existing escort.
## The deadline and outcome come from the server, including on reconnect.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("102c39f8")
const GOLD:=Color("f3c779")
const SEA:=Color("95e2cc")
var heading:Label
var speech:Label
var remaining:Label
var meter:ColorRect
var options:Array[Button]=[]
var deadline:=0
var selected:=false
var submit:Callable

func setup(host:Control,plan:Dictionary,send:Callable) -> void:
	submit=send
	var move:Dictionary=plan.get("move",{})
	var q:Dictionary=plan.get("question",{})
	var replies:Array=["Follow me to "+str(move.get("table","")),"Stay at "+str(plan.table)] if move else q.answers
	var height:=196.+replies.size()*68.
	UI.place(host,self,Rect2(404,(900.-height)*.5,792,height))
	add_theme_stylebox_override("panel",UI.box(INK,Color("416574"),21,1))
	heading=UI.text(self,Rect2(32,18,582,36),"Table change   ·   "+str(plan.table) if move else "A guest asks   ·   Party of %d"%int(plan.guests),21,GOLD,810)
	remaining=UI.text(self,Rect2(597,18,163,36),"",19,GOLD,720,HORIZONTAL_ALIGNMENT_RIGHT)
	speech=UI.text(self,Rect2(32,60,728,85),str(move.reason if move else q.prompt),25,UI.PAPER,680)
	speech.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	speech.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	UI.block(self,Rect2(32,151,728,4),Color("48626c"))
	meter=UI.block(self,Rect2(32,151,728,4),SEA)
	deadline=int(q.get("until",0))
	for i in replies.size():
		var button:=UI.button(self,Rect2(32,172+i*68.,728,58),"%d    %s"%[i+1,replies[i]],_select.bind(i),19)
		UI.skin(button,Color("0d424a"),Color("44777b"),Color("116b6f"),13)
		options.append(button)
	options[0].grab_focus()

func _select(index:int) -> void:
	if selected:return
	selected=true
	for button in options:button.disabled=true
	submit.call(index)

func answer(reply:Dictionary,next:Callable) -> void:
	deadline=0
	for button in options:button.hide()
	options.clear()
	heading.text="Thanks for helping!" if reply.correct else "Time’s up" if reply.late else "Try this answer next time"
	remaining.text="Answer  +4" if reply.correct else "" if reply.late else "Answer  −3"
	meter.color=SEA if reply.correct else GOLD
	meter.size.x=728.
	speech.text=reply.answer
	var advance:=UI.button(self,Rect2(32,177,728,56),"Choose a table    E",_select.bind(0),20)
	UI.skin(advance,Color("0d5657"),Color("44777b"),Color("116b6f"),13)
	options.append(advance)
	submit=func(_i:int):next.call()
	selected=false
	advance.grab_focus()
	size.y=261.
	position.y=(900.-size.y)*.5

func update_time(now:int) -> void:
	if selected or not deadline:return
	var ms:=maxi(0,deadline-now)
	remaining.text="%d s"%ceili(ms*.001)
	meter.size.x=728.*clampf(ms/12000.,0.,1.)
	meter.color=GOLD if ms<=3000 else SEA
	if not ms:_select(-1)

func key(event:InputEventKey,hud) -> void:
	var i:int=int(event.keycode)-KEY_1
	if i>=0 and i<options.size() and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		_select(i)
	elif not selected:hud._menu_key(event,options)
