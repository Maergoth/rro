extends Control
## Session selection is separate from the unsaved "New character" flow.
const UI=preload("res://scripts/atlas_ui.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const Portrait=preload("res://scripts/career_portrait.gd")
const FaceTile=preload("res://scripts/creator_tile.gd")
const BLUE:=Color("103e5d")
const SEA:=Color("007c84")
const WHITE:=Color("fbfeff")
const PALE:=Color("e6f3f7")
const CENTER:=HORIZONTAL_ALIGNMENT_CENTER
var game
var people: Array
var cards: Array[Button]=[]
var emblems: Array[Panel]=[]
var checks: Array[Panel]=[]
var selection:=0
var current: String
var portrait
var resume: Button
var create: Button
var notice: Label
var failure: Label
var detail: Label
var actor_name: Label
var scroller: ScrollContainer
var busy:=false
var can_create:=true

func tile(parent,rect: Rect2,fill: Color,radius:=30) -> Panel:
	var p:=Panel.new()
	UI.place(parent,p,rect)
	p.add_theme_stylebox_override("panel",UI.box(fill,Color.TRANSPARENT,radius))
	return p

func button(parent,rect: Rect2,title: String,callback: Callable,fill: Color,pt:=21) -> Button:
	var b:=UI.button(parent,rect,title,callback,pt)
	UI.skin(b,fill,fill,fill.lightened(.12),30)
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(mode,BLUE)
	b.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,30,3))
	return b

func setup(parent,data: Dictionary) -> void:
	game=parent
	people=data.characters
	current=data.selectedId
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sky:=Backdrop.new()
	sky.fitting=true
	sky.fitting_x=405
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.back_button(self,Rect2(66,48,189,54),leave,"Back to title")
	var plaque:=tile(self,Rect2(136,773,542,100),Color("103e5de8"),44)
	actor_name=UI.text(plaque,Rect2(27,3,488,56),"",34,WHITE,810,CENTER,true)
	detail=UI.text(plaque,Rect2(26,56,490,34),"",19,Color("a6ebd8"),690,CENTER)
	var weeks:=int(data.get("streak",people[0].get("streak",0)))
	# Keep small rosters compact. On longer lists the next row peeks into
	# view, leaving the primary action in reach while the player scrolls.
	var list_height:=mini(people.size()*108-12,448)
	var top:=119+(48 if weeks else 0)
	var height:=top+list_height+222
	var box:=tile(self,Rect2(784,(900-height)*.5,747,height),WHITE,44)
	UI.text(box,Rect2(44,20,407,78),"Characters",46,BLUE,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	var shared:=int(data.cashCents)
	UI.text(box,Rect2(451,26,248,28),"Shared cash",17,Color("476b82"),630,HORIZONTAL_ALIGNMENT_RIGHT)
	var purse:=UI.text(box,Rect2(451,51,248,39),UI.money(shared),26,SEA,830,HORIZONTAL_ALIGNMENT_RIGHT)
	purse.mouse_filter=MOUSE_FILTER_PASS
	purse.tooltip_text="Every character can spend this balance. Gear and vehicles stay with their owners."
	if weeks:
		var status:="%d/12 weeks without funds"%weeks
		if weeks>=12:status="Bankruptcy   ·   Earn money to lift account penalties."
		var warning:=tile(box,Rect2(44,106,659,43),Color("ffede4"),17)
		UI.text(warning,Rect2(10,0,639,43),status,17,Color("a23e25"),740,CENTER)
	scroller=ScrollContainer.new()
	UI.place(box,scroller,Rect2(44,top,659,list_height))
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroller.follow_focus=true
	var list:=VBoxContainer.new()
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	scroller.add_child(list)
	list.add_theme_constant_override("separation",12)
	for i in people.size():
		var person: Dictionary=people[i]
		if person.id==current:selection=i
		var b:=button(list,Rect2(),"",choose.bind(i),PALE)
		cards.append(b)
		b.custom_minimum_size=Vector2(610,96)
		var emblem:=tile(b,Rect2(14,12,72,72),WHITE,36)
		emblem.mouse_filter=MOUSE_FILTER_IGNORE
		emblem.clip_children=CLIP_CHILDREN_AND_DRAW
		emblems.append(emblem)
		UI.text(b,Rect2(108,11,451,40),person.name,24,BLUE,820)
		UI.text(b,Rect2(108,49,451,32),role_text(person),18,Color("406982"),640)
		var badge:=tile(b,Rect2(0,0,34,34),SEA,17)
		badge.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT,PRESET_MODE_KEEP_SIZE)
		badge.position.x-=28
		badge.mouse_filter=MOUSE_FILTER_IGNORE
		UI.mark(badge,"check",6,6,22,WHITE)
		checks.append(badge)
		b.tooltip_text=person.name if person.name.length()>28 else ""
	resume=button(box,Rect2(44,top+list_height+25,659,70),"Play",play,Color("beef69"),25)
	UI.mark(resume,"right",604,22,26,BLUE)
	UI.block(box,Rect2(44,height-100,659,2),Color("d9e9ed"))
	var fee:=int(data.newCharacterFeeCents)
	can_create=shared>=fee
	var cost:=UI.money(fee)
	create=button(box,Rect2(32,height-85,683,61),"New character",fresh,Color.TRANSPARENT,20)
	create.alignment=HORIZONTAL_ALIGNMENT_LEFT
	UI.skin(create,Color.TRANSPARENT,Color.TRANSPARENT,PALE,26)
	create.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,SEA,26,3))
	for mode in ["normal","hover","pressed","disabled"]:
		create.get_theme_stylebox(mode).content_margin_left=56
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		create.add_theme_color_override(mode,SEA)
	create.add_theme_color_override("font_disabled_color",Color("718999"))
	UI.mark(create,"plus",11,16,29,SEA if can_create else Color("718999"))
	var message:="Cost: "+cost.replace(",","")
	notice=UI.text(create,Rect2(257,0,412,61),message,17,Color("406982") if can_create else Color("a23e25"),620,HORIZONTAL_ALIGNMENT_RIGHT)
	create.disabled=not can_create
	failure=UI.text(self,Rect2(285,44,1000,60),"",19,WHITE,730,CENTER)
	failure.add_theme_stylebox_override("normal",UI.box(Color("9c381f"),Color.TRANSPARENT,28))
	failure.hide()
	choose(selection)
	scroller.ensure_control_visible.call_deferred(cards[selection])
	# The scrollbar changes before the container has repositioned its rows.
	# Mount previews against the final row bounds after scrolling settles.
	scroller.get_v_scroll_bar().value_changed.connect(schedule_faces)
	schedule_faces()
	resume.grab_focus()

