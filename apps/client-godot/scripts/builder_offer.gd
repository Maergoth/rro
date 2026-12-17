extends Button
## A rank is a choice of purchase, not a second item on the floor.
## The preview borrows this exact offer until the server accepts placement.
const UI=preload("res://scripts/atlas_ui.gd")
const COLORS:={"common":Color("e5f0f6"),"uncommon":Color("88e8b9"),"rare":Color("86caff"),
	"epic":Color("dcacff"),"legendary":Color("ffb365")}
const MUTED:=Color("bad6df")
signal rank_changed(offer_id:String)
var variants:Array
var offer:Dictionary
var ranks:Array[Button]=[]
var caption:String
var prices:Label
var area:Label
var features:Label
var availability:Label
var funds:int
var built:bool

func _cash(cents:int) -> String:
	return "$"+String.num(cents/100.,0 if cents%100==0 else 2)

func setup(title:String,icon:Texture2D,options:Array,choice:String) -> void:
	variants=options
	caption=title
	mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	UI.skin(self,Color("173954"),Color("2b526b"),Color("245377"),12)
	if icon:
		var mat:=Panel.new()
		mat.mouse_filter=MOUSE_FILTER_IGNORE
		mat.add_theme_stylebox_override("panel",UI.box(Color("f9f2e3"),Color.TRANSPARENT,9))
		UI.place(self,mat,Rect2(10,11,54,54))
		var image:=TextureRect.new()
		image.mouse_filter=MOUSE_FILTER_IGNORE
		image.texture=icon
		image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		UI.place(self,image,Rect2(14,15,46,46))
	var x:=73 if icon else 11
	UI.text(self,Rect2(x,6,286-x,24),title.replace("High-Temperature","High-Temp"),16,UI.PAPER,770)
	prices=UI.text(self,Rect2(x,27,290-x,21),"",14,UI.GOLD,730)
	area=UI.text(self,Rect2(x,48,290-x,20),"",14,MUTED,620)
	var selected:=0
	var width:=276./options.size()
	for i in options.size():
		var variant:Dictionary=options[i]
		if variant.offerId==choice:selected=i
		var nameplate:="Rank %d   ·   %s" if options.size()==1 else "R%d  %s"
		var label:String=nameplate%[variant.rank,str(variant.rarity).capitalize()]
		var tab:=UI.button(self,Rect2(10+i*width,73,width-4,29),label,_switch.bind(i),12 if options.size()>2 else 13)
		tab.tooltip_text="Rank %d of 10    ·    %s"%[variant.rank,"Shift reward" if variant.get("owned") else _cash(variant.costCents)]
		ranks.append(tab)
	features=UI.text(self,Rect2(12,107,273,0),"",13,UI.MINT,650)
	features.clip_text=false
	features.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	features.text_overrun_behavior=TextServer.OVERRUN_NO_TRIMMING
	availability=UI.text(self,Rect2(12,110,276,22),"",14,UI.MINT,740)
	_show_offer(selected)

func _switch(index:int) -> void:
	if offer.offerId==variants[index].offerId:return
	_show_offer(index)
	rank_changed.emit(offer.offerId)

func _show_offer(index:int) -> void:
	offer=variants[index]
	set_meta("offer",offer)
	set_meta("price",offer.costCents)
	for i in ranks.size():
		var tab:=ranks[i]
		var tint:Color=COLORS[variants[i].rarity]
		UI.skin(tab,tint if index==i else UI.INK,tint,tint.lightened(.1) if index==i else Color("284961"),9)
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			tab.add_theme_color_override(state,UI.INK if index==i else tint)
	prices.text="Reward" if offer.get("owned") else _cash(offer.costCents)
	if offer.get("upkeepCents"):prices.text+="    ·    %s / month"%_cash(offer.upkeepCents)
	area.text="%d × %d tiles"%[offer.width,offer.height]
	if offer.get("stock")!=null:
		area.text+="    ·    "+("%d owned"%offer.owned if offer.get("owned") else "%d left"%offer.stock)
	var lines:=PackedStringArray()
	if offer.get("capacity"):lines.append(offer.capacity)
	if offer.get("bonuses"):lines.append("   ·   ".join(offer.bonuses))
	features.text="\n".join(lines)
	features.visible=not lines.is_empty()
	features.size.y=0.
	var h:=features.get_minimum_size().y+4 if features.visible else 0.
	features.size.y=h
	availability.position.y=107+h
	custom_minimum_size.y=134+h
	set_budget(funds,built)
	tooltip_text="\n".join([caption,prices.text,area.text,features.text,availability.text])

func set_budget(treasury:int,room_built:bool) -> void:
	funds=treasury
	built=room_built
	disabled=not built or offer.costCents>funds or offer.get("stock")==0
	availability.add_theme_color_override("font_color",UI.GOLD if disabled else UI.MINT)
	if not built:availability.text="Build a room first"
	elif offer.get("stock")==0:availability.text="Sold out this rotation"
	elif offer.costCents>funds:availability.text="%s short"%_cash(offer.costCents-funds)
	elif offer.get("owned"):availability.text="Place reward  ›"
	else:availability.text="Buy on placement  ›"
