extends "res://scripts/service_games.gd"
## The same station controls and receipt format as the tray and dish games.
const BIN_LABELS := ["Food scraps","Cans & bottles","General waste"]
const BIN_PAINT := [Color("268762"), Color("327cac"), Color("585274")]
const WASTE := [["Apple core","Banana peel","Carrot tops"],["Soda can","Glass bottle","Soup can"],["Broken mug","Snack wrapper","Used glove"]]
const PARTS := ["Drive gear","Pump impeller","Mesh filter"]
const FLOOR := [Color("af653c"),Color("cd4f76"),Color("4fa3c8")]
const AMBER := Color("ffb84d")

var _order: Array[int] = []
var _mess := 0

func setup(challenge: Dictionary, phase: int) -> void:
	super.setup(challenge,phase)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(challenge.seed) + phase*31
	_order.clear()
	_mess = rng.randi_range(0,2)
	var direction := 1 if rng.randi_range(0,1) else -1
	match _kind:
		"trash":
			instruction = "Sort the item into the right bin."
			for i in 3:
				var bin := posmod(_mess + direction*(i-_target),3)
				_order.append(bin)
				var b := _button(Rect2(50+302*i,159,256,287),BIN_LABELS[bin])
				b.pressed.connect(_choose.bind(i))
		"maintenance":
			instruction = "Match the missing part in the service panel to a replacement."
			for i in 3:
				var part := posmod(_mess + direction*(i-_target),3)
				_order.append(part)
				var b := _button(Rect2(586,15+148*i,364,135),PARTS[part])
				b.pressed.connect(_choose.bind(i))
		"spill":
			instruction = "Wipe the spills in number order. Beat the clock for a better score."
			var floor_sites := [Vector2(124,118),Vector2(332,121),Vector2(540,119),Vector2(224,328),Vector2(440,328)]
			for i in 5:
				var p: Vector2 = floor_sites[i] + Vector2(rng.randf_range(-15,15),rng.randf_range(-28,28))
				_spots.append(p)
				var step := _sequence.find(i)
				var b := _button(Rect2(p - Vector2(85,62),Vector2(170,124)),"Puddle " + str(step+1))
				b.visible = step >= 0
				b.pressed.connect(_wipe.bind(i))

func _choose(i: int) -> void:
	if _done:return
	get_tree().call_group("rro_audio","play_effect","bin" if _kind=="trash" else "wrench")
	_inputs.append(i)
	_finish()

func _wipe(i: int) -> void:
	if _done:return
	get_tree().call_group("rro_audio","play_effect","splash")
	var step := _inputs.size()
	_effects.append({"p":_spots[i],"time":_time,"ok":i==_sequence[step]})
	buttons[_sequence[step]].disabled = true
	_inputs.append(i)
	if _inputs.size() == _sequence.size():_finish()
	else:queue_redraw()

func _hover(i: int) -> bool:
	return not _done and (buttons[i].is_hovered() or buttons[i].has_focus())

func _draw() -> void:
	match _kind:
		"trash":_trash()
		"maintenance":_repair()
		"spill":_spill()

