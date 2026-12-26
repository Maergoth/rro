extends Panel
## A shared ordered list feeds each installed fountain and bar gun.
const UI=preload("res://scripts/atlas_ui.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var editor
var selection:Array=[]
var options:Dictionary={}
var count:Label
var status:Label
var rows:Array[Label]=[]
var accept:Button

func setup(host) -> void:
	editor=host
	selection=editor.drinks.duplicate()
	name="SoftDrinkBook"
	UI.place(editor,self,Rect2(123,46,1354,808))
	add_theme_stylebox_override("panel",UI.box(Color("fcfeff"),Color.TRANSPARENT,42))
	UI.back_button(self,Rect2(44,24,183,49),editor._end_soft_drinks,"Back to menu").tooltip_text="Discard this selection."
	UI.text(self,Rect2(252,14,550,65),"Soft drinks",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	count=UI.text(self,Rect2(938,20,370,50),"",23,SEA,815,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.text(self,Rect2(46,78,1260,37),"Choose drinks to stock and sell. Smaller machines use the first four lines. Set charges under Recipes & prices.",18,MID,640)
	for id in editor.soft_ids:
		var item:Dictionary=editor.catalog[id]
		var i:=options.size()
		var b:=UI.button(self,Rect2(46+226*(i%4),136+176*floori(i/4.),215,164),"",_toggle.bind(id))
		b.name="Stock_"+id
		b.tooltip_text="%d ml   ·   %s per serving   ·   %s"%[item.mix[0].ml,editor.money(item.ingredientCents),item.family]
		options[id]=b
		UI.place(b,Picture.new(id,[],"cold"),Rect2(62,6,90,77))
		UI.mark(b,"check",174,13,25,SEA).name="Check"
		UI.text(b,Rect2(4,84,207,30),item.label,18,INK,810,CENTER)
		UI.text(b,Rect2(4,114,207,31),"",16,MID,710,CENTER).name="Status"
	var panel:=Panel.new()
	UI.place(self,panel,Rect2(972,136,338,516))
	panel.add_theme_stylebox_override("panel",UI.box(Color("edf8f8"),Color.TRANSPARENT,28))
	UI.text(panel,Rect2(21,17,296,35),"Installed equipment",21,INK,820)
	var fountain:String="%d nozzles"%editor.fountain_capacity if editor.fountain_capacity else "Offline"
	var gun:String="%d buttons"%editor.gun_capacity if editor.gun_capacity else "None online"
	for i in 2:
		UI.text(panel,Rect2(21,57+32*i,130,31),["Fountain","Bar gun"][i],17,MID,680)
		UI.text(panel,Rect2(148,57+32*i,169,31),[fountain,gun][i],17,INK,790,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.block(panel,Rect2(20,130,298,2),Color("c9e6e6"))
	for i in editor.soft_capacity:
		UI.text(panel,Rect2(20,144+35*i,38,33),"%02d"%(i+1),16,MID,760)
		rows.append(UI.text(panel,Rect2(63,144+35*i,254,33),"",17,INK,780))
	if editor.soft_capacity<10:
		var help:=UI.text(panel,Rect2(20,310,295,170),"For ten lines, install a rank 5 or higher drink station or bar well in the builder. Multiple machines share one selection.",17,MID,680)
		help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status=UI.text(self,Rect2(47,677,886,98),"",18,MID,665)
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	accept=UI.button(self,Rect2(972,713,338,56),"Use in draft",editor._end_soft_drinks.bind(true),21)
	accept.name="UseSoftDrinks"
	UI.primary(accept)
	options.values()[0].grab_focus()
	_update()

func _slot(id:String) -> String:
	for slot in editor.drink_order:
		if editor.recipe_id(slot)==id:return slot
	return "tap-"+id

func _toggle(id:String) -> void:
	var lines:Dictionary=editor.soft_lines(selection)
	if lines.has(id):
		selection.erase(lines[id])
	elif lines.size()>=editor.soft_capacity:
		status.add_theme_color_override("font_color",Color("a73925"))
		status.text="Install or repair a drink station or bar well before adding a flavor." if not editor.soft_capacity else "All %d lines are in use. Remove a flavor to make room for %s."%[editor.soft_capacity,editor.catalog[id].label]
		return
	else:selection.append(_slot(id))
	_update()

func _update() -> void:
	var lines:Dictionary=editor.soft_lines(selection)
	var ids:=lines.keys()
	count.text="%d of %d lines in use"%[ids.size(),editor.soft_capacity]
	for id in options:
		var b:Button=options[id]
		var index:=ids.find(id)
		var enabled:=index>=0
		var key:String=lines.get(id,_slot(id))
		var charge:int=editor.charge(key)
		UI.skin(b,Color("dbf7eb") if enabled else Color("e4f4f7"),SEA if enabled else Color("e4f4f7"),Color("caefea"),22)
		b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,INK,23,2))
		b.get_node("Check").visible=enabled
		b.get_node("Status").text=("Line %d"%(index+1) if enabled else "Off")+"   ·   "+(editor.money(charge) if charge else "Included")
	for i in rows.size():
		rows[i].text=editor.catalog[ids[i]].label if i<ids.size() else "Empty"
		rows[i].add_theme_color_override("font_color",INK if i<ids.size() else MID)
	accept.disabled=selection.is_empty()
	status.add_theme_color_override("font_color",Color("a73925") if accept.disabled else MID)
	if accept.disabled:status.text="Keep at least one drink on the menu."
	elif editor.starter_pours:status.text="Saving your first menu replaces the starter pours with your selection. Hot drinks and mixed recipes use separate equipment."
	else:status.text="These flavors count toward menu upkeep. Hot drinks and mixed recipes use separate equipment."
