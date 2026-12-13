extends Control
## Pick a personal car or walk to work, between training and the gear shop.
const UI = preload("res://scripts/atlas_ui.gd")
const CareerSky = preload("res://scripts/career_sky.gd")
const ART := "res://runtime3d/data/supply"
const INK := Color("103e5d")
const SEA := Color("007c84")
const MUTED := Color("496c80")
const PAPER := Color("fbfeff")
const ICE := Color("e6f3f7")
const LIME := Color("beef69")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

var game
var choices: Array
var buttons: Array[Button] = []
var buy: Button
var walk: Button
var selected := 0
var wallet := 0
var balance: Label
var notice: Label
var marks: Array[Panel] = []
var models: Array[Node3D] = []
var elapsed := 0.0
var busy := false

static func money(cents: int) -> String:
	var whole := str(floori(cents / 100.0))
	for pos in range(whole.length() - 3, 0, -3):
		whole = whole.insert(pos, ",")
	return "$" + whole + (".%02d" % (cents % 100) if cents % 100 else "")

func panel(parent: Control, rect: Rect2, fill: Color, radius: int) -> Panel:
	var p := Panel.new()
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UI.box(fill, Color.TRANSPARENT, radius))
	UI.place(parent, p, rect)
	return p

func setup(host) -> void:
	game = host
	var profile: Dictionary = game.bootstrap.character
	choices = profile.startingCar.choices
	wallet = int(profile.cashCents)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sky := CareerSky.new()
	add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.text(self, Rect2(63, 21, 940, 74), "Choose your commute", 51, INK, 760, HORIZONTAL_ALIGNMENT_LEFT, true)
	UI.text(self, Rect2(65, 91, 1460, 39), "Older cars cost more to maintain. Form and Function each add 1% XP per point for your first hour on shift.", 21, INK, 660)
	var leave := UI.button(self,Rect2(1024,33,184,50),"     Back to title",func():
		if not busy:game.character_draft.leave_setup()
	,18)
	UI.skin(leave,INK,INK,Color("225c79"),25)
	UI.mark(leave,"left",15,13,23,PAPER)
	var cash := panel(self, Rect2(1230, 42, 301, 69), INK, 35)
	UI.text(cash, Rect2(0, 0, 301, 69), money(wallet) + "   available", 22, PAPER, 720, CENTER)
	var stock: Dictionary = {"items": []}
	if ResourceLoader.exists("res://runtime3d/look_render.gd") and FileAccess.file_exists(ART + ".json"):
		stock = JSON.parse_string(FileAccess.get_file_as_string(ART + ".json"))
	for i in choices.size():
		card(i, stock.items)
	var footer := panel(self, Rect2(65, 748, 1470, 115), INK, 38)
	balance = UI.text(footer, Rect2(34, 14, 710, 46), "", 24, PAPER, 730)
	notice = UI.text(footer, Rect2(34, 58, 710, 38), "", 18, Color("c7e6ed"), 560)
	walk = UI.button(footer, Rect2(762, 21, 279, 73), "Walk   ·   $0", on_foot, 21)
	UI.skin(walk, SEA, Color("71d0cf"), Color("12868a"), 37)
	walk.tooltip_text="Keep all your money. No upkeep, personal deliveries or vehicle XP bonus. You can buy a car later."
	buy = UI.button(footer, Rect2(1057, 21, 385, 73), "", purchase, 22)
	UI.skin(buy, LIME, LIME, Color("d2fa94"), 37)
	buy.add_theme_stylebox_override("disabled", UI.box(Color("d4e2e5"), ICE, 37))
	buy.add_theme_color_override("font_disabled_color", MUTED)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		buy.add_theme_color_override(key, INK)
	select(0)

