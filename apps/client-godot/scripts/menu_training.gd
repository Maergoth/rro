extends "res://scripts/practice.gd"
## Choose a pairing from this restaurant. Reuse live stations in a table drill.
const Art=preload("res://scripts/menu_editor.gd")
const STAGES={"order":"Server","prep":"Cook","sear":"Cook","inspect":"Chef","pour":"Server","tray":"Server"}
const SHORT={"order":"Order","prep":"Prep","sear":"Grill","inspect":"Plate","pour":"Make a drink","tray":"Tray"}
var restaurant: String
var catalog: Dictionary={}
var cards: Dictionary={}
var tip: Label
var pairing: Label
var course_switch: Button

func setup_menu(host,house: String,venue: String) -> void:
	ui=host
	restaurant=house
	title=venue
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,43,32,65,"chef",LIME,INK)
	heading=ui.label(panel,Rect2(126,21,646,60),"Menu training",36,INK,860)
	show_status()
	back=ui.button(panel,Rect2(811,20,221,57),"Training",leave,PALE,INK,18)
	caption=ui.label(panel,Rect2(61,125,961,65),"Reading today's menu…",20,MID,660,CENTER)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	note=ui.label(panel,Rect2(61,665,952,85),"",18,GREEN,730,CENTER)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	again=ui.button(panel,Rect2(804,688,216,59),"Try again",retry,LIME,INK,19)
	again.hide()
	advance=ui.button(panel,Rect2(570,688,214,59),"Next",next_step,PALE,INK,19)
	advance.hide()
	refresh_menu()

