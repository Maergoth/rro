extends Panel
## A reading is a sample taken on arrival. Only perception supplies ongoing notices.
const UI=preload("res://scripts/atlas_ui.gd")
var game
var caption: Label
var action: Button
var reading: Dictionary={}
var dismissed:=""

func setup(host) -> void:
	game=host
	add_theme_stylebox_override("panel",UI.box(Color("103448f5"),UI.MINT,25,2))
	caption=UI.text(self,Rect2(),"",17,UI.PAPER,710)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	action=UI.button(self,Rect2(),"",respond,16)
	UI.skin(action,Color("167163"),UI.MINT,Color("218979"),20)
	get_parent().resized.connect(arrange)
	arrange()
	hide()

func arrange() -> void:
	var area: Vector2=get_parent().size
	size=Vector2(minf(590,area.x-28),64)
	position=Vector2((area.x-size.x)*.5,area.y-137).round()
	caption.position=Vector2(20,0)
	caption.size=Vector2(size.x-(175 if action.visible else 40),64)
	action.position=Vector2(size.x-148,10)
	action.size=Vector2(136,44)

func update_state(snapshot: Dictionary) -> void:
	hide()
	if game.current_floor.visits_blocked or snapshot.shift.state=="closing":return
	var sample: Dictionary=snapshot.get("checkResult") if snapshot.get("checkResult") else {}
	if sample and sample.id!=dismissed:
		reading=sample
		var age:=maxi(0,floori((snapshot.serverTime-sample.at)/1000.))
		caption.text=sample.message
		if sample.spotId=="kitchen":caption.text+="   ·   "+("Just checked" if age==0 else "%ds ago"%age)
		action.visible=sample.has("taskId")
		action.text="Turn now" if sample.get("pan") else "View ticket"
		action.disabled=false
		show()
		arrange()
		return
	for ticket in snapshot.tasks:
		if ticket.claimedByCharacterId==game.bootstrap.character.id and ticket.context.get("panCue"):
			reading={"id":"cue","cue":true}
			caption.text="Your pan    ·    "+ticket.context.panCue
			action.text="Visit kitchen"
			action.visible=true
			action.disabled=snapshot.get("walkingTo","")=="kitchen"
			show()
			arrange()
			return

func respond() -> void:
	if reading.is_empty() or game.current_floor.visits_blocked:return
	if reading.get("cue"):
		game.current_floor.request_visit("kitchen")
		return
	dismissed=reading.id
	hide()
	if reading.get("pan"):
		game.realtime.send_command("kitchen.turn",game.current_shift_id,{"taskId":reading.taskId,"phase":reading.phase})
		return
	for ticket in game.latest_snapshot.tasks:
		if ticket.id==reading.taskId:
			var panel=game.current_task_panel
			if panel.cleanup_only:panel.toggle_cleanup()
			panel.select_task(ticket)
			return
	game.show_status("This ticket was already handled.")
