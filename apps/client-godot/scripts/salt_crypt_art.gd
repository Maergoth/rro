extends Control
## Salt Quay, Glass Garden and Ember Works. Stone has broad, quiet planes
## and warm worn rims. A brighter finish marks glass, brass and live attacks.
## The games grid uses the light illustration. Only the live run receives
## a 3D viewport, with the gameplay cues on a separate crisp overlay.
const Vault=preload("res://scripts/salt_crypt_vault.gd")
const Models=preload("res://scripts/salt_crypt_models.gd")
const INK:=Color("0b172b")
const CREAM:=Color("fff3cd")
const GOLD:=Color("ffc75f")
const AQUA:=Color("83f3e6")
const RED:=Color("ff684e")
const AREAS:=[
	[Color("324d67"),Color("49637b"),Color("88e9ea")],
	[Color("23454c"),Color("436764"),Color("acf89b")],
	[Color("573b49"),Color("755454"),Color("ffa351")]]
var run
var vault:Vault

func present(fraction:float) -> void:
	if not vault:
		vault=Vault.new()
		add_child(vault)
		queue_redraw()
	vault.present(run,fraction)

static func _shape(canvas:Control,p:Vector2,coords:Array,color:Color,k:=1.) -> void:
	var points:=PackedVector2Array()
	for i in range(0,coords.size(),2):points.append(p+Vector2(coords[i],coords[i+1])*k)
	canvas.draw_colored_polygon(points,color)

static func _gem(canvas:Control,p:Vector2,w:float,h:float,c:Color) -> void:
	if w<.1 or h<.1:return
	var facet:=h*.52
	_shape(canvas,p,[0,-h,w,0,0,h,-w,0],c)
	_shape(canvas,p,[0,-h,0,facet,-w,0],c.lightened(.36))
	_shape(canvas,p,[w,0,0,h,0,facet],c.darkened(.26))

static func symbol(canvas:Control,p:Vector2,kind:int,c:Color,k:float) -> void:
	match kind:
		0:
			canvas.draw_circle(p,8*k,c,false,2,true)
			canvas.draw_circle(p,2*k,c)
		1,6:
			for side in [-1,1]:
				var v:=Vector2(side,-1)*k
				canvas.draw_line(p-v*11,p+v*11,c,3*k,true)
				canvas.draw_line(p-v*6-Vector2(4,side*4)*k,p-v*6+Vector2(4,side*4)*k,c,3*k,true)
			if kind==6:_gem(canvas,p+Vector2.UP*9*k,5*k,8*k,GOLD)
		2:
			canvas.draw_rect(Rect2(p-Vector2(14,9)*k,Vector2(28,20)*k),c,false,3*k)
			canvas.draw_line(p-Vector2(13,2)*k,p+Vector2(13,-2)*k,c,3*k)
			canvas.draw_circle(p,4*k,c)
		3:
			for offset in [-7,0,7]:canvas.draw_circle(p+Vector2(offset,abs(offset)-4)*k,7*k,c,false,2*k,true)
		4:
			canvas.draw_circle(p-Vector2(6,5)*k,7*k,c,false,4*k,true)
			canvas.draw_line(p,p+Vector2(13,13)*k,c,4*k)
			canvas.draw_line(p+Vector2(7,8)*k,p+Vector2(12,3)*k,c,4*k)
		5:
			_shape(canvas,p,[-14,-10,-6,0,0,-14,6,0,14,-10,11,9,-11,9],c,k)
			canvas.draw_line(p+Vector2(-10,14)*k,p+Vector2(10,14)*k,c,2*k)
		7:
			_shape(canvas,p,[0,-14,8,0,-8,0],c,k)
			canvas.draw_circle(p,8*k,c)
			canvas.draw_arc(p,13*k,.1*PI,.9*PI,16,c,2*k,true)
		8:
			canvas.draw_line(p+Vector2(-10,12)*k,p+Vector2(6,-6)*k,c,4*k,true)
			canvas.draw_line(p+Vector2(-2,-13)*k,p+Vector2(13,1)*k,c,8*k,true)

static func item_icon(card:Control,slot:int,rank:int,offset:Vector2) -> void:
	var icon:=Control.new()
	icon.mouse_filter=MOUSE_FILTER_IGNORE
	card.add_child(icon)
	icon.size=Vector2(70,62)
	icon.position=offset
	icon.draw.connect(_draw_item.bind(icon,slot,rank))

