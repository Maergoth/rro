extends Control
## Session selection is separate from the unsaved "New character" flow.
const UI=preload("res://scripts/atlas_ui.gd")
const Content=preload("res://scripts/content_bindings.gd")
const Backdrop=preload("res://scripts/career_sky.gd")
const Portrait=preload("res://scripts/career_portrait.gd")
const FaceTile=preload("res://scripts/creator_tile.gd")
const BLUE:=Color("103e5d")
const SEA:=Color("007c84")
const WHITE:=Color("fbfeff")
const PALE:=Color("e6f3f7")
const RUST:=Color("a13028")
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
var board:Panel
var back:Button
var my_data:Button
var export_panel
var remove:Button
var confirmation:Panel
var typed_name:LineEdit
var confirm:Button
var cancel:Button
var prompt:Label
var explanation:Label
var target_id:String
var target_name:String
var target_role:String
var needs_refresh:=false
var rejection:String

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
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sky:=Backdrop.new()
	sky.fitting=true
	sky.fitting_x=405
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back=UI.back_button(self,Rect2(66,48,189,54),leave,"Back to title")
	my_data=button(self,Rect2(66,116,189,48),"My data",ask_export,WHITE,18)
	my_data.tooltip_text="Save a private copy of your account and character records."
	var plaque:=tile(self,Rect2(136,773,542,100),Color("103e5de8"),44)
	actor_name=UI.text(plaque,Rect2(27,3,488,56),"",34,WHITE,810,CENTER,true)
	detail=UI.text(plaque,Rect2(26,56,490,34),"",19,Color("a6ebd8"),690,CENTER)
	failure=UI.text(self,Rect2(270,22,485,106),"",17,WHITE,730,CENTER)
	failure.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	list_characters(data)

func list_characters(data:Dictionary) -> void:
	if board:
		board.hide()
		board.queue_free()
		cards.clear()
		emblems.clear()
		checks.clear()
	people=data.characters
	current=data.selectedId
	selection=0
	var weeks:=int(data.get("streak",people[0].get("streak",0)))
	# Keep small rosters compact. On longer lists the next row peeks into
	# view, leaving the primary action in reach while the player scrolls.
	var list_height:=mini(people.size()*108-12,448)
	var top:=119+(48 if weeks else 0)
	var height:=top+list_height+222
	var box:=tile(self,Rect2(784,(900-height)*.5,747,height),WHITE,44)
	board=box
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
	create=button(box,Rect2(32,height-85,420,61),"New character",fresh,Color.TRANSPARENT,20)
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
	notice=UI.text(create,Rect2(233,0,171,61),message,17,Color("406982") if can_create else Color("a23e25"),620,HORIZONTAL_ALIGNMENT_RIGHT)
	create.disabled=not can_create
	UI.block(box,Rect2(466,height-73,2,37),Color("d9e9ed"))
	remove=button(box,Rect2(482,height-83,221,57),"Delete character",ask_delete,Color.TRANSPARENT,18)
	UI.skin(remove,Color.TRANSPARENT,Color.TRANSPARENT,Color("ffe8df"),24)
	remove.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,RUST,24,3))
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		remove.add_theme_color_override(mode,RUST)
	remove.disabled=people.size()==1
	if remove.disabled:
		remove.add_theme_color_override("font_disabled_color",Color("617b8d"))
		remove.size.y=33
		remove.tooltip_text="Your account needs at least one character."
		UI.text(box,Rect2(470,height-52,245,27),"Keep at least one character",15,Color("476b82"),570,CENTER)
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
	var role: String=person.get("roleId",Content.ROLE_HOST_BUSSER)
	var label: String=Content.role_label(role)
	return "%s    ·    Level %d"%[label,person.level]

func choose(index: int) -> void:
	if busy or confirmation:return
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
	if busy:return
	if export_panel:export_panel.go_back()
	elif confirmation and not needs_refresh:close_delete()
	else:game.show_title()

func fresh() -> void:
	if busy or confirmation or not can_create:return
	set_busy(true)
	game.other_names=people.map(func(row):return row.name)
	game.load_bootstrap(true)

func set_busy(value: bool) -> void:
	busy=value
	back.disabled=value
	my_data.disabled=value
	create.disabled=value or not can_create
	resume.disabled=value
	remove.disabled=value or people.size()==1

