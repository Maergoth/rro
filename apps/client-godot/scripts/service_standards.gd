extends Control
## Shared reference from the team room and live floor. No ticket is claimed.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("466d81")
const WHITE:=Color("fbfeff")
const PALE:=Color("e8f4f8")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const STAGES:=[
	["Greet and take drink orders","From seating. Bring drinks first.","2 min","2 min"],
	["Take the food order","After drinks, ask about appetizers.","2 min","90 sec"],
	["Serve the appetizer, if ordered","Then take the main order.","8 min","8 min"],
	["Serve the main","From the main order","15 min","15 min"],
	["Check the first bites","After the main reaches the table","2 min","90 sec"],
	["Offer a box or clear","After the main reaches the table","18 min","15 min"]
]
const TIPS:=[
	["server","Start a ticket","Select a ticket to preview it. Choose Start to take it, or use Cover to help another station."],
	["host-busser","Answer calls within 2 minutes","Anyone can check a table. Watch for refills with dinner or after dessert."],
	["cook","Watch the grill and the pass","Food keeps cooking when you step away. Run finished plates promptly. Remakes keep the original target."],
	["dishwasher","Finish the meal","Some guests want dessert. Take payment when they’re ready, then clear and reset the table."]
]
var game
var dismiss: Button

func panel(parent: Control,bounds: Rect2,tone: Color,radius: int) -> Panel:
	var p:=Panel.new()
	p.add_theme_stylebox_override("panel",UI.box(tone,Color.TRANSPARENT,radius))
	UI.place(parent,p,bounds)
	return p

func setup(host) -> void:
	game=host
	var live:=is_instance_valid(game.current_floor)
	if live:game.current_floor.visits_blocked=true
	name="ServiceStandardsGuide"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	UI.block(self,Rect2(0,0,1600,900),Color("082a49b0"))
	var page:=panel(self,Rect2(151,61,1298,778),WHITE,42)
	UI.mark(page,"manager",43,32,54,SEA)
	UI.text(page,Rect2(114,18,752,65),"Service standards",39,INK,870,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(page,Rect2(116,78,930,31),"Use the column for when the party arrived. Keep that pace through the meal.",18,MID,610)
	dismiss=UI.button(page,Rect2(1064,36,190,53),"Back to shift" if live else "Back to team",close,18)
	UI.skin(dismiss,INK,INK,SEA,26)
	var timetable:=panel(page,Rect2(42,133,706,546),PALE,28)
	UI.text(timetable,Rect2(26,10,340,48),"Table timing",23,INK,820)
	UI.text(timetable,Rect2(402,10,145,48),"Off hours",17,SEA,790,CENTER)
	UI.text(timetable,Rect2(554,10,135,48),"Rush",17,Color("995018"),790,CENTER)
	for i in STAGES.size():
		var y:=62+80*i
		var step: Array=STAGES[i]
		if i%2==0:panel(timetable,Rect2(10,y,686,78),WHITE,17)
		UI.text(timetable,Rect2(26,y+8,378,32),step[0],19,INK,800)
		UI.text(timetable,Rect2(26,y+39,378,29),step[1],16,MID,570)
		UI.text(timetable,Rect2(402,y,145,78),step[2],20,SEA,820,CENTER)
		UI.text(timetable,Rect2(554,y,135,78),step[3],20,Color("995018"),820,CENTER)
	for i in TIPS.size():
		var tip: Array=TIPS[i]
		var y:=132+i*138
		var badge:=panel(page,Rect2(785,y+8,54,54),Color("cff2e4"),27)
		UI.mark(badge,tip[0],10,10,34,SEA)
		UI.text(page,Rect2(856,y,398,42),tip[1],21,INK,820)
		var detail:=UI.text(page,Rect2(856,y+42,398,87),tip[2],17,MID,580)
		detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		detail.vertical_alignment=VERTICAL_ALIGNMENT_TOP
		if i<TIPS.size()-1:UI.block(page,Rect2(856,y+128,390,1),PALE)
	var foot:=panel(page,Rect2(42,699,1212,51),INK,26)
	UI.text(foot,Rect2(22,0,798,51),"Guests leave after one hour. Settle the bill before they go.",18,WHITE,690)
	if live:UI.text(foot,Rect2(834,0,356,51),"Service continues while you read.",17,Color("b4f4cc"),720,HORIZONTAL_ALIGNMENT_RIGHT)
	dismiss.grab_focus()

func close() -> void:
	if game.menu_window==self:
		game.menu_window=null
		if is_instance_valid(game.current_floor):game.current_floor.visits_blocked=false
	queue_free()