static func _draw_item(icon:Control,slot:int,rank:int) -> void:
	var p:=Vector2(35,31)
	var jewel:Color=[Color("a0b9c1"),AQUA,Color("91bdff"),Color("c796ff"),GOLD][mini(4,rank)]
	match slot:
		0:
			icon.draw_arc(p-Vector2(0,13),11,PI,TAU,18,GOLD,3,true)
			_shape(icon,p,[-16,-10,16,-10,12,20,-12,20],GOLD)
			_shape(icon,p,[-12,-6,12,-6,8,16,-8,16],INK)
			_gem(icon,p+Vector2(0,5),7,11,jewel)
		1:
			_shape(icon,p,[-20,-14,-7,-22,0,-10,7,-22,20,-14,26,21,0,15,-26,21],jewel.darkened(.3))
			_shape(icon,p,[-8,-22,0,-10,8,-22,20,19,0,13,-20,19],jewel)
			_gem(icon,p,7,9,GOLD)
		2:
			icon.draw_circle(p,22,GOLD,false,3,true)
			_gem(icon,p,15,26,jewel)
			_gem(icon,p,4,8,CREAM)

func _draw() -> void:
	if not run:return
	if vault:
		draw_texture_rect(vault.get_texture(),Rect2(Vector2.ZERO,size),false)
		return
	draw_set_transform(Vector2.ZERO,0,size/Vector2(600,360))
	var area:int=run.area()
	var base:Color=AREAS[area][0]
	var stone:Color=AREAS[area][1]
	var light:Color=AREAS[area][2]
	draw_rect(Rect2(0,0,600,360),INK)
	for row in 8:
		for col in 11:
			var p:=Vector2(8+col*54,15+row*42)
			var seed_color:float=fposmod(19*row+47*col+31*run.cell,11)/80.
			var tint:=base.darkened(seed_color)
			draw_rect(Rect2(p,Vector2(53,41)),tint.darkened(.32))
			_shape(self,p,[0,3,3,0,49,0,53,4,53,34,49,38,0,38],tint)
			draw_line(p+Vector2(4,1),p+Vector2(46,1),tint.lightened(.10),1.5)
			if seed_color>.1:
				_shape(self,p,[44,0,49,0,52,4,50,8,46,3],stone.darkened(.24))
				draw_line(p+Vector2(47,9),p+Vector2(42,15),tint.darkened(.18),1.)
	var middle:=Vector2(300,180)
	for r in [89,95,107]:draw_circle(middle,r,Color(light,.16),false,2.,true)
	for i in 12:
		var v:=Vector2.UP.rotated(i*PI/6.)
		draw_line(middle+v*94,middle+v*108,Color(light,.24),5,true)
	symbol(self,middle,run.rooms[run.cell],Color(light,.17),2.4)
	for side in 2:
		var y:=side*339
		for j in 15:
			var p:=Vector2(40*j,y)
			draw_rect(Rect2(p,Vector2(39,21)),stone.darkened(.55))
			_shape(self,p,[0,3,3,0,35,0,39,4,39,12,2,12],stone)
			draw_line(p+Vector2(4,1),p+Vector2(34,1),stone.lightened(.26),2)
		var wall:=side*580
		for j in 8:
			var p:=Vector2(wall,21+40*j)
			draw_rect(Rect2(p,Vector2(20,38)),stone.darkened(.35))
			draw_rect(Rect2(p,Vector2(13,35)),stone)
			if j%2:continue
			match area:
				0:
					for k in 3:_gem(self,p+Vector2(9+k*3,8+k*11),4,8,light.darkened(.32))
				1:
					for k in 5:
						var v:=Vector2.UP.rotated(k*1.25)*10
						_shape(self,p+Vector2(10,22)+v,[-8,3,5,-10,8,2,0,9],light.darkened(.55+k*.045))
				2:
					draw_circle(p+Vector2(10,19),10,INK)
					for k in 3:draw_line(p+Vector2(5,14+5*k),p+Vector2(15,14+5*k),light,2,true)
	for x in [71,529]:
		for y in [27,330]:
			var p:=Vector2(x,y)
			_shape(self,p,[-16,-6,11,-8,17,-2,15,10,-13,12],INK)
			_shape(self,p,[-14,-6,11,-7,15,-2,13,5,-11,7],stone)
			draw_line(p+Vector2(-9,5),p+Vector2(10,4),GOLD,2.)

