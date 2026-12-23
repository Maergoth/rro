extends Panel
const Bindings=preload("res://scripts/control_bindings.gd")
## The walk-in shows stock on the shelf and at each workstation separately.
## The server reserves capacity for the trip when it accepts a pickup.
signal picked(kind:String,item:String,count:int)
signal dismissed
const UI=preload("res://scripts/atlas_ui.gd")
const TRIP:=24
const INK:=Color("102b39")
const SEA:=Color("146f73")
const PALE:=Color("a4c7ce")
const GOLD:=Color("ffd38a")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
const KINDS:=["protein","produce"]
var drawers:Array=[]
var kind:="protein"
var item:=""
var count:=1
var limit:=0
var height:=0.
var tabs:Dictionary={}
var rows:Array[Button]=[]
var scroll:ScrollContainer
var list:VBoxContainer
var capacity:Label
var used:ColorRect
var inbound:ColorRect
var summary:Label
var counter:Label
var minus:Button
var plus:Button
var maximum:Button
var take:Button

func setup(snapshot:Array,area:Vector2) -> void:
	name="WalkInStock"
	height=minf(546.,area.y-24.)
	size=Vector2(534,height)
	position=(area-size)*.5
	add_theme_stylebox_override("panel",UI.box(Color("102b39fc"),Color("7dc9bf"),23,2))
	UI.text(self,Rect2(21,8,176,46),"Walk-in",25,GOLD,820)
	UI.text(self,Rect2(189,10,275,42),"↑ ↓  Item      ← →  Quantity",15,PALE,620,HORIZONTAL_ALIGNMENT_RIGHT)
	UI.skin(UI.button(self,Rect2(474,10,43,40),"×",dismissed.emit,24),INK,INK,SEA,17)
	for index in KINDS.size():
		var key:String=KINDS[index]
		tabs[key]=UI.button(self,Rect2(20+index*251,56,243,42),"Protein   ·   Grill" if index==0 else "Produce   ·   Prep",_tab.bind(key))
	capacity=UI.text(self,Rect2(21,104,492,29),"",16,UI.MINT,700)
	UI.block(self,Rect2(21,137,492,5),Color("315662"))
	used=UI.block(self,Rect2(21,137,0,5),UI.MINT)
	inbound=UI.block(self,Rect2(21,137,0,5),GOLD)
	UI.text(self,Rect2(32,148,184,27),"Ingredient",15,PALE,650)
	for i in 3:
		UI.text(self,Rect2(240+i*84,148,84,27),["Walk-in","Drawer","Space ea."][i],15,PALE,650,CENTER)
	scroll=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(self,scroll,Rect2(20,180,494,height-284))
	list=VBoxContainer.new()
	scroll.add_child(list)
	UI.block(self,Rect2(20,height-96,494,1),Color("315662"))
	summary=UI.text(self,Rect2(21,height-93,492,31),"",16,PALE,660)
	minus=UI.button(self,Rect2(20,height-59,48,42),"−",_adjust.bind(-1),23)
	counter=UI.text(self,Rect2(68,height-59,62,42),"",22,UI.PAPER,800,CENTER)
	plus=UI.button(self,Rect2(130,height-59,48,42),"+",_adjust.bind(1),22)
	maximum=UI.button(self,Rect2(187,height-59,70,42),"Max",_adjust.bind(TRIP))
	take=UI.button(self,Rect2(270,height-59,244,42),"",_submit)
	refresh(snapshot)

func _drawer() -> Dictionary:
	for drawer in drawers:
		if drawer.kind==kind:return drawer
	return {}

func _free(drawer:Dictionary) -> int:
	return maxi(0,int(drawer.capacity)-int(drawer.used)-int(drawer.get("held",0)))

func _max_units(drawer:Dictionary,row:Dictionary) -> int:
	var space:=maxi(1,int(row.space))
	var room:=int(drawer.capacity)-int(drawer.get("held",0))-int(row.ready)*space
	return maxi(0,mini(int(row.reserve),floori(float(mini(room,TRIP))/space)))

func refresh(snapshot:Array) -> void:
	if not snapshot:
		dismissed.emit()
		return
	if drawers==snapshot:return
	drawers=snapshot.duplicate(true)
	if not _drawer():kind=drawers[0].kind
	_render()

func _tab(key:String) -> void:
	if key==kind:return
	kind=key
	item=""
	_render()

