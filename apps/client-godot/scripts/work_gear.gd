extends RefCounted
## One grade and the same role-specific effect wherever an item is inspected.
const UI=preload("res://scripts/atlas_ui.gd")
const GRADES={
	"green": ["Uncommon",Color("126446"),Color("6de5a5")],
	"blue": ["Rare",Color("135fb4"),Color("72c5ff")],
	"purple": ["Epic",Color("7f38ba"),Color("d5a1ff")],
	"orange": ["Legendary",Color("a64104"),Color("ffa656")]
}

static func grade(item: Dictionary) -> String:
	return GRADES[item.get("rarity","green")][0]

static func tint(item: Dictionary, bright:=false) -> Color:
	return GRADES[item.get("rarity","green")][2 if bright else 1]

static func role(id: String) -> String:
	return "Business" if id=="owner" else "Host / Busser" if id=="host-busser" else id.capitalize()

static func roles(item: Dictionary,stock: Dictionary) -> String:
	if not item.has("allowedRoleIds") or item.allowedRoleIds.size()==stock.roleSlots.size():return "All roles"
	var names:=PackedStringArray()
	for id in item.allowedRoleIds:names.append(role(id))
	return ", ".join(names)

static func slot(item: Dictionary,stock: Dictionary,role_id: String) -> String:
	if item.kind=="consumable":return "Single use"
	for row in stock.slots:
		if row.id in item.equipSlots and row.id in stock.roleSlots[role_id]:return row.label
	return "Work gear"

static func bonus(item: Dictionary,role_id: String) -> String:
	var boosts: Dictionary=item.roleStats[role_id]
	var key: String=boosts.keys()[0]
	var stat: String="Mechanical Sense" if key=="mechanical" else key.capitalize()
	return "+%d %s rating   ·   %s" % [boosts[key],stat,role(role_id)]

static func icon(parent: Control,item: Dictionary,rect: Rect2) -> TextureRect:
	var path: String="res://assets/items/"+item.iconId.replace(".","-")+".png"
	var image:=TextureRect.new()
	image.texture=load(path)
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,image,rect)
	return image
