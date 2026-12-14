extends RefCounted
## Same shapes on the hot station and on the plates leaving the pass.
## Coordinates are local to a 150 px square around the center of a burner.
const MenuArtwork=preload("res://scripts/menu_art.gd")

# The plate and side are drawn by the pass. The chef adds the tomato last.
static func burger(board,p: Vector2,k: float,parts: Dictionary,mode: String) -> void:
	var image:=MenuArtwork.texture(parts.id,parts.modifiers,"",mode)
	if image:
		var size:=image.get_size()*.58*k
		board.draw_texture_rect(image,Rect2(p-size*.5,size),false)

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

# Draw the part that is on the heat. The menu illustration belongs on
# the ticket, since the garnish and crockery stay at the pass.
static func grill_piece(board,p:Vector2,k:float,heat:float,angle:float,flipped:bool,family:String,id:String) -> bool:
	if family.is_empty() or family in ["Steak","Lamb","Pork","Burger"] or id=="tomato":return false
	var brown:=clampf(heat/.6,0.,1.)
	var burnt:=clampf((heat-.64)*1.8,0.,1.)
	var crust:=Color("f7c285").lerp(Color("a55327"),brown).lerp(Color("402422"),burnt)
	var flesh:=Color("ffdaa0").lerp(Color("de9040"),brown).lerp(Color("663120"),burnt)
	board.draw_set_transform(p,angle,Vector2.ONE*k)
	match family:
		"Skewer","Seafood":
			for lane in [-1,1]:
				var row:float=lane*20.
				if family=="Skewer":board._line(Vector2(-74,row),Vector2(72,row),Color("bd915c"),5.)
				for n in 3:
					var at:=Vector2((n-1)*40.,row)
					if family=="Skewer":
						board._line(at+Vector2(-17,-9),at+Vector2(-17,10),Color("a63120") if n%2 else Color("638632"),7.)
					board._disk(at,17,crust)
					board._disk(at+Vector2(0,-2),14,flesh)
					board._line(at+Vector2(-10,-5),at+Vector2(-4,-11),flesh.lightened(.28),3.)
		"Fish":
			flesh=Color("fa916c").lerp(Color("f9b789"),brown).lerp(Color("6b3d28"),burnt)
			board._shape([-68,-27,26,-38,61,-23,70,26,25,44,-59,26],Color("393d42"))
			board._shape([-68,-29,26,-39,61,-25,67,18,25,35,-59,20],flesh)
			for i in 6:
				var x:float=-53+18*i
				board._line(Vector2(x,-24),Vector2(x+6,0),flesh.lightened(.46),3.)
				board._line(Vector2(x+6,0),Vector2(x-3,19),flesh.lightened(.4),3.)
		"Breakfast","Vegetable":
			board._disk(Vector2.ZERO,57,crust.darkened(.17))
			board._disk(Vector2(0,-3),55,crust)
			board._disk(Vector2(0,-3),50,flesh)
			for n in 14:
				board._disk(Vector2.from_angle(n*2.31)*sqrt(n+1.)*11.,2+n%3,crust)
		"Chicken","Rice bowl":
			board._oval(Vector2(-21,2),43,42,crust)
			board._oval(Vector2(15,-3),48,32,crust)
			board._oval(Vector2(-21,-1),40,38,flesh)
			board._oval(Vector2(15,-6),45,28,flesh)
			for i in 4:board._line(Vector2(-41+21*i,-16),Vector2(-34+21*i,-24),flesh.lightened(.25),3.)
		_:
			board._shape([-64,-29,-48,-40,48,-37,62,-27,65,29,51,41,-53,41,-64,29],crust)
			board._shape([-62,-31,-47,-42,47,-39,60,-28,61,19,51,32,-51,31,-62,20],flesh)
			for i in 19:board._disk(Vector2(50.*sin(i*3.8),25.*cos(i*6.9)),1.5+i%3,crust)
	if flipped:
		for i in 5:
			var x:=float(i-2)*19.
			var mark:=Color(Color("35231d"),clampf(brown*.79+burnt,0.,1.))
			board._line(Vector2(x,-21),Vector2(x,20),mark,4.)
			if absf(sin(angle))>.05 and i<3:
				board._line(Vector2(-45,x+19),Vector2(45,x+19),Color(mark,mark.a*absf(sin(angle))),3.)
	board.draw_set_transform(Vector2.ZERO)
	return true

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
