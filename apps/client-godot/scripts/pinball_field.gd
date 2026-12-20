extends Control
## Original coastal cabinet art. Static geometry is drawn once, using
## the same posts, rails and kickers as the collision solver.
const UI=preload("res://scripts/atlas_ui.gd")
const NIGHT:=Color("080f20")
const DARK:=Color("10223c")
const JADE:=Color("1c4a59")
const STEEL:=Color("435975")
const BLUE:=Color("4878ba")
const MINT:=Color("6ff1da")
const SKY:=Color("9ed5f7")
const CREAM:=Color("ffefcc")
const HOT:=Color("ff6d6e")
const GOLD:=Color("ffcb61")
const PURPLE:=Color("bb9bff")
const PEARLS:=[MINT,GOLD,HOT]
const AWARDS:=["","BUOY","BAY BONUS","SKILL SHOT","SLING","TARGET","BEACON LIT","JACKPOT"]
const UNDER:=Vector2(0,4)
const BOARD:=Rect2(355,9,566,702)
var machine
var bold:=UI.font(880)
var fine:=UI.font(590)
var display:=UI.font(900,true)
var tight:=UI.font(850,false,2)
var badge:=UI.box(Color("17334b"),Color("307680"),17,2)
var ready_lamp:=UI.box(GOLD,CREAM,17,2)
var fire_lamp:=UI.box(HOT,CREAM,17,2)
var key_down:=UI.box(MINT,CREAM,12,2)

func prepare(device) -> void:
	machine=device
	queue_redraw()

func text(canvas,x:float,y:float,caption:String,pt:int,tint:Color,font:Font=null) -> void:
	var face:=font if font else bold
	var pos:=Vector2(x-face.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x*.5,y)
	canvas.draw_string(face,pos,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,tint)

func panel(r:Rect2,bg:Color,stroke:Color,rad:=18,w:=2) -> void:
	draw_style_box(UI.box(bg,stroke,rad,w),r)

func ball(c,at:Vector2,r:float) -> void:
	c.draw_circle(at+UNDER,r+1,Color("020d22a8"),true,-1.,true)
	c.draw_circle(at,r,Color("182c4c"),true,-1.,true)
	c.draw_circle(at,r-1,SKY,true,-1.,true)
	c.draw_circle(at-Vector2(0,r*.13),r*.79,STEEL,true,-1.,true)
	c.draw_circle(at-Vector2(.1,.34)*r,r*.61,Color("d8f4ff"),true,-1.,true)
	c.draw_circle(at-Vector2(.30,.44)*r,r*.26,Color.WHITE,true,-1.,true)
	c.draw_arc(at,r*.78,.40,2.12,10,Color("6c98b4"),1.8,true)

func star(c,at:Vector2,r:float,tint:Color) -> void:
	if r<.5:return
	var shape:=PackedVector2Array()
	for i in 8:shape.append(at+Vector2.from_angle(PI*.25*i)*(r*.26 if i%2 else r))
	c.draw_colored_polygon(shape,tint)

func screw(p:Vector2) -> void:
	draw_circle(p,6,NIGHT)
	draw_circle(p,4.3,STEEL)
	draw_line(p-Vector2(2,2),p+Vector2(2,2),NIGHT,2,true)

