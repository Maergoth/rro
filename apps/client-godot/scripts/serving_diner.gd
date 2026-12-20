extends RefCounted
## One visual identity for a seat, from the first greeting to dessert.
const INK:=Color("103650")
const SKIN:=["b97353","efba87","915b45","eaa575","865441","cf9069","f4c391","b76e48"]
const HAIR:=["40282c","86442a","28232c","573429","d3d5d5","55332d","dfaa48","2b2221"]
const UI=preload("res://scripts/atlas_ui.gd")

static func draw(canvas:CanvasItem,p:Vector2,diner:Dictionary,scale_factor:float=1.) -> void:
	var seat:=int(diner.seat)
	var style:=posmod(seat-1,SKIN.size())
	var tint:=Color(diner.color)
	var skin:=Color(diner.get("skin",SKIN[style]))
	var hair:=Color(diner.get("hair",HAIR[style]))
	style=posmod(int(diner.get("cut",style)),SKIN.size())
	canvas.draw_set_transform(p,0.,Vector2.ONE*scale_factor)
	canvas.draw_circle(Vector2.ZERO,42,INK,true,-1,true)
	canvas.draw_circle(Vector2.ZERO,40,tint,true,-1,true)
	canvas.draw_circle(Vector2.ZERO,35,tint.lerp(Color.WHITE,.79),true,-1,true)
	if style in [1,4,6]:
		for x in [-12,12]:canvas.draw_circle(Vector2(x,-1),14,hair,true,-1,true)
	canvas.draw_colored_polygon(PackedVector2Array([Vector2(-26,21),Vector2(-21,15),Vector2(0,8),Vector2(21,15),
		Vector2(26,21),Vector2(17,31),Vector2(0,36),Vector2(-17,31)]),Color(diner.get("shirt",diner.color)))
	canvas.draw_circle(Vector2(0,10),8,skin.darkened(.13),true,-1,true)
	for x in [-18,18]:canvas.draw_circle(Vector2(x,-3),4.5,skin,true,-1,true)
	canvas.draw_circle(Vector2(0,-9),20,hair,true,-1,true)
	canvas.draw_circle(Vector2(0,-5),18,skin,true,-1,true)
	if style in [2,6]:
		for j in 6:
			canvas.draw_circle(Vector2(-17+j*6.8,-17-sin(j*PI/5.)*7),7,hair,true,-1,true)
	elif style in [3,5]:
		canvas.draw_arc(Vector2(0,-3),17,.15,PI-.15,22,hair,6.,true)
		canvas.draw_line(Vector2(-9,6),Vector2(9,6),hair,4.,true)
	else:
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-19,-6),Vector2(-17,-17),Vector2(-10,-24),
			Vector2(9,-24),Vector2(18,-15),Vector2(18,-5),Vector2(9,-17),Vector2(-3,-11),Vector2(1,-15)]),hair)
	for x in [-7,7]:
		canvas.draw_line(Vector2(x-4,-9),Vector2(x+4,-10),hair,2.,true)
		canvas.draw_circle(Vector2(x,-4),2.3,INK,true,-1,true)
		canvas.draw_circle(Vector2(x-.6,-4.8),.7,Color.WHITE,true,-1,true)
		if style in [0,4,7]:
			canvas.draw_arc(Vector2(x,-4),6,0,TAU,24,INK,1.7,true)
	if style in [0,4,7]:canvas.draw_line(Vector2(-2,-5),Vector2(2,-5),INK,1.6,true)
	canvas.draw_arc(Vector2(0,1),5,.51,PI-.51,12,Color("5d302d"),2.1,true)
	canvas.draw_circle(Vector2(0,29),12,INK,true,-1,true)
	canvas.draw_string(UI.font(800),Vector2(-12,35),str(seat),HORIZONTAL_ALIGNMENT_CENTER,24,16,Color.WHITE)
	canvas.draw_set_transform(Vector2.ZERO)
