extends Node
## Each practice burner keeps its own workspace, clock and technique.
## An unstarted recipe is only an offer. The server starts and grades heat.
const Station=preload("res://scripts/kitchen_games.gd")
const UI=preload("res://scripts/atlas_ui.gd")
var host
var pans: Array[Dictionary]=[]
var focus:=0
var adding:=false
var pending_since:=0

func setup(screen,data: Dictionary) -> void:
	host=screen
	var choices: Array=host.house_menu.mains.duplicate()
	var recipe: Dictionary=data.challenge.recipe
	if choices.size()>1:choices.erase(recipe.id)
	pans.append({"selection":host.selection.duplicate()})
	for i in range(1,int(data.practiceBurners)):
		var choice: String=choices[(i-1)%choices.size()]
		var order: Dictionary={"menuId":choice,"drinkId":host.selection.get("drinkId",host.house_menu.drinks[0]),"phase":0}
		pans.append({"selection":order})
	install(data)

func install(data: Dictionary) -> void:
	var current: Dictionary=pans[focus]
	if current.has("view"):
		current.view.hide()
		current.view.queue_free()
	var view:=Station.new()
	UI.place(host.area,view,Rect2(0,0,960,460))
	current.sample=data
	current.view=view
	current.selection=host.selection.duplicate()
	current.outcome={}
	host.workspace=view
	host.sample=data
	host.outcome={}
	host.again.hide()
	view.pan_pressed.connect(operate)
	view.food_selected.connect(switch_to)
	view.setup(data.challenge,int(host.selection.get("phase",0)))
	host.caption.text=view.instruction
	host.note.size.x=952
	host.note.text=data.challenge.assist+host.practice_target(data.challenge)
	host.status.text=host.ui.training_status()
	redraw_rack()
	if adding:
		adding=false
		operate()

func switch_to(entry: Dictionary) -> void:
	if host.busy or focus==int(entry.slot):return
	var current: Dictionary=pans[focus]
	current.note=host.note.text
	current.width=host.note.size.x
	current.retry=host.again.visible
	if is_instance_valid(host.advance):
		current.advance=host.advance.visible
		current.next=host.advance.text
		host.advance.hide()
	current.view.hide()
	focus=int(entry.slot)
	current=pans[focus]
	host.selection=current.selection.duplicate()
	host.again.hide()
	if not current.has("view"):
		adding=true
		request()
		return
	host.workspace=current.view
	host.sample=current.sample
	host.outcome=current.outcome
	host.workspace.show()
	host.caption.text=host.workspace.instruction
	host.note.size.x=current.width
	host.note.text=current.note
	host.status.text=host.ui.training_status()
	host.again.visible=current.retry
	if is_instance_valid(host.advance):
		host.advance.visible=current.advance
		host.advance.text=current.next
	redraw_rack()

func request() -> void:
	if host.busy:return
	host.busy=true
	host.again.hide()
	if is_instance_valid(host.workspace):host.workspace.hide()
	host.workspace=null
	host.caption.text="Setting up the next cut…"
	var body: Dictionary={"shiftId":host.ui.game.current_shift_id,"kind":"sear","roleId":"cook",
		"requestId":Crypto.new().generate_random_bytes(16).hex_encode()}.merged(host.selection)
	host.ui.game.api.post_json(host.ROUTE,body,offered)

func offered(ok: bool,data: Dictionary,_code: int) -> void:
	host.busy=false
	if ok:install(data)
	else:
		host.caption.text=data.get("error",{}).get("message","Couldn’t set up this dish.")
		host.again.show()

func operate() -> void:
	if host.busy or host.workspace._done:return
	host.busy=true
	var body: Dictionary={"shiftId":host.ui.game.current_shift_id,"kind":"sear","roleId":"cook","example":host.sample.example}
	pending_since=Time.get_ticks_msec()
	if host.workspace._down_at<0:
		body.startCooking=true
		host.ui.game.api.post_json(host.ROUTE,body,started)
	else:
		body.inputs=[0,roundi(absf(host.workspace.turn_degrees))]
		host.ui.game.api.post_json(host.ROUTE,body,graded)

func started(ok: bool,data: Dictionary,_code: int) -> void:
	host.busy=false
	if not ok:
		host.note.text=data.get("error",{}).get("message","Try starting the food again.")
		return
	var delay:=floori((Time.get_ticks_msec()-pending_since)*.5)
	host.workspace.show_pan(float(data.panScale),int(data.heatedMs)+delay)
	host.note.text=host.sample.challenge.assist+host.practice_target(host.sample.challenge)
	redraw_rack()

func graded(ok: bool,data: Dictionary,code: int) -> void:
	if ok:
		host.workspace.finish_pan()
		pans[focus].outcome=data
	host.feedback(ok,data,code,host.area)
	redraw_rack()

func _process(_delta: float) -> void:
	if not is_instance_valid(host) or not is_instance_valid(host.workspace):return
	if not pans[focus].has("view"):return
	for i in pans.size():
		var item: Dictionary=pans[i]
		if not item.has("view") or item.view._down_at<0:continue
		var challenge: Dictionary=item.sample.challenge
		var slot: Dictionary=host.workspace.grill[i]
		slot.heat=item.view._elapsed/3000.
		slot.rotation=item.view.turn_degrees
		if item.view._elapsed>=int(challenge.target+challenge.tolerance+300):
			slot.cue="Burnt"
			if focus==i and not host.busy:operate()
		host.workspace.queue_redraw()

func redraw_rack() -> void:
	var view=host.workspace
	view.grill.clear()
	view.grill_focus=focus
	for i in pans.size():
		var item: Dictionary=pans[i]
		var slot:={"focus":i==focus,"menu":item.selection,"phase":item.selection.get("phase",0)}
		if item.has("view"):
			var sample: Dictionary=item.sample
			var recipe: Dictionary=sample.challenge.recipe
			slot.menu={"menuId":recipe.id,"course":recipe.course,"tomato":Station.Recipe.is_tomato(recipe)}
			slot.duration=sample.challenge.target*sample.panScale/1000.
			slot.ticket={"slot":i}
			if item.view._down_at>=0:slot.owner="Cooking"
			if item.outcome:
				slot.owner="Finished"
				slot.result="%d%% match"%int(item.outcome.get("matchPercent",0)) if item.outcome.get("success") else "Try again"
				slot.heat=item.view._elapsed/3000.
				slot.rotation=item.view.turn_degrees
		else:slot.offer={"slot":i}
		view.grill.append(slot)
	view.arrange_grill()
	view.queue_redraw()

func leave() -> void:
	host.busy=true
	host.ui.game.api.post_json(host.ROUTE,{"shiftId":host.ui.game.current_shift_id,"cancelCooking":true},cancelled)

func cancelled(ok: bool,data: Dictionary,_code: int) -> void:
	host.busy=false
	if not ok:
		host.note.text=data.get("error",{}).get("message","Choose Back to retry.")
		return
	set_process(false)
	host.selection=pans[0].selection.duplicate()
	host.cooking=null
	host.leave()
	queue_free()
