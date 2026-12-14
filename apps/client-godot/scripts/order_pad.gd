extends Control
## Live table conversation. Never draw the requested item and its answer
## buttons together. Only the server evaluates the response.
signal played(inputs: Array)
const UI=preload("res://scripts/atlas_ui.gd")
const Food=preload("res://scripts/menu_editor.gd")
const Side=preload("res://scripts/side_plate.gd")
const Voice=preload("res://scripts/guest_voice.gd")
const Seat=preload("res://scripts/serving_diner.gd")
const INK:=Color("103e5d")
const GREEN:=Color("007d7f")
const MID:=Color("496c80")
const PALE:=Color("e3f2f6")
const WHITE:=Color("fbfeff")
const GOLD:=Color("ffcd75")
const MINT:=Color("b6eedc")
const LIME:=Color("bbee68")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const EXAMPLES:=[
	"“Welcome in! How’s your day?”","“Hungry enough to take on our chef?”",
	"“What can I get you?”","“Welcome. May I offer you a drink?”"]
const TONE_ICONS:=["chat","guest","clock","server"]
const PARTS:={"drink":"drink","refill":"refill","starter":"appetizer","main":"main course","side":"side","dessert":"dessert"}
const LAST_FADE_MS:=620.

class Diner:
	extends "res://scripts/career_portrait.gd"
	var gesture: String
	var since:=0.
	var wary:=false
	func react(kind: String) -> void:
		gesture=kind
		since=elapsed
	func _process(delta: float) -> void:
		super._process(delta)
		if actor and wary:actor.rotation.y-=.8
		if actor and gesture:actor.react(gesture,elapsed-since)

var order: Dictionary
var instruction: String
var diner: Diner
var choices: Array[Button]=[]
var modifiers: Array[Button]=[]
var send: Button
var laugh: Button
var laugh_meter: ColorRect
var laugh_result: Label
var speech: Panel
var quote: Label
var words: PackedStringArray
var spoken: Array[Label]=[]
var speaker: Voice
var cadence:=0.
var time_bar: ColorRect
var start_ms:=-1
var laugh_ms:=-1
var item:=-1
var change:=-1
var listening:=false
var finished:=false

func panel(parent: Control,rect: Rect2,tint: Color,radius:=25) -> Panel:
	var box:=Panel.new()
	box.mouse_filter=MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",UI.box(tint,Color.TRANSPARENT,radius))
	UI.place(parent,box,rect)
	return box

func button(rect: Rect2,caption: String,call: Callable,pt:=19) -> Button:
	var b:=UI.button(self,rect,caption,call,pt)
	b.focus_mode=FOCUS_NONE
	for mode in ["font_color","font_hover_color","font_pressed_color"]:b.add_theme_color_override(mode,INK)
	b.add_theme_color_override("font_disabled_color",MID)
	UI.skin(b,PALE,Color.TRANSPARENT,Color("d2efed"),20)
	return b

func setup(data: Dictionary,style: Dictionary) -> void:
	order=data
	clip_contents=true
	set_process(false)
	set_process_input(false)
	portrait(style)
	if order.part=="tone":
		instruction="Choose a greeting for this table."
		greet()
		return
	instruction="Listen, then enter their "+PARTS[order.part]+"."
	laugh=button(Rect2(263,385,288,64),"Laugh   ·   Space",join_in,21)
	laugh.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	laugh.hide()
	UI.skin(laugh,GOLD,INK,Color("ffe49d"),29)
	UI.block(laugh,Rect2(44,50,200,4),Color("edb153"))
	laugh_meter=UI.block(laugh,Rect2(44,50,200,4),INK)
	laugh_result=UI.text(self,Rect2(263,384,302,64),"",18,GREEN,740,CENTER)
	if order.seen:
		show_menu()
		return
	speech=panel(self,Rect2(265,14,686,345),PALE,32)
	var tail:=Polygon2D.new()
	tail.color=PALE
	tail.polygon=PackedVector2Array([Vector2(3,132),Vector2(-24,144),Vector2(3,162)])
	speech.add_child(tail)
	UI.text(speech,Rect2(32,18,620,46),"LISTEN   /   "+str(PARTS[order.part]).to_upper(),17,GREEN,820)
	quote=UI.text(speech,Rect2(35,61,616,203),"",29,INK,700,HORIZONTAL_ALIGNMENT_LEFT,true)
	quote.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	UI.block(speech,Rect2(35,272,616,5),Color("c8dbe2"))
	time_bar=UI.block(speech,Rect2(35,272,616,5),GREEN)
	UI.text(speech,Rect2(34,282,623,48),"Remember it. The menu opens when the words fade.",18,MID,630)
	# Let the reaction register before the first drink. Measure from the
	# first displayed words, independent of the server's tick and latency.
	if order.part=="drink" and order.reaction:
		quote.text=order.reaction
		diner.react({"They light up.":"proud","They look away.":"turn"}.get(order.reaction,"nod"))
		await get_tree().create_timer(.8).timeout
		if not is_inside_tree() or not is_visible_in_tree():return
	quote.text=""
	quote.hide()
	speaker=Voice.new()
	add_child(speaker)
	if not speaker.prepare(order):
		speaker.free()
		speaker=null
	else:
		visibility_changed.connect(func():
			if not is_visible_in_tree() and speaker:speaker.stop())
	prepare_words()
	listening=true
	set_process(true)
	set_process_input(true)