func _trash() -> void:
	_round(Rect2(0,0,960,460),Color("ddf1ed"),26)
	_round(Rect2(0,286,960,174),Color("c3dfe0"),26)
	for i in 7:
		draw_line(Vector2(480+(i-3)*117,286),Vector2(480+(i-3)*155,460),Color("b1d4d6"),3)
	_round(Rect2(167,13,626,130),SHADOW,44)
	_round(Rect2(167,8,626,130),PAPER,44)
	var item: String = WASTE[_mess][_variant]
	_label("SORT THIS ITEM",349,53,376,16,SEA)
	_label(item,338,102,398,33,INK,true)
	var drift := 3.0*sin(_time*3.2)
	draw_set_transform(Vector2(275,73+drift),-.14)
	_waste(item)
	draw_set_transform(Vector2.ZERO,0.0)
	for i in 3:
		var category := _order[i]
		var fill: Color = BIN_PAINT[category]
		var chosen: bool = _done and _inputs[0] == i
		var raised := _hover(i) or chosen
		var x := 178+i*302
		draw_set_transform(Vector2(x,291),0)
		_oval(Vector2(0,136),113,13,SHADOW)
		if raised:
			var glow: Color = RED if chosen and i != _target else MINT
			_round(Rect2(-123,-132,246,282),glow,35)
		for side in [-1,1]:
			draw_circle(Vector2(side*69,114),23,INK,true,-1,true)
			draw_circle(Vector2(side*69,114),10,Color("96b2be"),true,-1,true)
			draw_circle(Vector2(side*69,114),4,PAPER)
		_poly([-104,-69,104,-69,88,119,-88,119],INK)
		_poly([-99,-65,99,-65,84,114,-84,114],fill)
		_poly([72,-64,99,-64,84,114,59,114],fill.darkened(.16))
		_poly([-92,-61,-79,-61,-68,95,-79,95],fill.lightened(.17))
		_round(Rect2(-104,-77,208,19),INK,8)
		var top := -108 if raised else -83
		_round(Rect2(-41,top-17,82,23),INK,8)
		_round(Rect2(-32,top-10,64,11),fill.lightened(.25),3)
		_round(Rect2(-114,top,228,27),fill.lightened(.18),10,INK,4)
		_round(Rect2(-103,top+6,204,4),GLINT,2)
		draw_circle(Vector2(0,-1),42,PAPER,true,-1,true)
		match category:
			0:
				_poly([-15,21,-23,4,-22,-11,-10,-22,6,-23,24,-29,22,-4,16,12,2,21],fill)
				draw_line(Vector2(-22,27),Vector2(12,-12),fill.darkened(.35),5,true)
				draw_line(Vector2(-5,7),Vector2(-9,-8),PAPER,3,true)
			1:
				for j in 3:
					var angle := TAU*j/3
					draw_arc(Vector2.ZERO,24,angle,angle+1.5,20,fill,7,true)
					var p := Vector2.from_angle(angle+1.5)*24
					var d := Vector2.from_angle(angle+1.5)
					draw_colored_polygon(PackedVector2Array([p-11*d,p+11*d,p+14*d.rotated(PI*.5)]),fill)
			2:
				_round(Rect2(-17,-14,34,39),fill,6)
				_round(Rect2(-23,-22,46,6),fill,3)
				_round(Rect2(-9,-28,18,7),fill,3)
				for j in [-8,0,8]:draw_line(Vector2(j,-7),Vector2(j,17),PAPER,3)
		_label(BIN_LABELS[category],-99,88,198,21,PAPER)
		draw_set_transform(Vector2.ZERO,0)

