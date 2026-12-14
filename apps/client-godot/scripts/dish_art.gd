extends RefCounted
## Same shapes on the hot station and on the plates leaving the pass.
## Coordinates are local to a 150 px square around the center of a burner.
static func burger(board,p: Vector2,k: float,uncovered:=false) -> void:
	board.draw_set_transform(p,0.,Vector2.ONE*k)
	if uncovered:
		# Keep the top bun to one side while the Chef adds the tomato.
		board.draw_set_transform(p+Vector2(-33,-31)*k,0.,Vector2.ONE*k)
		board._oval(Vector2.ZERO,63,33,Color("924016"))
		board._oval(Vector2(0,-3),62,32,Color("fcac41"))
		board._oval(Vector2(0,-4),54,27,Color("ffe297"))
		for i in 18:
			var crumb:=Vector2.from_angle(i*2.4)*sqrt((i+1)/18.)*Vector2(49,23)
			board._disk(crumb,2.,Color("edb563"))
		board.draw_set_transform(p,0.,Vector2.ONE*k)
	board._oval(Vector2(1,37),63,21,Color("7f351c"))
	board._oval(Vector2(0,33),62,19,Color("e89735"))
	board._oval(Vector2(0,27),62,16,Color("ffc469"))
	for n in 8:
		board._oval(Vector2(-53+15*n,22+sin(n)*4),15,11,Color("448334"))
		board._oval(Vector2(-53+15*n,18+sin(n)*4),15,10,Color("9fc93b"))
	board._oval(Vector2(0,13),65,20,Color("4c201c"))
	board._oval(Vector2(0,8),65,18,Color("893e22"))
	for n in 14:
		board._disk(Vector2(-54+n*8,15+7*sin(PI*n/13)),1.9,Color("d37a3b"))
	board._shape([-63,0,45,-11,62,5,23,23,-9,9,-35,18],Color("ffd15c"))
	if uncovered:
		board.draw_set_transform(Vector2.ZERO)
		return
	board._oval(Vector2(0,0),64,14,Color("ab271c"))
	board._oval(Vector2(0,-5),65,15,Color("ee5438"))
	board._oval(Vector2(0,-16),66,23,Color("914418"))
	board._oval(Vector2(0,-22),65,25,Color("e38727"))
	board._oval(Vector2(0,-28),61,26,Color("f6a536"))
	board._oval(Vector2(-7,-35),47,17,Color("ffbd58"))
	for n in 18:
		var sesame:=Vector2.from_angle(n*2.4)*sqrt((n+1)/18.)*Vector2(49,18)+Vector2(0,-29)
		board._line(sesame,sesame+Vector2.from_angle(n*1.8)*3.5,Color("fff1c3"),2.8)
	board.draw_set_transform(Vector2.ZERO)

static func patty(board,p: Vector2,k: float,heat: float,angle: float,flipped:=false) -> void:
	board.draw_set_transform(p,angle,Vector2.ONE*k)
	var brown:=clampf(heat/.52,0.,1.)
	var charred:=clampf((heat-.52)*2.,0.,1.)
	var meat:=Color("ee8575").lerp(Color("a35828"),brown).lerp(Color("492728"),charred)
	board._disk(Vector2(2,3),64,Color("5a241c"))
	board._disk(Vector2.ZERO,63,meat.darkened(.24))
	for i in 19:
		var edge:=Vector2.from_angle(i*TAU/19.)*(55.+sin(i*1.51)*2.)
		board._disk(edge,8,meat.darkened(.29))
	board._disk(Vector2.ZERO,58,meat)
	for i in 46:
		var point:=Vector2.from_angle(i*2.4)*sqrt((i+1)/47.)*55.
		board._disk(point,2.+i%3,meat.lightened(.19) if i%2 else meat.darkened(.29))
	if not flipped:
		board.draw_set_transform(Vector2.ZERO)
		return
	for i in 5:
		var offset:=-40.+20*i
		var length:=sqrt(54.*54.-offset*offset)
		var tone:=Color(Color("37191a"),clampf(.08+.8*brown+.13*charred,0.,1.))
		board._line(Vector2(offset,-length),Vector2(offset,length),tone,4.+3.*brown)
		if absf(sin(angle))>.05:
			board._line(Vector2(-length,offset),Vector2(length,offset),Color(tone,tone.a*absf(sin(angle))),3.+3.*brown)
	board.draw_set_transform(Vector2.ZERO)

