extends Control
## Lightweight property illustrations. Browsing never opens an interior viewport.
const Tower=preload("res://scripts/city_tower.gd")
var kind:String
var level_count:=0
var scheme:Array=[]
const GRASS:=Color("8bd286")
const TRIM:=Color("fff5d3")
const GLASS:=Color("377496")
const ROOF:=Color("39678a")

static func place(parent:Control,bounds:Rect2,listing:Dictionary) -> void:
	var art:=new()
	art.kind=listing.get("listingId",listing.get("id",""))
	var site=listing.get("parcel")
	if site and site.get("tower",false):
		art.level_count=int(site.get("stories",listing.get("stories",2)))
		art.scheme=Tower.KEY[posmod(hash(site.id),Tower.KEY.size())]
	art.mouse_filter=MOUSE_FILTER_IGNORE
	parent.add_child(art)
	art.position=bounds.position
	art.size=bounds.size

func point(x:float,z:float,y:float=0.) -> Vector2:
	return Vector2(82+9*x-8*z,38+4*x+4*z-y)

func face(points:PackedVector2Array,color:Color) -> void:
	draw_colored_polygon(points,color)
	points.append(points[0])
	draw_polyline(points,color,.65,true)

func box(x:float,z:float,w:float,d:float,h:float,color:Color,y:=0.) -> void:
	var a:=point(x,z+d,y+h)
	var b:=point(x+w,z+d,y+h)
	var c:=point(x+w,z,y+h)
	var drop:=Vector2(0,h)
	if h>0:
		face([a,b,b+drop,a+drop],color.darkened(.08))
		face([b,c,c+drop,b+drop],color.darkened(.29))
	face([a,b,c,point(x,z,y+h)],color)

func tree(x:float,z:float,r:float) -> void:
	var center:=point(x,z,r*1.55)
	box(x-.15,z-.15,.3,.3,r*1.5,Color("8d6553"))
	draw_circle(center,r,Color("278f7d"),true,-1,true)
	draw_circle(center-Vector2(.15,.28)*r,.76*r,Color("49be80"),true,-1,true)
	draw_circle(center-Vector2(.3,.5)*r,.44*r,Color("94de80"),true,-1,true)

func wing(x:float,z:float,w:float,d:float,floors:int,paint:Color,roof:Color,peaked:bool,door:=true) -> void:
	var h:=floors*17.
	box(x,z,w,d,h,paint)
	for story in floors:
		var y:=story*17.
		var panes:=roundi(w/1.85)
		for i in panes:
			var left:=x+(i+.5)*w/panes-.54
			if door and i==floori(panes*.5) and story==0:
				box(left-.18,z+d,1.44,.16,13,TRIM)
				box(left,z+d+.18,1.08,.1,12,Color("994f3f"))
				box(left-.46,z+d+.1,2,.85,1.6,roof,13)
				draw_circle(point(left+.75,z+d+.33,5),.7,TRIM)
			else:
				box(left-.13,z+d,1.34,.11,9,TRIM,y+4)
				box(left,z+d+.14,1.08,.07,7,GLASS,y+5)
				box(left,z+d+.22,.44,.03,7,Color("7bcadd"),y+5)
		for i in floori(d/1.6):
			box(x+w,z+.45+i*1.6,.12,.88,8,GLASS,y+4)
		box(x-.1,z-.08,w+.2,d+.22,1.4,TRIM,y+16)
	if not peaked:
		box(x-.26,z-.26,w+.52,d+.52,2.7,roof,h+1.4)
		box(x+.42,z+.42,w-.84,d-.84,1,roof.lightened(.18),h+4.1)
		return
	var ridge:=point(x+w*.5,z+d+.36,h+15)
	var end:=point(x+w+.38,z+d+.36,h+1)
	var eave:=point(x+w+.38,z-.36,h+1)
	face([ridge,point(x-.38,z+d+.36,h+1),end],paint)
	face([ridge,end,eave,point(x+w*.5,z-.36,h+15)],roof)
	draw_polyline([point(x-.38,z+d+.36,h+1),ridge,end],roof.darkened(.24),3,true)
	draw_circle(point(x+w*.5,z+d+.36,h+6),2.6,GLASS,true,-1,true)

# These are isometric listing illustrations. Match the actual tower's
# palette, glazed stair core, upper windows and sheltered entrance.
func tower_box(p:Vector2,left:Vector2,right:Vector2,h:float,paint:Color) -> void:
	var lift:=Vector2.UP*h
	face([p,p+left,p+left+lift,p+lift],paint)
	face([p,p+right,p+right+lift,p+lift],paint.darkened(.22))
	var top:=p+lift
	face([top,top+left,top+left+right,top+right],paint.lightened(.18))

