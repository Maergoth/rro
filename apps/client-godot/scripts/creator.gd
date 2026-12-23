extends Control
const Bindings=preload("res://scripts/control_bindings.gd")
## Career uses the same live wardrobe, inventory and save contract as the art studio.
signal leave
signal graphics_requested
const UI = preload("res://scripts/atlas_ui.gd")
const Tile = preload("res://scripts/creator_tile.gd")
const SIZE := Vector2(1600, 900)
const BLUE := Color("103e5d")
const TEAL := Color("007c84")
const FADED := Color("466d81")
const PALE := Color("e6f3f7")
const WHITE := Color("fbfeff")
const LIME := Color("beef69")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
enum { BUILD, TONE, FACE, HAIR, DYE, BEARD, PALETTE, REVIEW, SHOP }
const NAMES := ["Build", "Skin tone", "Face", "Hairstyle", "Hair color", "Facial hair", "Outfit colors", "Review", "Gear shop"]
const PROMPTS := [
	"Choose a build. You can change it later.",
	"Pick a swatch to see it on your character.",
	"Try a face, then drag the model to check the profile.",
	"Try a cut. You’ll pick the colors next.",
	"Choose a pair or tap either color to mix your own.",
	"Pick a style or keep a clean shave.",

	"Pick a pair or mix your own colors.",
	"Select a row to change it before you move on.",
	"Buying gear is optional."
]
const KEYS := ["broad", "tone", "head", "hair", "", "beard", "", "", ""]
const BEARDS := ["Clean shaven", "Stubble", "Moustache", "Goatee", "Short beard"]
const PAIRS := ["Café", "Oxblood", "Navy", "Charcoal", "Cream", "Plum"]

var edit
var checkout
var name_field: LineEdit
var sky
var inventory_entry := false
var loadout
var tray: Panel
var heading: Label
var heading_text := ""
var step := BUILD
var group := 0
var gallery:ScrollContainer
var magnification:=1.
var reviewing := false
var card: Panel
var body: Control
var title: Label
var hint: Label
var counter: Label
var progress: Array[ColorRect] = []
var previous: Button
var shuffle_button: Button
var undo: Button
var controls := {}
var choices := {}
var checks := {}
var values := {}

var prior := {}
var saved := {}
var message: Panel
var note: Label
var feedback: Tween
var framed := false
var framing:=Vector4.ZERO
var focus_x:=0.
var target := 0.0
var elapsed := 0.0
var reaction := ""
var reaction_time := 1.5
var pending := ""
var wheel_key := ""
var original := ""
var popup: Control
var rotating := false
var leave_dialog:=preload("res://scripts/creator_exit.gd").new()
var back_to_title: Button
var graphics: Button
var returning_to_title := false