func refresh_menu() -> void:
	ui.game.api.post_json(ROUTE,{"shiftId":ui.game.current_shift_id},loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not is_inside_tree():return
	if not ok:
		caption.text=data.get("error",{}).get("message","Can’t load the service menu.")
		return
	catalog=data.menu
	house_menu=data.menu
	ui.update_training(data)
	selection={"restaurantId":restaurant,"course":selection.get("course",1),
		"menuId":selection.menuId if selection.get("menuId") in catalog.mains else catalog.mains[0],
		"drinkId":selection.drinkId if selection.get("drinkId") in catalog.drinks else catalog.drinks[0]}
	menu()

func leave() -> void:
	if busy:return
	if is_instance_valid(cooking):
		cooking.leave()
		return
	advance.hide()
	if kind=="":queue_free()
	else:
		clear_area()
		kind=""
		back.text="Training"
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
	back.text="Training"
	heading.text="Menu training"
	caption.text="Pair a dish with a drink. Pick any station below to practice this order."
	var row:=0
	for is_main in [true,false]:
		var items: Array=catalog.mains if is_main else catalog.drinks
		var choices: Array=catalog.choices if is_main else catalog.drinkChoices.duplicate()
		if not is_main:choices.sort_custom(func(left,right):return left.weight>right.weight)
		var span:=972./items.size()
		var i:=0
		for entry in choices:
			if entry.id not in items:continue
			var tile: Button=ui.button(area,Rect2(i*span,row*120,span-12,108),"",select.bind("menuId" if is_main else "drinkId",entry.id),PALE,INK)
			var art
			if is_main:
				art=Art.Plate.new()
				art.dish=entry.id
				art.paired=entry.has("firstCourse")
				UI.place(tile,art,Rect2(13,14,100,100))
				art.scale=Vector2(.78,.78)
			else:
				art=Art.Glass.new()
				art.drink=entry.id
				UI.place(tile,art,Rect2((span-12-48)/2.,2,80,80))
				art.scale=Vector2(.60,.60)
			art.mouse_filter=Control.MOUSE_FILTER_IGNORE
			if is_main:
				ui.label(tile,Rect2(94,8,span-110,32),entry.label,19,INK,830)
				ui.label(tile,Rect2(94,39,span-110,28),entry.difficulty+"   ·   "+("2 courses" if entry.courses>1 else entry.side),16,MID,680)
				ui.label(tile,Rect2(94,67,span-110,30),Art.Target.card(entry),15 if entry.has("firstCourse") else 16,GREEN,820)
				tile.tooltip_text=Art.Target.hint(entry)
			else:
				ui.label(tile,Rect2(2,51,span-16,26),entry.label,18,INK,820,CENTER)
				ui.label(tile,Rect2(2,77,span-16,23),"%s  ·  %d pour%s"%[entry.difficulty,entry.steps,"" if entry.steps==1 else "s"],14,GREEN,680,CENTER)
			cards[entry.id]=tile
			i+=1
		row+=1
	var detail: Panel=ui.panel(area,Rect2(0,242,960,106),INK,25)
	pairing=ui.label(detail,Rect2(14,7,932,44),"",20,WHITE,810,CENTER)
	tip=ui.label(detail,Rect2(14,47,932,53),"",17,Color("a6f2d4"),670,CENTER)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	course_switch=ui.button(detail,Rect2(768,23,175,60),"",switch_course,LIME,INK,17)
	for key in STAGES:
		var x:=options.size()*162
		var b: Button=ui.button(area,Rect2(x,366,150,92),"",start.bind(key),LIME if key=="order" else PALE,INK)
		ui.label(b,Rect2(0,5,150,35),SHORT[key],21,INK,820,CENTER)
		ui.label(b,Rect2(0,37,150,22),STAGES[key],15,MID,650,CENTER)
		var count: Label=ui.label(b,Rect2(0,60,150,22),"",14,GREEN,720,CENTER)
		count.name="Count"
		options[key]=b
	select("menuId",selection.menuId)

func switch_course() -> void:
	selection.course=3-int(selection.course)
	select("menuId",selection.menuId)

func select(field: String,id: String) -> void:
	if field=="menuId" and selection.get(field)!=id:selection.course=1
	selection[field]=id
	for key in cards:
		var picked: bool=key in [selection.menuId,selection.drinkId]
		UI.skin(cards[key],Color("d8f8e7") if picked else PALE,GREEN if picked else PALE,Color("c7efe6"),23)
		cards[key].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
	var dish: Dictionary=catalog.choices.filter(func(d):return d.id==selection.menuId)[0]
	var drink: Dictionary=catalog.drinkChoices.filter(func(d):return d.id==selection.drinkId)[0]
	course_switch.visible=dish.has("secondCourse")
	pairing.size.x=740 if course_switch.visible else 932
	tip.size.x=pairing.size.x
	if not course_switch.visible:selection.course=1
	var paired:=dish.has("firstCourse") and course_switch.visible
	course_switch.text=("View main" if selection.course==1 else "View starter") if paired else "View course %d"%(3-int(selection.course))
	if selection.course==2:dish=dish.secondCourse
	elif paired:dish=dish.firstCourse
	if dish.get("targetSeconds"):
		var start:="the first course arrives" if selection.course==2 else "the order reaches the kitchen"
		caption.text="Aim for %s after %s. "%[Art.Target.duration(dish.targetSeconds),start]+Art.Target.allowance(dish.targetSeconds)+"\nPick a station to practice. Food loses quality under the lamp even during extra time."
	var layers:=PackedStringArray()
	for ingredient in dish.garnish:layers.append(catalog.ingredients[int(ingredient)])
	var step:="Course %d   "%selection.course if course_switch.visible else ""
	if paired:step="Starter   ·   " if selection.course==1 else "Main   ·   "
	pairing.text=step+dish.cut+"   ·   "+dish.crust
	if not paired or selection.course!=1:pairing.text+="   ·   "+dish.side
	if not course_switch.visible:pairing.text+="     "+" › ".join(layers)
	tip.text=dish.method
	for station in options:
		var phases:=int(drink.steps if station=="pour" else 3 if station=="order" else dish.phaseCounts[station])
		options[station].get_node("Count").text="1 step" if phases==1 else "%d steps"%phases
		options[station].tooltip_text=HINTS[station]
		options[station].disabled=selection.course==2 and station in ["order","pour"]
	note.size.x=952
	var blend:=PackedStringArray()
	for part in drink.mix:blend.append("%d ml %s"%[part.ml,part.label])
	note.text="The second course goes to the same table. Drinks went out at the start." if selection.course==2 else "%s    ·    %d ml    ·    %s\n%s"%[drink.label,drink.ml,drink.note,"    +    ".join(blend)]

func start(key: String) -> void:
	advance.hide()
	role=STAGES[key].to_lower()
	super.start(key)
	back.text="Back to menu"

func next_step() -> void:
	selection.phase=int(selection.get("phase",0))+1
	start(kind)

func feedback(ok: bool,data: Dictionary,code: int,view) -> void:
	super.feedback(ok,data,code,view)
	if ok and is_instance_valid(view) and view==area:
		var recipe: Dictionary=sample.challenge.recipe
		var explanation: String={
			"order":recipe.name+" = "+recipe.cut+" + "+recipe.side,
			"prep":recipe.method,
			"sear":recipe.cut+"   ·   "+recipe.crust,
			"inspect":recipe.cut+" with "+recipe.side,
			"pour":recipe.note,
			"tray":recipe.cut+"   ›   "+recipe.side+("   ›   "+recipe.drink if recipe.includeDrink else ""),
		}[kind]
		if kind in ["inspect","tray"] and Art.Target.is_tomato(recipe):
			explanation=recipe.cut+(" + "+recipe.drink if kind=="tray" and recipe.includeDrink else "")
		note.text=assessment(data)+"    ·    "+explanation
		var index:=int(selection.get("phase",0))
		var phases:=int(sample.challenge.mix.parts.size() if kind=="pour" else 3 if kind=="order" else recipe.phaseCounts.get(kind,1))
		if not data.get("success",false) or int(data.get("modifier",0))<0:
			if not ui.rested_claimed:status.text=ui.training_table+"   ·   Retry this step to earn rested XP."
			return
		if index+1<phases:
			var next: String={"order":["Confirm side","Confirm drink"],"pour":["Next pour","Next pour"],"inspect":["Add side","Garnish"],"tray":["Next step","Serve"],"sear":["Baste","Stir onions"]}[kind][index]
			advance.text=next
			advance.show()
			note.size.x=485
			note.text=assessment(data)
