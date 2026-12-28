extends RefCounted
## Shared drag destination. The icon never accepts a click on its own.
const INK:=Color("0b2735ec")
const PAPER:=Color("fff2d3")
const MINT:=Color("96f7d8")

static func hit(rect:Rect2,at:Vector2) -> bool:
	return rect.has_area() and at.distance_squared_to(rect.get_center())<=rect.size.x*rect.size.x*.25

static func draw(view:Control,rect:Rect2,face:Font,hover:bool) -> void:
	var p:=rect.get_center()
	var r:=rect.size.x*.5
	var ink:=MINT if hover else PAPER
	view.draw_circle(p,r,Color("086962") if hover else INK,true,-1,true)
	view.draw_circle(p,r,ink,false,3. if hover else 1.8,true)
	# Open palm, a shorter little finger, thumb and cuff.
	var palm:=p-Vector2(0,r*.13)
	var unit:=r/48.
	view.draw_circle(palm,15.5*unit,ink,true,-1,true)
	for i in 5:
		var origin:=palm+Vector2(i*8-12,-3)*unit
		var tip:=origin+Vector2((i-1.5)*1.6,[-18,-24,-21,-15,0][i])*unit
		if i==4:
			origin=palm+Vector2(-9,6)*unit
			tip=palm+Vector2(-23,-7)*unit
		view.draw_line(origin,tip,ink,6.5*unit,true)
		view.draw_circle(tip,3.25*unit,ink,true,-1,true)
	view.draw_line(palm+Vector2(-10,14)*unit,palm+Vector2(10,14)*unit,ink,6.*unit,true)
	view.draw_string(face,p+Vector2(-r,r*.68),"Carry",HORIZONTAL_ALIGNMENT_CENTER,2.*r,roundi(unit*17.),ink)