func setup(host) -> void:
	edit = host
	size = SIZE
	mouse_filter = MOUSE_FILTER_IGNORE
	fit()
	get_viewport().size_changed.connect(fit)
	if not edit.session.character.appearance.get("creator"):
		edit.look.top = 0
		edit.look.apron = 2
		edit.look.legs = 0
		edit.look.shoes = 0
	saved = edit.look.duplicate()
	# The model is one continuous shot. Only the control area changes pages.
	previous = UI.back_button(self,Rect2(51,43,120,51),back)
	heading = UI.text(self, Rect2(191, 38, 304, 64), "Create a character" if edit.first_setup else "Your character", 30, WHITE, 850)
	heading_text = heading.text
	back_to_title = button(self,Rect2(507,43,149,51),"      Exit to title",request_title,WHITE,18)
	UI.mark(back_to_title,"exit",14,14,23,BLUE)
	graphics = button(self,Rect2(667,43,146,51),"      Graphics",func():graphics_requested.emit(),WHITE,18)
	UI.mark(graphics,"sliders",17,14,23,BLUE)
	card = box(self, Rect2(866, 46, 654, 808), WHITE, 42, true)
	counter = UI.text(card, Rect2(44, 27, 290, 32), "", 16, TEAL, 800, HORIZONTAL_ALIGNMENT_LEFT, false, 2)
	for i in REVIEW + 1:
		progress.append(UI.block(card, Rect2(314 + i * 34, 41, 28, 6), PALE))
	title = UI.text(card, Rect2(42, 65, 575, 71), "", 49, BLUE, 780, HORIZONTAL_ALIGNMENT_LEFT, true)
	hint = UI.text(card, Rect2(44, 141, 570, 35), "", 19, FADED, 540)
	edit.continue_button = button(card, Rect2(43, 704, 568, 65), "Next", forward, LIME, 23)
	edit.status = UI.text(card, Rect2(34, 661, 586, 36), "", 16, TEAL, 650, CENTER)
	tray = box(self, Rect2(149, 789, 584, 70), Color("103e5def"), 35, true)
	var left := button(tray, Rect2(10, 10, 50, 50), "", rotate_by.bind(-1), WHITE)
	UI.mark(left, "left", 13, 13, 24, BLUE)
	UI.text(tray, Rect2(65, 0, 152, 70), "Drag to turn\nScroll to zoom", 16, WHITE, 600, CENTER)
	var right := button(tray, Rect2(222, 10, 50, 50), "", rotate_by.bind(1), WHITE)
	UI.mark(right, "right", 13, 13, 24, BLUE)
	shuffle_button = button(tray, Rect2(292, 10, 170, 50), "Randomize", shuffle_look, LIME, 18)
	shuffle_button.tooltip_text = "Reroll all unlocked choices"
	undo = button(tray, Rect2(470, 10, 104, 50), "Undo", restore, WHITE, 18)
	undo.disabled = true
	message = box(self, Rect2(39, 680, 270, 52), BLUE, 26, true)
	message.mouse_filter = MOUSE_FILTER_IGNORE
	UI.mark(message, "check", 19, 12, 28, LIME)
	note = UI.text(message, Rect2(49, 0, 204, 52), "", 20, WHITE, 710, CENTER)
	message.hide()
	# Reuse the server-backed shop and keep it mounted when leaving the optional step.
	var shop_panel := ScrollContainer.new()
	shop_panel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.place(card, shop_panel, Rect2(44, 164, 570, 490))
	controls.shop_panel = shop_panel
	shop_panel.add_child(edit.shop)
	edit.shop.custom_minimum_size.x = 544
	edit.shop.setup(edit, edit.session, edit.api)
	var preferred: String = edit.session.character.styleShop.roleId if inventory_entry and edit.session.character.styleShop.pending else str(edit.session.character.activeRoleId)
	for i in edit.shop.roles.item_count:
		if edit.shop.roles.get_item_metadata(i) == preferred:
			edit.shop.roles.select(i)
			edit.shop.select_role(i)
			break
	edit.shop.listing.custom_minimum_size.y = 164
	leave_dialog.confirmed.connect(exit_creator)
	add_child(leave_dialog)
	edit.dress()
	go_to(REVIEW if edit.session.character.appearance.get("creator") else BUILD)
	if inventory_entry:open_store("bag")

func fit() -> void:
	var available := get_viewport().get_visible_rect().size
	scale = Vector2.ONE * minf(available.x / SIZE.x, available.y / SIZE.y)
	position = (available - SIZE * scale) * .5

func box(parent: Control, rect: Rect2, fill: Color, radius: int, shadow := false) -> Panel:
	var p := Panel.new()
	var style := UI.box(fill, Color.TRANSPARENT, radius)
	style.corner_detail = 16
	if shadow:
		style.shadow_size = 19
		style.shadow_offset = Vector2(0, 9)
		style.shadow_color = Color("105e8136")
	p.add_theme_stylebox_override("panel", style)
	UI.place(parent, p, rect)
	return p

