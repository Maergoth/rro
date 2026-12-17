extends Panel
## Edits stay in this sheet until applied to the draft menu.
const UI=preload("res://scripts/atlas_ui.gd")
const Picture=preload("res://scripts/menu_picture.gd")
const INK:=Color("103e5d")
const SEA:=Color("007c84")
const MID:=Color("45657b")
var fields:Dictionary={}
var summary:Label
var apply:Button

func setup(editor) -> void:
	name="DailySales"
	UI.place(editor,self,Rect2(123,46,1354,808))
	add_theme_stylebox_override("panel",UI.box(Color("fcfeff"),Color.TRANSPARENT,42))
	UI.back_button(self,Rect2(44,24,183,49),editor._end_targets,"Back to menu").tooltip_text="Cancel changes to daily sales."
	UI.text(self,Rect2(252,14,620,65),"Daily sales",38,INK,860,HORIZONTAL_ALIGNMENT_LEFT,true)
	UI.text(self,Rect2(46,76,1230,34),"Enter expected servings per day. When you save the menu, entrées and hot appetizers set the kitchen’s prep targets.",18,MID,640)
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	UI.place(self,scroll,Rect2(46,124,1282,566))
	var grid:=Control.new()
	scroll.add_child(grid)
	for group in [["Entrée",editor.mains],["Appetizer",editor.starters],["Side",editor.sides],["Dessert",editor.desserts],["Drink",editor.drinks]]:
		for slot in group[1]:
			var entry:Dictionary=editor.item_for(slot)
			var i:=fields.size()
			var p:=Panel.new()
			p.add_theme_stylebox_override("panel",UI.box(Color("edf6f8"),Color.TRANSPARENT,18))
			UI.place(grid,p,Rect2((i%2)*638,floori(i/2.)*71,623,64))
			UI.place(p,Picture.new(entry.get("id",slot)),Rect2(8,3,76,58))
			var category:String=group[0]
			var title:String=entry.get("label",slot.capitalize())
			if slot=="tasting":
				if "tomato" in editor.starters:category="Entrée + starter"
				elif not editor.variations.has(slot):title="Onion steak"
			if slot=="tomato" and "tasting" in editor.mains:category="Appetizer · standalone orders only"
			UI.text(p,Rect2(93,4,308,23),category,15,SEA,725)
			UI.text(p,Rect2(93,24,312,35),title,19,INK,815)
			var field:=LineEdit.new()
			fields[slot]=field
			field.text=str(int(editor.daily_sales.get(slot,10)))
			field.set_meta("previous",int(field.text))
			field.max_length=3
			field.add_theme_constant_override("minimum_character_width",3)
			field.select_all_on_focus=true
			field.alignment=HORIZONTAL_ALIGNMENT_CENTER
			field.add_theme_font_override("font",UI.font(820))
			field.add_theme_font_size_override("font_size",22)
			field.add_theme_color_override("font_color",INK)
			field.add_theme_color_override("caret_color",SEA)
			field.add_theme_stylebox_override("normal",UI.box(Color.WHITE,Color("bddae4"),13))
			field.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,13,2))
			UI.place(p,field,Rect2(463,10,88,44))
			field.text_changed.connect(_typed.bind(field))
			field.focus_exited.connect(_commit.bind(field))
			field.text_submitted.connect(_submitted.bind(field))
			for delta in [-1,1]:
				var b:=UI.button(p,Rect2(410 if delta<0 else 560,10,45,44),"−" if delta<0 else "+",_add.bind(field,delta),23)
				UI.skin(b,SEA,SEA,Color("078b95"),20)
	grid.custom_minimum_size=Vector2(1261,ceili(fields.size()/2.)*71-7)
	summary=UI.text(self,Rect2(49,701,884,39),"",22,INK,815)
	UI.text(self,Rect2(49,741,938,34),"A target of 0 skips planned prep. Guests can only order entrées with ready portions in stock.",17,MID,655)
	apply=UI.button(self,Rect2(1023,711,282,58),"Apply to menu",editor._end_targets.bind(true),20)
	UI.skin(apply,SEA,SEA,Color("078b95"),28)
	_total()

func _total() -> void:
	var n:=0
	for field in fields.values():n+=int(field.text)
	summary.text="%d servings per day   ·   %d menu items"%[n,fields.size()]

func _typed(value:String,field:LineEdit) -> void:
	if value and (not value.is_valid_int() or value[0] in ["-","+"]):
		field.text=str(int(field.get_meta("previous",0)))
		field.caret_column=field.text.length()
	else:field.set_meta("previous",int(value))
	_total()

func _commit(field:LineEdit) -> void:
	field.text=str(int(field.text))

func _submitted(_s:String,field:LineEdit) -> void:
	field.release_focus()

func _add(field:LineEdit,delta:int) -> void:
	field.text=str(clampi(int(field.text)+delta,0,999))
	_typed(field.text,field)
