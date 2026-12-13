extends "res://scripts/practice.gd"
## Choose a pairing from this restaurant. Reuse live stations in a no-stakes drill.
const Art=preload("res://scripts/menu_editor.gd")
const STAGES={"order":"Server","prep":"Cook","sear":"Cook","inspect":"Chef","pour":"Server","tray":"Server"}
const SHORT={"order":"Order","prep":"Prep","sear":"Grill","inspect":"Inspect","pour":"Pour","tray":"Tray"}
var restaurant: String
var catalog: Dictionary={}
var cards: Dictionary={}
var tip: Label
var pairing: Label
var advance: Button

func setup_menu(host,house: String,venue: String) -> void:
	ui=host
	restaurant=house
	title=venue
	panel=ui.panel(self,Rect2(259,58,1082,784),WHITE,48,true)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.mark(panel,43,32,65,"chef",LIME,INK)
	heading=ui.label(panel,Rect2(126,21,646,60),"Menu training",36,INK,860)
	ui.label(panel,Rect2(128,79,888,35),venue+"    /    Off the clock    ·    No costs or XP",18,GREEN,680)
	back=ui.button(panel,Rect2(811,36,221,57),"Back home",leave,PALE,INK,18)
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
	ui.game.api.get_json("/v1/restaurants/"+restaurant+"/menu",loaded)

func loaded(ok: bool,data: Dictionary,_code: int) -> void:
	if not is_inside_tree():return
	if not ok:
		caption.text=data.get("error",{}).get("message","Can’t load the service menu.")
		return
	catalog=data
	selection={"restaurantId":restaurant,
		"menuId":selection.menuId if selection.get("menuId") in catalog.mains else catalog.mains[0],
		"drinkId":selection.drinkId if selection.get("drinkId") in catalog.drinks else catalog.drinks[0]}
	menu()

func leave() -> void:
	advance.hide()
	if kind=="":ui.dismiss()
	else:
		clear_area()
		kind=""
		back.text="Back home"
		caption.text="Reading today's menu…"
		refresh_menu()

func menu() -> void:
	clear_area()
	busy=false
	kind=""
	options.clear()
	cards.clear()
	back.text="Back home"
	heading.text="Menu training"
	caption.text="Pair a dish with a drink. Pick any station below to practice this order."
	var row:=0
	for is_main in [true,false]:
		var items: Array=catalog.mains if is_main else catalog.drinks
		var choices: Array=catalog.choices if is_main else catalog.drinkChoices
		var span:=972./items.size()
		var i:=0
		for entry in choices:
			if entry.id not in items:continue
			var tile: Button=ui.button(area,Rect2(i*span,row*120,span-12,108),"",select.bind("menuId" if is_main else "drinkId",entry.id),PALE,INK)
			var art
			if is_main:
				art=Art.Plate.new()
				art.dish=entry.id
				UI.place(tile,art,Rect2(13,14,100,100))
				art.scale=Vector2(.78,.78)
			else:
				art=Art.Glass.new()
				art.drink=entry.id
				UI.place(tile,art,Rect2(10,13,80,80))
			art.mouse_filter=Control.MOUSE_FILTER_IGNORE
			ui.label(tile,Rect2(101,16,span-125,36),entry.label,20,INK,830)
			ui.label(tile,Rect2(101,53,span-125,35),entry.side if is_main else "%d ml"%entry.ml,18,GREEN,680)
			cards[entry.id]=tile
			i+=1
		row+=1
	var detail: Panel=ui.panel(area,Rect2(0,242,960,106),INK,25)
	pairing=ui.label(detail,Rect2(14,7,932,44),"",20,WHITE,810,CENTER)
	tip=ui.label(detail,Rect2(14,52,932,42),"",17,Color("a6f2d4"),670,CENTER)
	for key in STAGES:
		var x:=options.size()*162
		var b: Button=ui.button(area,Rect2(x,366,150,92),"",start.bind(key),LIME if key=="order" else PALE,INK)
		ui.label(b,Rect2(0,9,150,41),SHORT[key],22,INK,820,CENTER)
		ui.label(b,Rect2(0,49,150,28),STAGES[key],16,MID,650,CENTER)
		options[key]=b
	select("menuId",selection.menuId)

func select(field: String,id: String) -> void:
	selection[field]=id
	for key in cards:
		var picked: bool=key in [selection.menuId,selection.drinkId]
		UI.skin(cards[key],Color("d8f8e7") if picked else PALE,GREEN if picked else PALE,Color("c7efe6"),23)
		cards[key].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,3))
	var dish: Dictionary=catalog.choices.filter(func(d):return d.id==selection.menuId)[0]
	var drink: Dictionary=catalog.drinkChoices.filter(func(d):return d.id==selection.drinkId)[0]
	var layers: Array=[]
	for ingredient in dish.garnish:layers.append(catalog.ingredients[int(ingredient)])
	pairing.text=dish.cut+"    /    "+dish.crust+"      ·      "+dish.side+"     "+ "   ›   ".join(layers)
	tip.text=dish.method
	note.size.x=952
	note.text="%s    ·    %d ml    ·    %s\nLoad the tray with the steak first, then the side and the drink."%[drink.label,drink.ml,drink.note]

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
			"inspect":"Plate %d has a substitution."%(int(sample.challenge.target)+1),
			"pour":"Aim for %d ml."%roundi(sample.challenge.target/5.),
			"tray":recipe.cut+"   ›   "+recipe.side+"   ›   "+recipe.drink,
		}[kind]
		note.text=data.outcome+"    ·    "+explanation
		var index:=int(selection.get("phase",0))
		if kind in ["order","pour"] and index<2:
			advance.text=(["Confirm side","Confirm drink"] if kind=="order" else ["Short pour","Tall pour"])[index]
			advance.show()
			note.size.x=485
