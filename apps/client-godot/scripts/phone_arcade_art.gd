extends Control
## The previews and the playing surface draw the same seeded world.
const UI=preload("res://scripts/atlas_ui.gd")
const COLORS:=[Color("f99b53"),Color("63decb"),Color("e9799d"),Color("9c9aff")]
const NIGHT:=Color("102038")
const SUN:=Color("ffda81")
const ICE:=Color("97f3de")
const PAPER:=Color("fff6d8")
const FIELD:=Vector2(600,360)
var run
var aim:=15
var fraction:=1.
var face:Font=UI.font(790)
var crypt

func _ready() -> void:
	clip_contents=true
	mouse_filter=MOUSE_FILTER_IGNORE
	if run and run.mode==3:
		crypt=preload("res://scripts/salt_crypt_art.gd").new()
		crypt.run=run
		crypt.show_behind_parent=true
		crypt.mouse_filter=MOUSE_FILTER_IGNORE
		add_child(crypt)
		crypt.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _draw() -> void:
	if not run:return
	draw_set_transform(Vector2.ZERO,0,size/FIELD)
	match run.mode:
		0:_kite()
		1:_kiln()
		2:_pearl()
		3:_crypt()

func _tag(center:Vector2,s:String,pt:int,tint:Color) -> void:
	draw_string(face,center-Vector2(95,0),s,HORIZONTAL_ALIGNMENT_CENTER,190,pt,tint)

func _sky(top:Color,low:Color) -> void:
	for i in 20:draw_rect(Rect2(0,18*i,600,18),top.lerp(low,i/19.))

func _gem(center:Vector2,w:float,h:float,c:Color) -> void:
	draw_colored_polygon(PackedVector2Array([center+Vector2.UP*h,center+Vector2.RIGHT*w,center+Vector2.DOWN*h,center+Vector2.LEFT*w]),c)

func _glow(center:Vector2,r:float,tint:Color) -> void:
	draw_circle(center,r*2,Color(tint,.11))
	draw_circle(center,r*1.5,Color(tint,.24))
	draw_circle(center,r,tint)

func _kite() -> void:
	var scroll:=lerpf(run.previous_scroll,run.scroll,fraction)
	var frames:float=run.ticks-1.+fraction
	var vertical:=lerpf(run.previous_dy,run.dy,fraction)
	_sky(Color("394979"),Color("ffc393"))
	_glow(Vector2(488,92),47,SUN)
	for i in 6:
		var p:=Vector2(690-fmod(154*i+scroll*.21,798),38+fmod(79*i,202))
		for j in 4:draw_circle(p+Vector2(j*21,6 if j%2 else 0),22-j,Color("ffe6d128"))
	for i in 14:
		var x:float=i*54-fmod(scroll*.32,54)
		var h:float=32+fposmod((i+floori(scroll*.32/54.))*47,96)
		draw_rect(Rect2(x,360-h,53,h),Color("67506c"))
		for j in 3:draw_rect(Rect2(x+7+j*14,372-h,6,11),Color("ecab83"))
	for tower in run.towers:
		var t:Vector2=Vector2(tower)+Vector2.RIGHT*(run.scroll-scroll)
		if t.x>630:continue
		var gap:int=run.gap()
		for top in [true,false]:
			var y:int=int(t.y)+(-gap if top else gap)
			var start:int=0 if top else y
			var h:int=y if top else 360-y
			draw_rect(Rect2(t.x-18,start,36,h),NIGHT)
			draw_rect(Rect2(t.x-14,start,6,h),Color("36566c"))
			draw_rect(Rect2(t.x-24,y-10 if top else y,48,10),Color("53cbbf"))
			draw_rect(Rect2(t.x-20,y-4 if top else y,40,4),ICE)
		if t.x>=105:
			_glow(t,9,SUN)
			_gem(t,4,8,PAPER)
	var p:=Vector2(105,lerpf(run.previous_y,run.y,fraction))
	var last:=p
	for j in 8:
		var q:=p+Vector2(-8*(j+1),sin(frames*.4-j*.8)*6-vertical*j*.4)
		draw_line(last,q,SUN,2)
		if j%3==1:_gem(q,6,4,Color("ff8060"))
		last=q
	if run.shield or run.grace>0:draw_circle(p,24,ICE if run.grace>0 else Color("92f8db8c"),false,2)
	_gem(p,20,15,Color("ff6b42"))
	draw_colored_polygon(PackedVector2Array([p-Vector2(0,15),p+Vector2(20,0),p-Vector2(20,0)]),PAPER)
	draw_line(p-Vector2(0,15),p+Vector2(0,15),SUN,2)
	_gem(p,6,5,NIGHT)

