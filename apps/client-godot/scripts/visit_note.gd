extends Panel
const Bindings=preload("res://scripts/control_bindings.gd")
## A reading is a sample taken on arrival. Only perception supplies ongoing notices.
const UI=preload("res://scripts/atlas_ui.gd")
const Round=preload("res://scripts/activity_round.gd")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const PAGE_SIZE:=6
var game
var caption: Label
var alert: Label
var refunds: Label
var action: Button
var reading: Dictionary={}
var dismissed:=""
var pan_buttons: Dictionary={}
var grill_buttons: Dictionary={}
var cards: Dictionary={}
var pan_sample:=-1
var page:=0
var previous: Button
var forward: Button

# The color is a snapshot of the crust at inspection time. Never animate it
# toward the target or reveal its progress after walking away.
class PanSketch:
	extends Control
	var crust:=Color("de6960")
	func _draw() -> void:
		var center:=Vector2(20,23)
		draw_line(center,Vector2(41,2),Color("adcaca"),7,true)
		draw_circle(center,19,Color("adcaca"),true,-1,true)
		draw_circle(center,16.5,Color("0e2336"),true,-1,true)
		draw_set_transform(center,-.51)
		draw_style_box(UI.box(crust,Color("eac28e"),8),Rect2(-12,-9,24,18))
		for x in [-6,0,6]:
			draw_line(Vector2(x,-6),Vector2(x,6),Color("66291da6"),2,true)
		draw_set_transform(Vector2.ZERO)
		draw_arc(center,22,.1*PI,.9*PI,16,Color("ffc167"),2.5,true)

func setup(host) -> void:
	game=host
	add_theme_stylebox_override("panel",UI.box(Color("103448f5"),UI.MINT,25,2))
	caption=UI.text(self,Rect2(),"",17,UI.PAPER,710)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refunds=UI.text(self,Rect2(),"",16,UI.GOLD,710)
	refunds.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	refunds.hide()
	alert=UI.text(self,Rect2(),"",16,UI.GOLD,750,CENTER)
	alert.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	alert.hide()
	action=UI.button(self,Rect2(),"",respond,16)
	UI.skin(action,Color("167163"),UI.MINT,Color("218979"),20)
	previous=UI.button(self,Rect2(8,4,57,30),"‹",change_page.bind(-1),21)
	forward=UI.button(self,Rect2(8,4,57,30),"›",change_page.bind(1),21)
	previous.tooltip_text="Previous six pans"
	forward.tooltip_text="Next six pans"
	get_parent().resized.connect(arrange)
	arrange()
	hide()

func arrange() -> void:
	var area: Vector2=get_parent().size
	var head:=38 if cards else 64
	var count:=cards.size()
	var width:=minf(area.x-28,clampf(count*256,590,850))
	if (alert.visible or refunds.visible) and not cards:width=minf(850,area.x-28)
	var receipt:=0
	if refunds.visible:
		refunds.position=Vector2(20,head-6)
		refunds.size.x=width-40
		receipt=refunds.get_line_count()*(refunds.get_line_height()+4)+8
		refunds.size.y=receipt-8
	var notices:=0
	if cards:notices=50
	elif alert.visible:
		notices=32 if alert.text.length()<49 else 56
		if width<700 and alert.text.length()>100:notices=76
	var rows:=2 if count>4 else 1
	size=Vector2(width,head+receipt+notices+(102*rows+6 if cards else 0))
	position=Vector2((area.x-size.x)*.5,area.y-73-size.y).round()
	caption.position=Vector2(20,0)
	caption.size=Vector2(size.x-(175 if action.visible else 40),head)
	caption.horizontal_alignment=CENTER if cards else HORIZONTAL_ALIGNMENT_LEFT
	alert.position=Vector2(14,size.y-notices-4)
	alert.size=Vector2(size.x-28,notices)
	action.position=Vector2(size.x-148,10)
	action.size=Vector2(136,44)
	previous.visible=count>PAGE_SIZE
	forward.visible=count>PAGE_SIZE
	if not cards:return
	if count>PAGE_SIZE:
		forward.position.x=size.x-65
		previous.disabled=page==0
		forward.disabled=(page+1)*PAGE_SIZE>=count
		caption.position.x=68
		caption.size.x=width-136
	var cols:=3 if rows==2 else count
	var span:=floorf((width-16)/cols)
	var index:=-page*PAGE_SIZE-1
	for id in cards:
		index+=1
		var card: Panel=cards[id]
		card.visible=index>=0 and index<PAGE_SIZE
		if not card.visible:continue
		card.position=Vector2(11+(index%cols)*span,head+102*floori(float(index)/cols))
		card.size=Vector2(span-6,96)
		var sketch: Control=card.get_node("Pan")
		sketch.visible=card.size.x>=198
		sketch.position.x=roundf(card.size.x*.5-94)
		var inset:=26 if sketch.visible else 0
		for part in ["Title","Reading"]:
			card.get_node(part).position.x=inset
			card.get_node(part).size.x=card.size.x-inset
		var turn: Button=pan_buttons[id]
		var grill: Button=grill_buttons[id]
		grill.size.x=floorf((card.size.x-20.)*.5)
		grill.position.x=8.
		grill.text="Open grill" if grill.size.x>=90 else "Grill"
		turn.size.x=grill.size.x
		turn.position.x=grill.position.x+grill.size.x+4.
		turn.add_theme_font_size_override("font_size",14 if turn.size.x<90 else 16)