func play() -> void:
	if busy or confirmation:return
	set_busy(true)
	var id: String=people[selection].id
	game.other_names=people.filter(func(row):return row.id!=id).map(func(row):return row.name)
	game.api.post_json("/v1/characters/select",{"id":id},selected)

func selected(ok: bool,body: Dictionary,_code: int) -> void:
	if ok:game.load_bootstrap()
	else:
		set_busy(false)
		feedback(body.get("error",{}).get("message","Couldn’t switch characters."))

func feedback(message:String,success:=false) -> void:
	var style:=UI.box(SEA if success else RUST,Color.TRANSPARENT,28)
	style.content_margin_left=16
	style.content_margin_right=16
	failure.add_theme_stylebox_override("normal",style)
	failure.text=message
	var lines:=failure.get_line_count()
	failure.size.y=maxf(54,lines*25+14)
	failure.position.y=maxf(8.,75.-failure.size.y*.5)
	failure.show()

func _input(event:InputEvent) -> void:
	if not is_visible_in_tree() or is_queued_for_deletion():return
	# A fast reply can uncover Play or another character under a second click.
	if event is InputEventMouseButton and event.double_click and event.button_index==MOUSE_BUTTON_LEFT and not confirmation:
		get_viewport().set_input_as_handled()
	if (confirmation or export_panel) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()

func ask_export() -> void:
	if busy or confirmation or export_panel:return
	failure.hide()
	board.hide()
	back.text="Back"
	my_data.hide()
	export_panel=preload("res://scripts/account_export.gd").new()
	UI.place(self,export_panel,Rect2(784,175,747,550))
	export_panel.dismissed.connect(func():
		export_panel=null
		back.text="Back to title"
		board.show()
		my_data.show()
		my_data.grab_focus())
	export_panel.setup(game.api)

