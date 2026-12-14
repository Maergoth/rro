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
var selection:=0
var current: String
var portrait
var resume: Button
var create: Button
var notice: Label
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
	var back:=button(self,Rect2(66,48,189,54),"     Back to title",leave,WHITE,18)
	UI.mark(back,"left",18,15,24,BLUE)
	var plaque:=tile(self,Rect2(136,773,542,100),Color("103e5de8"),44)
	actor_name=UI.text(plaque,Rect2(27,3,488,56),"",34,WHITE,810,CENTER,true)
	detail=UI.text(plaque,Rect2(26,56,490,34),"",19,Color("a6ebd8"),690,CENTER)
	var box:=tile(self,Rect2(784,49,747,802),WHITE,44)
	UI.text(box,Rect2(48,27,650,84),"Your characters",48,BLUE,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	var purse:=tile(box,Rect2(44,121,657,108),BLUE,28)
	UI.text(purse,Rect2(25,10,264,35),"ACCOUNT WALLET",16,Color("a6ebd8"),800,HORIZONTAL_ALIGNMENT_LEFT,false,1)
	UI.text(purse,Rect2(25,41,290,55),preload("res://scripts/starting_car.gd").money(data.cashCents),32,WHITE,820)
	var copy:=UI.text(purse,Rect2(318,10,312,87),"Characters share cash. Skills, gear and vehicles stay with each character.",17,WHITE,560)
	copy.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	scroller=ScrollContainer.new()
	UI.place(box,scroller,Rect2(44,257,664,372))
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var list:=VBoxContainer.new()
	scroller.add_child(list)
	list.add_theme_constant_override("separation",12)
	for i in people.size():
		var person: Dictionary=people[i]
		if person.id==current:selection=i
		var b:=button(list,Rect2(),"",choose.bind(i),PALE)
		cards.append(b)
		b.custom_minimum_size=Vector2(635,108)
		var emblem:=tile(b,Rect2(15,13,82,82),WHITE,41)
		emblem.mouse_filter=MOUSE_FILTER_IGNORE
		emblem.clip_children=CLIP_CHILDREN_AND_DRAW
		emblems.append(emblem)
		UI.text(b,Rect2(115,11,413,36),person.name,23,BLUE,820)
		UI.text(b,Rect2(115,44,452,28),role_text(person),17,Color("406982"),620)
		var upkeep:=preload("res://scripts/starting_car.gd").money(int(person.get("upkeepCents",0)))
		UI.text(b,Rect2(115,70,452,28),"Upkeep   "+upkeep+" / month",16,SEA,730)
		UI.mark(b,"right",568,39,29,SEA)
	var fee:=int(data.newCharacterFeeCents)
	can_create=data.cashCents>=fee
	var cost:=preload("res://scripts/starting_car.gd").money(fee)
	var message:="Creating a character costs "+cost+" when you save."
	if not can_create:
		var missing:=preload("res://scripts/starting_car.gd").money(fee-int(data.cashCents))
		message="New character   ·   "+cost+"   ·   Earn "+missing+" more to create one."
	notice=UI.text(box,Rect2(44,625,657,65),message,17,Color("406982"),570,CENTER)
	notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	create=button(box,Rect2(44,693,295,66),"+  New character",fresh,PALE)
	create.disabled=not can_create
	resume=button(box,Rect2(354,693,347,66),"Play",play,Color("beef69"),23)
	choose(selection)
	scroller.ensure_control_visible.call_deferred(cards[selection])
	scroller.get_v_scroll_bar().value_changed.connect(show_faces)
	show_faces.call_deferred()
	resume.grab_focus()

# Keep a single still of each visible face. Large rosters don't need an
# animated model and its own viewport for every row offscreen.
func show_faces(_offset:=0.) -> void:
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
	return "Level %d    ·    %s    ·    %d XP"%[person.level,label,person.xp]

func choose(index: int) -> void:
	if busy:return
	selection=index
	for i in cards.size():
		var fill:=Color("d7f8ee") if i==index else PALE
		UI.skin(cards[i],fill,SEA if i==index else fill,Color("cff1f5"),29)
		if i==index:cards[i].add_theme_stylebox_override("normal",UI.box(fill,SEA,29,3))
	var person: Dictionary=people[index]
	if is_instance_valid(portrait):portrait.queue_free()
	portrait=Portrait.new()
	UI.place(self,portrait,Rect2(124,130,566,649))
	portrait.mouse_filter=MOUSE_FILTER_IGNORE
	portrait.setup(person.appearance)
	actor_name.text=person.name
	detail.text=role_text(person)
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
		notice.text=body.get("error",{}).get("message","Couldn’t switch characters.")