func change_page(direction: int) -> void:
	page=clampi(page+direction,0,maxi(0,ceili(float(cards.size())/PAGE_SIZE)-1))
	update_state(game.latest_snapshot)
	_focus_first()

func key_choices() -> Array:
	if action.visible:return [action]
	var choices:=[]
	for id in cards:
		if cards[id].visible:
			choices.append(grill_buttons[id])
			choices.append(pan_buttons[id])
	return choices+[previous,forward]

func _focus_first() -> void:
	for button in key_choices():
		if button.is_visible_in_tree() and not button.disabled:
			button.grab_focus()
			return

func show_pans(sample: Dictionary) -> void:
	# Leave every pan in its original slot until the next inspection. A
	# double-click after a turn must never land on another cut.
	if pan_sample!=int(sample.get("at",-1)):
		for card in cards.values():
			card.hide()
			card.queue_free()
		cards.clear()
		pan_buttons.clear()
		grill_buttons.clear()
		page=0
		pan_sample=int(sample.get("at",-1))
		for pan in sample.get("pans",[]):
			var card:=Panel.new()
			add_child(card)
			card.add_theme_stylebox_override("panel",UI.box(Color("1d4253"),Color.TRANSPARENT,17))
			var sketch:=PanSketch.new()
			sketch.name="Pan"
			sketch.mouse_filter=MOUSE_FILTER_IGNORE
			match pan.message:
				"Almost ready":sketch.crust=Color("ee9353")
				"Ready to finish":sketch.crust=Color("c5752d")
				"Overdone":sketch.crust=Color("784332")
			UI.place(card,sketch,Rect2(0,3,42,46))
			UI.text(card,Rect2(0,2,0,23),pan.label,16,UI.PAPER,780,CENTER).name="Title"
			var tint: Color=UI.MINT if pan.message=="Ready to finish" else UI.GOLD if pan.message=="Overdone" else Color("d2e9ed")
			UI.text(card,Rect2(0,23,0,24),pan.message,15,tint,690,CENTER).name="Reading"
			var turn:=UI.button(card,Rect2(8,50,128,38),"Finish",turn_pan.bind(pan),16)
			UI.skin(turn,Color("167163"),UI.MINT,Color("218979"),19)
			var grill:=UI.button(card,Rect2(8,50,128,38),"Open grill",open_pan.bind(pan.taskId,int(pan.phase)),15)
			grill.tooltip_text="Return to this pan to adjust it or switch to another order."
			UI.skin(grill,Color("1a5574"),Color("7dcbe6"),Color("286483"),19)
			grill_buttons[pan.taskId]=grill
			pan_buttons[pan.taskId]=turn
			cards[pan.taskId]=card
	for task_id in cards:
		if sample.pans.any(func(p):return p.taskId==task_id):continue
		var card: Panel=cards[task_id]
		card.modulate=Color(1,1,1,.77)
		card.get_node("Reading").text="Off heat"
		card.get_node("Reading").add_theme_color_override("font_color",UI.DIM)
		var failure:=""
		for notice in game.latest_snapshot.get("panNotices",[]):
			if notice.taskId==task_id and notice.at>=pan_sample:failure=notice.get("outcome","Missed")
		var turn: Button=pan_buttons[task_id]
		turn.text=failure if failure else "Finished"
		grill_buttons[task_id].disabled=true
		turn.disabled=true
		if failure:
			UI.skin(turn,Color("924031"),Color("f7a996"),Color("924031"),19)
			turn.add_theme_color_override("font_disabled_color",UI.PAPER)

