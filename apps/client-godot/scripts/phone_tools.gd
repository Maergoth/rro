extends Control
## Small offline apps. The notepad uses the same conflict-aware server store as N.
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("122e3c")
const SEA:=Color("006758")
const PAPER:=Color("fff8e6")
const CREDITS:="Map credits"
const MAP_SOURCES:={
	"OpenFreeMap":"https://openfreemap.org/",
	"© OpenMapTiles":"https://openmaptiles.org/",
	"© OpenStreetMap contributors":"https://www.openstreetmap.org/copyright",
	"Open Database License 1.0":"https://opendatacommons.org/licenses/odbl/1-0/"}
const WIKI:={
	"Help and shortcuts":"Search for a task such as clock out or tow home. Back returns to your results. The center bar goes home. For settings and key bindings, open Utilities → Options. For help with a problem, open Utilities → Support and copy your game version and device details.",
	"Getting around":"Open Maps and pick a stop. In the driver’s seat, press F to start Auto if your car has built-in navigation. Close the doors and check your fuel or charge first. Press F again, steer or brake to take over. A mounted phone gives directions. Stop and press E to get out.",
	"Sharing a ride":"On foot, face another player’s stopped car and press E to ask for a ride. The driver presses Y to accept or N to decline. As a passenger you can open Maps or your phone. Wait for a full stop and press E to get out.",
	"Neighbours and pets":"Face a pedestrian and press E to say hello. Look down at a nearby cat or dog and wait for the pet prompt. Press E to reach out. Walking away or looking away ends the stroke. You may see a small flock pass overhead.",
	"Street crossings":"Watch the crosswalks. Auto and local traffic follow posted stop signs and traffic lights. In Japan and Britain, keep left. A collision with a pedestrian can cost the driver Mental Health. Allow room for people to cross before you turn.",
	"Gas, charging and emergency service":"Park in a Relay lane and step out. Click the red pump’s nozzle or the green EV charger, then follow the open cover to the round port by your rear wheel and click it. Hold the mouse button on the handle to fill. Release to stop and pay. Disconnect with E and click the holder to return it. Utilities → Tow offers home charging, emergency fuel and towing.",
	"Parking and towing":"Park in a marked bay or your garage, or parallel to the curb. A car left blocking traffic can be towed after ten minutes. For a tow, step outside on foot. Open Utilities → Tow → Tow car and choose Nearest Relay or My home if available. You stay where you are. A flooded car goes to Relay for recovery.",
	"Dining and leaving":"At the host stand, choose Be seated to dine or Work here to ask about a job. Each diner pays their own check. Select Pay & leave to review yours and confirm when you’re ready. You can leave before the first course.",
	"Ordering at a table":"Invite a friend before ordering. Open the menu with M and call your server with R. When they reach you, order your course. Click served food or drinks to eat or sip. F lets you stand or sit again. To finish the visit, choose Pay & leave, then Leave restaurant.",
	"First shift and training":"At work, approach a station from the staff side and press E. To practice, find an empty dining table with your hands free, press E to sit and T for Training. Stand with E before taking a live ticket. Your shift and the guests’ clocks keep running.",
	"Orders, trays and mistakes":"Use N to write down seat numbers and changes. At the pass, collect a plate or balance a tray, then press E. At the table, drag each item to the guest who ordered it. For a replacement, use Recook at the heated pass and select the seat and reason.",
	"Checking ID":"Before serving alcohol, ask for ID at the guest’s seat. Match the photo to the person, compare the birth date with Today and check the expiration. The game requires age 21 or older. Use Accept ID or Refuse ID. Hand back leaves the decision open.",
	"Restrooms and clean hands":"Check the sink, soap, paper towels and toilet paper. Supplies and cleanliness carry over between shifts. A guest uses all three supplies. Hand washing uses soap and towels. Early upkeep gives no task credit. After dirty work, choose Wash hands at a stocked sink or the dish station and stay there for five seconds.",
	"Host greetings and seating":"Face approaching guests. Follow the timed prompts at 15 feet to acknowledge, 10 feet to speak and 5 feet to hold the door. Thank guests on their way out. Smile at seated diners and check for questions or a request to switch tables. Wipe dirty settings before seating the next party.",
	"Mixing at the bar":"Drag the scoop through the ice and release above the rim for each portion. To shake, fit the tin over the glass, shake back and forth, then return to the rim and release to strain. For soda, click the gun to set a glass. Drag from a flavor button to the rim and hold right click to pour.",
	"Carry or restart a drink":"Under Mix, choose a recipe. Drag the finished drink to your hand to serve it or to a numbered pad for pickup. Drag a bad pour to the bar sink to start again. If you serve before ringing it in, add the drink to the guest’s check afterward. Always verify ID before serving alcohol.",
	"Glass in Ice and restocking":"Drag slowly past other bottles and return each to its own spot. A hard collision closes the ice well. Carry three hot water loads from a sink, then three ice loads from the kitchen machine. Stand still to fill and pour. A swap takes 20 seconds, uses a fresh 2 L pack and discards whatever was left.",
	"Health and recovery":"First aid near the light switch restores Physical Health. A break in the walk-in or on the service pad restores Mental Health. Press H (default) at the right spot. Each use restores 5 with a minute between visits. A clinic restores both for $25 while off duty. Each day restores 10% of what is missing.",
	"Hiring and crew bonuses":"Check the company computer for applicants. Stamina delays breaks, Dexterity speeds work, Charisma softens mistakes and Intelligence helps cover a different job. Pair matching purple symbols on active NPCs for a shared bonus. Legendary workers bring a talent that works alone. Hiring during a shift changes the next crew.",
	"Getting a job":"Check Apps → Store → Jobs for openings, then travel to the restaurant. Choose Work here at the host stand. Pick your duty before clocking in. To clock out, face the stand and hold F. Watch local rush hours and the service standards for each venue.",
	"Skills and training":"A character's level is the sum of their skill levels. Open Character to inspect the skill web. Follow linked nodes to train skills. Stamina helps physical work, intellect helps mental work, dexterity improves finesse and speed, and charisma helps with people and prices.",
	"Find or tour a home":"Off duty, open Apps → Store → Homes and choose an address. Follow the route to the sale sign, step out and press E. Choose Tour home for a free look. Check the unit number on the apartment landing. Return to the sign to rent or buy.",
	"Homes and building":"On your own land, press B to build. V switches views. Use Page Up and Page Down to change floors. Separate buildings can share the same lot. Connect levels with stairs. In an apartment you can arrange furnishings inside your unit. Use X to store an item. Save before you leave.",
	"Restaurant building":"As owner, press B on your commercial lot. Lay floors for separate buildings. Use Lot tools for stairs and parking. Keep both landings and the path to the street clear. Place tables and stations on any connected floor. Ctrl+Z undoes a change. Check the quote and press Ctrl+S to save. If the plan is rejected, check the rejection message and try again.",
	"Shift controls":"On duty, press Tab for shift controls, C for your character and I for inventory. Use N outside a text box for private notes. To finish work, face the host stand and hold F. The world keeps running while you use the phone.",
	"Eating at home":"After cooking, sit near a dining or coffee table. Aim at the table and press E to serve the meal. Aim at your plate and press E again to eat while seated. Move to stand up.",
	"Roommates and clothes":"Give a friend a key. They become a roommate when they sleep in one of your beds. Sleeping in a bed sets your spawn point. Household bonuses are shared among occupants. Clothes go to a wardrobe. Sell unused clothes or add a wardrobe if it fills up.",
	"Food and groceries":"Favorite a restaurant in Food, then tap its logo for directions. To stock your kitchen off duty, open Apps → Store → Food. Buy up to twelve packs per order. Check the remaining shelf life and cook a meal for a rested bonus.",
	"Fishing":"Buy tackle at the pier. Watch the bobber and click as it dips. Hold to reel and ease off when the fish runs. Watch both your rod and your line. Wear the fish down and bring it close to land it.",
	"Friends, posts and calls":"Use Comms to find contacts and send requests. Friend Finder only lists players who opt in. Camera photos start private. In Social, share with Friends or Everyone. Calls need acceptance. Use the call screen to mute or hang up.",
	"Pocket games":"Upgraded phones include Games. In Kite Post, Shift doubles forward speed. In Glass Kiln, match four touching tiles to score. In Pearl Tide, hit every orange orb.",
	"Salt Crypt":"Read the room map to see which exits connect. Move through the door on the marked side to leave. Check chests, merchants and events along the way. Compare a find with your equipped gear before you sell it.",
	"Money and cars":"Car costs include normal upkeep and any loan payments. Collisions add damage costs. At a dealer you can repair a vehicle or trade it in. Keep cash for home and car bills.",
	"Phone controls":"Escape or P opens the phone in ordinary play. Close the active panel first. Use the curved arrows at the bottom right to rotate the phone. Open Utilities for Options, Main menu or Desktop. To clock out normally, return to the host stand and hold F.",
	CREDITS:"The regional street maps use OpenFreeMap, © OpenMapTiles and © OpenStreetMap contributors under the Open Database License (ODbL) 1.0. The world map uses Natural Earth. Addresses and listings are for play. Select a source below to open it in your browser."}