func prepare_words() -> void:
	# Reserve each word's place so the remaining words never jump on wrap
	# or slide backwards when the beginning of the sentence disappears.
	words=("“"+str(order.line).strip_edges()+"”").split(" ",false)
	var tail:=minf(LAST_FADE_MS,float(order.readMs)*.65)
	cadence=(float(order.readMs)-tail)/words.size()
	var face:=UI.font(760,true)
	var x:=0.
	var y:=0.
	var gap:=face.get_string_size(" ",HORIZONTAL_ALIGNMENT_LEFT,-1,35).x
	for word in words:
		var w:=ceilf(face.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,35).x)
		if x+w>612.:
			x=0.
			y+=50.
		var label:=UI.text(speech,Rect2(35+x,y,w+4,50),"",35,INK,760,HORIZONTAL_ALIGNMENT_LEFT,true)
		label.add_theme_font_override("font",face)
		label.hide()
		spoken.append(label)
		x+=w+gap
	for label in spoken:label.position.y+=137.-y*.5

func speak(ms: int) -> void:
	# The last word has its own tail. Earlier words overlap for less than
	# one beat, so the reader sees at most a pair, even on the longest line.
	if speaker:speaker.at_time(ms)
	for i in spoken.size():
		var start:=speaker.word_starts[i] if speaker else i*cadence
		var age:=ms-start
		var last:=i==spoken.size()-1
		var beat:=cadence
		var fade:=float(order.readMs)-words.size()*cadence if last else cadence*.87
		if speaker:
			if last:
				beat=minf(cadence,(float(order.readMs)-start)*.6)
				fade=float(order.readMs)-start-beat
			else:
				beat=speaker.word_starts[i+1]-start
				var following:=speaker.word_starts[i+2] if i+2<spoken.size() else float(order.readMs)
				fade=minf(cadence,following-speaker.word_starts[i+1])*.87
		var word:=spoken[i]
		if age<0. or age>=beat+fade:
			if word.visible:
				word.text=""
				word.hide()
			continue
		if not word.visible:
			word.text=words[i]
			word.show()
		word.modulate.a=smoothstep(0.,minf(60.,beat*.2),age)*(1.-smoothstep(beat,beat+fade,age))