func _render() -> void:
	var drawer:=_drawer()
	for key in tabs:
		var active:bool=key==kind
		tabs[key].disabled=not drawers.any(func(d):return d.kind==key)
		UI.skin(tabs[key],SEA if active else INK,UI.MINT if active else Color("3c666e"),SEA,12)
	var held:=int(drawer.get("held",0))
	capacity.text="Drawer   %d / %d used     ·     %d free"%[drawer.used,drawer.capacity,_free(drawer)]
	if held:capacity.text+="     ·     %d inbound"%held
	var unit:=492./maxi(1,int(drawer.capacity))
	used.size.x=unit*drawer.used
	inbound.position.x=21+used.size.x
	inbound.size.x=unit*mini(held,maxi(0,int(drawer.capacity)-int(drawer.used)))
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	var first:=-1
	var prior:=-1
	for row in drawer.items:
		var index:=rows.size()
		if item==row.id:prior=index
		var available:=_max_units(drawer,row)>0
		if first<0 and available:first=index
		var button:=UI.button(list,Rect2(),"",_choose.bind(index),15)
		button.custom_minimum_size=Vector2(476,42)
		var label:=UI.text(button,Rect2(12,0,201,42),row.label,17,UI.PAPER if available else PALE,720)
		button.tooltip_text=label.text
		for i in 3:
			UI.text(button,Rect2(220+i*84,0,84,42),str(int([row.reserve,row.ready,row.space][i])),16,UI.MINT if i==0 and available else PALE,720,CENTER)
		rows.append(button)
	if rows.is_empty():
		var note:=UI.text(list,Rect2(),"No stock in the walk-in.",17,PALE,650,CENTER)
		note.custom_minimum_size=Vector2(476,52)
	_choose(prior if prior>=0 else maxi(first,0))

func _choose(index:int) -> void:
	var drawer:=_drawer()
	var row:Dictionary=drawer.items[index] if index<rows.size() else {}
	if item!=row.get("id",""):count=1
	item=row.get("id","")
	for i in rows.size():
		var selected:=index==i
		UI.skin(rows[i],Color("22505b") if selected else Color("183847"),GOLD if selected else INK,Color("23606b"),10)
	if row:_scroll_to_choice.call_deferred()
	limit=_max_units(drawer,row) if row else 0
	count=clampi(count,1,limit) if limit else 0
	counter.text=str(count)
	minus.disabled=count<=1
	plus.disabled=count>=limit
	maximum.disabled=plus.disabled
	take.disabled=not count
	if count:
		var space:=count*int(row.space)
		summary.text="Carry   %d / %d space"%[space,TRIP]
		if space>_free(drawer):summary.text+="   ·   Other stock returns to the walk-in."
		summary.add_theme_color_override("font_color",GOLD if space>_free(drawer) else PALE)
		take.text=Bindings.hint("E    Take to ")+("grill" if kind=="protein" else "prep")
		UI.primary(take)
	else:
		summary.text="No reserve left." if not row or int(row.reserve)<=0 else "No room for another portion of this item."
		summary.add_theme_color_override("font_color",PALE)
		take.text="Unavailable"
		UI.skin(take,INK,Color("315662"),SEA)
		take.add_theme_color_override("font_disabled_color",PALE)

func _scroll_to_choice() -> void:
	if rows and is_inside_tree():scroll.ensure_control_visible(rows[_index()])

func _index() -> int:
	var drawer:=_drawer()
	for i in rows.size():
		if drawer.items[i].id==item:return i
	return 0

func _adjust(amount:int) -> void:
	if limit<1:return
	count=clampi(count+amount,1,limit)
	_choose(_index())

func _submit() -> void:
	if count>0 and count<=limit and item:picked.emit(kind,item,count)

func navigate(event:InputEventKey) -> bool:
	if not event.pressed:return false
	match Bindings.code(event):
		KEY_E,KEY_ENTER,KEY_KP_ENTER:
			if not event.echo:_submit()
		KEY_TAB:
			var other:="produce" if kind=="protein" else "protein"
			if not event.echo and not tabs[other].disabled:_tab(other)
		KEY_LEFT,KEY_RIGHT:_adjust(-1 if event.keycode==KEY_LEFT else 1)
		KEY_UP,KEY_DOWN:
			if rows:_choose(posmod(_index()+(-1 if event.keycode==KEY_UP else 1),rows.size()))
		_:return false
	return true