func turn_pan(pan: Dictionary) -> void:
	if game.current_floor.visits_blocked or not pan_buttons.has(pan.taskId):return
	var button: Button=pan_buttons[pan.taskId]
	if button.disabled:return
	var hud=game.current_floor.floor_hud
	if is_instance_valid(hud):
		var tasks:Array=game.latest_snapshot.get("tasks",[])
		if not tasks.any(func(t):return t.id==pan.taskId and t.context.get("panActive") and hud.can_start(t)):return
	button.disabled=true
	grill_buttons[pan.taskId].disabled=true
	button.text="Finishing…"
	game.realtime.send_command("kitchen.turn",game.current_shift_id,{"taskId":pan.taskId,"phase":pan.phase,"finish":true})

func _refunds_at_check(snapshot:Dictionary,sample:Dictionary) -> void:
	refunds.hide()
	if not sample or sample.spotId=="kitchen":return
	for party in snapshot.get("parties",[]):
		if party.id!=sample.spotId:continue
		var notes:Array=party.get("refunds",[])
		if notes.is_empty():return
		var recent:=notes.slice(maxi(0,notes.size()-3))
		recent.reverse()
		if notes.size()>3:recent.append("+ 1 earlier refund" if notes.size()==4 else "+ %d earlier refunds"%(notes.size()-3))
		refunds.text="\n".join(recent)
		refunds.show()
		return

func update_state(snapshot: Dictionary) -> void:
	if game.current_floor.visits_blocked or snapshot.shift.state=="closing":
		hide()
		return
	var sample: Dictionary=snapshot.get("checkResult") if snapshot.get("checkResult") else {}
	if sample.get("id")==dismissed:sample={}
	if not sample or sample.id!=reading.get("id"):_refunds_at_check(snapshot,sample)
	var messages:=Round.pan_messages(snapshot,game.bootstrap.character.id)
	show_pans(sample if sample.get("pans") else {})
	# Suppress a duplicate only when its card is on this page. Cues for
	# other burners and changes since the manual check remain visible.
	if cards:
		var shown:=cards.keys().slice(page*PAGE_SIZE,(page+1)*PAGE_SIZE)
		for pan in sample.pans:
			if pan.taskId in shown:messages.erase(pan.label+"  ·  "+pan.message)
	alert.text=Round.pan_summary(messages)
	alert.visible=not messages.is_empty()
	if cards and not messages:
		alert.text="The heat stays on. Finish each pan separately."
		alert.show()
	action.disabled=false
	var opened:bool=sample.has("taskId") and (reading.get("id")!=sample.id or not visible)
	if sample and sample.id!=dismissed:
		reading=sample
		var age:=maxi(0,floori((snapshot.serverTime-sample.at)/1000.))
		caption.text="Your pans" if cards else sample.message
		if cards.size()>PAGE_SIZE:caption.text+="   %d/%d"%[page+1,ceili(float(cards.size())/PAGE_SIZE)]
		if sample.spotId=="kitchen":
			if not cards and snapshot.has("kitchen"):
				var k:Dictionary=snapshot.kitchen
				caption.text+="\n%d of %d burners free"%[k.available,k.capacity]
			else:caption.text+="   ·   "+("Just checked" if age==0 else "%ds ago"%age)
		if cards:caption.text+=Bindings.hint("   ·   F to check again")
		action.visible=not cards and sample.has("taskId")
		action.text=Bindings.hint("E   View ticket")
		for ticket in snapshot.get("tasks",[]):
			if ticket.id==sample.get("taskId") and ticket.get("context",{}).get("part")=="refill":
				action.text=Bindings.hint("E   Refill")
				break
	elif messages:
		reading={"id":"cue","cue":true}
		var has_pan: bool=snapshot.tasks.any(func(t):return not str(t.context.get("panCue","")).is_empty())
		caption.text="On the stove" if has_pan else "Kitchen"
		if messages.size()==1:
			caption.text=messages[0]
			alert.hide()
		action.text="Visit kitchen"
		action.visible=has_pan and not is_instance_valid(game.current_floor.floor_hud)
		action.disabled=snapshot.get("walkingTo","")=="kitchen"
	else:
		hide()
		return
	show()
	arrange()
	if opened:_focus_first()

func dismiss() -> void:
	dismissed=reading.get("id","")
	hide()

func open_pan(task:String,phase:int) -> void:
	dismiss()
	game.reopen_grill(task,phase)

func respond() -> void:
	if reading.is_empty() or game.current_floor.visits_blocked:return
	if reading.get("cue"):
		game.current_floor.request_visit("kitchen")
		return
	dismiss()
	if is_instance_valid(game.current_floor.floor_hud):
		if not game.current_floor.floor_hud.open_ticket(reading.taskId,true):
			game.show_status("This ticket was already handled.")
		return
	for ticket in game.latest_snapshot.tasks:
		if ticket.id==reading.taskId:
			var panel=game.current_task_panel
			panel.preview_from_floor(ticket)
			return
	game.show_status("This ticket was already handled.")
