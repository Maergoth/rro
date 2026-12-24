extends RefCounted

const BODY = preload("res://assets/atlas/DMSans.ttf")
const DISPLAY = preload("res://assets/atlas/Fraunces.ttf")
const PAPER = Color("fff4dc")
const GOLD = Color("ffc369")
const INK = Color("0a1725")
const MINT = Color("83e5be")
const DIM = Color("a6b9ca")
const RULE = Color("324354")
const TILE = Color("1a2b3d")
const CLEAR = Color.TRANSPARENT

static func money(cents: int) -> String:
	var whole := str(floori(absi(cents) / 100.0))
	for pos in range(whole.length() - 3, 0, -3):
		whole = whole.insert(pos, ",")
	return ("−" if cents<0 else "") + "$" + whole + (".%02d" % (absi(cents) % 100) if cents % 100 else "")

static func font(weight := 560, display := false, spacing := 0) -> FontVariation:
	var face := FontVariation.new()
	face.base_font = DISPLAY if display else BODY
	var server := TextServerManager.get_primary_interface()
	face.variation_opentype = {server.name_to_tag("wght"):weight, server.name_to_tag("opsz"):52 if display else 16}
	face.spacing_glyph = spacing
	return face

static func box(color: Color, edge := CLEAR, radius := 8, line := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if edge.a > 0.0:
		style.border_color = edge
		style.set_border_width_all(line)
	return style

static func place(parent: Control, child: Control, bounds: Rect2) -> void:
	parent.add_child(child)
	child.position = bounds.position
	child.size = bounds.size

static func block(parent: Control, bounds: Rect2, color: Color) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = color
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(parent, bar, bounds)
	return bar

static func text(parent: Control, bounds: Rect2, caption: String, pt: int, tint := PAPER, weight := 560, alignment := HORIZONTAL_ALIGNMENT_LEFT, display := false, spacing := 0) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = caption
	label.add_theme_font_override("font", font(weight, display, spacing))
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_color_override("font_color", tint)
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place(parent, label, bounds)
	return label

static func skin(btn: Button, fill: Color, edge: Color, over: Color, radius := 9) -> void:
	btn.add_theme_stylebox_override("normal",box(fill,edge,radius))
	btn.add_theme_stylebox_override("disabled",box(fill.darkened(.15),edge,radius))
	btn.add_theme_stylebox_override("hover",box(over,edge.lightened(.2),radius))
	btn.add_theme_stylebox_override("pressed",box(over.darkened(.1),edge,radius))
	btn.add_theme_stylebox_override("focus",box(CLEAR,PAPER,radius,2))

static func button(parent: Control, bounds: Rect2, caption: String, handler: Callable, pt := 17) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font",font(700))
	btn.add_theme_font_size_override("font_size",pt)
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		btn.add_theme_color_override(mode,PAPER)
	btn.add_theme_color_override("font_disabled_color",DIM)
	btn.pressed.connect(handler)
	skin(btn,TILE,RULE,Color("263e53"))
	place(parent,btn,bounds)
	return btn

static func back_button(parent: Control, bounds: Rect2, action: Callable, caption := "Back") -> Button:
	var btn := button(parent,bounds,caption,action,18)
	btn.name = "Back"
	btn.custom_minimum_size = bounds.size
	var ink := Color("114565")
	var radius := roundi(bounds.size.y * .5)
	skin(btn,Color("fbfeff"),Color("cde5ef"),Color("daf2fa"),radius)
	btn.add_theme_stylebox_override("focus",box(CLEAR,Color("007f92"),radius,3))
	for state in ["normal","hover","pressed","disabled"]:
		btn.get_theme_stylebox(state).content_margin_left = 26
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		btn.add_theme_color_override(key,ink)
	btn.add_theme_color_override("font_disabled_color",Color("466d81"))
	mark(btn,"left",14,(bounds.size.y-24)*.5,24,ink)
	return btn

static func primary(btn: Button) -> void:
	skin(btn,GOLD,Color("ffcf89"),Color("ffda92"))
	for mode in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		btn.add_theme_color_override(mode,INK)
	btn.add_theme_color_override("font_disabled_color",Color("473621"))

# Draw small line icons in a 24-unit grid to keep strokes sharp at UI scale.
# These stops use the same silhouettes on the phone and dashboard.
static func service_pin(canvas:Control,at:Vector2,kind:String,r:float) -> void:
	var ink:=Color("0b293c")
	canvas.draw_circle(at,r,ink,true,-1.,true)
	canvas.draw_circle(at,r-1.7,Color("0f9284") if kind=="clinic" else Color("ffc666"),true,-1.,true)
	if kind=="clinic":
		canvas.draw_line(at-Vector2(.5*r,0.),at+Vector2(.5*r,0.),Color.WHITE,r*.31,true)
		canvas.draw_line(at-Vector2(0.,.5*r),at+Vector2(0.,.5*r),Color.WHITE,r*.31,true)
	else:
		canvas.draw_colored_polygon([at+Vector2(.22,-.67)*r,at+Vector2(-.46,.085)*r,at+Vector2(-.02,.085)*r,
			at+Vector2(-.2,.67)*r,at+Vector2(.46,-.085)*r,at+Vector2(.02,-.085)*r],ink)

class Mark:
	extends Control
	var symbol: String
	var tint: Color
	func line(coords: Array, w := 1.8) -> void:
		var points := PackedVector2Array()
		for i in range(0,coords.size(),2):points.push_back(Vector2(coords[i],coords[i+1]))
		draw_polyline(points,tint,w,true)
	func circle(x: float, y: float, r: float, fill := false) -> void:
		draw_circle(Vector2(x,y),r,tint,fill,-1.0 if fill else 1.8,true)
	func arc(x: float, y: float, r: float, a: float, b: float) -> void:
		draw_arc(Vector2(x,y),r,a*PI,b*PI,32,tint,1.8,true)
	func cloche() -> void:
		line([1,18,23,18])
		arc(12,16,8.5,1,2)
		line([10,4.5,14,4.5])
		line([12,5,12,7.5])
		arc(12,16,5.5,1.07,1.34)
	func person(x: float, y: float) -> void:
		circle(x,y,3.5)
		arc(x,y+12,6.5,1,2)
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO,0,size/24.0)
		match symbol:
			"home":
				line([1,11,12,2,23,11])
				line([4,9,4,21,10,21,10,14,14,14,14,21,20,21,20,9])
			"clinic":
				line([12,6,9,3,5,3,2,6,2,10,5,15,12,21,19,15,22,10,22,6,19,3,15,3,12,6])
				line([8,11.5,16,11.5])
				line([12,7.5,12,15.5])
			"fuel":
				line([2,21,17,21])
				line([4,21,4,3,14,3,14,21])
				line([4,10,14,10])
				line([14,12,17,12,17,17,19,19,21,17,21,8,17,4])
				line([18,5,18,9,21,9])
			"car":
				line([3,17,2,16,2,11,5,9,8,4,17,4,20,10,22,12,22,17,20,17])
				line([5,10,19,10,13,10,13,4])
				circle(6,17,2.6)
				circle(17,17,2.6)
				line([9,17,14,17])
			"cart":
				line([1,3,4,3,7,16,20,16])
				line([5,6,22,6,20,13,6,13])
				circle(9,20,1.7)
				circle(18,20,1.7)
			"bag":
				line([4,7,20,7,22,21,2,21,4,7])
				arc(12,7,4,1,2)
				line([8,9,8,11,8,9])
				line([16,9,16,11,16,9])
			"earth":
				circle(12,12,10)
				line([2,12,22,12])
				line([12,2,8,6,7,12,8,18,12,22,16,18,17,12,16,6,12,2])
			"bartender":
				line([2,5,22,5,12,15,2,5])
				line([12,15,12,21,7,21,17,21])
				line([6,9,18,9])
				circle(17,4,2.5)
			"music":
				line([8,17,8,6,20,3,20,14])
				line([8,9,20,6])
				circle(5.5,18,3.4)
				circle(17.5,15,3.4)
			"server","logo":
				cloche()
				line([4,21,20,21])
				if symbol=="logo":
					line([20,1,20,7,20,4,17,4,23,4],1.4)
					line([3,5,3,9,3,7,1,7,5,7],1.3)
			"cook":
				arc(9,16,6.5,0,1)
				line([1.6,15,16,15,22.5,9],2)
				line([5,12,6,9,4,6,5,3])
				line([10,11,11,8,9,5,10,2])
				line([15,12,16,9,14,6,15,3])
			"chef":
				arc(12,7,5,1,2)
				arc(6.5,10.5,4.5,.55,1.57)
				arc(17.5,10.5,4.5,1.43,2.45)
				line([6,15,6,21,18,21,18,15])
				line([6,17,18,17])
				line([10,17,10,13])
				line([14,17,14,13])
			"host-busser":
				arc(12,14,7.5,1,2)
				line([1,20,23,20,21,17,3,17,1,20])
				line([10,4,14,4])
				line([12,4,12,6])
				line([3,14.5,21,14.5])
			"dishwasher":
				circle(10,13.5,8.5)
				arc(10,13.5,5,.13,1.42)
				circle(18,6,3)
				circle(21,12,1.4)
			"manager":
				line([8,5,4.5,5,4.5,22,19.5,22,19.5,5,16,5])
				line([8,3,16,3,16,7,8,7,8,3])
				line([8,13,11,16,16,11])
			"owner":
				line([4,12,4,21,20,21,20,12])
				line([2,10,4,4,20,4,22,10,2,10])
				for x in [4.5,9.5,14.5,19.5]:arc(x,10,2.5,0,1)
				line([10,21,10,16,14,16,14,21])
			"guest":
				line([4,2,4,7,2,10,2,21])
				line([4,7,6,10,6,21])
				line([10,3,12,12,21,12,23,3,10,3])
				line([11,7,22,7])
				line([16.5,12,16.5,21,12,21,21,21])
			"crew":
				person(9,8)
				arc(16,8,3.4,-.45,.45)
				arc(16,20,6.5,-.5,0)
			"player":person(12,8)
			"clock":
				circle(12,12,9.5)
				line([12,6,12,12,16.5,14.5])
			"hanger":
				arc(12,6,3.2,1,2.5)
				line([12,9,12,11,2,17,2,19,22,19,22,17,12,11])
			"play":
				draw_colored_polygon(PackedVector2Array([Vector2(5,2),Vector2(22,12),Vector2(5,22)]),tint)
			"sliders":
				for pair in [[8,5],[16,12],[10,19]]:
					var x: int=pair[0]
					var y: int=pair[1]
					line([2,y,x-2.5,y])
					line([x+2.5,y,22,y])
					circle(x,y,2.5)
			"chat":
				line([8,19,3,22,4,16,2,13,2,8,5,4,9,3,15,3,19,4,22,8,22,13,19,17,15,19,8,19])
				for x in [8,12,16]:circle(x,11,1.1,true)
			"exit":
				line([13,4,4,4,4,20,13,20])
				line([10,12,22,12,17,7,22,12,17,17])
			"check":line([4,12,10,18,21,6],2.5)
			"left":line([16,5,9,12,16,19],2.2)
			"right":line([8,5,15,12,8,19],2.2)
			"arrow":
				line([3,12,21,12,14,5,21,12,14,19],2.1)
			"info":
				circle(12,12,10)
				line([12,11,12,17],2.4)
				circle(12,7,1.3,true)
			"mouse":
				arc(12,9,6.5,1,2)
				arc(12,15,6.5,0,1)
				line([5.5,9,5.5,15])
				line([18.5,9,18.5,15])
				line([12,6,12,11])
			"plus","minus":
				line([5,12,19,12])
				if symbol=="plus":line([12,5,12,19])
			"locate":
				circle(12,12,7.5)
				circle(12,12,2.4,true)
				line([12,1,12,5])
				line([12,19,12,23])
				line([1,12,5,12])
				line([19,12,23,12])
			"close":
				line([5,5,19,19])
				line([5,19,19,5])

