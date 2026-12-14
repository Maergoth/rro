extends Control
## Shared menu and order-pad artwork. The plate fits a square of any size.
var dish: String:
	set(value):
		dish=value
		queue_redraw()

func _init() -> void:
	mouse_filter=MOUSE_FILTER_IGNORE

func _draw() -> void:
	var zoom:=minf(size.x,size.y)/100.
	if zoom<=0.:return
	draw_set_transform(size/2.,0,Vector2.ONE*zoom)
	draw_circle(Vector2(1,3),48,Color("143e5b26"),true,-1,true)
	draw_circle(Vector2.ZERO,48,Color.WHITE,true,-1,true)
	draw_arc(Vector2.ZERO,43,0,TAU,72,Color("67b7bb"),2,true)
	draw_circle(Vector2.ZERO,36,Color("e2eff0"),true,-1,true)
	serving(self,dish,size/2.,zoom)

static func serving(canvas: CanvasItem,kind: String,center: Vector2,scale_factor: float) -> void:
	canvas.draw_set_transform(center,0,Vector2.ONE*scale_factor)
	match kind:
		"fries","Fries":
			for i in 13:
				var mid:=Vector2.from_angle(i*2.4)*sqrt(float(i+1))*4.85
				var tilt:=.7*sin(i*4.8)+.33*cos(i*3.9)
				var v:=Vector2.from_angle(tilt-PI*.5)*(15.+i%5)
				var n:=v.normalized().orthogonal()
				var p:=PackedVector2Array([mid-v-n*3.5,mid+v-n*3.5,mid+v+n*3.5,mid-v+n*3.5])
				canvas.draw_colored_polygon(p,Color("ffbe44") if i%3 else Color("efa037"))
				p.append(p[0])
				canvas.draw_polyline(p,Color("98521c"),1.25,true)
				canvas.draw_line(mid-v+n*1.8,mid+v+n*1.8,Color("ffea8b"),1.7,true)
		"tomato":
			canvas.draw_circle(Vector2(0,2),31,Color("8d2622"),true,-1,true)
			canvas.draw_circle(Vector2.ZERO,29,Color("f95a32"),true,-1,true)
			for i in 5:
				var v:=Vector2.from_angle(i*TAU/5)
				canvas.draw_line(Vector2.ZERO,v*25.,Color("ffad57"),3.8,true)
				canvas.draw_circle(v.rotated(.58)*17.,4.3,Color("b63819"),true,-1,true)
			for i in [-1,0,1]:
				canvas.draw_line(Vector2(i*13-6,-19),Vector2(i*13+6,19),Color("702c1a"),3.2,true)
			for i in 3:
				canvas.draw_circle(Vector2(18+sin(i*2.)*7,-20+cos(i*2.)*6),5.7,Color("488437"),true,-1,true)
		"garden","salad","Side salad":
			for i in 30:
				var p:=Vector2.from_angle(i*2.4)*(26.-i*.78)
				var tip:=Vector2.from_angle(i*1.6)*9.
				var side:=tip.orthogonal()*.8
				canvas.draw_colored_polygon(PackedVector2Array([p+tip,p+side,p-tip,p-side]),[Color("4c893f"),Color("a8cf4c"),Color("73aa45")][i%3])
				canvas.draw_line(p-tip,p+tip,Color("386837"),1.2,true)
			for p in [Vector2(-18,-11),Vector2(10,-14),Vector2(1,12),Vector2(22,8)]:
				canvas.draw_circle(p,5.8,Color("9f3926"),true,-1,true)
				canvas.draw_circle(p-Vector2(0,.9),5.3,Color("ee5433"),true,-1,true)
				canvas.draw_circle(p-Vector2(2.,2.),2.,Color("ff9f66"),true,-1,true)
			if kind=="garden":
				for p in [Vector2(-19,-16),Vector2(4,3),Vector2(20,21)]:
					canvas.draw_circle(p,8,Color("376132"),true,-1,true)
					canvas.draw_circle(p,6.3,Color("e1ef94"),true,-1,true)
					canvas.draw_circle(p,3.4,Color("aad166"),true,-1,true)
				for p in [Vector2(17,-12),Vector2(-11,19),Vector2(-1,-17)]:
					canvas.draw_arc(p,7,.3,5.75,19,Color("c071ab"),3.4,true)
					canvas.draw_arc(p,6,.3,5.75,19,Color("ffe2ef"),1.4,true)
		"cake":
			# A cut wedge. Keep the ganache edge and cream layers legible at 48px.
			for layer in [[25,"48222a"],[21,"844333"],[14,"ffd5a6"],[10,"6b302c"],[3,"a8603e"],[-1,"57251f"]]:
				var y: int=layer[0]
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(-28,y-13),Vector2(29,y),
					Vector2(29,y+7),Vector2(13,y+11),Vector2(-28,y-2)]),Color(layer[1]))
			var cap:=PackedVector2Array([Vector2(-28,-14),Vector2(16,-23),Vector2(24,-20),Vector2(29,-11),Vector2(29,6)])
			canvas.draw_colored_polygon(cap,Color("71362b"))
			canvas.draw_line(cap[0],cap[4],Color("412128"),3.,true)
			canvas.draw_line(Vector2(-19,-14),Vector2(13,-20),Color("c88253"),2.5,true)
			for i in 3:
				canvas.draw_line(Vector2(i*8-8,-14-i*1.6),Vector2(i*8-13,-11+i*3.1),Color("ffd8af"),2.,true)
			canvas.draw_circle(Vector2(12,-16),9,Color("ffebcc"),true,-1,true)
			canvas.draw_circle(Vector2(12,-20),7.3,Color("bc2345"),true,-1,true)
			canvas.draw_circle(Vector2(10,-22),2.5,Color("ff916e"),true,-1,true)
			canvas.draw_line(Vector2(11,-26),Vector2(15,-32),Color("4c7b39"),2.7,true)
		"sundae":
			canvas.draw_line(Vector2(0,10),Vector2(0,30),Color("28557c"),5.,true)
			canvas.draw_line(Vector2(-15,30),Vector2(15,30),Color("28557c"),3.7,true)
			canvas.draw_line(Vector2(15,-5),Vector2(25,-30),Color("a25721"),8.,true)
			canvas.draw_line(Vector2(15,-5),Vector2(25,-30),Color("fdae45"),5.,true)
			for scoop in [[-13,-7,"f28799"],[13,-8,"884637"],[1,-16,"ffdf9a"]]:
				var p:=Vector2(scoop[0],scoop[1])
				canvas.draw_circle(p,14.3,Color("7d3141"),true,-1,true)
				canvas.draw_circle(p,12.6,Color(scoop[2]),true,-1,true)
				canvas.draw_arc(p,8.,3.2,4.55,12,Color("fff7da"),3.,true)
			var bowl:=PackedVector2Array([Vector2(-29,-1),Vector2(29,-1),Vector2(21,13),Vector2(5,22),Vector2(-5,22),Vector2(-21,13),Vector2(-29,-1)])
			canvas.draw_colored_polygon(bowl.slice(0,6),Color("8ee3e5"))
			canvas.draw_polyline(bowl,Color("22506c"),2.7,true)
			canvas.draw_line(Vector2(-18,3),Vector2(-10,12),Color.WHITE,3.,true)
			for i in 4:
				var p:=Vector2(-13+8*i,sin(i*2.)*3.)
				canvas.draw_circle(p,5,Color("bf1749"),true,-1,true)
				canvas.draw_circle(p-Vector2(1,1),1.7,Color("ff8293"),true,-1,true)
			canvas.draw_circle(Vector2(-1,-30),6,Color("c7253a"),true,-1,true)
			canvas.draw_circle(Vector2(-3,-32),2.,Color("ffb68d"),true,-1,true)
		"potatoes","Roasted potatoes":
			for i in 8:
				var p:=Vector2.from_angle(i*TAU/7.)*(21. if i<7 else 0.)
				var edge:=PackedVector2Array()
				for j in 6:edge.append(p+Vector2.from_angle(i+j*PI/3.)*(10.+2.*sin(i+j)))
				canvas.draw_colored_polygon(edge,Color("b46327"))
				canvas.draw_colored_polygon(PackedVector2Array([edge[0],edge[1],edge[2],edge[3],p]),Color("ffcf73"))
				edge.append(edge[0])
				canvas.draw_polyline(edge,Color("854426"),1.6,true)
				canvas.draw_line(p-Vector2(2,2),p+Vector2(2,1),Color("477443"),2.,true)
				canvas.draw_circle(p+Vector2(3,-4),1.3,Color("6d4427"))
		"vegetables","Seasonal vegetables":
			for i in 17:
				var p:=Vector2.from_angle(i*2.4)*(25.-i*1.25)
				var v:=Vector2.from_angle(i*1.7)*8.
				match i%3:
					0:
						canvas.draw_line(p-v,p+v,Color("b8441f"),9.,true)
						canvas.draw_line(p-v,p+v,Color("f28c2a"),6.,true)
					1:
						canvas.draw_line(p-v,p+v,Color("a2ba48"),5.,true)
						for j in 3:
							var leaf:=p+v+Vector2.from_angle(j*TAU/3.)*4.
							canvas.draw_circle(leaf,5.8,Color("356337"),true,-1,true)
							canvas.draw_circle(leaf-Vector2(0,1.8),4.8,Color("68a644"),true,-1,true)
					2:
						canvas.draw_circle(p,8,Color("36845f"),true,-1,true)
						canvas.draw_circle(p,5.6,Color("ffdc80"),true,-1,true)
						canvas.draw_circle(p,2.3,Color("bd8e30"),true,-1,true)
	canvas.draw_set_transform(Vector2.ZERO)
