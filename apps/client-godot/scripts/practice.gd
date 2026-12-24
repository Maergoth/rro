extends Control
## All stations share the seated employee’s table and private results.
const Round=preload("res://scripts/activity_round.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const Well=preload("res://scripts/bar_work.gd")
const INK=Color("103e5d")
const GREEN=Color("007d7f")
const MID=Color("496c80")
const PALE=Color("e3f2f6")
const WHITE=Color("fbfeff")
const LIME=Color("beef69")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const ROUTE="/v1/character/practice"
const BAR_DRILLS={"draw":"Beer & wine","mix":"Cocktails","blend":"Frozen drinks"}
const STATION_NAMES={
	"pour":"Make a drink",
	"greet":"Greet the table","checkback":"Check on guests","payment":"Split a check",
	"prebus":"Collect empties","pan":"Scour a pan","maintenance":"Repair the washer"
}
const HINTS={
	"draw":"Measure one glass.","mix":"Pour in order and garnish.","blend":"Time the blender over ice.",
	"pour":"Prepare a full drink and check it before keeping it.","tray":"Balance the plate and drink.","order":"Enter an entrée, finish and side.",
	"greet":"Watch how the guest reacts.","checkback":"Bring each seat its request.","payment":"Group seats and send a receipt.",
	"scrub":"Scrub the plate clean.","pan":"Lift baked-on residue.","rack":"Wash and sort the dishes.","maintenance":"Fit and turn the part.",
	"trash":"Drag waste into bins.","spill":"Clear the wet floor.","seat":"Choose a table and set menus.",
	"prebus":"Leave plates with food in place.",
	"restock":"Fit soap, towels and paper.",
	"reset":"Collect plates and wipe crumbs.","sear":"Cook to the target temperature.","prep":"Slice along each fading guide.",
	"inspect":"Plate the main, side and finish.","staff":"Choose a role for the job.","dispatch":"Prioritize urgent calls."
}
var ui
var role: String
var title: String
var panel: Panel
var area: Control
var stations: Array=[]
var options: Dictionary={}
var back: Button
var heading: Label
var caption: Label
var note: Label
var busy:=false
var workspace
var sample: Dictionary
var outcome: Dictionary
var kind: String
var again: Button
var selection: Dictionary={}
var request_id:=""
var status: Label
var advance: Button
var cooking
var drink
var house_menu: Dictionary={}
var retry_bar:=false
var run_answers:=[]
var pending_grade:Dictionary={}
var repeat_drill:=false

func station_name(key:String) -> String:
	return STATION_NAMES.get(key,BAR_DRILLS.get(key,Round.TITLES.get(key,key)))

func show_status() -> void:
	back=UI.back_button(panel,Rect2(43,24,210,54),leave,"Back to training")
	status=ui.label(panel,Rect2(61,84,961,35),ui.training_status(),18,GREEN,680)
	advance=ui.button(panel,Rect2(570,688,214,59),"Next",next_step,PALE,INK,19)
	advance.hide()

func setup(host,id: String,tableside:=false) -> void:
	ui=host
	role=id
	title="Host / Busser" if role=="host-busser" else role.capitalize()
	UI.block(self,Rect2(0,0,1600,900),Color("0d3049ce"))
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,273,23,55,role,LIME,INK)
	heading=ui.label(panel,Rect2(345,21,680,60),title+" practice",36,INK,860)
	show_status()
	caption=ui.label(panel,Rect2(61,125,961,65),"Loading stations…",20,MID,660,CENTER)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note=ui.label(panel,Rect2(61,665,952,85),"",18,GREEN,730,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=ui.button(panel,Rect2(804,688,216,59),"Try again",retry,LIME,INK,19)
	again.hide()
	if tableside:
		start("tableside")
		return
	ui.game.api.post_json(ROUTE,{"roleId":role,"shiftId":ui.game.current_shift_id},loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	if not ok:
		caption.text=data.get("error",{}).get("message","Couldn’t load practice.")
		return
	ui.update_training(data)
	house_menu=data.menu
	stations=data.kinds
	menu()

func clear_area() -> void:
	if is_instance_valid(area):
		area.hide()
		area.queue_free()
	area=Control.new()
	UI.place(panel,area,Rect2(61,193,960,460))
	workspace=null
	drink=null
	outcome={}
	pending_grade={}
	repeat_drill=false
	advance.hide()
	note.text=""
	note.add_theme_color_override("font_color",GREEN)
	again.hide()

func leave() -> void:
	if busy and (is_instance_valid(workspace) or kind=="sear"):return
	if workspace is Well:
		workspace.close()
		return
	if is_instance_valid(cooking):
		cooking.leave()
		return
	if kind in ["","tableside"]:queue_free()
	else:menu()

func menu() -> void:
	clear_area()
	selection.clear()
	busy=false
	kind=""
	request_id=""
	rack_strokes=[]
	sample={}
	options.clear()
	back.text="Back to training"
	heading.text=title+" practice"
	status.text=ui.training_status()
	caption.text="Choose a station to practice."
	note.size.x=952
	note.text="Practice stays at this table. You can retry a missed step or switch stations."
	if role=="manager":
		cross_training()
		return
	var cols:=mini(stations.size(),3)
	if cols==0:return
	var span:=966./cols
	for i in stations.size():
		var key: String=stations[i]
		var y:=122 if stations.size()<=3 else 18+floori(i/3.0)*222
		var count:=mini(3,stations.size()-(3 if i>=3 else 0))
		var x: float=span*(i%3)+(cols-count)*span*.5
		var b: Button=ui.button(area,Rect2(x,y,span-14,198),"",start.bind(key),PALE,INK,18)
		options[key]=b
		ui.mark(b,floori(span*.5)-32,16,56,role,LIME if i%2==0 else Color("ffe0a0"),INK)
		ui.label(b,Rect2(8,72,span-30,43),station_name(key),23,INK,830,CENTER)
		var hint: Label=ui.label(b,Rect2(15,109,span-44,47),HINTS[key],17,MID,620,CENTER)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		ui.label(b,Rect2(10,153,span-34,38),"Start",18,GREEN,820,CENTER)

func cross_training() -> void:
	heading.text="Manager practice"
	caption.text="Set the lineup, direct the rush or practice a station you might need to cover."
	for i in 2:
		var key:String=["staff","dispatch"][i]
		if key not in stations:continue
		var b:Button=ui.button(area,Rect2(i*486,0,474,62),station_name(key),start.bind(key),LIME,INK,19)
		b.tooltip_text=HINTS[key]
		options[key]=b
	var groups:=[
		["host-busser","Host / Busser",["seat","prebus","reset","restock"]],
		["server","Server",["greet","order","pour","tray","checkback","payment"]],
		["bartender","Bartender",["draw","mix","blend"]],
		["cook","Cook",["prep","sear"]],
		["chef","Chef",["inspect"]],
		["dishwasher","Dishwasher",["scrub","pan","rack","spill","trash","maintenance"]]]
	for i in groups.size():
		var data:Array=groups[i]
		var board:Panel=ui.panel(area,Rect2(i*161,78,154,382),PALE,25)
		ui.mark(board,55,9,44,data[0],LIME if i%2==0 else Color("ffe0a0"),INK)
		ui.label(board,Rect2(3,53,148,32),data[1],17,INK,830,CENTER)
		var next:=90
		for key in data[2]:
			if key not in stations:continue
			var b:Button=ui.button(board,Rect2(6,next,142,41),station_name(key),start.bind(key),WHITE,INK,14,"",18)
			b.tooltip_text=HINTS[key]
			options[key]=b
			next+=48

func retry() -> void:
	if busy:return
	if pending_grade:
		_submit()
		return
	if repeat_drill:selection.erase("phase")
	start(kind) # Each deliberate retry is a new drill.

func next_step() -> void:
	if busy or not advance.visible:return
	selection.phase=int(selection.get("phase",0))+1
	start(kind)

func start(key: String) -> void:
	if busy:return
	if key=="sear" and is_instance_valid(cooking):
		cooking.request()
		return
	kind=key
	if request_id=="":request_id=Crypto.new().generate_random_bytes(16).hex_encode()
	again.text="Retry"
	busy=true
	clear_area()
	back.text="Back to stations"
	heading.text=station_name(kind)
	if kind=="tableside":
		back.text="Back to training"
		heading.text="Run a table"
	caption.text="Setting up…"
	ui.game.api.post_json(ROUTE,{"shiftId":ui.game.current_shift_id,"roleId":role,"kind":key,"requestId":request_id}.merged(selection),begin.bind(area))

func begin(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(view) or view!=area:return
	busy=false
	if _code>0:request_id=""
	if not ok:
		caption.text=data.get("error",{}).get("message","Couldn’t load this station.")
		again.show()
		return
	request_id=""
	ui.update_training(data)
	status.text=ui.training_status()
	sample=data
	if data.has("plating"):selection=data.plating.duplicate()
	if kind=="tableside":
		run_answers.clear()
		_run_stage()
		return
	if kind=="pour" and not selection.has("menuId"):
		selection={"menuId":data.challenge.recipe.id,"drinkId":data.drink.slot}
	if kind in BAR_DRILLS or data.get("drink",{}).has("well"):
		workspace=Well.new()
		add_child(workspace)
		panel.hide()
		workspace.drill_ready.connect(check_inputs)
		workspace.retry_drill.connect(_retry_bar)
		workspace.tree_exited.connect(_exit_bar)
		workspace.setup_training(ui.game,data.drink.well if kind=="pour" else data.challenge.recipe)
		if kind=="pour":workspace.leave.text="Back to menu" if selection.has("restaurantId") else "Back to stations"
		return
	if kind=="pour":
		drink=preload("res://scripts/practice_drink.gd").new()
		UI.place(area,drink,Rect2(0,0,960,460))
		drink.setup(self)
		return
	if kind=="sear":
		cooking=preload("res://scripts/practice_grill.gd").new()
		add_child(cooking)
		cooking.setup(self,data)
		return
	if data.has("wash"):
		rack_strokes=[]
		_show_board(data.wash,true)
	else:_show_board(data.challenge,false)

func _retry_bar() -> void:
	if busy:return
	if pending_grade:
		_submit()
		return
	retry_bar=true
	workspace.close()

func _exit_bar() -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	workspace=null
	panel.show()
	if retry_bar:
		retry_bar=false
		retry.call_deferred()
	elif kind=="pour":leave.call_deferred()
	else:menu.call_deferred()

var rack_strokes:Array=[]

func _run_stage() -> void:
	var stage:=run_answers.size()
	clear_area()
	var challenge:Dictionary=sample.run[stage]
	heading.text="%d / 3   ·   "%(stage+1)+["Load the tray","Serve each guest","Close both checks"][stage]
	match stage:
		0:workspace=Round.make_station("tray")
		1:workspace=Round.TableDelivery.new()
		2:workspace=preload("res://scripts/table_service.gd").new()
	UI.place(area,workspace,Rect2(0,0,960,460))
	workspace.played.connect(_run_answer.bind(stage),CONNECT_ONE_SHOT)
	workspace.setup(challenge,1 if stage==1 else 0)
	if stage==1:workspace.carry.hide()
	caption.text=workspace.instruction
	note.size.x=952
	if stage<2:
		var orders:=PackedStringArray()
		var targets:Dictionary=sample.run[1]
		for i in targets.parts.size():
			orders.append("Seat %d · %s"%[targets.sequence[i],targets.parts[i].label])
		note.text="     /     ".join(orders)
	else:note.text=challenge.assist

func _run_answer(input:Variant,stage:int) -> void:
	if busy or stage!=run_answers.size():return
	run_answers.append(input)
	if stage==2:check_inputs(run_answers)
	else:_run_stage()

func _show_board(challenge:Dictionary,washing:bool) -> void:
	var index:=int(selection.get("phase",0))
	if kind=="rack":heading.text="1 / 2   ·   Wash the rack" if washing else "2 / 2   ·   Sort the rack"
	elif int(sample.get("phaseCount",1))>1:heading.text="%d / %d   ·   %s"%[index+1,sample.phaseCount,station_name(kind)]
	if challenge.has("turnover"):workspace=preload("res://scripts/turnover.gd").new()
	elif challenge.has("seating") or challenge.has("service"):workspace=preload("res://scripts/table_service.gd").new()
	else:workspace=Round.make_station(challenge.kind)
	UI.place(area,workspace,Rect2(0,0,960,460))
	if washing:workspace.played.connect(_washed,CONNECT_ONE_SHOT)
	else:workspace.played.connect(check_inputs,CONNECT_ONE_SHOT)
	if challenge.has("conversation"):
		challenge=challenge.merged({"conversation":challenge.conversation.merged({"practice":true})},true)
	workspace.setup(challenge.merged({"washTogether":true}) if washing else challenge,index)
	caption.text=workspace.instruction
	note.size.x=952
	note.text=challenge.assist
	if challenge.has("conversation"):
		if kind=="greet":note.text="Hover over a line to see the guest’s reaction. Pick two that earn a smile."
		else:
			caption.text="Practice table %s   ·   %s"%[challenge.conversation.table,workspace.instruction]
			note.text="Use the table number above. Click the guest after they finish to replay the order for free."
	elif challenge.has("seating"):note.text="Pick the smallest clean table that fits. Set one menu at each guest’s seat."
	elif washing or kind=="scrub":note.text="Hold left to scrub or right to scour. Sweep back over dark spots before releasing to rinse."
	elif kind=="pan":note.text="Hold right to scour. Move off a dark spot and back over it before releasing to rinse."
	elif kind=="staff":note.text="Choose who normally handles the request. Your crew stays on their current duties."
	elif kind=="dispatch":note.text="Start with the shortest time left. You can send help to three stations."
	if kind in ["prep","inspect","tray","order"]:note.text+=practice_target(challenge)

func _washed(strokes:Array) -> void:
	rack_strokes=strokes.duplicate()
	if workspace.remaining:
		# A failed wash is graded as-is. Only clean dishes reach sorting.
		check_inputs([])
		return
	workspace.hide()
	workspace.queue_free()
	_show_board(sample.challenge,false)

func practice_target(challenge: Dictionary) -> String:
	var recipe: Dictionary=challenge.get("recipe",{})
	if not recipe.get("targetSeconds"):return ""
	if recipe.has("orderPart"):
		for dish in house_menu.get("choices",[]):
			if dish.id==recipe.id and dish.get("firstCourse"):
				return "\n"+Round.Target.card(dish)
	var target:="Table target "+Round.Target.duration(recipe.targetSeconds)
	if challenge.get("kind")=="sear":
		var guide:=Round.Target.grill_guide(recipe)
		if guide:return "\n"+guide+"   ·   "+target
	return "\n"+target

func check_inputs(inputs: Variant) -> void:
	if busy or not sample or is_queued_for_deletion():return
	var body:={"shiftId":ui.game.current_shift_id,"roleId":role,"kind":kind,"example":sample.example,"started":sample.started,"inputs":inputs}
	if sample.has("wash"):body.strokes=rack_strokes
	if kind=="order" and sample.challenge.has("conversation"):
		body.merge(workspace.conversation.table_info())
	pending_grade=body.merged(selection)
	_submit()

func _submit() -> void:
	busy=true
	again.hide()
	note.text="Checking your work…"
	ui.game.api.post_json(ROUTE,pending_grade,feedback.bind(area))

func feedback(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(view) or view!=area:return
	busy=false
	if ok or _code>0:pending_grade={}
	if pending_grade:again.text="Retry check"
	again.show()
	outcome=data
	if ok:
		ui.update_training(data)
		status.text=ui.training_status()
		if int(data.get("restedGranted",0))>0:
			var added: String="1,000" if data.restedGranted==1000 else str(int(data.restedGranted))
			status.text="%s   ·   +%s rested XP   ·   Double base XP on tickets until it runs out."%[ui.training_table,added]
	var passed:bool=ok and data.get("success",false) and data.get("modifier",0)>=0
	get_tree().call_group("rro_audio","play_effect","complete" if passed else "miss")
	note.size.x=716
	note.text=assessment(data) if ok else data.get("error",{}).get("message","Try once more.")
	if workspace is Well:
		var message:=note.text
		if ok:
			message=("Passed" if data.success else "Try again")+"   ·   %d / 100\n"%int(data.matchPercent)+data.outcome
			if data.get("restedGranted"):message+="\n+%d rested XP"%int(data.restedGranted)
		workspace.drill_feedback(ok,message,not pending_grade.is_empty())
	elif is_instance_valid(drink):
		drink.feedback(ok,data)
	elif ok:
		_review(passed,data)

func _review(passed:bool,data:Dictionary) -> void:
	var index:=int(selection.get("phase",0))
	var phases:=int(sample.get("phaseCount",1))
	var complete:=passed and index+1==phases
	if kind!="sear":
		note.add_theme_color_override("font_color",GREEN if passed else Color("aa4029"))
		repeat_drill=complete and selection.has("menuId")
		if complete:again.text="Repeat drill" if repeat_drill else "New example"
		elif phases>1:again.text="Repeat step" if passed else "Retry step"
		else:again.text="Try again" if selection.has("menuId") else "New example"
	var next_names:={"order":["Confirm side","Confirm drink"],"inspect":["Add side","Garnish"],"sear":["Baste","Finish onions"]}
	if passed and not complete:
		advance.text=next_names[kind][index]
		advance.show()
		note.size.x=485
		caption.text="Step %d of %d passed. Continue or practice this step again."%[index+1,phases]
		return
	var detail:=_coaching(data)
	if detail:note.text+="\n"+detail
	if not passed:
		caption.text="Try step %d again to finish the drill."%(index+1) if phases>1 else "Try again to pass this drill."
	elif kind=="tableside":caption.text="Table complete. No guest was charged."
	else:
		var name_text:String=sample.challenge.get("recipe",{}).get("name",station_name(kind))
		caption.text="Station complete   ·   "+name_text

func _coaching(data:Dictionary) -> String:
	var challenge:Dictionary=sample.challenge
	var recipe:Dictionary=challenge.get("recipe",{})
	var passed:bool=data.get("success",false) and data.get("modifier",0)>=0
	if data.get("rewash"):
		return "Sweep over the dark spots twice before releasing to rinse." if kind=="pan" else "Keep scrubbing the remaining spots before releasing to rinse."
	if passed:
		if kind=="inspect" and recipe.get("side"):return recipe.cut+" with "+recipe.side
		if kind=="prep":return recipe.method
		if kind=="sear":return recipe.cut+"   ·   "+recipe.crust
		return ""
	match kind:
		"greet":return "Watch for a smile before choosing each line."
		"tray":return "Place the heavier plate nearer the middle. Keep the balance marker in the center."
		"prep":return "Follow each line end to end with one straight swipe."
		"inspect":return "Center the "+str(challenge.parts[0].label)+" on its guide."
		"staff":return "This job goes to the "+str(workspace.NAMES[workspace.spin%workspace.STAFF.size()])+"."
		"dispatch":
			var roles:=PackedStringArray()
			for slot in challenge.sequence:
				roles.append(workspace.NAMES[(int(slot)+workspace.spin)%workspace.STAFF.size()])
			return "Shortest time first   ·   "+"   ›   ".join(roles)
		"maintenance":return "Use the "+str(workspace.PARTS[workspace._mess]).to_lower()+". Turn the pointer to green."
		"trash","rack":
			for i in challenge.sequence.size():
				var slot:=int(challenge.sequence[i])
				if workspace.sorting.drops[i]==slot:continue
				if kind=="rack":return "Move dish %d to %s."%[i+1,workspace.RACKS[slot]]
				return "Move the %s to %s."%[workspace._item(i).to_lower(),workspace.BIN_LABELS[workspace._order[slot]]]
	return ""

func assessment(data: Dictionary) -> String:
	if data.has("accuracy") and data.outcome.contains("%"):return data.outcome
	var score=data.get("matchPercent")
	return ("%d%% match    ·    "%score if score!=null else "")+data.outcome
