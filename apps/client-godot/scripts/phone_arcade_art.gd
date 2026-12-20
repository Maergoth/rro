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
var face:Font=UI.font(790)

func _ready() -> void:
	clip_contents=true
	mouse_filter=MOUSE_FILTER_IGNORE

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
	_sky(Color("394979"),Color("ffc393"))
	_glow(Vector2(488,92),47,SUN)
	for i in 6:
		var p:=Vector2(690-fmod(154*i+run.scroll*.21,798),38+fmod(79*i,202))
		for j in 4:draw_circle(p+Vector2(j*21,6 if j%2 else 0),22-j,Color("ffe6d128"))
	for i in 14:
		var x:=i*54-fmod(run.scroll*.32,54)
		var h:float=32+fmod(i*47,96)
		draw_rect(Rect2(x,360-h,53,h),Color("67506c"))
		for j in 3:draw_rect(Rect2(x+7+j*14,372-h,6,11),Color("ecab83"))
	for t in run.towers:
		if t.x>630:continue
		var gap:int=run.gap()
		for top in [true,false]:
			var y:int=t.y+(-gap if top else gap)
			var start:int=0 if top else y
			var h:int=y if top else 360-y
			draw_rect(Rect2(t.x-18,start,36,h),NIGHT)
			draw_rect(Rect2(t.x-14,start,6,h),Color("36566c"))
			draw_rect(Rect2(t.x-24,y-10 if top else y,48,10),Color("53cbbf"))
			draw_rect(Rect2(t.x-20,y-4 if top else y,40,4),ICE)
		if t.x>=105:
			_glow(t,9,SUN)
			_gem(t,4,8,PAPER)
	var p:=Vector2(105,run.y)
	var last:=p
	for j in 8:
		var q:=p+Vector2(-8*(j+1),sin(run.ticks*.4-j*.8)*6-run.dy*j*.4)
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
	for i in 2:
		var delta:=Vector2(run.DIRECTIONS[run.rot])*i
		var p:=origin+(Vector2(run.x,shadow)+delta)*28
		draw_rect(Rect2(p-Vector2(12,12),Vector2(24,24)),COLORS[run.pair[i]-1],false,2)
		_glass(origin+(Vector2(run.x,run.y)+delta)*28,run.pair[i])
		_glass(Vector2(494+i*28,137),run.upcoming[i])
	_tag(Vector2(508,101),"NEXT",17,SUN)
	_tag(Vector2(90,141),"PERK IN",16,SUN)
	_tag(Vector2(90,187),str(6-run.placed%6),36,PAPER)
	_tag(Vector2(90,218),"drops",16,PAPER)
	_tag(Vector2(505,240),"Match 4+",19,ICE)
	_tag(Vector2(505,266),"side by side",17,PAPER)

func _pearl() -> void:
	_sky(Color("105e73"),NIGHT)
	for i in 16:
		var p:=Vector2((i*79)%600,365-fmod(i*47+run.clock*.7,380))
		draw_circle(p,12+i%7,Color("ffffff16"),false,2)
	for peg in run.pegs:
		draw_circle(peg,13,Color("021f37"))
		draw_circle(peg,11,Color("4cc9b5"))
		draw_circle(peg,7,Color("13728b"))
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
	_glow(pearl,8,SUN)
	draw_circle(pearl-Vector2(2,3),3,PAPER)
	var left:int=run.net()-42-run.wide
	var width:int=84+run.wide*2
	draw_rect(Rect2(left,348,width,12),Color("c77b55"))
	draw_rect(Rect2(left-3,346,width+6,4),SUN)

func _crypt() -> void:
	draw_rect(Rect2(Vector2.ZERO,FIELD),Color("13192e"))
	for i in 9:
		for j in 15:
			draw_rect(Rect2(j*40+1,i*40+1,38,38),Color("26324a") if (i+j)%2 else Color("222c42"))
	for p in [Vector2(42,42),Vector2(558,42),Vector2(42,318),Vector2(558,318)]:
		draw_rect(Rect2(p-Vector2(6,0),Vector2(12,17)),NIGHT)
		_glow(p,6+sin(run.ticks*.51),Color("ff9954"))
		_gem(p,4,9,SUN)
	var hero:=Vector2(run.hero)
	if run.hero!=run.target:
		draw_circle(run.target,9,ICE,false,2)
		draw_line(hero,run.target,Color("87efcb4a"),1)
	draw_circle(hero,run.reach,Color("81e6e240"),false,1)
	if run.cooldown>82:
		var wave:float=(91-run.cooldown)/8.
		draw_circle(hero,155*wave,Color(ICE,.55*(1.-wave)))
		draw_circle(hero,155*wave,ICE,false,3)
	for e in run.enemies:
		var p:=Vector2(e.at)
		var r:=20 if e.boss else 12
		draw_circle(p+Vector2(0,4),r+1,NIGHT)
		draw_circle(p,r,Color("eb795d") if e.boss else Color("9f78eb"))
		_gem(p+Vector2(-r*.65,-r*.7),5,11,SUN if e.boss else Color("d3abff"))
		_gem(p+Vector2(r*.65,-r*.7),5,11,SUN if e.boss else Color("d3abff"))
		draw_circle(p,r*.68,NIGHT)
		for dx in [-4,4]:draw_circle(p+Vector2(dx,0),2,SUN)
		draw_rect(Rect2(p.x-r,p.y-r-8,2*r,3),NIGHT)
		draw_rect(Rect2(p.x-r,p.y-r-8,2*r*float(e.hp)/e.max,3),Color("ff735f"))
	if run.strike>6:draw_line(hero,run.bolt,ICE,run.strike-5)
	draw_circle(hero,17,Color("f78c6e") if run.hurt>12 else ICE)
	draw_circle(hero,12,Color("196777"))
	_gem(hero,9,12,PAPER)
	draw_line(hero+Vector2(10,13),hero+Vector2(18,-8),SUN,4)
	_glow(hero+Vector2(18,-8),4,ICE)