func paint(b: Button, fill: Color, active := false) -> void:
	var background := Color("daf7ed") if active else fill
	UI.skin(b, background, TEAL if active else Color.TRANSPARENT, background.lerp(Color("b2ebed"), .38), mini(27, floori(b.size.y * .5)))
	if active:
		b.add_theme_stylebox_override("normal", UI.box(background, TEAL, 24, 3))
	b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, Color("159bb9"), 24, 2))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state, BLUE)
	b.add_theme_color_override("font_disabled_color", FADED)

func button(parent: Control, rect: Rect2, text: String, action: Callable, fill := PALE, pt := 20) -> Button:
	var b := UI.button(parent, rect, text, action, pt)
	paint(b, fill)
	b.pivot_offset = rect.size * .5
	return b

func blocked() -> bool:
	return is_instance_valid(loadout) or edit.saving or edit.shop.busy or is_instance_valid(popup) or leave_dialog.visible

func forward() -> void:
	if blocked():return
	if step == REVIEW:
		if edit.first_setup:
			var chosen_name:=name_field.text.strip_edges()
			if chosen_name.length()<2 or "<" in chosen_name or ">" in chosen_name:
				edit.status.text="Choose a name of 2–40 characters."
				name_field.grab_focus()
				return
			for other in checkout.game.other_names:
				if chosen_name.nocasecmp_to(other)==0:
					edit.status.text="Another character already uses that name."
					return
			edit.session.character.name=chosen_name
			checkout.next_role(edit.look)
		else:checkout.finish(self,edit.look)
	elif step == SHOP or reviewing:
		go_to(REVIEW)
	else:
		go_to(step + 1)

func back() -> void:
	if leave_dialog.visible:
		leave_dialog.cancel()
		return
	if is_instance_valid(loadout):
		loadout.back()
		return
	if is_instance_valid(popup):
		close_color(false)
		return
	if blocked():return
	if step == SHOP or reviewing:
		go_to(REVIEW)
	elif step == BUILD or (step == REVIEW and edit.session.character.appearance.get("creator")):
		returning_to_title = false
		if saved == edit.look and not checkout.changed():exit_creator()
		else:confirm_exit()
	else:
		go_to(step - 1)

func request_title() -> void:
	var draft: Dictionary = edit.look
	if is_instance_valid(loadout):
		if loadout.locked() or leave_dialog.visible:return
		# Trying on an item changes the preview, but not the underlying draft.
		draft = loadout.base
	elif blocked():return
	returning_to_title = true
	if saved == draft and not checkout.changed():exit_creator()
	else:confirm_exit()

func confirm_exit() -> void:
	rotating=false
	if is_instance_valid(loadout):
		loadout.hide_box()
		if is_instance_valid(loadout.grid):loadout.grid.cancel_drag()
	leave_dialog.open()

func exit_creator() -> void:
	if returning_to_title or (edit.first_setup and not edit.session.character.appearance.get("creator")):leave.emit()
	else:edit.finished.emit()

func go_to(index: int, direct := false) -> void:
	if blocked():return
	if index == SHOP:
		if not edit.first_setup:open_store("bag")
		return
	step = index
	magnification=1.
	reviewing = direct
	edit.page = 2 if step == SHOP else 1 if step == PALETTE else 0
	edit.status.text = ""
	message.hide()
	counter.text = "OPTIONAL" if step == SHOP else "STEP %d OF %d" % [step + 1, REVIEW + 1]
	for i in progress.size():
		progress[i].visible = step != SHOP
		progress[i].color = TEAL if i <= step else Color("cde3eb")
	title.text = NAMES[step]
	hint.text = PROMPTS[step]
	back_to_title.visible = step != BUILD or direct
	var next: Button = edit.continue_button
	if step == REVIEW:next.text = "Next   ·   Choose direction" if edit.first_setup else "Save changes"
	elif direct or step == SHOP:next.text = "Done"
	else:next.text = "Next   ·   " + NAMES[step + 1]
	shuffle_button.disabled = step == SHOP
	undo.disabled = step == SHOP or prior.is_empty()
	controls.shop_panel.visible = step == SHOP
	hint.visible = step != SHOP
	group = 0
	if step in [FACE, HAIR]:
		group = maxi(0, floori(allowed_values(KEYS[step]).find(int(edit.look[KEYS[step]])) / 8.0))
	target = 1.0 if step in [FACE, HAIR, DYE, BEARD] else .52 if step == TONE else 0.0
	edit.angle = -.24 if target > 0.0 else -.32
	rotating = false
	pending = ""
	reaction = ""
	reaction_time = 1.5
	build_page()