func _draw() -> void:
	if not machine:return
	draw_rect(Rect2(Vector2.ZERO,size),NIGHT)
	for i in 51:
		var x:=32.*i
		draw_line(Vector2(x,0),Vector2(x-345.,720.),Color("0d192c"),9,true)
	for left in [25,939]:
		panel(Rect2(left,25,316,669),Color("142442"),STEEL,35,3)
		panel(Rect2(left+9,34,298,651),DARK,Color("213e5f"),29,1)
		for x in [left+27,left+288]:
			for y in [52,666]:screw(Vector2(x,y))
	panel(BOARD,STEEL,SKY,31,2)
	panel(BOARD.grow(-6),NIGHT,Color("8ec6d6"),27)
	panel(BOARD.grow(-14),Color("123c4b"),Color("1f6570"),20)
	for i in 16:
		var direction:=Vector2.from_angle(i*TAU/16.)
		var p:=Vector2(612,337)+direction*123.
		draw_line(p,p+98.*direction,Color("1d4854"),2,true)
	for i in 4:
		draw_arc(Vector2(612,259),95+52*i,0,TAU,72,JADE,2,true)
	for i in 20:
		var x:=427.+fposmod(i*147.3,373.)
		var y:=134.+fposmod(i*165.7,318.)
		star(self,Vector2(x,y),3.+i%5,Color("41697a"))
	# Painted harbour, rising sun and a striped lighthouse.
	harbor()
	text(self,183,249,"HIGH",61,NIGHT,display)
	text(self,183,245,"HIGH",61,CREAM,display)
	text(self,183,303,"TIDE",66,NIGHT,display)
	text(self,183,298,"TIDE",66,HOT,display)
	panel(Rect2(48,334,270,115),NIGHT,STEEL,18,2)
	text(self,183,363,"S C O R E",17,SKY,tight)
	text(self,184,494,"BEST THIS SESSION",14,SKY,tight)
	line_rule(64,304,550)
	text(self,183,589,"BALL",16,SKY,tight)
	text(self,1097,78,"LIGHT THE BAY",21,CREAM,tight)
	text(self,1097,162,"All three earn 2,500 and +1×",17,CREAM)
	text(self,1097,184,"Flips rotate the lit letters.",16,SKY,fine)
	text(self,1055,224,"MULTIPLIER",15,SKY,tight)
	line_rule(963,1229,246)
	line_rule(963,1229,393)
	text(self,1097,422,"FLIPPERS",16,SKY,tight)
	for i in 2:
		panel(Rect2(963+141*i,435,127,63),NIGHT,STEEL,12)
	text(self,1097,521,"A / D or arrow keys",16,SKY,fine)
	draw_launcher()
	for poly in machine.slings:
		draw_colored_polygon(poly,Color("182745"))
		draw_polyline(poly,Color("d65178"),12.,true)
		var center:Vector2=(poly[0]+poly[1]+poly[2])/3.
		star(self,center,19,HOT)
		star(self,center,8,CREAM)
	for rail in machine.rails:
		var a:=Vector2(rail.x,rail.y)
		var b:=Vector2(rail.z,rail.w)
		draw_line(a+UNDER,b+UNDER,NIGHT,13.,true)
	for rail in machine.rails:
		var a:=Vector2(rail.x,rail.y)
		var b:=Vector2(rail.z,rail.w)
		draw_line(a,b,STEEL,10.,true)
		draw_line(a,b,MINT,4.,true)
		draw_line(a-Vector2(0,1),b-Vector2(0,1),CREAM,1.,true)
		if a.y>100. and a.x>=561. and a.x<=664.:
			for p in [a,b]:
				draw_circle(p,6,DARK)
				draw_circle(p,4,GOLD)
	for i in 3:
		var c:Vector2=machine.LIGHTS[i]
		draw_circle(c+UNDER,44,NIGHT)
		draw_circle(c,43,STEEL)
		draw_circle(c,41,Color("163246"))
		for n in 12:
			var a:=n*TAU/12.
			draw_line(c+Vector2.from_angle(a)*34,c+Vector2.from_angle(a)*39,PEARLS[i],2,true)
	for i in 6:
		var p:=Vector2(612,385)+Vector2.from_angle(i*PI/5.-PI)*116.
		draw_circle(p,3,Color("63b5ad"))
	for x in machine.BANK_X:
		for y in machine.BANK_Y:
			panel(Rect2(x-14,y-25,28,50),NIGHT,STEEL,7)
			for dy in [-18,18]:draw_circle(Vector2(x,y+dy),2.5,STEEL)
	for i in 3:
		for s in [-1.,1.]:
			var p:=Vector2(612+s*(55.+i*10.),451.-i*19.)
			draw_line(p,p+Vector2(-s*12.,-8.),Color("4e97a9"),3,true)
	text(self,612,645,"▼",16,Color("c88762"))
	for x in [378,898]:
		for y in [33,686]:screw(Vector2(x,y))

func draw_launcher() -> void:
	panel(Rect2(846,234,44,435),Color("09243a"),Color("224154"),18)
	for y in range(278,536,30):
		draw_polyline(PackedVector2Array([Vector2(860,y),Vector2(870,y-10),Vector2(880,y)]),Color("387c89"),3,true)
	for j in 5:
		draw_line(Vector2(849,581+13*j),Vector2(854,581+13*j),GOLD,2,true)

