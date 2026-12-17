extends "res://scripts/kitchen_games.gd"
## Uses the same press / drag / release handling as ingredient prep.
signal sliced
const GUIDE := Color("103e51")
const LIME := Color("c4ff99")
const MAPLE := Color("efba7f")
const LEVELS := [112.,200.,288.]
var protein := ""
var widths: Array = []
var inputs: Array = []

func load_cut(kind: String) -> void:
	protein=kind
	_game={"kind":"prep"}
	_done=kind.is_empty()
	stroke.clear()
	cuts.clear()
	inputs.clear()
	widths=[]
	hint=""
	clip_contents=true
	mouse_default_cursor_shape=CURSOR_ARROW if _done else CURSOR_CROSS
	queue_redraw()

# Interpolate between mouse events so even a fast swipe crossing the
# entire board in one frame is measured at exactly the same three heights.
func crossings() -> Array:
	if stroke[0].y>stroke[-1].y:stroke.reverse()
	if stroke[0].y>LEVELS[0] or stroke[-1].y<LEVELS[2]:return []
	var samples: Array=[]
	var segment:=1
	for y in LEVELS:
		while segment<stroke.size() and stroke[segment].y<y:segment+=1
		var a: Vector2=stroke[segment-1]
		var b: Vector2=stroke[segment]
		var x: float=b.x if a.y==b.y else remap(y,a.y,b.y,a.x,b.x)
		var u:=roundi((x-60.)/.9)
		if absi(u-200*(cuts.size()+1))>90:return []
		samples.append(u)
	return samples

func finish_slice() -> void:
	var points:=crossings()
	stroke.clear()
	if points.is_empty():
		hint="Swipe from one end of the highlighted line to the other."
		sliced.emit()
		return
	inputs.append(points)
	var path:=PackedVector2Array()
	for i in 3:path.append(Vector2(60.+points[i]*.9,LEVELS[i]))
	cuts.append(path)
	get_tree().call_group("rro_audio","play_effect","chop")
	_done=cuts.size()==4
	if _done:mouse_default_cursor_shape=CURSOR_ARROW
	sliced.emit()

func _wood() -> void:
	_box(Rect2(1,5,1018,395),Color("a56841"),36)
	_box(Rect2(1,0,1018,391),MAPLE,36)
	for i in 7:
		var y:=32.+i*54.
		_line(Vector2(9,y),Vector2(1010,y),Color("ac67352e"),2.)
		for j in 7:
			var x:=33.+posmod(j*141+i*47,865)
			_line(Vector2(x,y+9),Vector2(x+40+20*(j%4),y+9),Color("fff8c734"),3.)
			_line(Vector2(x+22,y+19),Vector2(x+75,y+19),Color("86432610"),2.)
	_box(Rect2(17,18,986,359),Color.TRANSPARENT,25,Color("ffd9a4"),3)
	_box(Rect2(17,15,986,359),Color.TRANSPARENT,25,Color("be7d4e"),3)

# Rounded ends, fat cap and a layer of shaded muscle. All three cuts
# occupy the same width so spacing does not depend on the selected protein.
func _edge(t: float,upper: bool) -> float:
	var tip:=maxf(0.,1.-minf(t,1.-t)*16.)
	var radius:=sqrt(1.-tip*tip)
	var side:=-1. if upper else 1.
	if protein=="patty":return 195.+side*radius*91.
	if protein=="medallion":return 198.+side*radius*(100.-22.*t+3.*sin(t*20.))+6.*sin(t*8.)
	return 195.+side*radius*(102.+4.*sin(19.*t)+5.*cos(12.*t))+5.*sin(t*14.)

func _layer(inset: float,dy: float,tint: Color,extra_top:=0.) -> void:
	var path:=PackedVector2Array()
	for upper in [true,false]:
		for i in 101:
			var t:=float(i if upper else 100-i)/100.
			if not upper and (i==0 or i==100):continue
			var y:=_edge(t,upper)
			y=lerpf(y,195.,inset*.012)+dy
			if upper:y+=extra_top*minf(1.,minf(t,1.-t)*18.)
			path.append(Vector2(60.+inset+t*(900.-2.*inset),y))
	draw_colored_polygon(path,tint)
	path.append(path[0])
	draw_polyline(path,tint,2,true)

