extends Control
# Distant waterfront, drawn behind the live globe and character.
var winter := false
var stage := false
var fitting := false
var fitting_x := 441.
var soft := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0,.39,.71,1])
	ramp.colors = PackedColorArray([Color("249ed7"),Color("61cbed"), Color("baf3ef"),Color("dcf9e6")])
	if soft:ramp.colors = PackedColorArray([Color("164568"),Color("186080"),Color("20869a"),Color("41a994")])
	var paint := GradientTexture2D.new()
	paint.fill_to = Vector2.DOWN
	paint.gradient = ramp
	paint.height = 900
	paint.width = 8
	var bg := TextureRect.new()
	bg.texture = paint
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = false
	bg.show_behind_parent = true
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func ellipse(x: float,y: float,w: float,h: float,color: Color) -> void:
	var points:=PackedVector2Array()
	for i in 96:
		var t:=TAU*i/96.
		points.append(Vector2(x+w*cos(t),y+h*sin(t)))
	draw_colored_polygon(points,color)
	points.append(points[0])
	draw_polyline(points,color,1.,true)

func cloud(x: float,y: float,k: float,tint: Color) -> void:
	for c in [[0,0,102,14],[-48,-13,44,22],[-12,-24,42,35],[36,-14,38,23],[74,-4,29,11]]:
		ellipse(x+c[0]*k,y+c[1]*k,c[2]*k,c[3]*k,tint)

func _draw() -> void:
	if soft:
		for i in 12:draw_circle(Vector2(253+i*153,770+sin(i*.6)*140),255,Color("ffffff06"),true,-1,true)
		return
	for i in range(12,0,-1):
		draw_circle(Vector2(477,385),255+i*36,Color(1,1,1,.026),true,-1,true)
	for c in [[50,256,1.4],[720,175,.84],[1050,305,1.4],[1540,260,.94],[79,509,1.1],[730,445,.66],[530,80,.39]]:
		cloud(c[0],c[1],c[2],Color("b7eff8"))
	var rng:=RandomNumberGenerator.new()
	rng.seed=1338
	for i in 65:
		var p:=Vector2(rng.randf_range(0,1600),rng.randf_range(78,555))
		var s:=rng.randf_range(1.3,4.6)
		if i%6==0:
			draw_colored_polygon(PackedVector2Array([p+Vector2(-s*2,0),p+Vector2(-1,-1),p+Vector2(0,-s*2.6),p+Vector2(1,-1),p+Vector2(s*2,0),p+Vector2(1,1),p+Vector2(0,s*2.6),p+Vector2(-1,1)]),Color("ffffffbc"))
		else:draw_circle(p,s,Color("ffffff77"),true,-1,true)
	for i in 14:
		ellipse(i*145,703,214,119+sin(i*3.3)*50,Color("89dcd7"))
	for layer in 2:
		var x:float=-30
		while x<1600:
			var w:=rng.randf_range(28,76)
			var y:=rng.randf_range(499+64*layer,664+22*layer)
			var color:=Color("77c8d9") if layer==0 else Color("509fbc")
			var style:=StyleBoxFlat.new()
			style.bg_color=color
			style.set_corner_radius_all(8)
			draw_style_box(style,Rect2(x,y,w,759-y))
			if rng.randf()>.5:
				draw_rect(Rect2(x+w*.23,y-12,w*.54,17),color)
				draw_line(Vector2(x+w*.5,y-12),Vector2(x+w*.5,y-44),color,3)
			for j in range(1,int((720-y)/18)):
				for a in 3:
					if rng.randf()>.34:draw_rect(Rect2(x+w*(.12+a*.28),y+j*18,w*.15,6),Color("c1faf445"))
			x+=w+4
	for i in 43:
		var x:=i*40.0-30
		var y:=702+sin(i*4.)*20
		var h:=rng.randf_range(26,95)
		ellipse(x,y,51,60,Color("3faaa9"))
		ellipse(x,y-h*.3,36,h,Color("3faaa9"))
		ellipse(x-9,y-h*.47,26,h*.79,Color("54c7b6"))
	ellipse(806,1030,1410,319,Color("ddfaf4") if winter else Color("ace68b"))
	ellipse(1570,981,910,252,Color("9be2d9") if winter else Color("61d7a5"))
	ellipse(-41,967,950,208,Color("87d5ce") if winter else Color("51c693"))
	if fitting:
		ellipse(fitting_x,766,286,52,Color("1b788564"))
		ellipse(fitting_x,751,284,53,Color("36a5ab"))
		ellipse(fitting_x,742,284,48,Color("fcfffe"))
		ellipse(fitting_x,742,264,40,Color("b9eee1"))
		ellipse(fitting_x,742,129,19,Color("78c7c2"))
	if stage:
		ellipse(431,703,270,46,Color("258da57f"))
		ellipse(431,691,266,47,Color("45c3bb"))
		ellipse(431,680,266,47,Color("f6ffff"))
		ellipse(431,680,247,40,Color("cbf4ee"))
		ellipse(420,680,127,19,Color("85cfc4"))
