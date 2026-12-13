extends Control

signal play_requested

const UI = preload("res://scripts/atlas_ui.gd")
const ART = preload("res://assets/ui/title.png")
const GOLD := Color("ffcb76")
const CREAM := Color("fff5d9")
const INK := Color("092c32")
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const DESIGN := Vector2(1600, 900)

var layout := Control.new()
var menu := Control.new()
var settings := preload("res://scripts/graphics_panel.gd").new()
var play: Button
var options: Button
var discord: Button
var back: Button
var notice: Label

func setup(version: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var artwork := TextureRect.new()
	artwork.texture = ART
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.place(self, layout, Rect2(Vector2.ZERO, DESIGN))
	resized.connect(fit)
	fit()
	build_logo()
	UI.place(layout, menu, Rect2(108, 414, 364, 348))
	play = action(menu, 0, "Play", begin, "play", true)
	options = action(menu, 92, "Options", show_options, "sliders")
	discord = action(menu, 171, "Discord", Callable(), "chat")
	discord.disabled = true
	discord.focus_mode = FOCUS_NONE
	discord.mouse_default_cursor_shape = CURSOR_ARROW
	discord.add_theme_color_override("font_disabled_color", Color("9bb3b6"))
	UI.text(discord, Rect2(232, 0, 104, 64), "Coming soon", 15, Color("9bb3b6"), 580, HORIZONTAL_ALIGNMENT_RIGHT)
	action(menu, 250, "Quit", get_tree().quit, "exit")
	notice = UI.text(layout, Rect2(10, 790, 560, 42), "", 18, GOLD, 600, CENTER)
	UI.text(layout, Rect2(65, 834, 450, 32), "v" + version, 15, Color("95aeb1"), 560, CENTER, false, 1)
	add_child(settings)
	settings.dismissed.connect(show_menu)
	back = settings.done
	play.grab_focus()

func fit() -> void:
	var ratio := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	layout.scale = Vector2.ONE * ratio
	layout.position = (size - DESIGN * ratio) * .5

class Crest:
	extends Control
	func _draw() -> void:
		var ink := Color("ffcb76")
		draw_arc(Vector2(40, 42), 24, PI, TAU, 54, ink, 3.5, true)
		draw_arc(Vector2(40, 42), 17, PI * 1.08, PI * 1.36, 25, ink, 2.5, true)
		draw_line(Vector2(40, 10), Vector2(40, 17), ink, 3.5, true)
		draw_line(Vector2(34, 10), Vector2(46, 10), ink, 4, true)
		draw_line(Vector2(9, 43), Vector2(71, 43), ink, 4, true)
		draw_line(Vector2(16, 50), Vector2(64, 50), ink, 2.5, true)
		for star in [Vector3(65, 12, 9), Vector3(12, 22, 6)]:
			var path := PackedVector2Array()
			for i in 8:
				var ray: Vector2 = Vector2.RIGHT.rotated(i * PI / 4) * star.z
				path.append(Vector2(star.x, star.y) + ray * (.32 if i % 2 else 1.0))
			draw_colored_polygon(path, ink)

func build_logo() -> void:
	UI.place(layout, Crest.new(), Rect2(250, 52, 80, 58))
	var rush := UI.text(layout, Rect2(46, 91, 376, 152), "Rush", 131, CREAM, 870, CENTER, true, -5)
	var amp := UI.text(layout, Rect2(407, 118, 106, 126), "&", 92, GOLD, 760, CENTER, true)
	var revenue := UI.text(layout, Rect2(8, 200, 558, 137), "Revenue", 111, CREAM, 860, CENTER, true, -5)
	for label in [rush, amp, revenue]:
		label.add_theme_color_override("font_shadow_color", Color("02232be6"))
		label.add_theme_constant_override("shadow_offset_x", 2)
		label.add_theme_constant_override("shadow_offset_y", 5)
	UI.text(layout, Rect2(173, 324, 242, 44), "ONLINE", 22, GOLD, 800, CENTER, false, 9)
	for x in [106, 378]:
		UI.block(layout, Rect2(x, 345, 96, 2), Color("eab86fa6"))
		var gem := UI.block(layout, Rect2(x + 44, 342, 8, 8), GOLD)
		gem.pivot_offset = Vector2(4, 4)
		gem.rotation = PI / 4

func action(parent: Control, y: int, caption: String, handler: Callable, symbol: String, primary := false) -> Button:
	var radius := 38 if primary else 32
	var h := radius * 2
	var btn := UI.button(parent, Rect2(0, y, parent.size.x, h), caption, handler if handler.is_valid() else noop, 31 if primary else 24)
	var edge := Color("ffe1a8") if primary else Color("5d8990")
	var fill := GOLD if primary else Color("10343be8")
	var tint := INK if primary else CREAM
	UI.skin(btn, fill, edge, Color("ffdf98") if primary else Color("21505a"), radius)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		btn.add_theme_color_override(state, tint)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := btn.get_theme_stylebox(state)
		style.content_margin_left = 88
		style.content_margin_right = 18
	var focus := UI.box(Color.TRANSPARENT, CREAM, radius + 5, 2)
	focus.set_expand_margin_all(5)
	btn.add_theme_stylebox_override("focus", focus)
	if symbol != "":
		UI.mark(btn, symbol, 32, radius - 13, 26, INK if primary else (GOLD if handler.is_valid() else Color("9bb3b6")))
	if primary:
		UI.mark(btn, "right", parent.size.x - 57, radius - 12, 24, INK)
	return btn

func noop() -> void:
	pass

func begin() -> void:
	if play.disabled:return
	play.disabled = true
	options.disabled = true
	play.text = "Connecting…"
	notice.text = ""
	play_requested.emit()

func retry(message: String) -> void:
	play.disabled = false
	options.disabled = false
	play.text = "Play"
	notice.text = message
	play.grab_focus()

func show_options() -> void:
	notice.text = ""
	menu.hide()
	settings.open()

func show_menu() -> void:
	notice.text = ""
	menu.show()
	options.grab_focus()
