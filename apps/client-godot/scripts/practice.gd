extends Control
## Paid drills run alongside service. Opening the list is free.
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
	"pour":"Measure one tap or bottle pour.","tray":"Load a guest’s tray.","order":"Match a guest to a dish.",
	"scrub":"Scrub the plate clean.","rack":"Drag dishes into racks.","maintenance":"Fit and turn the part.",
	"trash":"Drag waste into bins.","spill":"Clear the wet floor.","seat":"Fit a party at one table.",
	"reset":"Bus a used table.","sear":"Judge doneness.","prep":"Slice along each guide.",
	"inspect":"Plate the order.","staff":"Send the right coworker.","dispatch":"Prioritize urgent calls.",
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
var costs: Dictionary={}
var request_id:=""
var charge: Label

func price(key: String) -> String:
	return "$%.2f"%(int(costs.get(key,0))/100.)

func quote() -> void:
	charge=ui.label(panel,Rect2(128,79,875,35),"Restaurant pays for each drill   ·   Service continues",18,GREEN,680)

func setup(host,id: String) -> void:
	ui=host
	role=id
	title=role.capitalize()
	UI.block(self,Rect2(0,0,1600,900),Color("0d3049ce"))
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,43,32,65,role,LIME,INK)
	heading=ui.label(panel,Rect2(126,21,646,60),title+" practice",36,INK,860)
	quote()
	back=ui.button(panel,Rect2(811,36,221,57),"Training",leave,PALE,INK,18)
	caption=ui.label(panel,Rect2(61,125,961,65),"Loading stations…",20,MID,660,CENTER)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note=ui.label(panel,Rect2(61,665,952,85),"",18,GREEN,730,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=ui.button(panel,Rect2(804,688,216,59),"Try again",retry,LIME,INK,19)
	again.hide()
	ui.game.api.post_json(ROUTE,{"roleId":role,"shiftId":ui.game.current_shift_id},loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not ok:
		caption.text=data.get("error",{}).get("message","Couldn’t load practice.")
		return
	costs=data.costs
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
	if kind=="":queue_free()
	else:menu()

func menu() -> void:
	clear_area()
	busy=false
	kind=""
	request_id=""
	options.clear()
	back.text="Training"
	heading.text=title+" practice"
	charge.text="Restaurant pays for each drill   ·   Service continues"
	caption.text="Choose a station. Training uses your skills and grants no XP."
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
		var hint: Label=ui.label(b,Rect2(15,119,span-44,35),HINTS[key],17,MID,620,CENTER)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		ui.label(b,Rect2(10,153,span-34,38),"Start   ·   "+price(key),18,GREEN,820,CENTER)

func retry() -> void:
	start(kind) # Each deliberate retry is a new drill.

func start(key: String) -> void:
	if busy:return
	kind=key
	if request_id=="":request_id=Crypto.new().generate_random_bytes(16).hex_encode()
	again.text="Retry   ·   "+price(key)
	busy=true
	clear_area()
	back.text="All stations"
	heading.text=Round.TITLES[kind]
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
	charge.text="House paid "+price(kind)+"   ·   $%.2f labor  +  $%.2f supplies"%[data.laborCents/100.,data.suppliesCents/100.]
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
	var body:={"shiftId":ui.game.current_shift_id,"roleId":role,"kind":kind,"example":sample.example,"started":sample.started,"inputs":inputs}
	ui.game.api.post_json(ROUTE,body.merged(selection),feedback.bind(area))

func feedback(ok: bool,data: Dictionary,_code: int,view) -> void:
	if not is_instance_valid(view) or view!=area:return
	busy=false
	again.show()
	outcome=data
	get_tree().call_group("rro_audio","play_effect","complete" if ok and data.get("modifier",0)>=0 else "miss")
	note.size.x=716
	note.text=assessment(data) if ok else data.get("error",{}).get("message","Try once more.")

func assessment(data: Dictionary) -> String:
	if data.has("accuracy") and data.outcome.contains("%"):return data.outcome
	var score=data.get("matchPercent")
	return ("%d%% match    ·    "%score if score!=null else "")+data.outcome
