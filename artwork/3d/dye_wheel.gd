extends Control
## One hue / saturation disk with a brightness rail. No other picker modes.
signal changed(color: Color)
const CENTER:=Vector2(138,142)
const RADIUS:=115.
const BAR:=Rect2(281,27,25,230)
var h:=0.
var s:=0.
var v:=0.
var drag:=0
static var disk: ImageTexture
var hex:=LineEdit.new()
var valid:=true
signal validity_changed(ok:bool)

func setup(current: Color) -> void:
	h=current.h
	s=current.s
	v=current.v
	size=Vector2(330,280)
	if not hex.get_parent():
		hex.name="HexColor"
		hex.placeholder_text="#RRGGBB"
		hex.tooltip_text="Enter six hexadecimal digits with an optional #."
		hex.alignment=HORIZONTAL_ALIGNMENT_CENTER
		hex.position=Vector2(46,273)
		hex.size=Vector2(238,44)
		hex.add_theme_font_size_override("font_size",21)
		hex.add_theme_color_override("font_color",Color("153c57"))
		hex.add_theme_color_override("caret_color",Color("007c84"))
		hex.text_changed.connect(_parse_hex)
		hex.text_submitted.connect(func(_v):
			if valid:hex.release_focus()
			else:hex.select_all())
		add_child(hex)
	_sync_hex(current)
	mouse_default_cursor_shape=Control.CURSOR_CROSS
	if not disk:
		var image:=Image.create(462,462,false,Image.FORMAT_RGBA8)
		for y in 462:
			for x in 462:
				var point:=(Vector2(x,y)-Vector2(230.5,230.5))/230.
				if point.length()<=1.:image.set_pixel(x,y,Color.from_hsv(fposmod(point.angle()/TAU,1.),point.length(),1.))
		disk=ImageTexture.create_from_image(image)
	queue_redraw()

func _sync_hex(color:Color) -> void:
	hex.text="#"+color.to_html(false).to_upper()
	_validate(true)

func _validate(ok:bool) -> void:
	valid=ok
	var box:=StyleBoxFlat.new()
	box.bg_color=Color("e6f5f5" if ok else "ffe5dc")
	box.border_color=Color("007c84" if ok else "b53025")
	box.set_border_width_all(2)
	box.set_corner_radius_all(11)
	hex.add_theme_stylebox_override("normal",box)
	hex.add_theme_stylebox_override("focus",box)
	validity_changed.emit(ok)

func _parse_hex(raw:String) -> void:
	var value:=raw.strip_edges().trim_prefix("#")
	_validate(value.length()==6 and value.is_valid_hex_number(false) and not value.begins_with("-") and not value.begins_with("+"))
	if not valid:return
	var color:=Color(value)
	h=color.h
	s=color.s
	v=color.v
	changed.emit(color)
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		drag=0
		if event.pressed:
			if BAR.grow(9.).has_point(event.position):drag=2
			elif event.position.distance_to(CENTER)<=RADIUS+3:drag=1
	elif not event is InputEventMouseMotion:return
	if drag==0:return
	if drag==1:
		var pos: Vector2=(event.position-CENTER)/RADIUS
		h=fposmod(pos.angle()/TAU,1.)
		s=minf(pos.length(),1.)
	else:v=1.-clampf((event.position.y-BAR.position.y)/BAR.size.y,0.,1.)
	var color:=Color.from_hsv(h,s,v)
	_sync_hex(color)
	changed.emit(color)
	queue_redraw()
	accept_event()

func _draw() -> void:
	if not disk:return
	draw_texture_rect(disk,Rect2(CENTER-Vector2.ONE*RADIUS,Vector2.ONE*2.*RADIUS),false)
	for i in 230:
		draw_rect(Rect2(BAR.position+Vector2(0,i),Vector2(25,1)),Color.from_hsv(h,s,1.-i/229.))
	var dot:=CENTER+Vector2.from_angle(h*TAU)*s*RADIUS
	draw_circle(dot,10,Color("113850"),false,3.,true)
	draw_circle(dot,7,Color.WHITE,false,3.,true)
	var marker:=Rect2(276,24+(1.-v)*230,35,6)
	draw_rect(marker,Color("123453"),false,5.)
	draw_rect(marker,Color.WHITE,false,2.)
