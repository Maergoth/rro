extends Control
## Pick a personal car or the used bike between training and the gear shop.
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
var bike: Button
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
	UI.text(self, Rect2(65, 91, 1125, 39), "Your car boosts XP for your first hour each shift. Older cars cost more to maintain.", 21, INK, 660)
	var leave := UI.button(self,Rect2(1024,33,184,50),"     Back to title",func():
		if not busy:game.character_draft.leave_setup()
	,18)
	UI.skin(leave,INK,INK,Color("225c79"),25)
	UI.mark(leave,"left",15,13,23,PAPER)
	var cash := panel(self, Rect2(1230, 42, 301, 69), INK, 35)
	var fee:=int(game.character_draft.fee)
	UI.text(cash, Rect2(0, 0, 301, 46 if fee else 69), money(wallet) + "   available", 22, PAPER, 720, CENTER)
	if fee:UI.text(cash,Rect2(0,34,301,29),"After "+money(fee)+" creation fee",16,Color("a6ebd8"),650,CENTER)
	var stock: Dictionary = {"items": []}
	if ResourceLoader.exists("res://runtime3d/look_render.gd") and FileAccess.file_exists(ART + ".json"):
		stock = JSON.parse_string(FileAccess.get_file_as_string(ART + ".json"))
	for i in choices.size():
		card(i, stock.items)
	var footer := panel(self, Rect2(65, 748, 1470, 115), INK, 38)
	bike = UI.button(footer, Rect2(16, 13, 590, 89), "", ride_bike)
	UI.skin(bike, SEA, Color("71d0cf"), Color("12868a"), 35)
	var bike_item: int = stock.items.find_custom(func(item: Dictionary) -> bool: return item.recipe == "bike")
	var inset := 24
	if bike_item >= 0:
		panel(bike, Rect2(10, 8, 109, 73), ICE, 27)
		preview(bike, stock.items[bike_item], 0, Rect2(15, 9, 99, 71))
		inset = 132
	UI.text(bike, Rect2(inset, 8, 570-inset, 38), "Ride a used bike   ·   Free", 22, PAPER, 780)
	UI.text(bike, Rect2(inset, 44, 570-inset, 32), "−15 Physical Health at clock-in   ·   No XP bonus", 18, PAPER, 600)
	balance = UI.text(footer, Rect2(626, 14, 404, 46), "", 24, PAPER, 730, RIGHT)
	notice = UI.text(footer, Rect2(626, 58, 404, 38), "", 18, Color("c7e6ed"), 560, RIGHT)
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
	UI.text(b, Rect2(18, 67, 199, 34), vintage, 14, INK, 820, CENTER)
	for item in stock:
		var variant: int = item.variants.find_custom(func(v: Dictionary) -> bool: return v.key == car.sku)
		if variant >= 0:
			models.append(preview(b, item, variant, Rect2(17, 89, 200, 133)))
			break
	if models.size() == index:
		UI.mark(b, "car", 76, 105, 82, SEA)
		models.append(null)
	var price:=int(car.priceCents)
	var affordable:=wallet>=price
	UI.text(b, Rect2(17, 218, 200, 44), money(price), 27, SEA if affordable else Color("a84a31"), 830, CENTER)
	UI.text(b, Rect2(238, 62, 217, 45), "+%d%% XP bonus"%car.xpPercent, 26, SEA, 820, RIGHT)
	UI.text(b, Rect2(238, 103, 217, 32), "First hour each shift", 17, INK, 610, RIGHT)
	UI.block(b, Rect2(241, 144, 210, 2), ICE)
	UI.text(b, Rect2(238, 155, 217, 36), "Monthly upkeep", 17, MUTED, 610, RIGHT)
	UI.text(b, Rect2(238, 182, 217, 36), money(int(car.monthlyCents)), 21, INK, 740, RIGHT)
	b.tooltip_text="Upkeep is billed at month-end for the time you owned the car."
	var difference:=wallet-price
	UI.text(b, Rect2(235, 222, 221, 36), money(difference)+" left" if affordable else "Need "+money(-difference)+" more", 17, MUTED if affordable else Color("a84a31"), 680, RIGHT)

func preview(b: Button, item: Dictionary, variant: int, bounds: Rect2) -> Node3D:
	var frame := preload("res://scripts/preview_surface.gd").new()
	UI.place(b, frame, bounds)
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
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 1.34
	camera.far = 20.0
	camera.rotation.x = -.26
	var height := float(item.variants[variant].size[2]) / float(item.metres)
	camera.position = camera.basis.z * 6.0 + Vector3.UP * height * .45
	view.add_child(camera)
	return model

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
	notice.text = car.label

func ride_bike() -> void:
	if busy:return
	busy=true
	game.character_draft.choose_car({"bike":true})

func purchase() -> void:
	if busy or buy.disabled: return
	busy = true
	buy.disabled = true
	game.character_draft.choose_car(choices[selected])