func card(index: int, stock: Array) -> void:
	var car: Dictionary = choices[index]
	var loc:=index
	var y:=150+floori(loc/3.)*292
	var b := UI.button(self, Rect2(65 + 497 * (loc%3), y, 477, 273), "", select.bind(index))
	b.set_meta("rest",y)
	buttons.append(b)
	b.name = str(car.sku)
	var accent: Color = [Color("d6f4ea"), Color("dbeeff"), Color("ffebce")][loc%3]
	panel(b, Rect2(14, 62, 206, 156), accent, 22)
	var mark := panel(b, Rect2(417, 17, 36, 36), SEA, 18)
	UI.mark(mark, "check", 7, 7, 22, PAPER)
	marks.append(mark)
	UI.text(b, Rect2(26, 11, 385, 48), car.label, 25, INK, 790)
	var vintage: String="NEW" if car.age==0 else "%d YR OLD"%car.age
	var boost:=int(car.form)+int(car["function"])
	UI.text(b, Rect2(18, 67, 199, 34), vintage+"    ·    +%d%% XP"%boost, 14, INK, 820, CENTER)
	for item in stock:
		var variant: int = item.variants.find_custom(func(v: Dictionary) -> bool: return v.key == car.sku)
		if variant >= 0:
			preview(b, item, variant)
			break
	if models.size() == index:
		UI.mark(b, "car", 76, 105, 82, SEA)
		models.append(null)
	var price:=int(car.priceCents)
	var affordable:=wallet>=price
	UI.text(b, Rect2(17, 218, 200, 44), money(price), 27, SEA if affordable else Color("a84a31"), 830, CENTER)
	rating(b, 62, "Form", int(car.form), Color("d68c2c"))
	rating(b, 100, "Function", int(car["function"]), SEA)
	UI.block(b, Rect2(241, 144, 210, 2), ICE)
	cost(b, 150, "Upkeep / mo", int(car.monthlyCents))
	cost(b, 184, "First year", price+12*int(car.monthlyCents))
	b.tooltip_text="First year includes the purchase price and twelve months of upkeep."
	var difference:=wallet-price
	UI.text(b, Rect2(235, 222, 221, 36), money(difference)+" left" if affordable else "Need "+money(-difference)+" more", 17, MUTED if affordable else Color("a84a31"), 680, RIGHT)

func rating(b: Button, y: float, label: String, value: int, tint: Color) -> void:
	UI.text(b, Rect2(238, y, 82, 34), label, 17, INK, 700)
	for i in 10:
		panel(b, Rect2(320 + i * 11, y + 11, 9, 12), tint if i < value else ICE, 4)
	UI.text(b, Rect2(429, y, 26, 34), str(value), 19, INK, 760, RIGHT)

func cost(b: Button, y: float, label: String, cents: int) -> void:
	UI.text(b, Rect2(238, y, 112, 36), label, 17, MUTED, 610)
	UI.text(b, Rect2(348, y, 107, 36), money(cents), 18, INK, 740, RIGHT)

func preview(b: Button, item: Dictionary, variant: int) -> void:
	var frame := preload("res://scripts/preview_surface.gd").new()
	UI.place(b, frame, Rect2(17, 89, 200, 133))
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	frame.mount(view)
	var renderer = load("res://runtime3d/look_render.gd").new()
	view.add_child(renderer)
	renderer.shaders()
	renderer.strokes.set_shader_parameter("enabled", true)
	renderer.strokes.set_shader_parameter("choice", 0)
	var model: Node3D = renderer.load_art(ART + "-" + item.code + ".bin", 0)
	renderer.add_child(model)
	for child in model.get_children():
		if child.name != "V" + str(variant):
			child.free()
	model.scale = Vector3.ONE / float(item.metres)
	model.rotation.y = -.68
	models.append(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 1.34
	camera.far = 20.0
	camera.rotation.x = -.26
	var height := float(item.variants[variant].size[2]) / float(item.metres)
	camera.position = camera.basis.z * 6.0 + Vector3.UP * height * .45
	view.add_child(camera)

func _process(delta: float) -> void:
	elapsed += delta
	for i in models.size():
		if models[i] == null: continue
		var angle := -.68 + sin(elapsed * .85) * .34 if selected == i else -.68
		models[i].rotation.y = lerp_angle(models[i].rotation.y, angle, minf(delta * 6.0, 1.0))

func select(index: int) -> void:
	if busy: return
	selected = index
	for i in buttons.size():
		var b := buttons[i]
		var active := i == selected
		marks[i].visible = active
		var rim := SEA if active else PAPER
		b.add_theme_stylebox_override("normal", UI.box(PAPER, rim, 38, 5))
		b.add_theme_stylebox_override("hover", UI.box(PAPER, SEA if active else Color("6bd2ca"), 38, 5))
		b.add_theme_stylebox_override("pressed", UI.box(ICE, SEA, 38, 5))
		b.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, INK, 38, 2))
		b.position.y = int(b.get_meta("rest")) - (6 if active else 0)
	var car: Dictionary = choices[index]
	var left := wallet - int(car.priceCents)
	buy.disabled = left < 0
	buy.text = "Over budget" if buy.disabled else "Choose " + money(int(car.priceCents)) + "   ·   Next"
	buy.mouse_default_cursor_shape = Control.CURSOR_ARROW if buy.disabled else Control.CURSOR_POINTING_HAND
	balance.text = money(left) + " left for gear" if left >= 0 else "Short by " + money(-left)
	notice.text = "First year includes the price of the car and 12 months of upkeep."

func on_foot() -> void:
	if busy:return
	busy=true
	game.character_draft.choose_car({"walk":true})

func purchase() -> void:
	if busy or buy.disabled: return
	busy = true
	buy.disabled = true
	game.character_draft.choose_car(choices[selected])