func _waste(item: String) -> void:
	var green := Color("4c9f4d")
	var brown := Color("824636")
	match item:
		"Apple core":
			draw_line(Vector2(-2,-23),Vector2(4,-48),brown,6,true)
			_oval(Vector2(17,-40),14,7,green)
			_poly([-29,-26,30,-26,15,-12,12,10,27,26,-28,26,-13,11,-13,-12],Color("ffe399"))
			for side in [-1,1]:
				_oval(Vector2(side*13,-26),20,10,Color("eb5442"))
				_oval(Vector2(side*11,27),20,11,RED)
				_oval(Vector2(side*5,1),3,6,brown)
		"Banana peel":
			for side in [-1,1]:
				draw_polyline(PackedVector2Array([Vector2(0,-7),Vector2(side*18,14),Vector2(side*37,19),Vector2(side*46,10)]),AMBER,14,true)
				draw_circle(Vector2(side*46,10),5,brown)
			_poly([-8,-41,7,-41,14,-6,7,33,-4,41,-12,18],Color("ffdc4b"))
			_round(Rect2(-9,-46,16,8),brown,3)
		"Carrot tops":
			for i in range(-2,3):
				var leaf := Vector2(i*16,-38+abs(i)*9)
				draw_line(Vector2(0,17),leaf,green,6,true)
				draw_circle(leaf,11,green,true,-1,true)
				draw_circle(leaf+Vector2(5,8),8,green.lightened(.1))
			_poly([-25,11,25,11,15,37,-14,37],Color("ff8329"))
			_oval(Vector2(0,12),25,7,AMBER)
		"Soda can","Soup can":
			var paint: Color = RED if item=="Soda can" else SEA
			_round(Rect2(-29,-36,58,77),paint,10,INK,3)
			for y in [-34,36]:_oval(Vector2(0,y),29,7,Color("b5c9c8"))
			_oval(Vector2(0,-34),15,4,INK)
			_round(Rect2(-27,-19,54,40),paint.lightened(.2),3)
			_spark(Vector2(0,2),19,PAPER)
			_round(Rect2(-22,-23,5,53),Color("ffffff60"),3)
		"Glass bottle":
			_round(Rect2(-12,-46,24,50),SEA,6,INK)
			_round(Rect2(-25,-19,50,66),SEA,15,INK)
			_round(Rect2(-15,-47,30,9),Color("509a68"),3,INK)
			_round(Rect2(-23,0,46,30),PEACH,4)
			_round(Rect2(-18,-11,6,47),GLINT,3)
		"Broken mug":
			draw_arc(Vector2(20,4),20,-PI*.5,PI*.5,24,INK,10,true)
			_round(Rect2(-33,-24,60,61),PEACH,12,INK,4)
			_oval(Vector2(-3,-22),30,9,INK)
			_poly([-16,-20,7,-20,-5,-3,8,1,-15,29,-3,6,-14,1],PAPER)
			_poly([34,29,49,19,47,35],PEACH)
		"Snack wrapper":
			_poly([-39,-40,38,-40,29,-25,30,25,39,39,-39,39,-28,23,-28,-25],RED)
			_round(Rect2(-29,-23,59,46),AMBER,5)
			_oval(Vector2(0,0),18,13,Color("fff4ad"))
			for y in [-33,32]:draw_line(Vector2(-28,y),Vector2(29,y),PEACH,3)
		"Used glove":
			var blue := Color("3a82bc")
			for i in 4:
				_round(Rect2(-26+i*14,-43+abs(i-1)*5,13,54),blue,7)
			draw_line(Vector2(-35,-4),Vector2(-17,23),blue,16,true)
			_round(Rect2(-26,-8,55,41),blue,15)
			_round(Rect2(-21,25,45,18),blue.darkened(.1),4)
			for i in 5:draw_circle(Vector2(-11+i*6,sin(i*3.)*11+8),5,brown)