func build_page() -> void:
	if is_instance_valid(body):
		body.hide()
		body.queue_free()
	body = Control.new()
	UI.place(card, body, Rect2(43, 187, 568, 478))
	body.visible = step != SHOP
	choices.clear()
	checks.clear()
	values.clear()

	edit.lock_buttons.clear()
	edit.dyes.clear()
	match step:
		BUILD, FACE, HAIR, BEARD:portraits()
		TONE:tones()
		DYE, PALETTE:colors()

		REVIEW:summary()
	if KEYS[step] != "":lock_choice(KEYS[step], Rect2(145, 414, 278, 50))
	sync()
	body.modulate.a = 0.0
	body.position.y += 14
	var appear := body.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	appear.tween_property(body, "modulate:a", 1.0, .16)
	appear.tween_property(body, "position:y", 187.0, .21)

func lock_choice(key: String, rect: Rect2) -> void:
	var hold := button(body, rect, "", edit.toggle_lock.bind(key), PALE, 16)
	hold.tooltip_text = "Keep this choice when randomizing"
	edit.lock_buttons[key] = hold

func label_for(key: String, i: int) -> String:
	match key:
		"head":return edit.Look.face_label(i)
		"hair":return edit.Look.HAIR_LABELS[i]
		"beard":return BEARDS[i]
		"broad":return "Broad" if i else "Slim"
		"tone":return "Tone %02d" % (i + 1)
	return edit.GARMENTS[edit.FIELDS.find(key)][i]

func option(rect: Rect2, i: int, fn: Callable) -> Button:
	var tile := button(body, rect, "", fn)
	choices[i] = tile
	return tile

func marker(tile: Button, i: int) -> void:
	var check := box(tile, Rect2(tile.size.x - 34, 6, 28, 28), TEAL, 14)
	check.mouse_filter = MOUSE_FILTER_IGNORE
	UI.mark(check, "check", 4, 4, 20, Color.WHITE)
	checks[i] = check

func portraits() -> void:
	var key: String = KEYS[step]
	var indices := allowed_values(key)
	var count := indices.size()
	var cols := 2 if step == BUILD else 3 if step == BEARD else 4
	var layout:=body
	var width := ((538.0 if count>8 else 568.0) - (cols - 1) * 12.0) / cols
	var height := 310 if step == BUILD else 184 if step == BEARD else 162
	if count>8:
		gallery=ScrollContainer.new()
		UI.place(body,gallery,Rect2(0,0,568,392))
		gallery.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		gallery.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		gallery.follow_focus=true
		var rail:=gallery.get_v_scroll_bar()
		rail.custom_minimum_size.x=17
		for state in ["grabber","grabber_highlight","grabber_pressed"]:rail.add_theme_stylebox_override(state,UI.box(TEAL,Color.TRANSPARENT,8))
		rail.add_theme_stylebox_override("scroll",UI.box(PALE,Color.TRANSPARENT,8))
		layout=Control.new()
		layout.custom_minimum_size=Vector2(538,ceili(float(count)/cols)*(height+11))
		gallery.add_child(layout)
		gallery.set_deferred("scroll_vertical",group*346)
	for slot_index in count:
		var i: int = indices[slot_index]
		var row := floori(float(slot_index) / cols)
		var x: float = (slot_index % cols) * (width + 12)
		var y := 43 if step == BUILD else 5 + row * (height + 11)
		var b := button(layout,Rect2(x, y, width, height),"",choose.bind(i,key))
		choices[i]=b
		var data: Dictionary = edit.look.duplicate()
		data[key] = bool(i) if key == "broad" else i
		var tile := Tile.new()
		var text_height := 59 if step == BUILD else 39
		UI.place(b, tile, Rect2(6, 6, width - 12, height - text_height - 6))
		if count>8:tile.when_visible(gallery,data,key)
		else:tile.setup(data, key)
		UI.text(b, Rect2(3, height - text_height, width - 6, text_height), label_for(key, i), 25 if step == BUILD else 16, BLUE, 750, CENTER)
		marker(b, i)