func line_rule(x1:int,x2:int,y:int) -> void:
	draw_line(Vector2(x1,y),Vector2(x2,y),STEEL,1,true)
	star(self,Vector2((x1+x2)*.5,y),6,GOLD)

func harbor() -> void:
	var sun:=Vector2(183,141)
	for i in range(9,0,-1):draw_circle(sun,75+i*4,Color("ff907208"))
	draw_circle(sun,79,HOT,true,-1,true)
	for i in 6:
		var y:float=-60.+i*17.
		var half:=sqrt(79.*79.-y*y)
		draw_line(sun+Vector2(-half,y),sun+Vector2(half,y),GOLD.lerp(HOT,i/6.),14,true)
	for i in 28:
		var p:=Vector2(66+fposmod(i*134.93,228.),48+fposmod(i*78.71,140.))
		if p.distance_to(sun)>86:star(self,p,2.+i%5,CREAM)
	draw_colored_polygon(PackedVector2Array([Vector2(166,186),Vector2(176,115),Vector2(194,115),Vector2(204,186)]),NIGHT)
	for n in 3:
		var y:=127.+18.*n
		draw_line(Vector2(179-n*2,y),Vector2(189+n*2,y-6.),CREAM,7,true)
	draw_rect(Rect2(169,109,33,6),NIGHT)
	draw_rect(Rect2(174,90,22,20),NIGHT)
	draw_rect(Rect2(178,95,14,12),CREAM)
	draw_colored_polygon(PackedVector2Array([Vector2(168,93),Vector2(185,79),Vector2(202,93)]),NIGHT)
	draw_colored_polygon(PackedVector2Array([Vector2(191,98),Vector2(275,77),Vector2(275,104),Vector2(191,105)]),Color("fff6c866"))
	for j in 3:
		var wave:=PackedVector2Array()
		for x in range(67,301,3):
			wave.append(Vector2(x,170+10*j+6*sin(x*.091+j)))
		wave.append(Vector2(300,219))
		wave.append(Vector2(67,219))
		draw_colored_polygon(wave,[JADE,Color("166777"),DARK][j])
		wave.resize(wave.size()-2)
		draw_polyline(wave,MINT,2,true)

