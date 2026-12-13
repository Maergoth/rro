extends ScrollContainer
## Private action receipts, populated only after the worker has acted.
const MINT:=Color("9af1d2")
const GOLD:=Color("ffd383")
const WHITE:=Color("eef6ff")
var rows:=VBoxContainer.new()
var previous:=-1

static func reward(data: Dictionary) -> String:
	var line:="+%d character XP"%data.get("personalXp",0)
	if data.get("dutyBonus"):line+=" (includes +%d on duty)"%data.dutyBonus
	if data.get("growth"):line+="   ·   +%d skill XP"%data.growth.amount
	return line

static func receipt(data: Dictionary) -> String:
	var item: Dictionary=data.get("assessment",{})
	var gear:="   ·   Gear +%d"%data.edition if data.get("edition") else ""
	if item.is_empty():return "%d / 100    ·    %s"%[data.score,str(data.outcome).capitalize()]+gear
	var text:=str(item.action)
	if item.get("match")!=null:text+=" %d%% match"%item["match"]
	return text+"    ·    %s  %d%%"%[item.subject,item.average]+gear

static func plates(item: Dictionary) -> String:
	var pieces:=PackedStringArray()
	for n in item.get("plates",[]):
		pieces.append("Plate %d   %d%%"%[pieces.size()+1,n])
	return "    ·    ".join(pieces)

func _ready() -> void:
	custom_minimum_size=Vector2(330,215)
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	add_child(rows)

func line(content: String,ink: Color,points: int) -> void:
	var label:=Label.new()
	label.text=content
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",ink)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(label)

func refresh(card: Dictionary) -> void:
	if not visible or previous==hash(card):return
	previous=hash(card)
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if not card.get("count",0):
		line("Complete an action to see how you did.",WHITE,16)
		return
	line("Your shift   %d%%   ·   %d actions"%[card.average,card.count],MINT,19)
	line("Match measures precision. Your score includes skills, gear and delays. Guests also judge the meal and the wait.",WHITE,14)
	for item in card.recent:
		rows.add_child(HSeparator.new())
		var ink:=MINT if item.average>=80 else GOLD
		line("%s   ·   %d%%"%[item.subject,item.average],ink,17)
		if item.get("receipt"):
			var tip: Dictionary=item.receipt
			if tip.has("name"):line("You helped   ·   %s led service"%tip.name,WHITE,14)
			else:line("$%.2f tip   ·   %d%% of $%.2f"%[tip.tipCents/100.,tip.percent,tip.checkCents/100.],GOLD,15)
		var details: String="%s   %d%% score"%[item.action,item.score]
		if item.get("match")!=null:details+="   ·   %d%% match"%item["match"]
		line(details,WHITE,15)
		if item.get("plates"):line(plates(item),MINT,15)
		line("Your average over %d %s"%[item.count,"action" if item.count==1 else "actions"],Color("a8c1cf"),13)
