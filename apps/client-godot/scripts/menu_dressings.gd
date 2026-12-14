extends Panel
## Only the outer service menu can publish changes to new tables.
const UI=preload("res://scripts/atlas_ui.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const PALE:=Color("e4f4f7")
const MINT:=Color("dbf7eb")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT:=HORIZONTAL_ALIGNMENT_RIGHT
var editor
var original:Array=[]
var options:Dictionary={}
var preview:TextureRect
var title:Label
var caption:Label
var offer:Label
var monthly:Label
var total:Label
var chance:Label
var happiness:Label

func setup(host) -> void:
	editor=host
	original=editor.dressings.duplicate()
	name="DressingBook"
	UI.place(editor,self,Rect2(123,46,1354,808))
	add_theme_stylebox_override("panel",UI.box(Color("fcfeff"),Color.TRANSPARENT,42))
	UI.mark(self,"chef",40,23,51,SEA)
	UI.text(self,Rect2(102,14,620,65),"Salad dressings",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(self,Rect2(46,77,1190,34),"Select what your kitchen stocks. Guests can choose one dressing per salad, regular, extra or on the side.",18,MID,640)
	var presets:=[["First %d"%editor.included_dressings,editor.included_dressings],["All",editor.dressing_choices.size()],["None",0]]
	for i in presets.size():
		var b:=UI.button(self,Rect2(539+139*i,26,128,46),presets[i][0],_preset.bind(presets[i][1]),17)
		b.name=["DefaultDressings","AllDressings","NoDressings"][i]
		UI.skin(b,SEA,SEA,Color("078b95"),23)
	var back:=UI.button(self,Rect2(1110,24,196,49),"Cancel",editor._end_dressings,18)
	UI.skin(back,INK,INK,Color("276485"),24)
	for item in editor.dressing_choices:
		var n:=options.size()
		var b:=UI.button(self,Rect2(46+226*(n%4),135+125*floori(n/4.),215,114),"",_toggle.bind(item))
		options[item.id]=b
		b.name="Dressing_"+item.id
		b.tooltip_text=item.label+"   ·   "+editor.money(item.ingredientCents)+" per regular portion"
		b.mouse_entered.connect(_inspect.bind(item))
		b.focus_entered.connect(_inspect.bind(item))
		UI.place(b,Picture.new("salad",[item.id]),Rect2(66,1,83,65))
		UI.text(b,Rect2(4,62,207,27),item.label,17,INK,790,CENTER)
		UI.text(b,Rect2(6,86,203,23),"Included" if not item.priceCents else "+"+editor.money(item.priceCents),15,MID,685,CENTER)
		UI.mark(b,"check",176,12,25,SEA).name="Check"
	var summary:=Panel.new()
	UI.place(self,summary,Rect2(972,135,338,526))
	summary.add_theme_stylebox_override("panel",UI.box(Color("edf8f8"),Color.TRANSPARENT,28))
	title=UI.text(summary,Rect2(12,11,314,33),"",21,INK,830,CENTER)
	preview=Picture.new("salad")
	UI.place(summary,preview,Rect2(63,45,212,153))
	caption=UI.text(summary,Rect2(10,194,318,31),"",16,MID,660,CENTER)
	UI.block(summary,Rect2(20,235,298,2),Color("c9e6e6"))
	offer=UI.text(summary,Rect2(20,244,298,39),"",21,INK,830)
	monthly=_stat(summary,286,"Dressings / month")
	total=_stat(summary,321,"Full menu / month")
	chance=_stat(summary,356,"Special requests")
	happiness=_stat(summary,391,"Guest happiness")
	var help:=UI.text(summary,Rect2(20,431,298,79),"",16,MID,650)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	help.text="More variety brings more requests. Fill them correctly and on time to earn the happiness bonus." if editor.offers_dressings() else "Enable a salad to offer dressings. Your selection stays on file at no cost until then."
	var terms:=UI.text(self,Rect2(973,663,336,54),"First %d included. Each additional dressing costs %s per month."%[editor.included_dressings,editor.money(editor.dressing_cost)],16,MID,665,CENTER)
	terms.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_inspect(editor.dressing_choices[0])
	var accept:=UI.button(self,Rect2(972,722,338,56),"Use in draft",editor._end_dressings.bind(false),21)
	accept.name="UseDressings"
	UI.primary(accept)
	options.values()[0].grab_focus()
	_update()
	update_costs(editor.forecast.get(editor.pricing,{}))

func _stat(panel:Panel,y:int,what:String) -> Label:
	UI.text(panel,Rect2(20,y,182,31),what,17,MID,680)
	return UI.text(panel,Rect2(203,y,115,31),"",18,INK,800,RIGHT)

func _inspect(item:Dictionary) -> void:
	title.text=item.label
	preview.set_serving("salad",[item.id])
	caption.text="Ingredient cost   "+editor.money(item.ingredientCents)+" / portion"

func _preset(count:int) -> void:
	editor.dressings.assign(options.keys().slice(0,count))
	_update()
	editor._refresh()

func _toggle(item:Dictionary) -> void:
	if item.id in editor.dressings:editor.dressings.erase(item.id)
	else:editor.dressings.append(item.id)
	_inspect(item)
	_update()
	editor._refresh()

func _update() -> void:
	for id in options:
		var b:Button=options[id]
		var enabled:bool=id in editor.dressings
		UI.skin(b,MINT if enabled else PALE,SEA if enabled else PALE,Color("caefea"),23)
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,2))
		b.get_node("Check").visible=enabled
	var count:int=editor.dressings.size()
	offer.text="%d of %d selected"%[count,options.size()]
	var extra:=maxi(0,count-editor.included_dressings) if editor.offers_dressings() else 0
	monthly.text=editor.money(extra*editor.dressing_cost)

func update_costs(estimate:Dictionary) -> void:
	total.text=editor.money(estimate.menuUpkeepCents) if estimate.has("menuUpkeepCents") else "…"
	var show:bool=not estimate.is_empty() and editor.effects.has("customOrderChance")
	chance.text="%d%%"%editor.effects.customOrderChance if show else "…"
	happiness.text="+%d"%editor.effects.varietyHappiness if show else "…"