func instruments(c) -> void:
	text(c,612,127,"+%d"%(750*c.multiplier),16,STEEL if c.skill_lit else GOLD,tight)
	text(c,612,148,"▼",11,STEEL if c.skill_lit else CREAM,tight)
	text(c,183,422,"%08d"%c.score,39,GOLD,bold)
	text(c,183,534,"%08d"%c.best,29,CREAM)
	text(c,183,664,"JACKPOTS   %d"%c.jackpots,14,GOLD if c.jackpots else STEEL,tight)
	var current:int=c.BEACONS[c.jackpots%3]
	var pulse:float=.5+.5*sin(c.shimmer*5.)
	if c.celebration:
		# Keep the lighthouse lit even when another hit replaces the score popup.
		var glow:=minf(1.,c.celebration*2.5)
		c.draw_circle(Vector2(185,101),24.+7.*pulse,Color(GOLD,glow*.35))
		for i in 10:
			var point:=Vector2(185,111)+Vector2.from_angle(i*TAU*.1+c.shimmer)*Vector2(108,53)
			star(c,point,glow*(5.+4.*pulse),GOLD)
		text(c,183,325,"JACKPOT!",19,Color(GOLD,glow),tight)
	target_bank(c,current,pulse)
	for i in 3:
		var life:=Vector2(133+50*i,620)
		if i+1>=c.ball_number and c.phase!=c.OVER:ball(c,life,13)
		else:c.draw_circle(life,11,STEEL,false,2,true)
		var tint:Color=PEARLS[i]
		var on:=bool(c.lamps&(1<<i))
		var lamp:=Vector2(1036+61*i,115)
		c.draw_circle(lamp,22,tint if on else NIGHT)
		c.draw_circle(lamp,20,tint,false,2,true)
		text(c,lamp.x,lamp.y+8,["B","A","Y"][i],22,NIGHT if on else tint)
		var pos:Vector2=c.LIGHTS[i]
		if c.beacon and i==current:
			c.draw_circle(lamp,25,GOLD,false,2,true)
			c.draw_circle(pos,46.+4.*pulse,Color(GOLD,.56+pulse*.36),false,3,true)
			for j in 5:star(c,pos+Vector2.from_angle(c.shimmer*1.6+j*TAU*.2)*51.,5.+pulse*3.,GOLD)
		var glow:float=c.lit[i]/.36
		var r:float=30.+glow*6.
		if glow:
			c.draw_circle(pos,r+15.,Color(tint,.34*glow))
			for j in 8:
				star(c,pos+Vector2.from_angle(j*PI/4.)*(75.-glow*31.),glow*7.,tint)
		c.draw_circle(pos,r+2.,NIGHT,true,-1.,true)
		c.draw_circle(pos,r,tint,true,-1.,true)
		c.draw_circle(pos,r-5.,tint.lightened(.5) if on else DARK,true,-1.,true)
		text(c,pos.x,pos.y+10,["B","A","Y"][i],28,DARK if on else tint,display)
		c.draw_arc(pos,r-3.,3.6,5.3,10,CREAM,2,true)
	for i in 2:
		var kick:PackedVector2Array=c.slings[i]
		var glow:float=c.lit[i+3]/.36
		if glow:c.draw_colored_polygon(kick,Color(HOT,glow*.83))
		c.draw_line(kick[0],kick[1],CREAM if glow else HOT,6,true)
		flipper(c,c.PIVOTS[i],c.bat_tip(i))
		var down:bool=c.angles[i]<.1
		if down:c.draw_style_box(key_down,Rect2(963+141*i,435,127,63))
		text(c,1026+141*i,461,"Left click" if not i else "Right click",17,NIGHT if down else CREAM)
		text(c,1026+141*i,484,"Left Shift" if not i else "Right Shift",16,DARK if down else SKY,fine)
	text(c,1197,230,"%d×"%c.multiplier,37,MINT,display)
	if c.gate:c.draw_line(Vector2(842,187),Vector2(890,186),GOLD,4,true)
	var can_launch:bool=c.phase==c.READY or c.phase==c.OVER and c.seat<0
	c.draw_style_box(badge if not can_launch or c.watching else fire_lamp if c.charging else ready_lamp,Rect2(968,542,258,92))
	var hint:Color=CREAM if not can_launch or c.watching else NIGHT
	var title:String="LAUNCH" if c.phase==c.READY else "PLAY AGAIN" if c.phase==c.OVER else "IN PLAY"
	if c.charging:title="RELEASE"
	if c.phase==c.LOST:title="BALL SAVED" if c.saved else "BALL OUT"
	if c.phase==c.OVER and c.seat>=0:title="ROUND OVER"
	text(c,1097,582,title,22,hint,tight)
	var detail:="Hold Space or click here" if can_launch else "Aim for the glowing buoy" if c.beacon else "Aim for the rail targets"
	if c.charging:detail="Power   %d%%"%roundi(c.power*100.)
	if c.phase==c.LOST:detail="Same ball returns" if c.saved else "Ball %d"%c.ball_number
	if c.phase==c.OVER and c.seat>=0:detail="%d pts"%c.score
	if c.watching:detail="Watching"
	text(c,1097,613,detail,17,hint,fine)
	if can_launch:
		c.draw_rect(Rect2(976,645,242,7),NIGHT)
		c.draw_rect(Rect2(976,645,242*c.power,7),HOT)
		c.draw_rect(Rect2(1028,642,9,13),MINT)
		var needle:float=976.+242.*c.power
		c.draw_line(Vector2(needle,640),Vector2(needle,657),CREAM,3)
		text(c,1097,674,"Mint aims for the top lane",15,SKY,fine)
	if c.phase!=c.OVER:
		var top:float=587.+c.power*52.
		for i in 10:
			var p:=Vector2(870.,lerpf(top,662.,i/10.))
			c.draw_line(p-Vector2(9.,-3.),p+Vector2(9.,-3.),STEEL,3,true)
		c.draw_rect(Rect2(857,top-5,26,9),HOT)
		c.draw_rect(Rect2(857,top-6,26,3),GOLD)
		c.draw_rect(Rect2(852,659,36,8),GOLD)
	if c.phase==c.ROLLING:
		for i in c.trail.size():
			c.draw_circle(c.trail[i],3.+i*.67,Color(MINT,.032*i))
		if c.saver>0.:text(c,612,533,"BALL SAVE   %d"%ceili(c.saver),15,MINT,tight)
		if c.flash>0.:
			var strength:=minf(1.,c.flash*5.)
			text(c,612,473,AWARDS[c.award],15,Color(CREAM,strength),tight)
			text(c,612,502,"+%s"%c.high_water,25,Color(GOLD,strength))
	if c.phase==c.OVER:
		c.draw_style_box(badge,Rect2(469,375,286,99))
		text(c,612,418,"GAME OVER",25,CREAM,tight)
		text(c,612,453,"%08d"%c.score,24,GOLD)
	elif c.phase!=c.LOST:
		if c.phase==c.READY:c.draw_circle(c.position_ball,15.+sin(c.shimmer*6.),GOLD,false,1.6,true)
		ball(c,c.position_ball,c.RADIUS)