var launcher
var app:=""
var filter:LineEdit
var list:ScrollContainer
var items:VBoxContainer
var article:=""
var reader:ScrollContainer
var content:VBoxContainer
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
		for scroll:ScrollContainer in [list,reader]:
			if not scroll:continue
			scroll.position=Vector2(0,86)
			scroll.size=size-Vector2(0,86)
		items.custom_minimum_size.x=size.x-24
		if content:content.custom_minimum_size.x=items.custom_minimum_size.x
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
	items=_column(list)
	_results("")
	if app=="search":filter.grab_focus()

func _column(scroll:ScrollContainer) -> VBoxContainer:
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var column:=VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	scroll.add_child(column)
	return column

func _row(label:String,fn:Callable,accent:=false) -> void:
	var b:Button=launcher.host.action(content if reader else items,Rect2(),label,fn,accent,24)
	b.custom_minimum_size.y=70
	b.clip_text=true

func _results(value:String) -> void:
	if reader:_return()
	for child in items.get_children():
		items.remove_child(child)
		child.queue_free()
	list.scroll_vertical=0
	var q:=value.to_lower().replace("-"," ").split(" ",false)
	if app=="support":
		if _matches(q,"Copy support details report version device"):_row("Copy support details",_diagnostic,true)
		if _matches(q,"Review controls and graphics options settings"):_row("Review controls and graphics",launcher.open_app.bind("options"))
		if q.is_empty():_row(CREDITS,_read.bind(CREDITS),true)
	if app=="search":
		for slug:String in launcher.LABELS:
			if slug in ["home","people","mailbox"] or not launcher.available(slug):continue
			var label:String=launcher.LABELS[slug]
			var terms:=" charge charging battery gas fuel rescue roadside emergency" if slug=="tow" else ""
			if not _matches(q,label+" "+slug+terms):continue
			_row(label,launcher.open_app.bind(slug),true)
	for key:String in WIKI:
		if key==CREDITS and app=="support" and q.is_empty():continue
		if not _matches(q,key+" "+WIKI[key]):continue
		_row(key,_read.bind(key))
	launcher.host.notice.text="Nothing found. Try a different word." if not items.get_child_count() else ""
	launcher.host.phone.refresh()

