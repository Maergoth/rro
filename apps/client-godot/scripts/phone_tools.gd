extends Control
## Small offline apps. The notepad uses the same conflict-aware server store as N.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("122e3c")
const SEA:=Color("006758")
const PAPER:=Color("fff8e6")
const WIKI:={
	"Getting around":"Open Maps and pick a stop. A car with a built-in tablet can auto-drive while you use the phone. A mounted device gives directions. Press F to take control. Stop and open the door to walk out. Hold Shift for extra speed and release it before a turn.",
	"Gas, charging and emergency service":"Park in a Relay lane and step out. Click the red pump’s nozzle or the green EV charger, then click the round port by your rear wheel. Hold the mouse button on the handle to fill. Release to stop and pay. Disconnect with E and click the holder to return it. Utilities → Tow offers home charging, emergency fuel and towing.",
	"Parking and towing":"Drive or reverse into a marked bay or your garage. Stop, open the door and step out to park. You can also park parallel to the curb. Leave a vehicle in a travel lane for ten minutes and a tow moves it to legal parking. Find your keys on the map. A submerged car returns home with full damage.",
	"Host greetings and seating":"Face approaching guests. Follow the timed prompts at 15 feet to acknowledge, 10 feet to speak and 5 feet to hold the door. Thank guests on their way out. Smile at seated diners and check for questions or a request to switch tables. Wipe dirty settings before seating the next party.",
	"Glass in Ice and restocking":"Drag slowly past other bottles and return each to its own spot. A hard collision closes the ice well. Aim at the skull for instructions. Carry three hot water loads from the sink, then three fresh ice loads from the kitchen machine. Stand still to fill and pour. Bottle replacements take 20 seconds each.",
	"Health and recovery":"First aid near the light switch restores Physical Health. A break in the walk-in or on the service pad restores Mental Health. Use the staff care key at the right spot. Each use restores 5 with a minute between visits. A clinic restores both for $25 while off duty. Each day restores 10% of what is missing.",
	"Hiring and crew bonuses":"Check the company computer for applicants. Stamina delays breaks, Dexterity speeds work, Charisma softens mistakes and Intelligence helps cover a different job. Pair matching purple symbols on active NPCs for a shared bonus. Legendary workers bring a talent that works alone. Hiring during a shift changes the next crew.",
	"Getting a job":"Check Jobs for openings, then travel to the restaurant. Walk inside to apply. Pick your duty before clocking in. Watch local rush hours and the service standards for each venue.",
	"Skills and training":"A character's level is the sum of their skill levels. Open Character to inspect the skill web. Follow linked nodes to train skills. Stamina helps physical work, intellect helps mental work, dexterity improves finesse and speed, and charisma helps with people and prices.",
	"Homes and building":"Find a house or lot in Store. Open the door to enter. Start on the ground floor and add stairs to unlock the next level, up to 20. Homes hold 1,000 pieces across placed furniture and storage. A switch controls lights over the same flooring.",
	"Roommates and clothes":"Invite roommates at home. Sleeping in a bed sets your spawn point. Household bonuses are shared among occupants. Clothes go to a wardrobe. Sell unused clothes or add a wardrobe if it fills up.",
	"Food and groceries":"Favorite a restaurant in Food, then tap its logo for directions. Groceries in Store go to your kitchen. Buy up to twelve packs per order. Check the remaining shelf life and cook a meal for a rested bonus.",
	"Fishing":"Buy tackle at the pier. Watch the bobber and click as it dips. Hold to reel and ease off when the fish runs. Watch both your rod and your line. Wear the fish down and bring it close to land it.",
	"Friends, posts and calls":"Use Comms to find contacts and send requests. Friend Finder only lists players who opt in. Choose who can see each post in Social. Calls need acceptance. Use the call screen to mute or hang up.",
	"Pocket games":"Upgraded phones include Games. In Kite Post, Shift doubles forward speed. In Glass Kiln, match four touching tiles to score. In Pearl Tide, hit every orange orb. In Salt Crypt, explore optional rooms for better rewards and tougher fights.",
	"Money and cars":"Car costs include normal upkeep and any loan payments. Collisions add damage costs. At a dealer you can repair a vehicle or trade it in. Keep cash for home and car bills.",
	"Phone controls":"Escape or P opens the phone in ordinary play. Drag the curved arrows at the bottom right to rotate it. Back steps out of an app. The center bar takes you home. Open Utilities for settings or to leave the game."}