func browse(delta: int) -> void:
	if blocked():return
	if is_instance_valid(gallery):
		group=maxi(0,group+delta)
		gallery.set_deferred("scroll_vertical",group*346)

func tones() -> void:
	for i in edit.Look.SKIN.size():
		var x: float = (i % 5) * 115.0
		var y := 30.0 + floori(i / 5.0) * 121.0
		var b := option(Rect2(x, y, 108, 111), i, choose.bind(i, "tone"))
		var swatch := box(b, Rect2(19, 8, 70, 70), Color(edit.Look.SKIN[i]), 35)
		swatch.mouse_filter = MOUSE_FILTER_IGNORE
		UI.text(b, Rect2(0, 79, 108, 27), "%02d" % (i + 1), 16, BLUE, 700, CENTER)
		marker(b, i)

func colors() -> void:
	var hair := step == DYE
	var keys := ["hair_primary", "hair_secondary"] if hair else ["primary", "secondary"]
	for i in 2:
		var x: float = i * 294
		UI.text(body, Rect2(x, 7, 272, 35), (["Base","Highlights"] if hair else ["Shirt","Trousers & trim"])[i], 19, BLUE, 730, CENTER)
		var mix := button(body, Rect2(x, 48, 274, 78), "", edit.show_dye.bind(keys[i]), PALE)
		mix.text = "Mix color"
		edit.dyes[keys[i]] = mix
		lock_choice(keys[i], Rect2(x + 25, 139, 224, 43))
	UI.text(body, Rect2(0, 215, 568, 32), "Color pairs", 19, FADED, 720, CENTER)
	var columns := 5 if hair else 3
	var width := 104 if hair else 181
	for i in (edit.Look.HAIR.size() if hair else edit.Look.DYES.size()):
		var y := 260 + floori(float(i) / columns) * 98
		var b := option(Rect2((i % columns) * (width + 11), y, width, 87), i, pair.bind(i))
		var colorset := pair_values(i)
		for k in 2:
			var swatch := box(b, Rect2(width * .5 - 37 + 34 * k, 22 if hair else 9, 43, 43), Color(colorset[k]), 22)
			swatch.mouse_filter = MOUSE_FILTER_IGNORE
		if not hair:UI.text(b, Rect2(0, 52, width, 30), PAIRS[i], 16, BLUE, 650, CENTER)
		marker(b, i)

func pair_values(i: int) -> Array:
	if step != DYE:return edit.Look.DYES[i]
	var base: String = edit.Look.HAIR[i]
	return [base, Color(base).lerp(Color("b08158"), .41).to_html(false)]

func pair(i: int) -> void:
	if blocked():return
	remember()
	if step == DYE:edit.choose(i, "hair_color")
	else:edit.preset(i)
	celebrate("Hair color" if step == DYE else PAIRS[i])

func paint_color(key: String) -> void:
	if not edit.dyes.has(key):return
	var b: Button = edit.dyes[key]
	var fill := Color(edit.look[key])
	paint(b, fill)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(state, BLUE if fill.get_luminance() > .5 else WHITE)