func _matches(words:PackedStringArray,entry:String) -> bool:
	var text:=entry.to_lower().replace("-"," ")
	for word in words:
		if not text.contains(word):return false
	return true

func _read(key:String) -> void:
	if reader:return
	filter.release_focus()
	article=key
	# Keep the filtered list and its scroll offset intact while reading.
	list.hide()
	reader=ScrollContainer.new()
	content=_column(reader)
	layout()
	_row("‹    Results",_return,true)
	for line:String in [key,WIKI[key]]:
		var label:=UI.text(content,Rect2(),line,32 if line==key else 27,INK,810 if line==key else 560)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.clip_text=false
		label.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	if key==CREDITS:
		for source:String in MAP_SOURCES:
			var link:=LinkButton.new()
			link.text=source
			link.uri=MAP_SOURCES[source]
			link.custom_minimum_size.y=52
			link.add_theme_font_override("font",UI.font(630))
			link.add_theme_font_size_override("font_size",23)
			for state in ["font_color","font_hover_color","font_focus_color","font_pressed_color"]:
				link.add_theme_color_override(state,SEA)
			content.add_child(link)
	launcher.host.phone.refresh()

func _return() -> void:
	if not reader:return
	reader.hide()
	reader.queue_free()
	reader=null
	content=null
	article=""
	list.show()
	launcher.host.phone.refresh()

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