func target_bank(c,current:int,pulse:float) -> void:
	# Each number is wired to a pair of retracting targets. The two rails
	# share progress, so a player can shoot either bank from either flipper.
	for i in 3:
		var down:bool=bool(c.drops&(1<<i))
		var tint:Color=PEARLS[i]
		for x in c.BANK_X:
			var p:=Vector2(x,c.BANK_Y[i])
			if down:
				c.draw_line(p-Vector2(7,0),p+Vector2(7,0),STEEL,3,true)
				continue
			c.draw_rect(Rect2(p-Vector2(11,20),Vector2(22,40)),tint.darkened(.4))
			c.draw_rect(Rect2(p-Vector2(11,20),Vector2(22,36)),tint)
			c.draw_line(p-Vector2(9,18),p+Vector2(9,-18),CREAM,2)
			text(c,p.x,p.y+5,str(i+1),19,NIGHT)
			var delta:=22 if x<612 else -22
			c.draw_polyline(PackedVector2Array([p+Vector2(delta*1.42,-6),p+Vector2(delta,0),p+Vector2(delta*1.42,6)]),tint,2,true)
		if not c.beacon:
			var led:=Vector2(1043+54*i,309)
			c.draw_circle(led,17,tint if down else NIGHT)
			c.draw_circle(led,16,tint,false,1.7,true)
			text(c,led.x,315,str(i+1),17,NIGHT if down else tint)
	if c.beacon:
		var target:String="BAY"[current]
		text(c,1097,276,"BEACON JACKPOT",18,GOLD,tight)
		text(c,1097,308,"Hit %s for +%d"%[target,c.jackpot_value()*c.multiplier],21,CREAM)
		c.draw_rect(Rect2(981,323,232,7),NIGHT)
		c.draw_rect(Rect2(981,323,232.*c.beacon/c.BEACON_TIME,7),GOLD.lerp(HOT,1.-float(c.beacon)/c.BEACON_TIME))
		text(c,1097,352,"Plus 3s of ball save",16,SKY,fine)
		text(c,1097,375,"Next jackpot grows" if c.jackpots<3 else "Maximum jackpot",15,MINT,fine)
		text(c,612,407,"SHOOT   "+target,20,GOLD.lerp(CREAM,pulse),tight)
		text(c,612,436,"%d s"%ceili(c.beacon/240.),21,CREAM)
	else:
		text(c,1097,276,"BEACON RUN",18,GOLD,tight)
		text(c,1097,352,"Hit 1, 2 and 3 on either rail.",17,CREAM)
		text(c,1097,375,"Then hit the glowing buoy.",16,SKY,fine)
		text(c,612,407,"HIGH TIDE",20,Color("75b9bf"),display)
		text(c,612,435,"+%d"%(300*c.multiplier),21,Color("72bcb9"),tight)

func flipper(c,a:Vector2,b:Vector2) -> void:
	c.draw_line(a+UNDER,b+UNDER,NIGHT,25,true)
	for item in [[NIGHT,24.],[HOT,20.],[CREAM,12.]]:
		c.draw_line(a,b,item[0],item[1],true)
		c.draw_circle(b,item[1]*.5,item[0],true,-1.,true)
		c.draw_circle(a,item[1]*.5+3.,item[0],true,-1.,true)
	c.draw_circle(a,7,STEEL)
	c.draw_circle(a,4,DARK)
	c.draw_line(a.lerp(b,.23),a.lerp(b,.88),GOLD,3,true)