func open_color(key: String) -> void:
	if blocked():return
	wheel_key = key
	original = edit.look[key]
	popup = Control.new()
	popup.mouse_filter=MOUSE_FILTER_IGNORE
	UI.place(self, popup, Rect2(Vector2.ZERO, SIZE))
	var shade := UI.block(popup, Rect2(866, 46, 654, 808), Color("103e5d39"))
	shade.mouse_filter = MOUSE_FILTER_STOP
	var panel := box(popup, Rect2(977, 185, 432, 532), WHITE, 36, true)
	edit.wheel_panel = panel
	UI.text(panel, Rect2(0, 24, 432, 54), key.capitalize(), 29, BLUE, 780, CENTER)
	var wheel = load("res://runtime3d/dye_wheel.gd").new()
	UI.place(panel, wheel, Rect2(50, 81, 330, 280))
	wheel.setup(Color(original))
	wheel.changed.connect(edit.dye.bind(key))
	button(panel, Rect2(30, 435, 163, 60), "Cancel", close_color.bind(false))
	var apply:=button(panel, Rect2(207, 435, 196, 60), "Done", close_color.bind(true), LIME)
	wheel.validity_changed.connect(func(ok:bool):
		apply.disabled=not ok
		apply.text="Done" if ok else "Use #RRGGBB")

func close_color(accept: bool) -> void:
	if not is_instance_valid(popup):return
	if not accept:edit.dye(Color(original), wheel_key)
	popup.hide()
	popup.queue_free()
	popup = null
	edit.wheel_panel = null
	if accept and edit.look[wheel_key] != original:
		remember()
		prior[wheel_key] = original
		celebrate("Color applied")
	sync()

func allowed_values(key: String) -> Array:
	if key == "broad":return [0, 1]
	if key == "hair":return range(edit.Look.HAIR_LABELS.size())
	return range(int(edit.Look.LIMITS[key]))



func open_store(section: String) -> void:
	if blocked() or edit.first_setup:return
	graphics.hide()
	back_to_title.show()
	back_to_title.position.x = 478
	heading.size.x = 280
	card.hide()
	tray.hide()
	message.hide()
	rotating = false
	sky.fitting_x=333.
	sky.queue_redraw()
	loadout = preload("res://scripts/loadout.gd").new()
	UI.place(self, loadout, Rect2(Vector2.ZERO, SIZE))
	loadout.setup(self, section)

func close_store() -> void:
	# The shop can show a garment without changing the actual outfit.
	edit.look=loadout.base.duplicate()
	graphics.show()
	back_to_title.position.x = 507
	heading.size.x = 304
	sky.fitting_x=441.
	sky.queue_redraw()
	loadout.hide()
	loadout.queue_free()
	loadout = null
	if inventory_entry:
		edit.finished.emit()
		return
	heading.text = heading_text
	card.show()
	tray.show()
	prior = {}
	edit.dress()
	go_to(step, reviewing)