func _glass(p:Vector2,index:int) -> void:
	var c:Color=COLORS[index-1]
	draw_rect(Rect2(p-Vector2(13,13),Vector2(26,26)),c.darkened(.48))
	draw_rect(Rect2(p-Vector2(12,12),Vector2(24,21)),c)
	draw_line(p+Vector2(-10,-10),p+Vector2(9,-10),c.lightened(.55),2)
	match index:
		1:_gem(p,6,7,NIGHT)
		2:draw_circle(p,6,NIGHT,false,3)
		3:
			draw_line(p-Vector2(6,0),p+Vector2(6,0),NIGHT,3)
			draw_line(p-Vector2(0,6),p+Vector2(0,6),NIGHT,3)
		4:draw_rect(Rect2(p-Vector2(5,5),Vector2(10,10)),NIGHT,false,3)

func _kiln() -> void:
	_sky(Color("19283d"),Color("643e53"))
	for x in [58,541]:
		for y in 10:
			_gem(Vector2(x,22+y*36),32,17,Color("ffffff0a"))
	draw_rect(Rect2(183,8,234,344),Color("fdc482"))
	draw_rect(Rect2(186,10,228,340),NIGHT)
	var origin:=Vector2(202,26)
	for i in 96:
		var p:=origin+Vector2(i%8,floori(i/8.))*28
		draw_rect(Rect2(p-Vector2(13,13),Vector2(26,26)),Color("25314a"))
		if run.grid[i]:_glass(p,run.grid[i])
		if run.lit_until>=run.ticks and run.flashes.has(i):_glow(p,(run.lit_until-run.ticks)*2+1,PAPER)
	var shadow:int=run.y
	while run.valid(run.x,shadow+1,run.rot):shadow+=1
	for i in run.pair.size():
		var delta:Vector2=Vector2(run.DIRECTIONS[run.rot])*i
		var p:=origin+(Vector2(run.x,shadow)+delta)*28
		draw_rect(Rect2(p-Vector2(12,12),Vector2(24,24)),COLORS[run.pair[i]-1],false,2)
		_glass(origin+(Vector2(run.x,run.y)+delta)*28,run.pair[i])
	for i in run.upcoming.size():
		_glass(Vector2(508+(i-(run.upcoming.size()-1)*.5)*28,137),run.upcoming[i])
	_tag(Vector2(508,101),"NEXT",17,SUN)
	_tag(Vector2(90,141),"PERK IN",16,SUN)
	_tag(Vector2(90,187),str(6-run.placed%6),36,PAPER)
	_tag(Vector2(90,218),"drops",16,PAPER)
	_tag(Vector2(505,240),"Match 4+",19,ICE)
	_tag(Vector2(505,266),"side by side",17,PAPER)

func _pearl() -> void:
	_sky(Color("105e73"),NIGHT)
	for i in 16:
		var p:=Vector2((i*79)%600,365-fmod(i*47+(run.clock+fraction-1.)*.7,380))
		draw_circle(p,12+i%7,Color("ffffff16"),false,2)
	for peg in run.pegs:
		var goal:bool=run.orange.has(peg)
		if goal:_glow(peg,9,Color("ffab36"))
		draw_circle(peg,13,Color("ffdc85") if goal else Color("021f37"))
		draw_circle(peg,11,Color("ff7019") if goal else Color("4cc9b5"))
		if goal:_gem(peg,5,7,Color("ffeb96"))
		else:draw_circle(peg,7,Color("13728b"))
		draw_circle(Vector2(peg)+Vector2(-3,-4),3,PAPER)
	if run.lit_until>=run.ticks:_glow(run.sparkle,2*(run.lit_until-run.ticks)+1,SUN)
	if not run.age:
		var p:=Vector2i(300,26)
		for i in range(1,25):
			p+=Vector2i(aim-15,4+floori(i/3.))
			var hit:=false
			for peg in run.pegs:
				if p.distance_squared_to(peg)<=400:
					hit=true
					break
			if hit:
				draw_circle(p,10,SUN,false,2)
				break
			if i%2:draw_circle(p,2,SUN)
	else:
		for i in run.trail.size():draw_circle(run.trail[i],i+1,Color("ffde875c"))
	var pearl:=Vector2(run.x,run.y)
	if run.age and run.trail:pearl=run.trail.back().lerp(pearl,fraction)
	_glow(pearl,8,SUN)
	draw_circle(pearl-Vector2(2,3),3,PAPER)
	var left:=lerpf(run.previous_net,run.net(),fraction)-42.-float(run.wide)
	var width:int=84+run.wide*2
	draw_rect(Rect2(left,348,width,12),Color("c77b55"))
	draw_rect(Rect2(left-3,346,width+6,4),SUN)

func _crypt() -> void:
	crypt.animate(self,run,fraction)