func draw_tower() -> void:
	var tile:=Color(scheme[0])
	var metal:=Color(scheme[1])
	var accent:=Color(scheme[2])
	var p:=Vector2(94.,111.)
	var w:=64.-level_count*1.55
	var left:=Vector2(-w,-w*.38)
	var right:=Vector2(w*.91,-w*.38)
	var h:=100.+left.y*2.
	var pitch:=h/level_count
	tower_box(p-(left+right)*.12,left*1.24,right*1.24,4.,Color("c4c4b8"))
	tower_box(p,left,right,h,tile)
	for i in level_count:
		var at:=p+Vector2.UP*(pitch*i)
		var sill:=at+Vector2.UP*pitch*.22
		var pane:=Vector2.UP*pitch*.59
		for edge:Vector2 in [left,right]:
			var tint:=metal if edge==left else metal.darkened(.24)
			for j in 3:
				var start:=sill+edge*(.064+j*.317)
				var end:=start+edge*.237
				var glass:=tint.lerp(Color("85d6db"),.21) if edge==left and j==1 else tint
				draw_colored_polygon([start,end,end+pane,start+pane],glass)
			draw_line(at,at+edge,tile.darkened(.26),.65,true)
	# Rooftop plant, core cap and the accent-colour canopy.
	var roof:=p+Vector2.UP*h
	tower_box(roof-(left+right)*.02,left*1.04,right*1.04,1.9,metal)
	tower_box(roof+left*.36+right*.26,left*.28,right*.36,6.,tile)
	tower_box(p+left*.03-right*.082+Vector2.UP*pitch*.77,left*.31,right*.12,2.2,accent)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO,0,size/Vector2(180,122))
	if level_count>0:
		draw_tower()
		return
	box(0,0,10,9,4,Color("57a883"),-5)
	box(0,0,10,9,1,GRASS,-1)
	tree(.85,2.3,9)
	tree(1.25,1.35,13)
	if kind!="plot":
		box(4.3,6,1.8,3,0,TRIM)
	match kind:
		"studio":
			wing(2,1.8,6,5,1,TRIM,Color("259b94"),false)
			box(3,2.5,1.8,1.6,4,Color("9fb3c0"),22)
		"loft":
			wing(1.6,1.5,6.8,5,2,Color("f3ac78"),ROOF,false)
			box(2.6,2.2,3.8,1.8,4,GLASS,39)
		"cottage","house":
			wing(2,1.45,6,5.2,1,TRIM,Color("ce624b"),true)
		"townhouse":
			wing(1.6,1.5,3.35,5,2,Color("edaa81"),ROOF,true,false)
			wing(4.95,1.5,3.35,5,2,Color("ffe3a1"),ROOF,true)
		"estate":
			wing(.8,1.7,8.4,3.9,2,TRIM,ROOF,false,false)
			wing(2.9,4,4.2,3.3,2,Color("f1b37c"),ROOF,true)
			box(3.4,7.4,3.2,.8,1.6,TRIM)
		"ranch":
			wing(.9,2.,8.2,4.4,1,Color("f1bf96"),Color("36766e"),true)
			box(1.,6.5,7.8,.91,1.3,TRIM)
			for x in [1.3,3.6,6.4,8.3]:box(x,7.1,.14,.17,11.,TRIM)
			box(.9,6.27,8.1,1.1,1.3,Color("36766e"),11.)
		"gallery":
			wing(1.2,1.55,7.6,4.8,2,Color("c97956"),Color("394a58"),false)
			box(1.9,2.05,5.4,1.6,4.3,GLASS,39.4)
			for n in 5:box(2.2+n*1.17,2.,.11,1.75,.4,TRIM,43.72)
			box(1.33,6.45,7.35,.93,1.5,Color("326868"),16.)
		"manor":
			wing(.92,1.45,8.16,4.7,2,TRIM,Color("465565"),false)
			for x in [.7,6.46]:wing(x,4.28,2.84,3.01,2,Color("e8cfb8"),ROOF,true,false)
			box(3.47,6.24,3.,1.02,2.,TRIM)
			for x in [3.71,6.11]:box(x,6.96,.25,.25,17.,TRIM)
			box(3.44,6.21,3.04,1.15,1.7,ROOF,17.)
		"plot":
			box(1.5,1.4,7,6,0,Color("ebd199"))
			for i in 8:draw_line(point(1.5+i,1.4),point(1.5+i,7.4),TRIM,1,true)
			for i in 7:draw_line(point(1.5,1.4+i),point(8.5,1.4+i),TRIM,1,true)
			box(5,7,.32,.32,21,ROOF)
			box(3.4,7,3.5,.3,12,Color("0d9185"),12)
			draw_polyline([point(4.2,7.4,17),point(5.2,7.4,22),point(6.2,7.4,17)],TRIM,2,true)
			box(4.65,7.36,1.1,.2,4,TRIM,14)
	tree(1.3,7.5,7.5)
	tree(9.2,4.1,10)
	tree(8.6,7.3,6.2)
	tree(7.7,7.8,4.8)
