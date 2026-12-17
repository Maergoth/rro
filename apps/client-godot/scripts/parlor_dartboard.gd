extends Node2D
## The wire positions in millimetres define both the picture and the hit test.
const UI=preload("res://scripts/atlas_ui.gd")
const CENTER:=Vector2(362,360)
const MM:=1.5
const BEDS:=[20,1,18,4,13,6,10,15,2,17,3,19,7,16,8,11,14,9,12,5]
const WIRES:=[6.35,15.9,99.,107.,162.,170.]
const CREAM:=Color("f0d8ad")
const DARK:=Color("172031")
const RED:=Color("d54933")
const GREEN:=Color("119074")
const BRASS:=Color("dca866")
const GAP:=TAU/20.
const BLACK:=Color("080f19")

# Base value in the low two digits, extra multipliers in the hundreds.
static func bed(point:Vector2) -> int:
	var p:=(point-CENTER)/MM
	var r:=p.length()
	if r>WIRES[5]:return 0
	if r<=WIRES[0]:return 125
	if r<=WIRES[1]:return 25
	var n:int=BEDS[posmod(roundi((p.angle()+PI*.5)/GAP),20)]
	if r>=WIRES[4]:return 100+n
	if r>=WIRES[2] and r<=WIRES[3]:return 200+n
	return n

static func score(id:int) -> int:
	return (id%100)*(1+floori(id*.01))

static func mark(id:int) -> String:
	if id==0:return "Miss"
	if id==25:return "Outer bull"
	if id==125:return "Bull"
	return ("T" if id>=200 else "D" if id>=100 else "")+str(id%100)

static func ring_point(angle:float,r:float) -> Vector2:
	return CENTER+Vector2.from_angle(angle)*r

func wedge(angle:float,inside:float,outside:float,tint:Color) -> void:
	var polygon:=PackedVector2Array()
	for step in 9:polygon.append(ring_point(angle+GAP*(step*.125-.5),outside*MM))
	for step in 9:polygon.append(ring_point(angle+GAP*(.5-step*.125),inside*MM))
	draw_colored_polygon(polygon,tint)

func hoop(radius:float,tint:Color,width:float) -> void:
	draw_arc(CENTER,radius,0,TAU,144,tint,width,true)

func rivet(p:Vector2) -> void:
	draw_circle(p+Vector2(0,2),5.7,BLACK,true,-1,true)
	draw_circle(p,4.6,BRASS,true,-1,true)
	draw_line(p-Vector2(2.7,1.9),p+Vector2(2.7,1.9),Color("603424"),1.3,true)
	draw_arc(p,3.4,3.1,5.52,10,Color("fff1cb"),1.,true)

func _draw() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=23860
	# Paneled walnut surround, laid up in vertical staves. No animation
	# or physics redraws this underlay during a throw.
	draw_rect(Rect2(0,0,1280,720),Color("261d21"))
	for i in 16:
		var tone:=Color("55302a").lightened(rng.randf_range(-.09,.038))
		draw_rect(Rect2(80*i+1,0,78,720),tone)
		draw_line(Vector2(80*i+2,0),Vector2(80*i+2,720),Color("cd885370"),2.)
		for fiber in 34:
			var x:=i*80+rng.randf_range(3.,77.)
			var y:=rng.randf_range(-170.,700.)
			draw_line(Vector2(x,y),Vector2(x+rng.randf_range(-2,2),y+rng.randf_range(22.,260.)),
				Color("26161d38") if fiber%2 else Color("fcc97312"),rng.randf_range(.6,2.4))
	for i in 16:
		draw_rect(Rect2(0,720-i*12.,1280,12),Color(BLACK,.025*(16-i)))
	for side in [0.,1.]:
		for q in [19.,700.]:
			var loc:=Vector2(23.+side*678,q)
			draw_line(loc,loc+Vector2(111.-222*side,0),BRASS,1.2,true)
			draw_line(loc,loc+Vector2(0,119. if q<100. else -119.),BRASS,1.2,true)
			rivet(loc)
	for i in 9:draw_circle(CENTER+Vector2(4,12),348.-i*2.,Color("080e1980") if i==8 else Color("080e1920"),true,-1,true)
	for spec in [[338.,BLACK],[334.,BRASS],[331.,Color("432d2b")],[326.,Color("8e4d38")],[318.,Color("4e2825")],[313.,BRASS],[310.,BLACK]]:
		draw_circle(CENTER,spec[0],spec[1],true,-1,true)
	draw_arc(CENTER,333.,-2.95,-.64,100,Color("ffdda3"),1.9,true)
	draw_arc(CENTER,316.,-3.12,-.35,100,Color("efa653"),1.7,true)
	var font:=UI.font(760)
	for index in 20:
		var angle:=GAP*index-PI*.5
		var alternating:bool=index%2!=0
		wedge(angle,WIRES[1],WIRES[5],CREAM if alternating else DARK)
		for k in [2,4]:wedge(angle,WIRES[k],WIRES[k+1],GREEN if alternating else RED)
		var pos:=ring_point(angle,282.)
		var digit:=str(BEDS[index])
		var length:=font.get_string_size(digit,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x
		draw_string(font,pos+Vector2(-length*.5,10.),digit,HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color("f6e3c9"))
		if index%2==1:rivet(ring_point(angle+GAP*.5,323.))
		draw_line(ring_point(angle+GAP*.5,295.),ring_point(angle+GAP*.5,301.),Color("956b4b"),1.5,true)
	draw_circle(CENTER,WIRES[1]*MM,GREEN)
	draw_circle(CENTER,WIRES[0]*MM,RED)
	# Short radial sisal fibres under raised nickel wiring.
	for i in 1700:
		var d:=Vector2.from_angle(rng.randf_range(-PI,PI))
		var at:=CENTER+d*sqrt(rng.randf())*252.
		draw_line(at,at+d*rng.randf_range(1.5,3.8),Color("491f172f") if i%2 else Color("ffe6bd37"),1.)
	for r in WIRES:
		hoop(r*MM+1.,Color("241b21af"),2.6)
		hoop(r*MM,Color("decda9"),1.1)
	for i in 20:
		var dir:=Vector2.from_angle(GAP*(i+.5))
		var a:Vector2=CENTER+dir*WIRES[1]*MM
		var b:Vector2=CENTER+dir*(WIRES[5]*MM+6.)
		draw_line(a+Vector2(.6,.95),b+Vector2(.6,.95),Color("141321c1"),2.3,true)
		draw_line(a,b,Color("daccad"),1.1,true)
	hoop(263.,Color("a48051"),1.)
	hoop(301.,Color("886441"),1.)