func summary() -> void:
	var data: Dictionary = edit.look
	for i in REVIEW:
		var y := i * 49
		var row := button(body, Rect2(0, y, 568, 45), "", go_to.bind(i, true), PALE)
		UI.text(row, Rect2(22, 0, 193, 45), NAMES[i], 17, BLUE, 720)
		UI.mark(row, "right", 525, 12, 21, TEAL)
		if i in [DYE, PALETTE]:
			for k in 2:
				var key: String = ["hair_primary","hair_secondary"][k] if i == DYE else ["primary","secondary"][k]
				var swatch := box(row, Rect2(433 + 38 * k, 7, 31, 31), Color(data[key]), 16)
				swatch.mouse_filter = MOUSE_FILTER_IGNORE
		else:
			var text := label_for(KEYS[i], int(data[KEYS[i]]))
			UI.text(row, Rect2(182, 0, 323, 45), text, 17, FADED, 590, HORIZONTAL_ALIGNMENT_RIGHT)
	if not edit.first_setup:
		controls.shop = button(body, Rect2(0, 404, 568, 62), "Inventory    ·    Upkeep  " + edit.shop.money(edit.session.character.personalUpkeep.totalCents)+" / month", open_store.bind("bag"), Color("ffecbe"), 19)
	else:
		var cost: String="Creation fee   "+edit.shop.money(checkout.fee) if checkout.fee else "Free to create"
		hint.text=cost+"    ·    "+edit.shop.money(edit.session.character.cashCents)+" available"
		UI.text(body,Rect2(1,391,132,59),"Name",19,BLUE,720)
		name_field=LineEdit.new()
		UI.place(body,name_field,Rect2(132,391,434,59))
		name_field.max_length=40
		name_field.placeholder_text="Enter a character name"
		name_field.add_theme_font_override("font",UI.font(690))
		name_field.add_theme_font_size_override("font_size",20)
		name_field.add_theme_color_override("font_color",BLUE)
		name_field.add_theme_color_override("caret_color",TEAL)
		name_field.add_theme_color_override("font_placeholder_color",FADED)
		var name_style:=UI.box(PALE,Color("bfdfed"),21,2)
		name_style.content_margin_left=19
		name_field.add_theme_stylebox_override("normal",name_style)
		name_field.add_theme_stylebox_override("focus",UI.box(Color.TRANSPARENT,TEAL,21,3))
		name_field.text=edit.session.character.name
		name_field.text_changed.connect(func(value: String):edit.session.character.name=value)
		name_field.text_submitted.connect(func(_value: String):forward())

func sync() -> void:
	if is_instance_valid(loadout):return
	if not is_instance_valid(body):return
	var data: Dictionary = edit.look
	for key in edit.lock_buttons:
		var hold: Button = edit.lock_buttons[key]
		var locked: bool = edit.locks.get(key, false)
		hold.text = ("Locked" if locked else "Lock") if step in [DYE, PALETTE] else ("Locked" if locked else "Lock this choice")
		paint(hold, PALE, locked)
	for key in edit.dyes:paint_color(key)
	for key in values:values[key].text = label_for(key, data[key])

	for i in choices:
		var chosen := false
		if step in [DYE, PALETTE]:
			var combination := pair_values(i)
			chosen = combination == ([data.hair_primary, data.hair_secondary] if step == DYE else [data.primary, data.secondary])
		else:chosen = int(data[KEYS[step]]) == i
		paint(choices[i], PALE, chosen)
		checks[i].visible = chosen

func remember() -> void:
	prior = edit.look.duplicate()
	undo.disabled = false

func choose(i: int, key: String) -> void:
	if blocked() or int(edit.look[key]) == i:return
	remember()
	edit.choose(i, key)
	celebrate(label_for(key, i))
	if choices.has(i):
		var b: Button = choices[i]
		var bounce := b.create_tween()
		bounce.tween_property(b, "scale", Vector2.ONE * .95, .065)
		bounce.tween_property(b, "scale", Vector2.ONE, .23).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func shuffle_look() -> void:
	if blocked() or step == SHOP:return
	var last: Dictionary = edit.look.duplicate()
	edit.shuffle()
	if last != edit.look:
		prior = last
		undo.disabled = false
		go_to(step, reviewing)
		celebrate("New look")
	else:celebrate("No changes")

func restore() -> void:
	if blocked() or prior.is_empty():return
	edit.look = prior
	prior = {}
	edit.dress()
	go_to(step, reviewing)
	celebrate("Restored")