func portrait(style: Dictionary) -> void:
	var tile:=panel(self,Rect2(5,13,235,435),INK,30)
	panel(tile,Rect2(10,55,215,215),Color("246482"),108)
	var guest:Dictionary=order.get("speaker",{})
	if guest.is_empty():
		UI.text(tile,Rect2(10,5,215,43),str(order.table).to_upper(),18,GOLD,800,CENTER)
	else:
		UI.text(tile,Rect2(11,2,213,47),"%s  ·  %s"%[order.table,guest.label],18,GOLD,820,CENTER)
		var bench:=Control.new()
		bench.mouse_filter=MOUSE_FILTER_IGNORE
		UI.place(tile,bench,Rect2(3,264,229,51))
		var diners:Array=order.get("diners",[])
		if diners.is_empty():diners=[guest]
		bench.draw.connect(func():
			var gap:=minf(47.,217./diners.size())
			for i in diners.size():
				var point:=Vector2(114.5+gap*(i-.5*(diners.size()-1)),25)
				var active:bool=diners[i].seat==guest.seat
				if active:bench.draw_circle(point,22.,GOLD,true,-1,true)
				Seat.draw(bench,point,diners[i],.47 if active else .32))
		bench.z_index=1
	diner=Diner.new()
	UI.place(tile,diner,Rect2(4,48,227,273))
	if not guest.is_empty():style=style.merged({"primary":str(guest.color).trim_prefix("#")},true)
	var outfit: Dictionary={"creator":style,"accessories":["earring-pair"] if style.get("earrings") else []}
	diner.setup(outfit)
	var camera:=diner.surface.get_camera_3d()
	camera.size=1.07
	camera.position.y=1.64
	var feedback: String=order.get("reaction","")
	diner.wary=feedback=="They look away."
	var accent:=MINT if feedback=="They light up." else Color("ffbfa8") if feedback=="They look away." else PALE
	var card:=panel(tile,Rect2(8,315,219,112),accent,24)
	var tone: String=order.get("tone","")
	UI.text(card,Rect2(6,10,207,33),tone.to_upper() if tone else "UP NEXT",15,INK,850,CENTER)
	var note:=UI.text(card,Rect2(6,39,207,58),feedback if feedback else "Listen once. Remember the order.",18,INK,750,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func greet() -> void:
	var cue:=panel(self,Rect2(263,13,689,118),INK)
	UI.text(cue,Rect2(23,8,645,34),"CHOOSE YOUR TONE   ·   IT LASTS THE WHOLE MEAL",16,GOLD,790)
	var clue:=UI.text(cue,Rect2(23,40,645,65),order.clue,22,WHITE,700)
	clue.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	for i in 4:
		var b:=button(Rect2(263+i%2*351,145+floori(i/2.)*157,337,145),"",commit_tone.bind(i))
		choices.append(b)
		var icon:=panel(b,Rect2(17,14,49,49),[MINT,GOLD,Color("c4e4fe"),Color("e4d7ff")][i],25)
		UI.mark(icon,TONE_ICONS[i],10,10,29,INK)
		UI.text(b,Rect2(78,13,242,49),order.choices[i],23,INK,830)
		var example:=UI.text(b,Rect2(19,65,302,68),EXAMPLES[i],18,MID,630)
		example.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func commit_tone(index: int) -> void:
	if finished:return
	item=index
	select(choices,item)
	submit()

func _process(_delta: float) -> void:
	if finished or not is_visible_in_tree():return
	if start_ms<0:start_ms=Time.get_ticks_msec()
	var ms:=Time.get_ticks_msec()-start_ms
	if listening:
		var duration:=maxi(1,int(order.readMs))
		var remaining:=clampf(1.-float(ms)/duration,0.,1.)
		time_bar.size.x=616*remaining
		speak(ms)
		if ms>=duration:
			listening=false
			if speaker:
				speaker.stop()
				speaker.queue_free()
				speaker=null
			words.clear()
			spoken.clear()
			speech.hide()
			speech.queue_free()
			show_menu()
	if int(order.laughAtMs)>0 and laugh_ms<0:
		if in_window(ms):
			if not laugh.visible:
				laugh.show()
				diner.react("proud")
				get_tree().call_group("rro_audio","play_effect","paper")
			laugh.pivot_offset=laugh.size*.5
			laugh.scale=Vector2.ONE*(1.+.037*sin(ms*.018))
			laugh_meter.size.x=200.*(1.-float(ms-int(order.laughAtMs))/int(order.laughWindowMs))
		elif laugh.visible:
			laugh.hide()
			laugh_result.text="The moment passed."
			laugh_result.add_theme_color_override("font_color",MID)
	if not listening and (laugh_ms>=0 or int(order.laughAtMs)==0 or ms>=order.laughAtMs+order.laughWindowMs):
		set_process(false)
		set_process_input(false)

func in_window(ms: int) -> bool:
	return int(order.laughAtMs)>0 and ms>=order.laughAtMs and ms<order.laughAtMs+order.laughWindowMs

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not laugh.visible:return
	var focus:=get_viewport().gui_get_focus_owner()
	if focus is TextEdit or focus is LineEdit:return
	if event is InputEventKey and event.keycode==KEY_SPACE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		join_in()

func join_in() -> void:
	var ms:=Time.get_ticks_msec()-start_ms
	if finished or order.seen or laugh_ms>=0 or not laugh.visible or not in_window(ms):return
	laugh_ms=ms
	laugh.hide()
	laugh_result.text="You laughed together."
	diner.react("nod")
	get_tree().call_group("rro_audio","play_effect","credit")

func show_menu() -> void:
	UI.text(self,Rect2(265,4,686,51),"Which "+PARTS[order.part]+" did they want?",25,INK,830)
	var count: int=order.choices.size()
	var width:=minf(290.,(688.-(count-1)*9.)/count)
	var detail: bool=not order.modifiers.is_empty()
	var h:=194 if detail else 294
	for i in count:
		var x:=607.+(i-.5*(count-1))*(width+9.)
		var b:=button(Rect2(x-width*.5,62,width,h),"",choose.bind(i,false))
		choices.append(b)
		var id: String=order.ids[i]
		var art
		var extent:=minf(112. if detail else 171.,width-16.)
		if order.part=="side":
			art=Side.new()
			art.dish=id
			UI.place(b,art,Rect2((width-extent)*.5,(h-61-extent)*.5,extent,extent))
		else:
			var drink: bool=order.part in ["drink","refill"]
			if drink:
				art=Food.Glass.new()
				art.drink=id
			else:
				art=Food.Plate.new()
				art.dish=id
				# Appetizers and sides have their own order. Never add a
				# tomato starter to the onion steak on the dinner pad.
				art.paired=false
			var span:=80. if drink else 100.
			UI.place(b,art,Rect2((width-extent)*.5,(h-61-extent)*.5,span,span))
			art.scale=Vector2.ONE*extent/span
		art.mouse_filter=MOUSE_FILTER_IGNORE
		var name_tag:=UI.text(b,Rect2(6,h-68,width-12,57),order.choices[i],17 if count>3 else 20,INK,770,CENTER)
		name_tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if detail:
		var cue: String=order.get("prompt","How many plates?" if order.modifiers.size()==2 else "How would they like it cooked?")
		UI.text(self,Rect2(266,266,685,35),cue,17,MID,710)
		var n: int=order.modifiers.size()
		var slot:=(688.-(n-1)*9.)/n
		for i in n:
			var b:=button(Rect2(263+(slot+9)*i,308,slot,57),"",choose.bind(i,true))
			var tag:=UI.text(b,Rect2(5,0,slot-10,57),order.modifiers[i],17,INK,740,CENTER)
			tag.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			modifiers.append(b)
	send=button(Rect2(628,385,324,64),"Confirm "+PARTS[order.part],submit,20)
	UI.skin(send,LIME,Color.TRANSPARENT,Color("caf487"),28)
	send.add_theme_stylebox_override("disabled",UI.box(PALE,Color.TRANSPARENT,28))
	send.disabled=true

func choose(index: int,detail: bool) -> void:
	if finished or listening:return
	if detail:
		change=index
		select(modifiers,change)
	else:
		item=index
		select(choices,item)
	send.disabled=item<0 or (not modifiers.is_empty() and change<0)
	get_tree().call_group("rro_audio","play_effect","paper")

func select(group: Array[Button],index: int) -> void:
	for i in group.size():
		var b:=group[i]
		if index==i:
			UI.skin(b,MINT,GREEN,MINT,20)
			for key in ["normal","hover","pressed"]:b.add_theme_stylebox_override(key,UI.box(MINT,GREEN,20,3))
		else:UI.skin(b,PALE,Color.TRANSPARENT,Color("d2efed"),20)

func submit() -> void:
	if finished or item<0 or (not modifiers.is_empty() and change<0):return
	finished=true
	set_process(false)
	set_process_input(false)
	for b in choices+modifiers:b.disabled=true
	if send:send.disabled=true
	if laugh:laugh.hide()
	get_tree().call_group("rro_audio","play_effect","paper")
	played.emit([item,change,laugh_ms])