func _hero(canvas:Control,p:Vector2,clock:float) -> void:
	var stride:=sin(clock*.64)*4. if run.hero!=run.target else 0.
	canvas.draw_circle(p+Vector2(0,13),15,Color("09101d88"))
	for side in [-1.,1.]:
		var foot:=p+Vector2(side*6,12+side*stride)
		canvas.draw_line(p,foot,INK,7)
		canvas.draw_circle(foot,3,GOLD)
	var coat:=RED if run.hurt>12 else Color("2ba7a4")
	_shape(canvas,p,[-9,-7,-18,13,-3,10,7,14,13,7,9,-7],coat.darkened(.45))
	_shape(canvas,p,[-8,-7,-10,7,0,11,10,8,8,-7],coat)
	canvas.draw_line(p+Vector2(-8,5),p+Vector2(8,5),GOLD,2.)
	var head:=p+Vector2(0,-9+absf(stride)*.45)
	_shape(canvas,head,[-13,2,-9,-10,0,-16,11,-9,14,5,0,12],coat)
	_shape(canvas,head,[-10,1,0,-7,10,1,7,7,-7,7],INK)
	canvas.draw_line(head-Vector2(8,9),head-Vector2(0,14),AQUA,2)
	for side in [-1,1]:canvas.draw_circle(head+Vector2(4*side,2),1.8,CREAM)
	canvas.draw_line(p+Vector2(11,13),p+Vector2(18,-15),GOLD,3)
	var charge:=p+Vector2(19,-18)
	canvas.draw_circle(charge,10,Color(AQUA,.18))
	_gem(canvas,charge,5,8,AQUA)
	_bar(canvas,p+Vector2(0,23),20,float(run.hp)/run.maximum(),AQUA)

func _bar(canvas:Control,p:Vector2,w:float,ratio:float,color:Color) -> void:
	canvas.draw_rect(Rect2(p.x-w-1,p.y-1,w*2+2,5),INK)
	canvas.draw_rect(Rect2(p.x-w,p.y,w*2*maxf(0,ratio),3),color)

func _enemy(canvas:Control,e:Dictionary,clock:float,fraction:float) -> void:
	var p:=Vector2(e.previous).lerp(e.at,fraction)
	var k:float=[.85,.95,1.1,1.33,1.62][e.kind]
	var c:Color=[Color("e37458"),Color("bf8dfa"),Color("a5969a"),Color("e99a42"),RED][e.kind]
	if e.slow>0:c=c.lerp(AQUA,.6)
	if clock-e.hit<2:c=CREAM
	canvas.draw_circle(p+Vector2(0,8*k),13*k,Color("0b13248c"))
	var bob:=sin(clock*.39+p.x*.05)
	p.y+=bob*(3. if e.kind==1 else 1.2)
	if e.kind==0:
		for side in [-1,1]:
			for j in 3:
				var origin:=p+Vector2(side*7,-4+j*5)
				canvas.draw_line(origin,origin+Vector2(side*(9+2*bob),3),c.darkened(.2),2.5,true)
			_gem(canvas,p+Vector2(side*13,-9),5,8,c)
	elif e.kind==1:
		_shape(canvas,p,[-9,-9,-16,15,-3,9,2,16,14,12,8,-9],c.darkened(.32))
		_gem(canvas,p+Vector2(0,-17),5,8,c)
	else:
		for side in [-1,1]:
			var arm:=p+Vector2(12*side,2)*k
			canvas.draw_line(arm-Vector2(0,7*k),arm+Vector2(0,9*k),INK,7*k)
			_gem(canvas,arm-Vector2(0,5*k),7*k,10*k,c)
		if e.kind>=3:symbol(canvas,p-Vector2(0,11*k),5,GOLD if e.kind==4 else c,k*.76)
	_shape(canvas,p,[-12,-4,-4,-12,6,-10,12,-3,9,10,0,14,-10,8],c.darkened(.36),k)
	_shape(canvas,p,[-11,-4,-3,-12,7,-9,11,-3,6,6,-8,5],c,k)
	_shape(canvas,p,[-9,-3,0,-1,9,-3,6,4,-6,4],INK,k)
	for side in [-1,1]:canvas.draw_circle(p+Vector2(side*4,1)*k,1.5*k,GOLD)
	if e.hp<e.max or e.kind>=3:_bar(canvas,p+Vector2(0,16*k),14*k,float(e.hp)/e.max,RED)

