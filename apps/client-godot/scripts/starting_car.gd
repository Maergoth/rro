extends Control
## One-time personal garage purchase, between training and the gear shop.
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
var selected := 0
var wallet := 0
var balance: Label
var notice: Label
var marks: Array[Panel] = []
var models: Array[Node3D] = []
var elapsed := 0.0
var busy := false

func money(cents: int) -> String:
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
	UI.text(self, Rect2(63, 21, 1000, 74), "Choose your first car", 52, PAPER, 760, HORIZONTAL_ALIGNMENT_LEFT, true)
	UI.text(self, Rect2(65, 91, 1150, 39), "Form boosts payouts while parked. Function speeds up deliveries and unlocks more routes.", 21, INK, 660)
	var leave := UI.button(self,Rect2(1024,33,184,50),"     Back to title",func():
		if not busy:game.show_title()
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
	balance = UI.text(footer, Rect2(42, 14, 862, 46), "", 26, PAPER, 730)
	notice = UI.text(footer, Rect2(42, 58, 862, 38), "", 19, Color("c7e6ed"), 560)
	buy = UI.button(footer, Rect2(961, 21, 480, 73), "", purchase, 23)
	UI.skin(buy, LIME, LIME, Color("d2fa94"), 37)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		buy.add_theme_color_override(key, INK)
	select(0)

func card(index: int, stock: Array) -> void:
	var car: Dictionary = choices[index]
	var b := UI.button(self, Rect2(65 + 500 * index, 155, 470, 565), "", select.bind(index))
	buttons.append(b)
	b.name = str(car.sku)
	var accent: Color = [Color("d6f4ea"), Color("dbeeff"), Color("ffebce")][index]
	panel(b, Rect2(12, 12, 446, 249), accent, 28)
	var mark := panel(b, Rect2(395, 28, 44, 44), SEA, 22)
	UI.mark(mark, "check", 9, 9, 26, PAPER)
	marks.append(mark)
	var tag: String = ["LOWEST COST", "BEST FUNCTION", "BEST FORM"][index]
	UI.text(b, Rect2(34, 19, 311, 39), tag, 15, INK, 830, HORIZONTAL_ALIGNMENT_LEFT, false, 2)
	for item in stock:
		var variant: int = item.variants.find_custom(func(v: Dictionary) -> bool: return v.key == car.sku)
		if variant >= 0:
			preview(b, item, variant)
			break
	UI.text(b, Rect2(33, 266, 410, 50), car.label, 29, INK, 780)
	if models.size() == index:
		UI.mark(b, "car", 155, 56, 160, SEA)
		models.append(null)
	UI.text(b, Rect2(33, 311, 165, 49), money(int(car.priceCents)), 32, SEA, 790)
	UI.text(b, Rect2(195, 314, 241, 44), "List price " + money(int(car.listCents)), 18, MUTED, 610, RIGHT)
	rating(b, 370, "Form", int(car.form), Color("d68c2c"))
	rating(b, 408, "Function", int(car["function"]), SEA)
	UI.block(b, Rect2(33, 455, 403, 2), ICE)
	cost(b, 467, "Monthly upkeep", int(car.monthlyCents))
	cost(b, 505, "Per delivery", int(car.deliveryCents))

func rating(b: Button, y: float, label: String, value: int, tint: Color) -> void:
	UI.text(b, Rect2(33, y, 116, 34), label, 20, INK, 700)
	for i in 10:
		panel(b, Rect2(159 + i * 24, y + 11, 20, 13), tint if i < value else ICE, 6)
	UI.text(b, Rect2(398, y, 38, 34), str(value), 21, INK, 760, RIGHT)

func cost(b: Button, y: float, label: String, cents: int) -> void:
	UI.text(b, Rect2(33, y, 246, 36), label, 19, MUTED, 610)
	UI.text(b, Rect2(285, y, 151, 36), money(cents), 21, INK, 740, RIGHT)

func preview(b: Button, item: Dictionary, variant: int) -> void:
	var frame := preload("res://scripts/preview_surface.gd").new()
	UI.place(b, frame, Rect2(35, 34, 400, 242))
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
		b.position.y = 143 if active else 155
	var car: Dictionary = choices[index]
	var left := wallet - int(car.priceCents)
	buy.disabled = left < 0
	buy.text = "Buy for " + money(int(car.priceCents)) + "   &   continue"
	balance.text = money(left) + " left for gear" if left >= 0 else "Short by " + money(-left)
	notice.text = "This one-time offer adds the car to your personal garage." if left >= 0 else "Select a less expensive car."

func purchase() -> void:
	if busy or buy.disabled: return
	busy = true
	buy.disabled = true
	buy.text = "Buying car…"
	game.api.post_json("/v1/character/starting-car", {"sku": choices[selected].sku}, receipt)

func receipt(ok: bool, data: Dictionary, _code: int) -> void:
	if ok:
		game.load_bootstrap()
	else:
		busy = false
		select(selected)
		notice.text = str(data.get("error", {}).get("message", "Couldn’t buy this car. Please try again."))