var launcher
var app:=""
var filter:LineEdit
var list:ScrollContainer
var items:VBoxContainer
var article:=""
var page:Control
var notebook
var output:Label
var number:="0"
var operand:=0.
var operator:=""
var replace_number:=false
var hour:=0
var minute:=0
var alarm_caption:Label
var weather:Control

func setup(root,slug:String) -> void:
	launcher=root
	app=slug
	resized.connect(layout)
	match app:
		"search","web","support":_search()
		"calculator":_calc()
		"alarm":_alarm()
		"notepad":
			notebook=preload("res://scripts/server_notepad.gd").new()
			add_child(notebook)
			notebook.setup(launcher.host.game)
			notebook.tree_exiting.connect(_paper_closed)
			launcher.host.notice.text="Left-click to type. Right-drag for ink. Close to save."
		"forecast":
			weather=Control.new()
			add_child(weather)
			weather.draw.connect(launcher.draw_weather.bind(weather))
			launcher.service.weather(launcher.region())
	layout()

func _paper_closed() -> void:
	if launcher.tools==self and not launcher.host.is_queued_for_deletion() and not launcher.host.game.is_queued_for_deletion():
		launcher.back.call_deferred()

func layout() -> void:
	if is_instance_valid(filter):
		filter.size=Vector2(size.x,64)
		list.position=Vector2(0,86)
		list.size=size-Vector2(0,86)
		items.custom_minimum_size.x=size.x-24
	if is_instance_valid(page):
		page.scale=Vector2.ONE*minf(size.x/page.size.x,size.y/page.size.y)
		page.position=(size-page.size*page.scale)*.5
	if is_instance_valid(notebook):
		notebook.scale=Vector2.ONE*minf(size.x/notebook.size.x,size.y/notebook.size.y)
		notebook.position=(size-notebook.size*notebook.scale)*.5
	if weather:
		weather.position=Vector2(10,(size.y-196)*.46)
		weather.size=Vector2(size.x-20,196)
		weather.queue_redraw()
	update_status()

func update_status() -> void:
	if weather:
		weather.queue_redraw()
		launcher.host.notice.text="Hourly outlook   ·   "+launcher.region().replace("-"," ").to_upper()+"   ·   District time"
	if alarm_caption:
		alarm_caption.text="Next alarm    "+launcher.service.alarm_text() if launcher.service.alarm else "No alarm set"
		launcher.host.notice.text="Local time   ·   Alerts while signed in to this character."

func _search() -> void:
	filter=LineEdit.new()
	add_child(filter)
	filter.clear_button_enabled=true
	filter.placeholder_text="Search apps or the District Wiki" if app=="search" else "Find a topic"
	filter.add_theme_font_size_override("font_size",25)
	filter.add_theme_stylebox_override("normal",UI.box(Color.WHITE,SEA,20,2))
	filter.add_theme_stylebox_override("focus",UI.box(Color.WHITE,INK,20,3))
	for key in ["font_color","caret_color","font_placeholder_color","clear_button_color"]:filter.add_theme_color_override(key,INK)
	filter.text_changed.connect(_results)
	list=ScrollContainer.new()
	list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(list)
	items=VBoxContainer.new()
	items.add_theme_constant_override("separation",12)
	list.add_child(items)
	_results("")
	if app=="search":filter.grab_focus()

func _row(label:String,fn:Callable,accent:=false) -> void:
	var b:Button=launcher.host.action(items,Rect2(),label,fn,accent,24)
	b.custom_minimum_size.y=70
	b.clip_text=true

func _results(value:String) -> void:
	for child in items.get_children():
		items.remove_child(child)
		child.queue_free()
	list.scroll_vertical=0
	var q:=value.to_lower().strip_edges()
	if app=="support":
		_row("Copy support details",_diagnostic,true)
		_row("Review controls and graphics",launcher.open_app.bind("options"))
	if app=="search":
		for slug:String in launcher.LABELS:
			if slug in ["home","people","mailbox"] or not launcher.available(slug):continue
			var label:String=launcher.LABELS[slug]
			var terms:=" charge charging battery gas fuel rescue roadside emergency" if slug=="tow" else ""
			if q and not (label+" "+slug+terms).to_lower().contains(q):continue
			_row(label,launcher.open_app.bind(slug),true)
	for key:String in WIKI:
		if q and not (key+" "+WIKI[key]).to_lower().contains(q):continue
		_row(key,_read.bind(key))
	launcher.host.notice.text="Nothing found. Try a different word." if not items.get_child_count() else ""
	launcher.host.phone.refresh()

