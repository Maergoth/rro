extends Control
## Bulk prep uses the same ingredient illustrations and swipes as a live
## ticket. Forecasts and clocks come from the same lots that feed service.
const Goal=preload("res://scripts/prep_target.gd")
const UI=preload("res://scripts/atlas_ui.gd")
const INK:=Color("103e5d")
const SEA:=Color("007b77")
const MID:=Color("47687c")
const RED:=Color("a33a24")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const MEALS:={"tomato":"Burger, steak and grilled tomato","basil":"Steak and onion steak duo","onion":"Onion steak duo","cheese":"Onion steak duo"}
var game
var board:=preload("res://scripts/kitchen_games.gd").new()
var tiles: Dictionary={}
var lots: Dictionary={}
var plans:Dictionary={}
var selected:=""
var pending:=""
var receipt: Dictionary={}
var hint: Label
var result: Label
var next: Button
var progress: Label
var details: Label
var empty: Panel
var offset:=0
var second:=-1
var problem:=""

func setup(host,counter: Label) -> void:
	game=host
	progress=counter
	for key in MEALS:
		var tile:=UI.button(self,Rect2(tiles.size()*257,0,246,110),"",select.bind(key))
		tiles[key]=tile
		UI.text(tile,Rect2(16,3,130,32),key.capitalize(),22,INK,820).name="Title"
		UI.text(tile,Rect2(105,5,125,28),"",17,SEA,790,HORIZONTAL_ALIGNMENT_RIGHT).name="Ready"
		UI.text(tile,Rect2(16,32,226,24),"",15,SEA,810).name="Target"
		UI.text(tile,Rect2(16,55,217,24),"",16,MID,670).name="Stock"
		UI.text(tile,Rect2(16,78,215,24),"",16,MID,710).name="Life"
		tile.tooltip_text=MEALS[key]
	UI.place(self,board,Rect2(97,125,960,460))
	board.scale=Vector2(.86,.86)
	board.played.connect(submit)
	empty=Panel.new()
	empty.add_theme_stylebox_override("panel",UI.box(Color("e3f2f5"),Color.TRANSPARENT,27))
	UI.place(self,empty,Rect2(0,140,1017,368))
	UI.text(empty,Rect2(20,116,977,57),"No whole packs left",32,INK,850,CENTER,true)
	UI.text(empty,Rect2(20,181,977,50),"Order ingredients in Kitchen stock or slice to order during service.",20,MID,630,CENTER)
	result=UI.text(self,Rect2(3,526,771,40),"",23,INK,810)
	hint=UI.text(self,Rect2(3,570,1008,35),"",18,MID,660)
	details=UI.text(self,Rect2(3,606,1008,35),"",16,SEA,720)
	next=UI.button(self,Rect2(802,536,209,50),"Next batch",another,18)
	UI.skin(next,SEA,SEA,INK,25)
	game.realtime.command_acknowledged.connect(accepted)
	game.realtime.command_rejected.connect(rejected)

func first_pack() -> String:
	for key in lots:
		if lots[key].whole>0:return key
	return ""

func update_stock(snapshot: Dictionary) -> bool:
	offset=int(snapshot.serverTime)-Time.get_ticks_msec()
	var current: Dictionary={}
	for row in snapshot.get("pantry",[]):current[row.ingredient]=row
	var targets:Dictionary=snapshot.get("prepTargets",{}).get("ingredients",{})
	if current==lots and targets==plans:return false
	plans=targets
	lots=current
	if not pending and not receipt and (not selected or not lots.get(selected,{}).get("whole",0)):
		if selected and board.cuts:problem="The crew used the last pack. Choose another ingredient."
		start(first_pack())
	if visible:render()
	return true

func select(key: String) -> void:
	if pending or (board.cuts and not receipt):return
	if not lots.get(key,{}).get("whole",0):return
	problem=""
	start(key)
	render()

func another() -> void:
	select(selected if lots[selected].whole else first_pack())

func start(key: String) -> void:
	selected=key
	receipt={}
	board.visible=not selected.is_empty()
	empty.visible=not board.visible
	if selected:board.setup(lots[selected].board,0)
	else:
		board.cuts.clear()
		board.stroke.clear()

