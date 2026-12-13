extends RefCounted
## One grade and the same task effects wherever an item is inspected.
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
	return "Host / Busser" if id=="host-busser" else id.capitalize()

static func roles(item: Dictionary,stock: Dictionary) -> String:
	if not item.has("allowedRoleIds") or item.allowedRoleIds.size()==stock.roleSlots.size():return "All roles"
	var names:=PackedStringArray()
	for id in item.allowedRoleIds:names.append(role(id))
	return ", ".join(names)

static func slot(item: Dictionary,stock: Dictionary,role_id: String) -> String:
	if item.kind=="consumable":return "Single use"
	if item.get("edition"):return item.edition.slotLabel
	for row in stock.slots:
		if row.id in item.equipSlots and row.id in stock.roleSlots[role_id]:return row.label
	return "Work gear"

static func bonus(item: Dictionary,role_id: String) -> String:
	var boosts: Dictionary=item.roleStats[role_id]
	var key: String=boosts.keys()[0]
	var stat: String=key.capitalize()
	if item.get("edition"):return "+%d %s rating"%[boosts[key],stat]
	return "+%d %s rating   ·   %s" % [boosts[key],stat,role(role_id)]

# The loadout editor changes a draft before Save. Count distinct IDs in that
# draft so a swap, role change, or a second copy never shows a stale bonus.
static func progress(item: Dictionary,role_id: String,wallet: Dictionary) -> Dictionary:
	var ed: Dictionary=item.edition
	var equipped:={}
	var owned:={}
	for link in wallet.get("loadouts",[]):
		if link.roleId==role_id:equipped[link.itemId]=true
	if wallet.get("borrowedTool",{}).get("roleId")==role_id:equipped[wallet.borrowedTool.itemId]=true
	for row in wallet.get("ownedItems",[]):
		if row.quantity>0:owned[row.itemId]=true
	var amount:=0
	for member in ed.members:
		if equipped.has(member.id):amount+=1
	if not wallet.has("loadouts"):amount=int(ed.get("equippedByRole",{}).get(role_id,0))
	var active: bool=amount>=ed.required
	return {"count":amount,"active":active,"equipped":equipped,"owned":owned}

static func _line(parent: Control,area: Rect2,caption: String,pt: int,color: Color,weight: int,align:=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label:=UI.text(parent,area,caption,pt,color,weight,align)
	var font:=label.get_theme_font("font")
	while pt>13 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>area.size.x:pt-=1
	label.add_theme_font_size_override("font_size",pt)
	return label

## Shared by Work gear (draft), legacy inventory, shift loot and World shop.
## Once equipped, both effects follow the actual task, including cover work.
static func effects(parent: Control,rect: Rect2,item: Dictionary,role_id: String,wallet: Dictionary,dark:=false) -> Panel:
	var box:=Panel.new()
	box.name="EditionEffects"
	box.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel",UI.box(Color("173f5d") if dark else Color("fbfeff"),tint(item,dark).lerp(Color("264760") if dark else Color.WHITE,.70),20))
	UI.place(parent,box,rect)
	var ed: Dictionary=item.edition
	var state:=progress(item,role_id,wallet)
	var group: bool=ed.required>1
	var w:=rect.size.x
	var ink:=Color("fcfeff") if dark else Color("123957")
	var quiet:=Color("bcd8e8") if dark else Color("506681")
	var green:=Color("88f2c4") if dark else Color("006b55")
	var accent:=tint(item,dark)
	var title: String=ed.setName if group else "Legendary effects"
	var count: String="%d / %d equipped"%[state.count,ed.members.size()] if group else "Equipped" if state.active else "Not equipped"
	_line(box,Rect2(15,7,w-160,30),title,20,accent,840).name="SetName"
	_line(box,Rect2(w-155,7,140,30),count,16,green if state.active else quiet,790,HORIZONTAL_ALIGNMENT_RIGHT).name="Progress"
	var rule: String="Match any 2   ·   Borrow the tool on shift" if group else "Single item   ·   "+role(role_id)+" loadout"
	_line(box,Rect2(15,37,w-30,24),rule,16,ink,660).name="Requirement"
	if group:
		var col:=(w-26.)*.5
		for i in ed.members.size():
			var member: Dictionary=ed.members[i]
			var wearing: bool=state.equipped.has(member.id)
			var x: float=13+(i%2)*col
			var y: float=65+floori(i/2.)*27
			var current: bool=member.id==item.id
			var name_color:=green if wearing else accent if current else quiet
			if member.slotLabel=="House tool":UI.mark(box,"bag",x,y+4,17,accent)
			elif wearing:UI.mark(box,"check",x,y+4,17,green)
			else:_line(box,Rect2(x,y,17,25),"•" if state.owned.has(member.id) else "–",18,name_color,800,HORIZONTAL_ALIGNMENT_CENTER)
			_line(box,Rect2(x+19,y,col-22,25),member.name,15,name_color,800 if current or wearing else 610).name="Member%d"%i
	var start:=122 if group else 70
	var span:=(rect.size.y-start-(40 if group else 80))/2.
	UI.block(box,Rect2(15,start,w-30,1),Color("466580") if dark else Color("d6e6f0"))
	_line(box,Rect2(15,start+4,w-144,26),"Task bonuses   ·   Any role",16,accent,800)
	_line(box,Rect2(w-129,start+4,114,26),"Active" if state.active else "Inactive",16,green if state.active else quiet,780,HORIZONTAL_ALIGNMENT_RIGHT).name="Status"
	for i in 2:
		var y: float=start+31+i*span
		_line(box,Rect2(15,y,w-30,span),ed.special if i==0 else ed.specialty,18,ink,690).name="General" if i==0 else "Specialty"
	if not group:
		_line(box,Rect2(15,rect.size.y-43,w-30,29),"Works on these tasks even when covering a teammate.",15,quiet,600)
	return box

static func members_tip(item: Dictionary,role_id: String,wallet: Dictionary) -> String:
	if not item.get("edition"):return ""
	var state:=progress(item,role_id,wallet)
	var ed: Dictionary=item.edition
	var lines:=PackedStringArray()
	for member in ed.members:
		var status: String="Equipped" if state.equipped.has(member.id) else "Owned" if state.owned.has(member.id) else "Missing"
		if member.slotLabel=="House tool":status="Borrow from the supply closet"
		lines.append("%s   ·   %s   ·   %s"%[member.name,member.slotLabel,status])
	if ed.required>1:lines.append("Two different pieces activate the set once. Spares do not count.")
	lines.append("Both bonuses follow the task, even when covering another role.")
	lines.append("Total extra quality from these effects is capped at +8 per action.")
	return "\n".join(lines)

static var portraits: Dictionary={}

static func thumbnail(item: Dictionary) -> Texture2D:
	if portraits.has(item.id):return portraits[item.id]
	if item.get("edition") and str(item.id).is_valid_filename():
		var source: String="res://runtime3d/data/icon-"+item.id+".bin"
		if FileAccess.file_exists(source):
			var image:=Image.new()
			if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(source))==OK:
				image.generate_mipmaps()
				portraits[item.id]=ImageTexture.create_from_image(image)
				return portraits[item.id]
	var path: String="res://assets/items/"+item.iconId.replace(".","-")+".png"
	return load(path) if ResourceLoader.exists(path) else null

static func icon(parent: Control,item: Dictionary,rect: Rect2) -> TextureRect:
	var image:=TextureRect.new()
	image.texture=thumbnail(item)
	image.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	UI.place(parent,image,rect)
	return image
