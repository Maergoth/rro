extends Control

signal play_requested
signal quit_requested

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
	UI.place(layout, menu, Rect2(108, 439, 364, 175))
	play = UI.button(menu, Rect2(0, 0, 364, 82), "Play", begin, 32)
	UI.skin(play, GOLD, Color("ffe1a8"), Color("ffdf98"), 41)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		play.add_theme_color_override(state, INK)
	var focus := UI.box(Color.TRANSPARENT, CREAM, 46, 2)
	focus.set_expand_margin_all(5)
	play.add_theme_stylebox_override("focus", focus)
	UI.mark(play, "play", 33, 28, 26, INK)
	options = utility(Rect2(0, 105, 198, 61), "Options", show_options, "sliders")
	UI.block(menu, Rect2(208, 119, 2, 32), Color("eab86f66"))
	utility(Rect2(221, 105, 143, 61), "Quit", quit_requested.emit, "exit")
	notice = UI.text(menu, Rect2(-96, 186, 556, 70), "", 18, GOLD, 600, CENTER)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.text(layout, Rect2(40, 834, 450, 32), "v" + version, 15, Color("95aeb1"), 560, HORIZONTAL_ALIGNMENT_LEFT, false, 1)
	if preload("res://scripts/video_settings.gd").dlss_mode >= 0:
		UI.text(layout,Rect2(1040,834,520,32),"NVIDIA® DLSS  ·  NVIDIA® RTX",15,Color("95aeb1"),560,HORIZONTAL_ALIGNMENT_RIGHT,false,1)
	add_child(settings)
	settings.dismissed.connect(show_menu)
	back = settings.back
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

func utility(bounds: Rect2, caption: String, handler: Callable, symbol: String) -> Button:
	var btn := UI.button(menu, bounds, caption, handler, 23)
	UI.skin(btn, Color.TRANSPARENT, Color.TRANSPARENT, Color("21505ac9"), 30)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, CREAM)
	for state in ["normal", "hover", "pressed", "disabled"]:
		btn.get_theme_stylebox(state).content_margin_left = 36
	UI.mark(btn, symbol, 28, 19, 23, GOLD)
	return btn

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