static func mark(parent: Control, kind: String, x: float, y: float, side: float, tint := GOLD) -> Mark:
	var glyph := Mark.new()
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.symbol = kind
	glyph.tint = tint
	place(parent,glyph,Rect2(x,y,side,side))
	return glyph

class Flag:
	extends Control
	var code: String
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO,0,size/Vector2(30,20))
		var white := Color("fff7ec")
		var red := Color("ea3946")
		var blue := Color("244a92")
		draw_rect(Rect2(0,0,30,20),white)
		match code:
			"jp":draw_circle(Vector2(15,10),6,Color("cf2342"),true,-1,true)
			"fr","mx":
				draw_rect(Rect2(0,0,10,20),blue if code=="fr" else Color("008764"))
				draw_rect(Rect2(20,0,10,20),red)
				if code=="mx":draw_circle(Vector2(15,10),2.6,Color("997337"))
			"ca":
				draw_rect(Rect2(0,0,7,20),red)
				draw_rect(Rect2(23,0,7,20),red)
				draw_colored_polygon(PackedVector2Array([Vector2(15,2),Vector2(18,8),Vector2(21,7),Vector2(20,12),Vector2(16,14),Vector2(15,18),Vector2(14,14),Vector2(10,12),Vector2(9,7),Vector2(12,8)]),red)
			"us":
				for row in 7:draw_rect(Rect2(0,40.0*row/13,30,20.0/13),red)
				draw_rect(Rect2(0,0,13,10.8),Color("274478"))
				for i in 4:
					for j in 3:draw_rect(Rect2(1+3*i,1+3*j,1.1,1.1),white)
			"gb":
				draw_rect(Rect2(0,0,30,20),Color("203c76"))
				for c in [white,red]:
					for j in [0,20]:draw_line(Vector2(0,j),Vector2(30,20-j),c,5.0 if c==white else 2.0,true)
				for c in [white,red]:
					draw_line(Vector2(15,0),Vector2(15,20),c,7.0 if c==white else 4.0)
					draw_line(Vector2(0,10),Vector2(30,10),c,7.0 if c==white else 4.0)

static func flag(parent: Control, code: String, x: float, y: float, w := 30.0) -> Flag:
	var glyph := Flag.new()
	glyph.code = code
	glyph.clip_contents = true
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place(parent,glyph,Rect2(x,y,w,w*2/3))
	return glyph