func _repair() -> void:
	_tiles()
	var accent: Color = [SEA,Color("4c6397"),Color("987050")][_variant]
	var correct: bool = _done and _inputs[0] == _target
	var lamp: Color = MINT if correct else Color("ff9757")
	# A commercial washer with its lower service hatch removed.
	for x in [88,418]:_round(Rect2(x,382,55,52),INK,8)
	_round(Rect2(51,47,462,371),INK,28)
	_round(Rect2(57,48,450,355),Color("a3beca"),24)
	_round(Rect2(65,50,434,338),Color("dcebf0"),18)
	_round(Rect2(42,30,477,84),INK,21)
	_round(Rect2(47,34,467,74),accent,18)
	_label("DISHWASHER",57,79,221,22,PAPER)
	for x in [300,329,358]:
		draw_circle(Vector2(x,70),8,INK)
		draw_circle(Vector2(x,70),5,lamp if x==300 else ICE)
	_round(Rect2(393,51,93,41),INK,7)
	_label("OK" if correct else "FAULT",393,78,93,17,lamp)
	_round(Rect2(146,124,268,17),INK,8)
	_round(Rect2(149,123,262,10),Color("719aaa"),5)
	_round(Rect2(91,162,378,210),Color("668795"),22,INK,4)
	_round(Rect2(102,174,356,187),INK,18)
	for x in [82,478]:
		for y in [143,383]:
			draw_circle(Vector2(x,y),6,Color("68828a"))
			draw_line(Vector2(x-3,y+3),Vector2(x+3,y-3),PAPER,2)
	for side in [-1,1]:
		for k in 3:
			var p := Vector2(280 + 113*side,225+41*k)
			var conduit := PackedVector2Array([p + Vector2(62*side,-7),p+Vector2(31*side,-7),p+Vector2(15*side,12),p+Vector2(-57*side,12)])
			draw_polyline(conduit,[Color("f29e56"),Color("69bcd7"),Color("91c788")][k],9,true)
			_round(Rect2(p.x+43*side-7,p.y-20,14,26),PAPER,4)
	draw_circle(Vector2(280,267),93,Color("517485"),true,-1,true)
	draw_circle(Vector2(280,267),86,INK,true,-1,true)
	draw_arc(Vector2(280,267),86,0,TAU,72,lamp,3,true)
	var pulse := .5 + .5*sin(_time*4)
	draw_set_transform(Vector2(280,267),0,Vector2.ONE*1.65)
	_part(_mess,not correct,pulse)
	draw_set_transform(Vector2.ZERO,0)
	for i in 3:
		var selected: bool = _done and _inputs[0] == i
		var highlight: Color = SEA if _hover(i) else Color("b4d7de")
		if selected:highlight = SEA if correct else RED
		var y := 15+i*148
		_round(Rect2(586,y+5,364,135),SHADOW,26)
		_round(Rect2(586,y,364,135),ICE if _hover(i) else PAPER,26,highlight,3)
		draw_set_transform(Vector2(656,y+67),0)
		_part(_order[i],false,0.0)
		draw_set_transform(Vector2.ZERO,0)
		_label(PARTS[_order[i]],710,y+75,222,22)

func _part(kind: int, socket: bool, pulse: float) -> void:
	var color: Color = [AMBER,Color("70ccd5"),Color("c090cf")][kind]
	var edge: Color = PEACH.lerp(PAPER,pulse) if socket else INK
	var base: Color = INK if socket else color
	match kind:
		0:
			var points := PackedVector2Array()
			for j in 8:
				for k in 4:
					var angle := TAU*(j*.125+k*.03125)
					points.append(Vector2.from_angle(angle)*(46 if k in [1,2] else 35))
			draw_colored_polygon(points,base)
			points.append(points[0])
			draw_polyline(points,edge,3,true)
			draw_circle(Vector2.ZERO,22,edge,true,-1,true)
			draw_circle(Vector2.ZERO,15,base,true,-1,true)
		1:
			for j in 3:
				var rot := j*TAU/3
				var blade := PackedVector2Array()
				for p in [Vector2(0,-5),Vector2(21,-29),Vector2(39,-28),Vector2(47,-17),Vector2(43,-5),Vector2(17,7),Vector2(0,5)]:
					blade.append(p.rotated(rot))
				draw_colored_polygon(blade,base)
				blade.append(blade[0])
				draw_polyline(blade,edge,3,true)
			draw_circle(Vector2.ZERO,15,edge,true,-1,true)
			draw_circle(Vector2.ZERO,9,base,true,-1,true)
		2:
			_round(Rect2(-31,-42,62,84),base,8,edge,3)
			for j in 6:
				draw_line(Vector2(-19,-25+j*10),Vector2(19,-25+j*10),edge,3,true)
			for x in [-10,0,10]:
				draw_line(Vector2(x,-26),Vector2(x,26),edge,2,true)
			for y in [-44,33]:_round(Rect2(-35,y,70,11),edge,4)

