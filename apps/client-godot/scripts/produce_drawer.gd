extends Control
## The kitchen shares a single pan per ingredient and prep date. The
## server groups the portions and sets the dates on the kitchen clock.
const UI=preload("res://scripts/atlas_ui.gd")
const Clock=preload("res://scripts/freshness_clock.gd")
const Goal=preload("res://scripts/prep_target.gd")
const INK:=Color("103e5d")
const SEA:=Color("007b77")
const MID:=Color("47687c")
const RED:=Color("a33a24")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const NAMES:={"tomato":"Sliced tomatoes","basil":"Basil leaves","onion":"Sliced onions","cheese":"Sliced cheese"}
var contents:=Control.new()
var rows:Array[Dictionary]=[]
var offset:=0
var second:=-1
var summary:Label

class Pan:
	extends "res://scripts/kitchen_games.gd"
	var ingredient:String
	var count:int

	func _draw() -> void:
		draw_style_box(UI.box(Color("c3d6db"),Color("7493a2"),14),Rect2(0,3,104,69))
		draw_style_box(UI.box(Color("eff8fa"),Color("afc8d2"),14),Rect2(0,0,104,69))
		draw_style_box(UI.box(Color("bdd5df"),Color("93b0bd"),10),Rect2(6,6,92,57))
		var layers:=mini(count,4)
		for i in layers:
			var x:=52.+(i-(layers-1)*.5)*13.
			_ingredient(INGREDIENTS.find(ingredient.capitalize()),Vector2(x,34+2*(i%2)),.36,.19*i-.24)

func _ready() -> void:
	summary=UI.text(self,Rect2(0,0,1008,44),"",21,INK,720)
	for heading in [["Pan",14,320],["Portions",352,114],["Prepared",475,238],["Expires",738,229]]:
		UI.text(self,Rect2(heading[1],54,heading[2],34),heading[0],17,MID,780,HORIZONTAL_ALIGNMENT_LEFT if heading[1]==14 else CENTER)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(0,95,1018,530))
	scroll.add_child(contents)

static func date_label(batch:Dictionary) -> String:
	return ("Today   ·   " if batch.get("today") else "")+str(batch.date)

static func stock_label(lot:Dictionary) -> String:
	var lines:=PackedStringArray()
	for batch in lot.get("batches",[]):
		lines.append("%s   × %d   ·   %s   ·   Expires %s"%[NAMES[lot.ingredient],batch.quantity,date_label(batch),batch.expiresOn])
	return "\n".join(lines)

static func receipt(batches:Array) -> String:
	var added:=PackedStringArray()
	var stored:=PackedStringArray()
	for item in batches:
		var overflow:=clampi(int(item.get("overflow",0)),0,int(item.left))
		if item.left>overflow:added.append("%s +%d"%[item.label,item.left-overflow])
		if overflow:stored.append("%s +%d"%[item.label,overflow])
	var destinations:=PackedStringArray()
	if added:destinations.append("Produce drawer   ·   "+"   ·   ".join(added))
	if stored:destinations.append("Walk-in   ·   "+"   ·   ".join(stored))
	return "     ".join(destinations) if destinations else "Made to order   ·   All portions used"

func render(lots:Dictionary,plans:Dictionary,clock_offset:int,drawer:Dictionary={}) -> void:
	offset=clock_offset
	summary.text="Dated produce pans"
	if drawer:
		var free:=maxi(0,int(drawer.capacity)-int(drawer.used)-int(drawer.get("held",0)))
		summary.text="%d / %d used   ·   %d free"%[drawer.used,drawer.capacity,free]
		if drawer.get("held"):summary.text+="   ·   %d inbound"%int(drawer.held)
		if not free:summary.text+="   ·   Extra portions go to the walk-in."
	for child in contents.get_children():child.queue_free()
	rows.clear()
	for key in lots:
		var lot:Dictionary=lots[key]
		var batches:Array=lot.get("batches",[])
		# Empty pans stay visible, including when there are no whole packs.
		if not batches:batches=[{"quantity":lot.portions}]
		for batch in batches:
			_row(lot,batch,plans.get(key,{}))
	contents.custom_minimum_size=Vector2(992,rows.size()*106)
	contents.size=contents.custom_minimum_size
	_clock()

func _row(lot:Dictionary,batch:Dictionary,plan:Dictionary) -> void:
	var card:=Panel.new()
	var count:=int(batch.quantity)
	card.add_theme_stylebox_override("panel",UI.box(Color("e8f3f7") if count else Color("f2f6f8"),Color.TRANSPARENT,20))
	UI.place(contents,card,Rect2(0,rows.size()*106,992,96))
	var pan:=Pan.new()
	pan.ingredient=lot.ingredient
	pan.count=count
	pan.mouse_filter=MOUSE_FILTER_IGNORE
	pan.process_mode=Node.PROCESS_MODE_DISABLED
	UI.place(card,pan,Rect2(14,12,104,72))
	UI.text(card,Rect2(137,14,211,36),NAMES[lot.ingredient],22,INK,820)
	var status:="%d ready"%lot.portions
	if plan:status+="   ·   "+Goal.status(plan)
	UI.text(card,Rect2(137,48,225,32),status,16,MID,660)
	UI.text(card,Rect2(352,14,114,68),str(count),29,SEA if count else MID,840,CENTER)
	var prepared:=date_label(batch) if batch.has("date") else "—" if count else "Empty"
	var stamped:=UI.text(card,Rect2(475,25,238,46),prepared,19,INK if count else MID,740,CENTER)
	var expiry:=UI.text(card,Rect2(738,14,229,36),str(batch.get("expiresOn","—")),19,INK,730,CENTER)
	var remaining:=UI.text(card,Rect2(738,48,229,31),"",16,SEA,710,CENTER)
	rows.append({"ingredient":lot.ingredient,"lot":lot,"batch":batch,"count":count,"prepared":stamped,"expiry":expiry,"remaining":remaining})

func _process(_delta:float) -> void:
	if visible and second!=floori((Time.get_ticks_msec()+offset)/1000.):_clock()

func _clock() -> void:
	var now:=Time.get_ticks_msec()+offset
	second=floori(now/1000.)
	for row in rows:
		if not row.batch.get("expiresAt"):continue
		var minutes:=ceili((int(row.batch.expiresAt)-now)/60000.)
		row.remaining.text=Clock.remaining(minutes)+" left" if minutes>0 else "Checking freshness…"
		row.remaining.add_theme_color_override("font_color",RED if Clock.fading(row.lot,minutes) else SEA)
