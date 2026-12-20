extends Control
## A station drill occupies a table only once the employee starts.
const Round=preload("res://scripts/activity_round.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK=Color("103e5d")
const GREEN=Color("007d7f")
const MID=Color("496c80")
const PALE=Color("e3f2f6")
const WHITE=Color("fbfeff")
const LIME=Color("beef69")
const CENTER=HORIZONTAL_ALIGNMENT_CENTER
const ROUTE="/v1/character/practice"
const BAR_DRILLS={"draw":"Beer & wine","mix":"Cocktails","blend":"Frozen drinks"}
const HINTS={
	"draw":"Measure one glass.","mix":"Pour in order and garnish.","blend":"Time the blender over ice.",
	"pour":"Measure one tap or bottle pour.","tray":"Load a guest’s tray.","order":"Match a guest to a dish.",
	"scrub":"Scrub the plate clean.","rack":"Wash and sort the dishes.","maintenance":"Fit and turn the part.",
	"trash":"Drag waste into bins.","spill":"Clear the wet floor.","seat":"Fit a party at one table.",
	"restock":"Fit soap, towels and paper.",
	"reset":"Bus a used table.","sear":"Cook to the target internal temperature.","prep":"Remember each angle. Drag to slice as the guide fades.",
	"inspect":"Plate the order.","staff":"Choose a role for each job.","dispatch":"Prioritize urgent calls."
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
var house_menu: Dictionary={}
var retry_bar:=false
var run_answers:=[]

func show_status() -> void:
	back=UI.back_button(panel,Rect2(43,24,210,54),leave,"Back to training")
	status=ui.label(panel,Rect2(61,84,961,35),ui.training_status(),18,GREEN,680)

func setup(host,id: String,tableside:=false) -> void:
	ui=host
	role=id
	title=role.capitalize()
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
	outcome={}
	note.text=""
	again.hide()

func leave() -> void:
	if busy:return
	if kind in BAR_DRILLS and is_instance_valid(workspace):
		workspace.close()
		return
	if is_instance_valid(cooking):
		cooking.leave()
		return
	if kind in ["","tableside"]:queue_free()
	else:menu()

func menu() -> void:
	clear_area()
	busy=false
	kind=""
	request_id=""
	options.clear()
	back.text="Back to training"
	heading.text=title+" practice"
	status.text=ui.training_status()
	caption.text="Choose a station to practice."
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
		ui.label(b,Rect2(8,80,span-30,48),BAR_DRILLS.get(key,Round.TITLES.get(key,key)),23,INK,830,CENTER)
		var hint: Label=ui.label(b,Rect2(15,119,span-44,35),HINTS[key],17,MID,620,CENTER)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		ui.label(b,Rect2(10,153,span-34,38),"Start",18,GREEN,820,CENTER)

func cross_training() -> void:
	heading.text="Manager cross-training"
	caption.text="Choose a task to practice."
	var groups:=[
		["host-busser","Host / Busser",["seat","reset","restock"]],
		["server","Server",["order","pour","tray"]],
		["bartender","Bartender",["draw","mix","blend"]],
		["cook","Cook",["prep","sear"]],
		["chef","Chef",["inspect"]],
		["dishwasher","Dishwasher",["scrub","rack","spill","trash","maintenance"]]]
	for i in groups.size():
		var data:Array=groups[i]
		var board:Panel=ui.panel(area,Rect2(i*161,5,154,443),PALE,25)
		ui.mark(board,47,18,60,data[0],LIME if i%2==0 else Color("ffe0a0"),INK)
		ui.label(board,Rect2(3,82,148,43),data[1],17,INK,830,CENTER)
		var next:=136
		for key in data[2]:
			if key not in stations:continue
			var title_text:String=BAR_DRILLS.get(key,Round.TITLES.get(key,key))
			var b:Button=ui.button(board,Rect2(6,next,142,50),title_text,start.bind(key),WHITE,INK,14,"",18)
			b.tooltip_text=HINTS[key]
			options[key]=b
			next+=59

func retry() -> void:
	start(kind) # Each deliberate retry is a new drill.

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
	heading.text=BAR_DRILLS.get(kind,Round.TITLES.get(kind,kind))
	if kind=="tableside":
		back.text="Back to training"
		heading.text="Run a table"
	caption.text="Setting up…"
	ui.game.api.post_json(ROUTE,{"shiftId":ui.game.current_shift_id,"roleId":role,"kind":key,"requestId":request_id}.merged(selection),begin.bind(area))

func begin(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_instance_valid(view) or view!=area:return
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
	if kind=="tableside":
		run_answers.clear()
		_run_stage()
		return
	if kind in BAR_DRILLS:
		workspace=preload("res://scripts/bar_work.gd").new()
		add_child(workspace)
		panel.hide()
		workspace.drill_ready.connect(check_inputs)
		workspace.retry_drill.connect(_retry_bar)
		workspace.tree_exited.connect(_exit_bar)
		workspace.setup_training(ui.game,data.challenge.recipe)
		return
	if kind=="sear":
		cooking=preload("res://scripts/practice_grill.gd").new()
		add_child(cooking)
		cooking.setup(self,data)
		return
	if data.has("wash"):
		_show_board(data.wash,true)
	else:_show_board(data.challenge,false)

func _retry_bar() -> void:
	retry_bar=true
	workspace.close()

func _exit_bar() -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	workspace=null
	panel.show()
	if retry_bar:
		retry_bar=false
		retry.call_deferred()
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
	if kind=="rack":heading.text="Wash the rack" if washing else "Sort the rack"
	workspace=Round.HotBrew.new() if challenge.has("brew") else Round.make_station(challenge.kind)
	if challenge.has("brew"):workspace.guide.connect(caption.set_text)
	UI.place(area,workspace,Rect2(0,0,960,460))
	if washing:workspace.played.connect(_washed)
	else:workspace.played.connect(check_inputs)
	workspace.setup(challenge.merged({"washTogether":true}) if washing else challenge,int(selection.get("phase",0)))
	caption.text=workspace.instruction
	note.size.x=952
	note.text="" if kind=="rack" else challenge.assist
	if kind in ["prep","inspect","tray","order"]:note.text+=practice_target(challenge)

func _washed(strokes:Array) -> void:
	rack_strokes=strokes.duplicate()
	if workspace.remaining:
		# A failed wash is graded as-is. Only clean dishes reach sorting.
		check_inputs([])
		return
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
	if busy:return
	busy=true
	var body:={"shiftId":ui.game.current_shift_id,"roleId":role,"kind":kind,"example":sample.example,"started":sample.started,"inputs":inputs}
	if sample.has("wash"):body.strokes=rack_strokes
	ui.game.api.post_json(ROUTE,body.merged(selection),feedback.bind(area))

func feedback(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_instance_valid(view) or view!=area:return
	busy=false
	again.show()
	outcome=data
	if ok:
		ui.update_training(data)
		status.text=ui.training_status()
		if int(data.get("restedGranted",0))>0:
			var added: String="1,000" if data.restedGranted==1000 else str(int(data.restedGranted))
			status.text="%s   ·   +%s rested XP   ·   Double base XP on tickets until it runs out."%[ui.training_table,added]
	get_tree().call_group("rro_audio","play_effect","complete" if ok and data.get("modifier",0)>=0 else "miss")
	note.size.x=716
	note.text=assessment(data) if ok else data.get("error",{}).get("message","Try once more.")
	if kind in BAR_DRILLS:
		var message:=note.text
		if ok:
			message=("Passed" if data.success else "Try again")+"   ·   %d / 100\n"%int(data.matchPercent)+data.outcome
			if data.get("restedGranted"):message+="\n+%d rested XP"%int(data.restedGranted)
		workspace.drill_feedback(ok,message)

func assessment(data: Dictionary) -> String:
	if data.has("accuracy") and data.outcome.contains("%"):return data.outcome
	var score=data.get("matchPercent")
	return ("%d%% match    ·    "%score if score!=null else "")+data.outcome
