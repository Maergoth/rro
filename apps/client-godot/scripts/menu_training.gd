extends "res://scripts/practice.gd"
## Choose a pairing from this restaurant. Reuse live stations in a table drill.
const Picture=preload("res://scripts/menu_picture.gd")
const Target=preload("res://scripts/recipe_target.gd")
const STAGES={"order":"Server","prep":"Cook","sear":"Cook","inspect":"Chef","pour":"Server","tray":"Server"}
const SHORT={"order":"Order","prep":"Prep","sear":"Grill","inspect":"Plate","pour":"Make a drink","tray":"Tray"}
const COUNTERS={"fountain":"Fountain","brewer":"Hot brewer","well":"Bar well"}
var restaurant: String
var catalog: Dictionary={}
var cards: Dictionary={}
var side_cards: Dictionary={}
var tip: Label
var pairing: Label
var course_switch: Button
var main_cards:Array[Button]=[]
var main_page:=0
var prior:Button
var following:Button
var drink_cards:Array[Button]=[]
var drink_page:=0
var prior_drinks:Button
var following_drinks:Button

func setup_menu(host,house: String,venue: String) -> void:
	ui=host
	restaurant=house
	title=venue
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,273,23,55,"chef",LIME,INK)
	heading=ui.label(panel,Rect2(345,21,680,60),"Menu training",36,INK,860)
	show_status()
	caption=ui.label(panel,Rect2(61,125,961,65),"Reading today's menu…",20,MID,660,CENTER)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note=ui.label(panel,Rect2(61,665,952,85),"",18,GREEN,730,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=ui.button(panel,Rect2(804,688,216,59),"Try again",retry,LIME,INK,19)
	again.hide()
	refresh_menu()

func refresh_menu() -> void:
	ui.game.api.post_json(ROUTE,{"shiftId":ui.game.current_shift_id},loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not is_inside_tree() or is_queued_for_deletion():return
	if not ok:
		caption.text=data.get("error",{}).get("message","Can’t load the service menu.")
		return
	catalog=data.menu
	house_menu=data.menu
	ui.update_training(data)
	var previous: String=selection.get("sideId","")
	selection={"restaurantId":restaurant,"course":selection.get("course",1),
		"menuId":selection.menuId if selection.get("menuId") in catalog.mains else catalog.mains[0],
		"drinkId":selection.drinkId if selection.get("drinkId") in catalog.drinks else catalog.drinks[0]}
	if catalog.get("sides"):
		selection.sideId=previous if previous in catalog.sides else catalog.sides[0]
	menu()

func leave() -> void:
	if busy and (is_instance_valid(workspace) or kind=="sear"):return
	if workspace is Well:
		workspace.close()
		return
	if is_instance_valid(cooking):
		cooking.leave()
		return
	advance.hide()
	if kind=="":queue_free()
	else:
		clear_area()
		busy=false
		request_id=""
		kind=""
		back.text="Back to training"
		caption.text="Reading today's menu…"
		refresh_menu()

func menu() -> void:
	clear_area()
	busy=false
	kind=""
	request_id=""
	status.text=ui.training_status()
	options.clear()
	cards.clear()
	main_cards.clear()
	drink_cards.clear()
	side_cards.clear()
	back.text="Back to training"
	heading.text="Menu training"
	caption.text="Pair a dish with a drink. Pick any station below to practice this order."
	var row:=0
	for is_main in [true,false]:
		var items: Array=catalog.mains if is_main else catalog.drinks
		var choices: Array=catalog.choices if is_main else catalog.drinkChoices.duplicate()
		if not is_main:choices.sort_custom(func(left,right):return left.weight>right.weight)
		var per_page:=3 if is_main else 5
		var paged:bool=items.size()>per_page
		var span:=882./per_page if paged else 972./items.size()
		if paged and is_main:
			prior=ui.button(area,Rect2(0,0,38,106),"‹",_page.bind(-1),PALE,INK,25)
			following=ui.button(area,Rect2(922,0,38,106),"›",_page.bind(1),PALE,INK,25)
			prior.tooltip_text="Previous entrées"
			following.tooltip_text="Next entrées"
		elif paged:
			prior_drinks=ui.button(area,Rect2(0,114,38,106),"‹",_page_drinks.bind(-1),PALE,INK,25)
			following_drinks=ui.button(area,Rect2(922,114,38,106),"›",_page_drinks.bind(1),PALE,INK,25)
			prior_drinks.tooltip_text="Previous drinks"
			following_drinks.tooltip_text="Next drinks"
		var i:=0
		for entry in choices:
			if entry.id not in items:continue
			var x:float=45+(i%per_page)*span if paged else i*span
			var tile: Button=ui.button(area,Rect2(x,row*114,span-12,106),"",select.bind("menuId" if is_main else "drinkId",entry.id),PALE,INK)
			var art:=Picture.new(entry.get("recipeId",catalog.get("variations",{}).get(entry.id,entry.id)))
			if is_main:
				art.first_course=catalog.get("variations",{}).get("tomato","tomato")
				art.paired=entry.has("firstCourse")
				UI.place(tile,art,Rect2(6,12,85,82))
			else:UI.place(tile,art,Rect2((span-12-66)/2.,1,66,52))
			if is_main:
				main_cards.append(tile)
				if entry.id==selection.menuId:main_page=floori(i/3.)
				var title:Label=ui.label(tile,Rect2(94,1,span-110,50),entry.label,17,INK,830)
				title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				title.add_theme_constant_override("line_spacing",0)
				ui.label(tile,Rect2(94,47,span-110,25),entry.difficulty+"   ·   "+("2 courses" if entry.courses>1 else entry.crust),14,MID,680)
				ui.label(tile,Rect2(94,71,span-110,29),Target.card(entry),13 if entry.has("firstCourse") else 16,GREEN,820)
				tile.tooltip_text=Target.hint(entry)
			else:
				drink_cards.append(tile)
				if entry.id==selection.drinkId:drink_page=floori(i/5.)
				var title:Label=ui.label(tile,Rect2(2,51,span-16,26),entry.label,15 if str(entry.label).length()>17 or paged else 18,INK,820,CENTER)
				title.clip_text=true
				tile.tooltip_text=entry.label
				var counter:String=COUNTERS.get(entry.get("station",""),"Drinks")
				ui.label(tile,Rect2(2,77,span-16,23),"%s  ·  %d step%s"%[counter,entry.steps,"" if entry.steps==1 else "s"],14,GREEN,680,CENTER)
			cards[entry.id]=tile
			i+=1
		row+=1
	if main_cards.size()>3:_page(0)
	if drink_cards.size()>5:_page_drinks(0)
	if catalog.get("sides"):
		ui.label(area,Rect2(0,227,140,50),"Side with main",17,INK,760,CENTER)
		var span: float=828./catalog.sides.size()
		for entry in catalog.sideChoices:
			if entry.id not in catalog.sides:continue
			var tile: Button=ui.button(area,Rect2(140+side_cards.size()*span,227,span-8,50),"",select.bind("sideId",entry.id),PALE,INK)
			var art:=Picture.new(catalog.get("variations",{}).get(entry.id,entry.id))
			UI.place(tile,art,Rect2(7,5,39,39))
			var label: Label=ui.label(tile,Rect2(46,0,span-62,50),entry.label,16,INK,780,CENTER)
			label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			side_cards[entry.id]=tile
	var detail: Panel=ui.panel(area,Rect2(0,284,960,100),INK,25)
	pairing=ui.label(detail,Rect2(14,4,932,32),"",20,WHITE,810,CENTER)
	tip=ui.label(detail,Rect2(14,33,932,65),"",16,Color("a6f2d4"),670,CENTER)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_constant_override("line_spacing",0)
	course_switch=ui.button(detail,Rect2(768,23,175,60),"",switch_course,LIME,INK,17)
	for key in STAGES:
		var x:=options.size()*162
		var b: Button=ui.button(area,Rect2(x,392,150,68),"",start.bind(key),LIME if key=="order" else PALE,INK)
		ui.label(b,Rect2(0,4,150,31),SHORT[key],20,INK,820,CENTER)
		var job:Label=ui.label(b,Rect2(5,34,75,24),STAGES[key]+"  ·",14,MID,660,HORIZONTAL_ALIGNMENT_RIGHT)
		job.name="Job"
		var count: Label=ui.label(b,Rect2(86,34,60,24),"",14,GREEN,720,HORIZONTAL_ALIGNMENT_LEFT)
		count.name="Count"
		options[key]=b
	select("menuId",selection.menuId)

func _page(delta:int) -> void:
	var last:=ceili(main_cards.size()/3.)-1
	main_page=clampi(main_page+delta,0,last)
	for i in main_cards.size():main_cards[i].visible=floori(i/3.)==main_page
	prior.disabled=main_page==0
	following.disabled=main_page==last

func _page_drinks(delta:int) -> void:
	var last:=ceili(drink_cards.size()/5.)-1
	drink_page=clampi(drink_page+delta,0,last)
	for i in drink_cards.size():drink_cards[i].visible=floori(i/5.)==drink_page
	prior_drinks.disabled=drink_page==0
	following_drinks.disabled=drink_page==last

func switch_course() -> void:
	selection.course=3-int(selection.course)
	select("menuId",selection.menuId)

func select(field: String,id: String) -> void:
	if field=="menuId" and selection.get(field)!=id:selection.course=1
	selection[field]=id
	for group: Dictionary in [cards,side_cards]:
		for key in group:
			var picked: bool=key in [selection.menuId,selection.drinkId,selection.get("sideId")]
			UI.skin(group[key],Color("d8f8e7") if picked else PALE,GREEN if picked else PALE,Color("c7efe6"),23)
			group[key].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
	var dish: Dictionary=catalog.choices.filter(func(d):return d.id==selection.menuId)[0]
	var drink: Dictionary=catalog.drinkChoices.filter(func(d):return d.id==selection.drinkId)[0]
	var study:=str(dish.label)
	course_switch.visible=dish.has("secondCourse")
	pairing.size.x=740 if course_switch.visible else 932
	tip.size.x=pairing.size.x
	if not course_switch.visible:selection.course=1
	var paired:=dish.has("firstCourse") and course_switch.visible
	course_switch.text=("View main" if selection.course==1 else "View starter") if paired else "View course %d"%(3-int(selection.course))
	if selection.course==2:dish=dish.secondCourse
	elif paired:dish=dish.firstCourse
	caption.text="Study "+study+" with "+str(drink.label)+("   ·   Table target "+Target.duration(dish.targetSeconds) if dish.get("targetSeconds") else "")+"\nChoose a station and pass each step. Retry any miss to finish the drill."
	var layers:=PackedStringArray()
	for ingredient in dish.garnish:layers.append(catalog.ingredients[int(ingredient)])
	var step:="Course %d   "%selection.course if course_switch.visible else ""
	if paired:step="Starter   ·   " if selection.course==1 else "Main   ·   "
	pairing.text=step+dish.cut+"   ·   "+dish.crust
	if not paired or selection.course!=1:
		var side: String=dish.side
		for option in catalog.get("sideChoices",[]):
			if option.id==selection.get("sideId"):side=option.label
		pairing.text+="   ·   "+side
	if not course_switch.visible:pairing.text+="     "+" › ".join(layers)
	tip.text=dish.method
	var guide:=Target.grill_guide(dish)
	if selection.course==2 and dish.get("id")=="tasting" and guide:
		tip.text="Prep onion, cheese and basil. Baste 3 times. Stir onions half a turn."
	if guide:tip.text+="\n"+("Live   ·   " if dish.get("tomato") or dish.get("protein")==null else "Standard medium   ·   ")+guide
	for station in options:
		var phases:=int(drink.steps if station=="pour" else 3 if station=="order" else dish.phaseCounts[station])
		options[station].get_node("Count").text="1 step" if phases==1 else "%d steps"%phases
		options[station].tooltip_text=STAGES[station]+"   ·   "+HINTS[station]
		options[station].disabled=selection.course==2 and station in ["order","pour"]
	options.order.tooltip_text="Match the main, side and drink to this menu. Practice a spoken order under Server."
	note.size.x=952
	var counter_name:String=COUNTERS.get(drink.get("station",""),"Drinks")
	options.pour.get_node("Job").text="Bar  ·" if drink.get("station")=="well" else "Server  ·"
	options.pour.tooltip_text=counter_name+"   ·   "+HINTS.pour
	var blend:=PackedStringArray()
	for part in drink.mix:blend.append("%d ml %s"%[part.ml,part.label])
	if drink.get("blendMs"):blend.append("Blend %.1f s"%(drink.blendMs*.001))
	if drink.get("garnish"):blend.append(drink.garnish)
	note.text="The second course goes to the same table. Drinks went out at the start." if selection.course==2 else "%s    ·    %d ml    ·    %s\n%s"%[drink.label,drink.ml,counter_name,"    ›    ".join(blend)]

func start(key: String) -> void:
	if busy:return
	advance.hide()
	role=STAGES[key].to_lower()
	super.start(key)
	back.text="Back to menu"