func ask_delete() -> void:
	if busy or confirmation or export_panel or people.size()<2:return
	var person:Dictionary=people[selection]
	# The highlighted row may differ from the session's active character.
	# Freeze both values so duplicate names can never redirect the request.
	target_id=person.id
	target_name=person.name
	target_role=role_text(person)
	failure.hide()
	board.hide()
	my_data.hide()
	back.text="Back"
	back.custom_minimum_size.x=120
	back.size.x=120
	confirmation=tile(self,Rect2(784,140,747,620),WHITE,44)
	UI.text(confirmation,Rect2(44,24,659,68),"Delete character?",42,BLUE,780,HORIZONTAL_ALIGNMENT_LEFT,true)
	var row:="Character %d of %d    ·    %s"%[selection+1,people.size(),target_role]
	UI.text(confirmation,Rect2(46,96,655,30),row,18,Color("476b82"),680)
	var selected_name:=UI.text(confirmation,Rect2(44,126,659,52),target_name,30,BLUE,780)
	# Even a 40-character name must be readable in full to confirm it.
	var width:=selected_name.get_theme_font("font").get_string_size(target_name,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x
	if width>650:selected_name.add_theme_font_size_override("font_size",floori(30.*650./width))
	var warning:=tile(confirmation,Rect2(44,191,659,149),Color("ffede4"),22)
	UI.text(warning,Rect2(21,10,617,36),"This is permanent. You can’t undo it.",21,RUST,830)
	var losses:="You lose progress, gear, vehicles, homes, furnishings, guest keys, crew and messages. You keep your shared cash. No refunds. Upkeep already incurred still applies."
	var note:=UI.text(warning,Rect2(21,46,617,92),losses,18,Color("733827"),590)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	prompt=UI.text(confirmation,Rect2(45,355,657,37),"Type the name exactly as shown to confirm.",19,BLUE,710)
	typed_name=LineEdit.new()
	UI.place(confirmation,typed_name,Rect2(44,398,659,60))
	typed_name.placeholder_text="Character name"
	typed_name.add_theme_font_override("font",UI.font(650))
	typed_name.add_theme_font_size_override("font_size",21)
	typed_name.add_theme_color_override("font_color",BLUE)
	typed_name.add_theme_color_override("font_uneditable_color",Color("476b82"))
	typed_name.add_theme_color_override("caret_color",BLUE)
	typed_name.add_theme_color_override("font_placeholder_color",Color("517387"))
	typed_name.add_theme_color_override("selection_color",Color("a6e5de"))
	for mode in ["normal","focus","read_only"]:
		var focus:bool=mode=="focus"
		var field:=UI.box(PALE,SEA if focus else Color("bdd4df"),16,3 if focus else 1)
		field.content_margin_left=16
		field.content_margin_right=16
		typed_name.add_theme_stylebox_override(mode,field)
	explanation=UI.text(confirmation,Rect2(46,463,655,55),"",17,RUST,670)
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	cancel=button(confirmation,Rect2(44,524,300,60),"Cancel",leave,PALE)
	confirm=button(confirmation,Rect2(359,524,344,60),"Delete permanently",submit_delete,RUST)
	confirm.add_theme_stylebox_override("disabled",UI.box(Color("f3e6e5"),Color.TRANSPARENT,30))
	confirm.add_theme_color_override("font_disabled_color",Color("86534e"))
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		confirm.add_theme_color_override(mode,WHITE)
	confirm.disabled=true
	typed_name.text_changed.connect(check_name)
	typed_name.grab_focus()

func check_name(value:String) -> void:
	if busy or needs_refresh:return
	confirm.disabled=value.is_empty() or value!=target_name
	explanation.text="That doesn’t match. Check spelling and capital letters." if value and not target_name.begins_with(value) else ""

func close_delete() -> void:
	confirmation.hide()
	confirmation.queue_free()
	confirmation=null
	back.text="Back to title"
	back.custom_minimum_size.x=189
	board.show()
	my_data.show()
	remove.grab_focus()

func pending(active:bool) -> void:
	set_busy(active)
	cancel.disabled=active
	typed_name.editable=not active and not needs_refresh
	confirm.disabled=active or (not needs_refresh and typed_name.text!=target_name)

func submit_delete() -> void:
	if busy or not confirmation:return
	if needs_refresh:
		refresh_list()
		return
	if target_name.is_empty() or typed_name.text!=target_name:return
	if people.size()<2 or selection>=people.size() or people[selection].id!=target_id or people[selection].name!=target_name:
		rejection="The character list changed. Select a character again."
		refresh_list()
		return
	pending(true)
	confirm.text="Deleting…"
	game.api.post_json("/v1/characters/delete",{"id":target_id,"confirmName":typed_name.text},deleted)

func deleted(ok:bool,data:Dictionary,code:int) -> void:
	if ok and data.get("characters") and not data.characters.any(func(row):return row.id==target_id):
		show_result(data,true)
		return
	# A lost response might mean the server already committed the deletion.
	# Only retry the read. A new deletion always requires a new confirmation.
	rejection=data.get("error",{}).get("message","Couldn’t verify deletion. The character list was refreshed.")
	if code==0 or code>=500:rejection="The connection dropped. Your character is still on the refreshed list."
	refresh_list()

func refresh_list() -> void:
	needs_refresh=true
	pending(true)
	prompt.text="Checking whether this character is still on your account."
	explanation.text=""
	confirm.text="Refreshing…"
	game.api.get_json("/v1/characters",refreshed)

func refreshed(ok:bool,data:Dictionary,code:int) -> void:
	if ok and data.get("characters"):
		show_result(data,false)
		return
	pending(false)
	back.text="Back to title"
	back.custom_minimum_size.x=189
	cancel.hide()
	prompt.text="Refreshing only checks the list. It won’t repeat the deletion."
	confirm.position.x=44
	confirm.size.x=659
	UI.skin(confirm,SEA,SEA,SEA.lightened(.1),30)
	confirm.text="Refresh list"
	explanation.text="Your session expired. Return to the title and sign in again." if code in [401,403] else "Can’t verify the change. Refresh the list once you reconnect."
	confirm.grab_focus()

func show_result(data:Dictionary,deleted_here:bool) -> void:
	set_busy(false)
	needs_refresh=false
	close_delete()
	game.other_names=[]
	list_characters(data)
	cards[selection].grab_focus()
	if deleted_here:feedback("Deleted %s (%s).\nYour shared cash was kept."%[target_name,target_role],true)
	elif data.characters.any(func(row):return row.id==target_id):feedback(rejection)
	else:feedback(target_name+" is no longer on your character list.",true)