func _read(key:String) -> void:
	article=key
	for child in items.get_children():
		items.remove_child(child)
		child.queue_free()
	list.scroll_vertical=0
	_row("‹    Results",_return,true)
	for line:String in [key,WIKI[key]]:
		var label:=UI.text(items,Rect2(),line,32 if line==key else 27,INK,810 if line==key else 560)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.clip_text=false
		label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	launcher.host.phone.refresh()

func _return() -> void:
	article=""
	_results(filter.text)

func _diagnostic() -> void:
	var details:="Rush & Revenue Online   %s\n%s   ·   %s\nDistrict   %s\nPhone   %s"%[launcher.host.game.CLIENT_VERSION,OS.get_name(),Engine.get_version_info().string,launcher.region(),launcher.host.phone.model]
	DisplayServer.clipboard_set(details)
	launcher.host.notice.text="Game version, system, district and phone copied. Paste into your support report."

func _calc() -> void:
	page=Control.new()
	UI.place(self,page,Rect2(0,0,604,632))
	output=UI.text(page,Rect2(8,0,582,102),"0",46,INK,800,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 20:
		var token:String=["C","±","%","÷","7","8","9","×","4","5","6","−","1","2","3","+","0",".","‹","="][i]
		launcher.host.action(page,Rect2((i%4)*152,106+floori(i/4.)*105,142,95),token,key.bind(token),i%4==3,34)

func key(token:String) -> void:
	if number=="Error" or token=="C":
		number="0"
		operand=0.
		operator=""
		replace_number=false
	if token=="C":
		output.text=number
		launcher.host.phone.refresh()
		return
	if token=="‹":
		number=number.left(-1)
		if number in ["","-"]:number="0"
	elif token=="±":number=str(-float(number))
	elif token=="%":number=str(float(number)*.01)
	elif token in ["+","−","×","÷","="]:
		var n:=float(number)
		if not replace_number:
			match operator:
				"+":n=operand+n
				"−":n=operand-n
				"×":n=operand*n
				"÷":n=operand/n if n!=0 else NAN
		operand=n
		number=str(n) if is_finite(n) else "Error"
		operator="" if token=="=" else token
		replace_number=true
	else:
		if replace_number:number="0"
		replace_number=false
		if token==".":
			if not "." in number:number+="."
		elif number.length()<13:number=token if number=="0" else number+token
	output.text=number+"   "+operator if replace_number else number
	launcher.host.phone.refresh()

func _alarm() -> void:
	var now:=Time.get_time_dict_from_system()
	hour=now.hour
	minute=now.minute
	if launcher.service.alarm:
		var time:String=launcher.service.alarm_text()
		hour=time.left(2).to_int()
		minute=time.right(2).to_int()
	else:adjust(5)
	page=Control.new()
	UI.place(self,page,Rect2(0,0,654,496))
	alarm_caption=UI.text(page,Rect2(0,0,654,60),"",26,SEA,710,HORIZONTAL_ALIGNMENT_CENTER)
	output=UI.text(page,Rect2(0,136,654,129),"",85,INK,830,HORIZONTAL_ALIGNMENT_CENTER)
	for i in 4:
		var delta:int=[60,1,-60,-1][i]
		launcher.host.action(page,Rect2(113+i%2*230,68 if i<2 else 273,194,67),"+ "+("hour" if i==0 else "minute") if i<2 else "− "+("hour" if i==2 else "minute"),adjust.bind(delta),false,24)
	launcher.host.action(page,Rect2(12,389,301,87),"Clear",launcher.service.set_alarm.bind(0),false,26)
	launcher.host.action(page,Rect2(330,389,310,87),"Set alarm",func():launcher.service.schedule(hour,minute),true,26)
	adjust(0)

func adjust(delta:int) -> void:
	var total:=posmod(hour*60+minute+delta,1440)
	hour=floori(total/60.)
	minute=total%60
	if output:output.text="%02d : %02d"%[hour,minute]
	launcher.host.phone.refresh()