func celebrate(text: String) -> void:
	get_tree().call_group("rro_audio","play_effect","select")
	var pool := ["nod","turn"] if target > .8 else ["wave","salute","proud","nod","turn"]
	pool.erase(reaction)
	pending = pool.pick_random()
	if feedback:feedback.kill()
	note.text = text
	message.show()
	message.position.y = 685
	message.modulate.a = 0.0
	feedback = message.create_tween()
	feedback.tween_property(message, "modulate:a", 1.0, .12)
	feedback.parallel().tween_property(message, "position:y", 669.0, .24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	feedback.tween_interval(.74)
	feedback.tween_property(message, "modulate:a", 0.0, .23)
	feedback.tween_callback(message.hide)

func rotate_by(direction: int) -> void:
	edit.angle += direction * PI * .25

func _unhandled_input(event: InputEvent) -> void:
	if leave_dialog.visible:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			back()
			get_viewport().set_input_as_handled()
		elif not edit.saving and Bindings.code(event) in [KEY_Q, KEY_E]:
			rotate_by(1 if Bindings.code(event) == KEY_E else -1)
	if event is InputEventMouseButton:
		var edge := 640 if is_instance_valid(loadout) else 845
		var inside:bool=event.position.x < edge * scale.x + position.x
		if event.button_index==MOUSE_BUTTON_LEFT:rotating=event.pressed and inside and not edit.saving
		elif inside and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var step_size:=1.13 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.13
			magnification=clampf(magnification*pow(step_size,maxf(.1,event.factor)),.52,1.85)
			get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and rotating and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		edit.angle -= event.relative.x * .009 / scale.x

func _process(delta: float) -> void:
	if not edit or edit.bodies.is_empty():return
	var actor = edit.bodies[0]
	elapsed += delta
	if pending != "" and reaction_time >= 1.5:
		reaction = pending
		pending = ""
		reaction_time = 0.0
	reaction_time += delta * (6.0 if pending != "" else 1.0)
	actor.pose(0, 0., 0., sin(elapsed * 1.87) * .84)
	if reaction_time < 1.5:actor.react(reaction, reaction_time)
	edit.root.rotation.y = -edit.angle + sin(elapsed * .78) * .022
	# Orthographic pixels/metre, pitch, subject height and screen baseline.
	# Keep the inventory zoomed out for checking the whole outfit together.
	var shot:=Vector4(336.,-.038,1.66,184.).lerp(Vector4(870.,-.038,1.66,367.),target)
	var center_x:=0.
	if is_instance_valid(loadout) and loadout.section=="gear":
		var item: Dictionary=loadout.active_item
		match loadout.category(item):
			"Shoes":shot=Vector4(1030.,-.38,.18,452.)
			"Shirt":shot=Vector4(650.,-.055,1.255,509.)
			"Pants":shot=Vector4(555.,-.05,.555,449.)
			"Belt":shot=Vector4(1190.,-.08,1.02,449.)
			"Jewelry":
				if item.slot in ["ears","nose"]:shot=Vector4(1490.,-.03,1.607,495.)
				if item.slot=="bracelet":
					var wrist: Vector3=actor.rig.get_bone_global_pose(actor.rig.find_bone("Hand_L")).origin
					center_x=actor.rig.to_global(wrist).x
					shot=Vector4(1740.,-.055,wrist.y+.03,449.)
			"Accessories":
				if item.get("slot") in ["timer","notebook","book","towel"]:
					shot=Vector4(1310.,-.11,.96,449.)
	shot.x*=magnification
	shot.w=lerpf(shot.w,435.,clampf(magnification-1.,0.,1.))
	var blend:=1.-exp(-delta*10.8) if framed else 1.
	framing=framing.lerp(shot,blend)
	focus_x=lerpf(focus_x,center_x,blend)
	framed = true
	var screen := get_viewport().get_visible_rect().size
	var ppm:=framing.x*scale.y
	var center := position.x + (333.0 if is_instance_valid(loadout) else 441.0) * scale.x
	var camera: Camera3D = edit.lens
	camera.size = screen.x / ppm
	camera.rotation = Vector3(framing.y,0,0)
	var baseline:=position.y+framing.w*scale.y
	camera.position = Vector3(focus_x+(screen.x * .5 - center) / ppm, framing.z+(baseline - screen.y * .5) / ppm, 0) + camera.basis.z * 12.0