func _meat() -> void:
	var color:=preload("res://scripts/protein_drawer.gd").raw_color(protein)
	_layer(-3.,24.,Color("a661424d"))
	_layer(-2.,15.,color.darkened(.5))
	_layer(0.,12.,color.darkened(.32))
	_layer(0.,0.,color.darkened(.48))
	_layer(3.,0.,Color("ffe2b6") if protein=="steak" else color.lerp(Color("fff8cf"),.62))
	_layer(8.,0.,color,17. if protein=="steak" else 0.)
	var rng:=RandomNumberGenerator.new()
	rng.seed=841
	if protein=="patty":
		for i in 475:
			var x:=rng.randf_range(89.,931.)
			var a:=Vector2(x,rng.randf_range(136.,253.))
			var b:=a+Vector2(rng.randf_range(-7.,10.),rng.randf_range(-10.,10.))
			_line(a,b,Color("92393785") if i%3 else Color("ffe1b699"),rng.randf_range(3.,7.))
		return
	for j in 3:
		var line:=PackedVector2Array()
		for i in 71:
			var t:=i/70.
			line.append(Vector2(104.+t*806.,148.+j*45.+10.*sin(t*13.+j*4.)+4.*sin(t*26.)))
		draw_polyline(line,Color("842d352c"),19.-j*4,true)
	for i in 56:
		var a:=Vector2(rng.randf_range(104.,882.),rng.randf_range(142.,237.))
		var b:=a+Vector2(rng.randf_range(12.,43.),rng.randf_range(-9.,11.))
		var fat:=Color("ffcd99bd") if i%3==0 else Color("ffad9078")
		_line(a,b,fat,2.+i%4)
		if i%3==0:_line(a.lerp(b,.63),b+Vector2(14,12),fat,2.5)
	if protein=="steak":
		var seam:=PackedVector2Array()
		for i in 86:
			var x:=95.+i*9.7
			seam.append(Vector2(x,234.+18.*sin(x*.013)+6.*sin(x*.025)))
		draw_polyline(seam,Color("ffcca1"),7.,true)
		draw_polyline(seam,Color("fff2cf"),2.,true)

func _draw_prep() -> void:
	_wood()
	if protein.is_empty():
		_box(Rect2(214,149,592,94),GUIDE,32)
		_text(Rect2(214,149,592,94),"No whole cuts in the walk-in",25,PAPER)
		return
	_meat()
	for i in 4:
		var x:=240.+i*180.
		if i<cuts.size():
			var path: PackedVector2Array=cuts[i].duplicate()
			path[0].y=_edge((path[0].x-60.)/900.,true)
			path[2].y=_edge((path[2].x-60.)/900.,false)+16.
			draw_polyline(path,Color("6d2a29"),13,true)
			draw_polyline(path,MAPLE,6,true)
			if widths.is_empty():
				_disk(Vector2(x,53),18,SEA)
				_text(Rect2(x-20,33,40,40),"✓",21,PAPER)
			continue
		var active:=i==cuts.size()
		var a:=Vector2(x,55)
		var b:=Vector2(x,342)
		_line(a,b,GUIDE if active else Color("4d221f55"),10 if active else 6)
		draw_dashed_line(a,b,LIME if active else Color("fff6deca"),4 if active else 3,12.,true,true)
		_disk(a,21 if active else 17,GUIDE if active else Color("89482f"))
		_text(Rect2(x-21,34,42,42),str(i+1),22,LIME if active else PAPER)
		_disk(b,15 if active else 9,GUIDE if active else Color("89482f"))
		_disk(b,9 if active else 5,LIME if active else PAPER)
	if stroke.size()>1:
		draw_polyline(stroke,GUIDE,9,true)
		draw_polyline(stroke,LIME,4,true)
		_disk(stroke[-1],7,PAPER)
	for i in widths.size():
		var rect:=Rect2(82+i*180,327,136,37)
		if widths[i]==null:
			_box(rect,Color("982e24"),19)
			_text(rect,"Discarded",18,PAPER)
			continue
		var pct:=int(widths[i])
		_box(rect,GUIDE if pct else SEA,19)
		var label:="Standard" if pct==0 else ("%d%% "%absi(pct))+("thinner" if pct<0 else "thicker")
		_text(rect,label,18,Color("ffdc9d") if pct>0 else PAPER)