func animate(canvas:Control,game,fraction:float) -> void:
	var clock:float=game.ticks-1.+fraction
	if not vault:
		if game.draft!=game.CLASS:return
		_hero(canvas,game.hero,0.)
		for e in game.enemies:_enemy(canvas,e,0.,1.)
		return
	for x in [71,529]:
		for y in [10,327]:
			var p:=Vector2(x,y)
			var flame:Color=Vault.FIRE[game.area()]
			for j in 5:
				var phase:=fposmod(clock*1.1+j*9.+x+y,30.)
				var ember:=p+Vector2(sin(phase*.2+j)*6,-phase)
				canvas.draw_circle(ember,1.5,Color(flame,1.-phase/30.))
	var hero:=Vector2(game.previous).lerp(game.hero,fraction)
	var tint:=Color(Models.SPIRITS[game.archetype])
	for step:int in game.DOORS:
		if not game.connected(step):continue
		var at:=Vector2(game.DOORS[step])
		var dir:=Vector2(game.CENTER).direction_to(at)
		var side:=dir.orthogonal()*10
		if game.can_exit(step):
			var tip:=at+dir*(4.+sin(clock*.25)*3.)
			canvas.draw_line(tip-dir*10-side,tip,AQUA,4.,true)
			canvas.draw_line(tip-dir*10+side,tip,AQUA,4.,true)
		else:
			canvas.draw_line(at-side*1.6,at+side*1.6,RED if game.rooms[game.cell+step]==game.BOSS and game.sealed else GOLD,4.,true)
	if game.draft==game.MAP:
		if game.event or game.rooms[game.cell]==game.BOSS:
			canvas.draw_circle(game.CENTER,40+sin(clock*.21)*2,Color(GOLD,.83),false,2.,true)
	else:canvas.draw_circle(hero,game.reach(),Color(tint,.28),false,1.5,true)
	canvas.draw_arc(hero,15,.12,PI-.12,18,tint,1.7,true)
	if game.guard>0:
		canvas.draw_circle(hero+Vector2.UP*8,26,Color(tint,.13))
		canvas.draw_arc(hero+Vector2.UP*8,26,-PI/2,-PI/2+TAU*game.guard/24.,40,tint,2.5,true)
	if game.hero!=game.target:
		canvas.draw_circle(game.target,8,tint,false,2,true)
		var waypoint:Vector2=game._waypoint(game.hero,game.target)
		canvas.draw_line(hero,waypoint,Color(tint,.42),1.5)
	for w in game.warnings:
		canvas.draw_circle(w.at,w.radius,Color(RED,.27))
		canvas.draw_circle(w.at,w.radius,RED,false,2.,true)
		canvas.draw_circle(w.at,maxf(1.,w.radius*(w.delay-fraction)/16.),CREAM,false,2.,true)
	var wave:float=(clock-game.burst_at)/9.
	if wave>0. and wave<1.:
		canvas.draw_circle(game.burst_center,game.radius()*wave,Color(tint,.32*(1.-wave)))
		canvas.draw_circle(game.burst_center,game.radius()*wave,tint,false,3.,true)
	var flash:float=(clock-game.blast_at)/10.
	if flash>0. and flash<1.:
		canvas.draw_circle(game.blast_center,97*flash,Color(GOLD,.5*(1.-flash)))
		canvas.draw_circle(game.blast_center,97*flash,RED,false,3.,true)
		for i in 14:
			var v:=Vector2.RIGHT.rotated(i*TAU/14.)*flash
			canvas.draw_line(game.blast_center+65*v,game.blast_center+108*v,CREAM,2,true)
	for e in game.enemies:
		var p:=Vector2(e.previous).lerp(e.at,fraction)
		if e.wind:
			var end:=Vector2(game.charge_end(e))
			var lane:=end-p
			if lane:
				canvas.draw_line(p,end,Color(RED,.31),22.,true)
				canvas.draw_line(p,end,RED,1.5,true)
				var progress:float=1.-e.wind/(13. if e.kind==game.RAM else 17.)
				if progress>0.:canvas.draw_line(p,p+lane*progress,CREAM,3.,true)
			canvas.draw_circle(end,12,RED,false,2.,true)
		if e.slow>0 or e.stun>0:
			canvas.draw_circle(p,14,AQUA if e.slow>0 else GOLD,false,2.,true)
			if e.stun>0:_gem(canvas,p-Vector2(0,23),3.,5.,CREAM)
		if e.hp<e.max or e.kind in [game.KEEPER,game.LORD]:_bar(canvas,p+Vector2(0,14),14.,float(e.hp)/e.max,RED)
	_bar(canvas,hero+Vector2(0,19),20,float(game.hp)/game.maximum(),tint)
	var age:float=clock-game.fired_at
	if age<3.:
		for bolt in game.bolts:
			var start:=hero+Vector2(0,-14)
			var mid:Vector2=(start+bolt)*.5+Vector2(6,-8)
			var path:=PackedVector2Array([start,mid,bolt])
			canvas.draw_polyline(path,Color(tint,.42),7,true)
			canvas.draw_polyline(path,CREAM,2,true)
			_gem(canvas,bolt,5,8,tint)
			if game.skills[1] or game.archetype==game.BASTION:canvas.draw_circle(bolt,65,Color(GOLD,.42),false,2,true)
	for spark in game.sparks:
		var drift:float=clock-spark.time
		for j in 5:
			var pos:Vector2=spark.at+Vector2.RIGHT.rotated(1.26*j)*drift*2.-Vector2(0,drift)
			_gem(canvas,pos,3.-drift*.2,5.-drift*.3,GOLD)
