extends ScrollContainer
## Live work shows what happened and who earned the tip. Only practice
## gives an immediate grade. The shift recap uses the original scorecard.
const MINT:=Color("9af1d2")
const GOLD:=Color("ffd383")
const WHITE:=Color("eef6ff")
var rows:=VBoxContainer.new()
var previous:=-1

static func reward(data: Dictionary) -> String:
	var line:="+%d character XP"%data.get("personalXp",0)
	if data.get("dutyBonus"):line+=" (includes +%d on duty)"%data.dutyBonus
	for key in ["growth","additionalGrowth"]:
		if data.get(key):line+="   ·   +%d %s XP"%[data[key].amount,str(data[key].get("role","skill")).capitalize()]
	return line

static func practice_receipt(data: Dictionary) -> String:
	var item: Dictionary=data.get("assessment",{})
	var text:="%d / 100    ·    %s"%[data.score,str(data.outcome).capitalize()]
	if item:
		text=str(item.action)
		if item.get("match")!=null:text+=" %d%% match"%item["match"]
		text+="    ·    %s  %d%%"%[item.subject,item.average]
	if data.get("edition"):text+="   ·   Gear +%d"%data.edition
	if data.has("critical"):
		text+="   ·   Critical success" if data.critical=="success" else "   ·   Critical failure"
	if item:
		var pieces:=PackedStringArray()
		for n in item.get("plates",[]):
			pieces.append("Plate %d   %d%%"%[pieces.size()+1,n])
		text+="\n"+("    ·    ".join(pieces) if pieces else "%s   ·   Action score %d%%"%[data.outcome,data.score])
	return text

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
		line("No recent work yet.",WHITE,16)
		return
	line("%d action%s this shift"%[card.count,"" if card.count==1 else "s"],MINT,19)
	for item in card.recent:
		rows.add_child(HSeparator.new())
		line(item.subject,WHITE,17)
		if item.count>1:line("%d actions   ·   Latest   %s"%[item.count,item.action],Color("a8c1cf"),14)
		elif item.action!=item.subject:line(item.action,Color("a8c1cf"),14)
		if item.get("receipt"):
			var tip: Dictionary=item.receipt
			if tip.has("name"):line("You helped   ·   Tip goes to %s"%tip.name,WHITE,14)
			else:line("$%.2f tip on $%.2f"%[tip.tipCents/100.,tip.checkCents/100.],GOLD,15)