func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(progress):return
	var now:=floori((Time.get_ticks_msec()+offset)/1000.)
	if now!=second:
		second=now
		update_clock()
	if selected and not pending and not receipt:
		progress.text="Swipe %d of 3"%mini(3,board.cuts.size()+1)

func update_clock() -> void:
	var wasted:=0
	for key in lots:
		var entry: Dictionary=lots[key]
		wasted+=int(entry.wasted)
		var life: Label=tiles[key].get_node("Life")
		var remaining:=ceili((float(entry.expiresAt)-offset-Time.get_ticks_msec())/60000.) if entry.get("expiresAt") else 0
		life.text="Best in %d days"%entry.qualityDays
		if entry.expiring>0:
			life.text=preload("res://scripts/freshness_clock.gd").expiry(entry.expiring,remaining)
		life.add_theme_color_override("font_color",RED if preload("res://scripts/freshness_clock.gd").fading(entry,remaining) else MID)
	details.text=Goal.details(plans.get(selected,{}))
	if not details.text:details.text=("Used in   "+MEALS[selected]+"       ·       " if selected else "")+"Total trimmed or expired   %d"%wasted

func render() -> void:
	for key in lots:
		var entry: Dictionary=lots[key]
		var tile: Button=tiles[key]
		var fill:=Color("d7f8ec") if selected==key else Color("eaf3f7")
		var style:=UI.box(fill,SEA if selected==key else fill,22,3)
		UI.skin(tile,fill,fill,Color("d4f7eb"),22)
		tile.add_theme_stylebox_override("normal",style)
		tile.add_theme_stylebox_override("disabled",style)
		tile.disabled=entry.whole<=0 or not pending.is_empty() or (not board.cuts.is_empty() and not receipt)
		tile.get_node("Stock").text="%d pack%s  ·  %d wasted"%[entry.whole,"" if entry.whole==1 else "s",entry.wasted]
		Goal.update(tile.get_node("Target"),plans.get(key,{}))
		tile.tooltip_text=Goal.details(plans[key]) if plans.has(key) else MEALS[key]
		tile.get_node("Ready").text="%d ready"%entry.portions
	update_clock()
	next.visible=not receipt.is_empty() and not first_pack().is_empty()
	result.add_theme_color_override("font_color",RED if problem else INK)
	result.size.x=765 if next.visible else 1010
	if not selected:
		progress.text="No packs"
		result.text=problem if problem else "Check the produce drawer for ready portions."
		hint.text="Slice to order when an ingredient runs out."
	elif receipt:
		progress.text="3 of 3"
		result.text="%d %s added to the drawer   ·   %d trimmed"%[receipt.portions,selected,receipt.trim]
		if receipt.get("overflow"):
			result.text="%d to drawer   ·   %d to walk-in   ·   %d trimmed"%[receipt.portions-receipt.overflow,receipt.overflow,receipt.trim]
		if receipt.get("date"):result.text+="   ·   "+str(receipt.date)
		hint.text=preload("res://scripts/work_scores.gd").reward(receipt)
		if receipt.growth.rankUp:hint.text+="   ·   +1 skill point"
	elif pending:
		progress.text="3 of 3"
		result.text="Stocking the produce drawer…"
		hint.text=""
	else:
		progress.text="Swipe %d of 3"%mini(3,board.cuts.size()+1)
		result.text=problem if problem else "Swipe between the dots on each %s guide."%selected
		hint.text="Clean cuts yield up to five portions. Each ingredient gets one dated pan per day."

func submit(points: Array) -> void:
	if not selected or pending:return
	problem=""
	pending=game.realtime.send_command("kitchen.prep",game.current_shift_id,{
		"ingredient":selected,"runId":Crypto.new().generate_random_bytes(16).hex_encode(),"inputs":points})
	render()

func accepted(id: String,data: Dictionary) -> void:
	if pending!=id:return
	pending=""
	receipt=data
	game.sound.play_effect("rank" if receipt.growth.rankUp else "complete")
	render()

func rejected(id: String,message: String) -> void:
	if pending!=id:return
	pending=""
	problem=message
	start(selected if lots[selected].whole else first_pack())
	render()