static func butter(board,p: Vector2,k: float) -> void:
	board.draw_set_transform(p,-.23,Vector2.ONE*k)
	board._oval(Vector2(0,6),46,23,Color("e39b2c84"))
	board._shape([-32,-13,13,-24,34,-13,34,12,-11,24,-32,12],Color("c98225"))
	board._shape([-30,-12,12,-22,32,-12,32,9,-10,20,-30,9],Color("ffcc42"))
	board._shape([-31,-13,12,-23,33,-13,-11,-2],Color("fff4a4"))
	board._shape([-10,-2,32,-12,32,9,-10,20],Color("ffdd61"))
	for i in 6:
		var sprig:=Vector2(-26+9*i,-13+4*sin(i*2.7))
		board._line(sprig,sprig+Vector2(3,3),Color("457536"),2)
	board.draw_set_transform(Vector2.ZERO)

static func onions(board,p: Vector2,k: float,heat: float,angle: float) -> void:
	board.draw_set_transform(p,angle,Vector2.ONE*k)
	var shade:=Color("fbe6cb").lerp(Color("de8323"),clampf(heat/.95,0.,1.)).lerp(Color("5b2516"),clampf((heat-.95)/.57,0.,1.))
	for i in 9:
		var off:=Vector2.from_angle(i*2.37)*sqrt((i+1)/9.)*37.
		var start:=i*1.84
		var radius:=15.+i%4*3.3
		board.draw_arc(off,radius,start,start+4.3,26,shade.darkened(.55),10.,true)
		board.draw_arc(off-Vector2(0,1),radius,start,start+4.3,26,shade,6.8,true)
		board.draw_arc(off-Vector2(0,1),radius-1.,start+.18,start+2.2,14,shade.lightened(.41),2.4,true)
	board.draw_set_transform(Vector2.ZERO)

static func skillet(board,p: Vector2,k: float,heat: float) -> void:
	board.draw_set_transform(p,0.,Vector2.ONE*k)
	board._line(Vector2(50,-22),Vector2(106,-42),Color("1e252b"),19)
	board._line(Vector2(50,-25),Vector2(106,-45),Color("8c9daa"),8)
	board._disk(Vector2(106,-45),4,Color("22212b"))
	board._disk(Vector2(0,3),77,Color("141b22"))
	board._disk(Vector2.ZERO,76,Color("a2b2be"))
	board._disk(Vector2.ZERO,73,Color("30363c"))
	board._disk(Vector2.ZERO,67,Color("53535b"))
	board._disk(Vector2.ZERO,63,Color("d6a642").lerp(Color("4b1d13"),clampf(heat-.5,0.,1.)))
	for i in 28:
		var point:=Vector2.from_angle(i*2.49)*(41.+i%8*2.7)
		board._disk(point,1.3+i%3,Color("fff5b38e"))
	board.draw_set_transform(Vector2.ZERO)

static func spoon(board,p: Vector2,k: float,angle: float) -> void:
	board.draw_set_transform(p,angle,Vector2.ONE*k)
	board._line(Vector2(0,0),Vector2(53,-54),Color("384658"),11.)
	board._line(Vector2(-1,-2),Vector2(52,-55),Color("d4e5ec"),6.)
	board._oval(Vector2.ZERO,17,13,Color("384658"))
	board._oval(Vector2(-1,-3),16,12,Color("f2fbfb"))
	board._oval(Vector2(-1,-2),12,8,Color("d1a145"))
	board._line(Vector2(-9,-4),Vector2(-1,-7),Color("ffdf68"),3.)
	board.draw_set_transform(Vector2.ZERO)
