extends Control
## Optional drills in the Skills menu. No live claim and no progression.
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
const HINTS={
	"pour":"Fill a glass to its line.","tray":"Build a tray in order.","order":"Match a guest to a dish.",
	"scrub":"Clean a plate against the clock.","rack":"Sort the wash load.","maintenance":"Match the worn part.",
	"trash":"Choose the right bin.","spill":"Clear the wet floor.","seat":"Fit a party at one table.",
	"reset":"Bus a used table.","sear":"Judge doneness.","prep":"Follow a recipe.",
	"inspect":"Spot the wrong plate.","staff":"Send the right coworker.","dispatch":"Prioritize urgent calls.",
	"invoice":"Check a supplier receipt.","budget":"Save enough for payroll."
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

func setup(host,id: String) -> void:
	ui=host
	role=id
	title="Business" if role=="owner" else role.capitalize()
	UI.block(self,Rect2(0,0,1600,900),Color("0d3049ce"))
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,43,32,65,role,LIME,INK)
	heading=ui.label(panel,Rect2(126,21,646,60),title+" practice",36,INK,860)
	ui.label(panel,Rect2(128,79,729,35),"Practice only    ·    No XP, pay or shift consequences",18,GREEN,680)
	back=ui.button(panel,Rect2(811,36,221,57),"Back to skills",leave,PALE,INK,18)
	caption=ui.label(panel,Rect2(61,125,961,65),"Loading stations…",20,MID,660,CENTER)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note=ui.label(panel,Rect2(61,665,952,85),"",18,GREEN,730,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=ui.button(panel,Rect2(804,688,216,59),"Try again",retry,LIME,INK,19)
	again.hide()
	ui.game.api.post_json(ROUTE,{"roleId":role},loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not ok:
		caption.text=data.get("error",{}).get("message","Couldn’t load practice.")
		return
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
	if kind=="":queue_free()
	else:menu()

func menu() -> void:
	clear_area()
	busy=false
	kind=""
	options.clear()
	back.text="Back to skills"
	heading.text=title+" practice"
	caption.text="Pick a station to try one step with your current skills."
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
		ui.label(b,Rect2(8,80,span-30,48),Round.TITLES[key],23,INK,830,CENTER)
		var hint: Label=ui.label(b,Rect2(15,127,span-44,55),HINTS[key],17,MID,620,CENTER)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func retry() -> void:
	start(kind)

func start(key: String) -> void:
	if busy:return
	kind=key
	busy=true
	clear_area()
	back.text="All stations"
	heading.text=Round.TITLES[kind]
	caption.text="Setting up…"
	ui.game.api.post_json(ROUTE,{"roleId":role,"kind":key}.merged(selection),begin.bind(area))

func begin(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_instance_valid(view) or view!=area:return
	busy=false
	if not ok:
		caption.text=data.get("error",{}).get("message","Couldn’t load this station.")
		again.show()
		return
	sample=data
	workspace=Round.make_station(kind)
	UI.place(area,workspace,Rect2(0,0,960,460))
	workspace.played.connect(check_inputs)
	workspace.setup(data.challenge,int(selection.get("phase",0)))
	caption.text=workspace.instruction
	note.size.x=952
	note.text=data.challenge.assist

func check_inputs(inputs: Array) -> void:
	if busy:return
	busy=true
	var body:={"roleId":role,"kind":kind,"example":sample.example,"started":sample.started,"inputs":inputs}
	ui.game.api.post_json(ROUTE,body.merged(selection),feedback.bind(area))

func feedback(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_instance_valid(view) or view!=area:return
	busy=false
	again.show()
	outcome=data
	get_tree().call_group("rro_audio","play_effect","complete" if ok and data.get("modifier",0)>=0 else "miss")
	note.size.x=716
	note.text=(data.outcome+"    ·    %+d to action score"%data.modifier) if ok else data.get("error",{}).get("message","Try once more.")
