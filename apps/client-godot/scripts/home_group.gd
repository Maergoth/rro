extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## A group invitation is live only in the leader's current home session.
const UI=preload("res://scripts/atlas_ui.gd")
const Catalog=preload("res://scripts/home_catalog.gd")
const INK=Color("103957")
const SEA=Color("006f78")
const PALE=Color("e6f5f7")
const GREEN=Color("c2ef74")
const PAPER=Color("fbfeff")
var room
var box:Panel
var content:Control
var feedback:Label
var crew:Dictionary={}
var actions:Dictionary={}
var pending:=false
var confirming:=false
var refresh_in:=0.

func setup(home) -> void:
	room=home
	UI.block(self,Rect2(0,0,1600,900),Color("041b3294")).mouse_filter=MOUSE_FILTER_STOP
	box=Panel.new()
	box.add_theme_stylebox_override("panel",UI.box(PAPER,Color.TRANSPARENT,36))
	UI.place(self,box,Rect2(425,151,750,598))
	UI.mark(box,"crew",35,26,43,SEA)
	UI.text(box,Rect2(94,17,450,58),"Group up",32,INK,840)
	UI.back_button(box,Rect2(592,24,126,48),room.dismiss)
	feedback=UI.text(box,Rect2(37,478,674,38),"Checking this home…",16,SEA,740)
	request()

func _process(delta:float) -> void:
	if pending or confirming or not is_visible_in_tree():return
	refresh_in-=delta
	if refresh_in<=0.:request()

func request(payload:Dictionary={}) -> void:
	if pending:return
	pending=true
	if not payload:
		room.game.api.get_json("/v1/crew",received)
	else:
		feedback.text="Updating crew…"
		room.game.api.post_json("/v1/crew",payload,received)

func received(ok:bool,data:Dictionary,_status:int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	pending=false
	refresh_in=3.
	if not ok or not data.has("meeting"):
		feedback.text=data.get("error",{}).get("message","You’re no longer in this home.")
		refresh_in=1.5
		return
	feedback.text=Bindings.hint("Face a friend’s stopped car and press E to ask for a ride.") if data.joined else "You keep your own money, gear and job."
	if crew==data and not confirming:return
	crew=data
	room.group_state=crew
	confirming=false
	draw_group()

func draw_group() -> void:
	if is_instance_valid(content):
		content.hide()
		content.queue_free()
	actions.clear()
	content=Control.new()
	UI.place(box,content,Rect2(32,84,686,496))
	var joined:bool=crew.joined
	var opening:bool=crew.meeting.open
	var heading:="Crew members" if joined else "People here"
	if joined and crew.house:heading=crew.house.name
	var people:Array=crew.people if joined else crew.meeting.people
	var trim:=81*(4-mini(people.size(),4)) if people else 0
	box.size.y=598-trim
	box.position.y=roundf((900.-box.size.y)*.5)
	feedback.position.y=478-trim
	var bottom:=434-trim
	UI.text(content,Rect2(5,0,674,44),heading+"   ·   "+str(people.size()),20,INK,780)
	var list:=ScrollContainer.new()
	UI.place(content,list,Rect2(0,53,686,328-trim))
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus=true
	var stack:=VBoxContainer.new()
	stack.add_theme_constant_override("separation",7)
	stack.size_flags_horizontal=SIZE_EXPAND_FILL
	list.add_child(stack)
	if not people:
		UI.mark(content,"home",308,108,70,SEA)
		UI.text(content,Rect2(4,196,678,50),"No one else here yet",23,INK,800,HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(content,Rect2(4,246,678,40),"Invite a friend from Access, then open your crew.",17,SEA,640,HORIZONTAL_ALIGNMENT_CENTER)
	for person in people:
		var row:=Panel.new()
		row.custom_minimum_size=Vector2(0,74)
		row.add_theme_stylebox_override("panel",UI.box(PALE,Color.TRANSPARENT,20))
		stack.add_child(row)
		UI.mark(row,"player",18,19,35,SEA)
		var name_tag:String=person.name+("  ·  You" if person.get("me",false) else "")
		UI.text(row,Rect2(69,5,393,33),name_tag,20,INK,800)
		var caption:String
		if joined:
			caption=("Leader" if person.leader else "Member")+"   ·   "+("Here" if person.here else "At work" if person.working else "Away")
		else:
			caption="Open crew" if person.open else "In a crew" if person.grouped else "Not grouped"
			if person.open:
				actions[person.id]=Catalog.button(row,Rect2(474,13,174,48),"Join crew",request.bind({"action":"join","leaderId":person.id}),GREEN)
		UI.text(row,Rect2(69,36,385,32),caption,16,SEA,670)
	if joined:
		actions.leave=Catalog.button(content,Rect2(0,bottom,214,53),"Confirm" if confirming else "Disband crew" if crew.leader else "Leave crew",leave,Color("ffe2d7"))
	if confirming:
		actions.cancel=Catalog.button(content,Rect2(236,bottom,450,53),"Keep crew",cancel)
		feedback.text="Disband this crew for everyone?" if crew.leader else "Leave this crew and keep your current job?"
	elif not joined or crew.leader:
		var x:=236 if joined else 0
		var label:="Stop accepting members" if opening else "Open crew to this home" if joined else "Start a crew here"
		actions.open=Catalog.button(content,Rect2(x,bottom,686-x,53),label,request.bind({"action":"gather","open":not opening}),PALE if opening else GREEN)

func leave() -> void:
	if pending:return
	if confirming:
		request({"action":"leave","confirm":true})
		return
	confirming=true
	draw_group()

func cancel() -> void:
	confirming=false
	refresh_in=0.
	draw_group()