func _spill() -> void:
	_round(Rect2(0,0,661,460), Color("79a5af"),24)
	for row in 6:
		for col in 8:
			var tint := Color("d5e9e7") if (row+col)%2 else Color("b8d9de")
			_round(Rect2(4+82*col,4+76*row,79,73),tint,6)
			draw_line(Vector2(13+col*82,10+row*76),Vector2(75+col*82,10+row*76),GLINT,2)
	var wins := 0
	for step in _sequence.size():
		var i: int = _sequence[step]
		var p: Vector2 = _spots[i]
		var past := step < _inputs.size()
		var next := step == _inputs.size()
		if past and _inputs[step] == i:
			wins += 1
			for j in 4:
				draw_line(p+Vector2(-50,-12+j*12),p+Vector2(38,-31+j*12),GLINT,7,true)
			_spark(p + Vector2(23,-26),16,PAPER)
			_spark(p + Vector2(-18,19),10,PAPER)
			continue
		var paint: Color = FLOOR[_variant]
		var pool := PackedVector2Array()
		for j in 68:
			var a := j * TAU / 68
			var r := .88+.08*cos(a*4+i*3.)+.12*sin(a*5+i)
			pool.append(p + Vector2.from_angle(a)*Vector2(85,57)*r)
		draw_colored_polygon(pool,paint)
		pool.append(pool[0])
		draw_polyline(pool,paint.darkened(.22),3,true)
		for j in 6:
			var q: Vector2 = p + Vector2.from_angle(i + j*TAU/6)*Vector2(85,61)
			_oval(q,5+j%3,4+j%2,paint)
		draw_arc(p+Vector2(-10,0),34,3.2,4.25,12,GLINT,5,true)
		draw_arc(p+Vector2(18,0),37,.07,.85,12,GLINT,5,true)
		if next:
			draw_arc(p,44+sin(_time*7)*5,0,TAU,48,MINT,4,true)
		var fill: Color = RED if past else MINT if next else ICE if _hover(i) else INK
		draw_circle(p,29,fill,true,-1,true)
		draw_arc(p,29,0,TAU,44,INK if next else PAPER,3,true)
		_label("×" if past else str(step+1),p.x-25,p.y+10,50,28,INK if next or (_hover(i) and not past) else PAPER)
	for fx in _effects:
		var f := clampf((_time-float(fx.time))/.44,0.,1.)
		var p: Vector2 = fx.p
		if fx.ok:
			draw_set_transform(p+Vector2(-60+130*f,sin(f*TAU)*16),-.35)
			for j in 12:
				draw_line(Vector2(-38+j*7,0),Vector2(-40+j*7,34+sin(j*11.)*6),PAPER,6,true)
			_round(Rect2(-43,-7,86,17),SEA,6,INK,2)
			_round(Rect2(-5,-109,10,103),AMBER,4,INK)
			draw_set_transform(Vector2.ZERO,0)
		else:draw_arc(p,32+f*27,0,TAU,48,RED,4,true)
	# Folding wet floor sign and progress lights.
	draw_set_transform(Vector2(810,153),0)
	_oval(Vector2(10,100),104,12,SHADOW)
	_poly([31,-101,49,-101,95,103,70,103],Color("bf7426"))
	_poly([-52,-104,49,-104,71,102,42,102,39,86,-43,86,-46,102,-77,102],Color("ffd44f"))
	_round(Rect2(-31,-89,62,14),PAPER,7)
	_poly([0,-58,49,27,-49,27],INK)
	_poly([0,-49,41,22,-41,22],Color("fff2a1"))
	draw_circle(Vector2(-7,-17),7,INK,true,-1,true)
	draw_polyline(PackedVector2Array([Vector2(-7,-8),Vector2(7,9),Vector2(23,0)]),INK,6,true)
	draw_line(Vector2(-19,4),Vector2(14,-13),INK,4,true)
	draw_line(Vector2(6,8),Vector2(-11,15),INK,5,true)
	_label("WET FLOOR",-66,63,132,17,INK)
	draw_set_transform(Vector2.ZERO,0)
	_label(["Coffee","Berry juice","Water"][_variant],670,310,280,30,INK,true)
	_label("%d of %d clean" % [wins,_sequence.size()],670,354,280,22,SEA)
	for i in _sequence.size():
		var tint: Color = ICE if i >= _inputs.size() else MINT if _inputs[i] == _sequence[i] else Color("ffa689")
		_round(Rect2(810+(i-_sequence.size()*.5)*43,385,36,14),tint,7)
	var remaining: float = maxf(0.0,_tolerance*.001 - _time)
	_label("%.1f s left" % remaining if remaining>0 else "Keep mopping!",670,435,280,19)