var updating_faces:=false
func schedule_faces(_offset:=0.) -> void:
	if updating_faces:return
	updating_faces=true
	get_tree().process_frame.connect(show_faces,CONNECT_ONE_SHOT)

# Keep a single still of each visible face. Large rosters don't need an
# animated model and its own viewport for every row offscreen.
func show_faces() -> void:
	updating_faces=false
	var bounds:=scroller.get_global_rect().grow(18.)
	for i in emblems.size():
		var slot:=emblems[i]
		if not bounds.intersects(slot.get_global_rect()):
			if slot.get_child_count():
				var old:=slot.get_child(0)
				slot.remove_child(old)
				old.queue_free()
			continue
		if slot.get_child_count():continue
		var face:=FaceTile.new()
		UI.place(slot,face,Rect2(Vector2.ZERO,slot.size))
		var look: Dictionary=load("res://runtime3d/appearance.gd").account(people[i].appearance)
		face.setup(look,"roster")
		face.surface.get_camera_3d().size=.635

func role_text(person: Dictionary) -> String:
	if person.starter:return "Finish your starting build"
	var role: String=person.get("roleId","host-busser")
	var label: String="Host / Busser" if role=="host-busser" else role.capitalize()
	return "%s    ·    Level %d"%[label,person.level]

func choose(index: int) -> void:
	if busy:return
	selection=index
	failure.hide()
	for i in cards.size():
		var fill:=Color("d7f8ee") if i==index else PALE
		UI.skin(cards[i],fill,Color.TRANSPARENT,Color("cff1f5"),26)
		cards[i].add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,BLUE,26,3))
		checks[i].visible=i==index
	var person: Dictionary=people[index]
	if is_instance_valid(portrait):portrait.queue_free()
	portrait=Portrait.new()
	UI.place(self,portrait,Rect2(124,130,566,649))
	portrait.mouse_filter=MOUSE_FILTER_IGNORE
	portrait.setup(person.appearance)
	actor_name.text=person.name
	var upkeep:=UI.money(int(person.get("upkeepCents",0)))
	detail.text="%d XP    ·    %s monthly upkeep"%[person.xp,upkeep] if not person.starter else "New character"
	resume.text="Continue setup" if person.starter else "Play"

func leave() -> void:
	if not busy:game.show_title()

func fresh() -> void:
	if busy or not can_create:return
	set_busy(true)
	game.other_names=people.map(func(row):return row.name)
	game.load_bootstrap(true)

func set_busy(value: bool) -> void:
	busy=value
	create.disabled=value or not can_create
	resume.disabled=value

func play() -> void:
	if busy:return
	set_busy(true)
	var id: String=people[selection].id
	game.other_names=people.filter(func(row):return row.id!=id).map(func(row):return row.name)
	game.api.post_json("/v1/characters/select",{"id":id},selected)

func selected(ok: bool,body: Dictionary,_code: int) -> void:
	if ok:game.load_bootstrap()
	else:
		set_busy(false)
		failure.text=body.get("error",{}).get("message","Couldn’t switch characters.")
		failure.show()
