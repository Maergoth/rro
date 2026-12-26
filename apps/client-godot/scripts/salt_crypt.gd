extends RefCounted
## One replay command per combat tick or paused choice. Mirror all scoring
## and random draws in server/salt-crypt.ts. Visual effects use no rolls.
const MAP:=0
const SKILL:=1
const LOOT:=2
const MARKET:=3
const HUNT:=1
const CHEST:=2
const TRADER:=3
const WARDEN:=4
const BOSS:=5
const ELITE:=6
const STAIRS:=21
const POTION:=216003
const CAPS:=[2,3,3,3,6,0,3,2]
const AREAS:=["Salt Quay","Glass Garden","Ember Works"]
const ROOMS:=["","Patrol","Chest","Trader","Warden","Guardian","Elite"]
const SKILLS:=["Forked bolt","Shatter","Quick draw","Short fuse","Keen edge","Heartwood","Cold snap","Siphon","Tonic","Bounty"]
const EFFECTS:=["Bolts hit one more target.","Bolts deal +1 damage to nearby foes.","Fire bolts 0.05 seconds faster.",
	"Recharge Burst 0.6 seconds faster.","Deal +1 damage with bolts and Burst.","Gain 6 health and raise the limit by 6.",
	"Slow each bolt target for 0.45 seconds longer.","Heal 1 more HP every fifth kill.","Carry another healing tonic.","Collect 6 gold."]
const SLOTS:=["Lantern","Mantle","Prism"]
const PREFIX:=["Plain","Brass","Cobalt","Jade","Opal","Coral","Flint","Amber","Ruby","Sun","Star"]
const BONUS:=[1,5,12]
var mode:=3
var ticks:=0
var points:=0
var level:=1
var ended:=false
var draft:=-1
var tape:Array[int]=[]
var state:int
var limit:int
var depth:=0
var visited:=0
var cell:=0
var sealed:=true
var rooms:Array[int]=[]
var seen:Dictionary={}
var hero:=Vector2i(300,180)
var previous:=hero
var target:=hero
var hp:=28
var gold:=0
var tonics:=1
var xp:=0
var cooldown:=0
var strike:=0
var hurt:=0
var kills:=0
var elapsed:=0
var gear:Array[int]=[0,0,0]
var skills:Array[int]=[0,0,0,0,0,0,0,0]
var options:Array[int]=[]
var slot:=-1
var rank:=0
var enemies:Array[Dictionary]=[]
var warnings:Array[Dictionary]=[]
var bolts:Array[Vector2]=[]
var sparks:Array[Dictionary]=[]
var fired_at:=-100
var burst_at:=-100
var burst_center:=Vector2.ZERO

func _init(initial:int,duration:int) -> void:
	state=initial
	limit=duration
	_next_floor()

func roll(n:int) -> int:
	state=state*48271%2147483647
	return state%n

func maximum() -> int:return 28+gear[1]*BONUS[1]+skills[5]*6
func damage() -> int:return 3+gear[0]*BONUS[0]+skills[4]
func reach() -> int:return 146+gear[2]*BONUS[2]
func gear_delta() -> int:return (rank-gear[slot])*BONUS[slot]
func equipped_hp() -> int:return maxi(1,hp+gear_delta()) if slot==1 else hp
func threat() -> int:return visited-1+3*(depth-1)
func required() -> int:return 8+4*(level-1)
func multiplier() -> int:return 100+(visited-1)*12
func area() -> int:return (depth-1)%AREAS.size()

func _score(base:int) -> void:
	points+=floori(float(base*multiplier())/100.)

func adjacent(a:int,b:int) -> bool:
	return absi(a%5-b%5)+absi(floori(a/5.)-floori(b/5.))==1

func _attached(i:int) -> bool:
	for j in 20:
		if rooms[j] and adjacent(i,j):return true
	return false

func _next_floor() -> void:
	depth+=1
	rooms.resize(20)
	rooms.fill(0)
	seen.clear()
	sealed=true
	var row:=1+roll(2)
	var start:=row*5
	rooms[start]=HUNT
	for x in range(1,4):
		rooms[x+row*5]=HUNT
		row+=1 if row==0 else -1 if row==3 else 1 if roll(2) else -1
		rooms[x+row*5]=[0,CHEST,WARDEN,TRADER][x]
	rooms[4+row*5]=BOSS
	for room in [HUNT,CHEST,TRADER,ELITE,HUNT]:
		var paths:Array[int]=[]
		for i in 20:
			if not rooms[i] and i%5<4 and _attached(i):paths.append(i)
		rooms[paths[roll(paths.size())]]=room
	_visit(start)

func _visit(dest:int) -> void:
	cell=dest
	if seen.has(cell):return
	seen[cell]=true
	visited+=1
	var room:=rooms[cell]
	if room==TRADER:
		draft=MARKET
		return
	if room==CHEST:
		_drop(1)
		draft=LOOT
		return
	draft=-1
	hero=Vector2i(300,180)
	previous=hero
	target=hero
	warnings.clear()
	enemies.clear()
	bolts.clear()
	sparks.clear()
	hurt=0
	strike=0
	elapsed=0
	cooldown=mini(cooldown,30)
	burst_at=-100
	var chief:=4 if room==BOSS else 3 if room in [WARDEN,ELITE] else 0
	# A patrol always has a caster beyond starter range and a slow guard.
	# Stagger each wall's entrances so foes cannot stack on the first tick.
	var count:=mini(14,6+floori(threat()/3.))-(1 if chief else 0)
	var caster:=-1 if chief else roll(2)
	for i in count:
		var kind:=0
		if i==0 and chief:kind=chief
		elif i==caster:kind=1
		elif not chief and i==3:kind=2
		elif visited>1 and roll(8)>=5:kind=1+roll(2)
		var health:int=[7,9,13,32,60][kind]+floori(threat()*.5)*(5 if kind==4 else 3 if kind==3 else 1)
		health+=floori(threat()*threat()/55.)*(3 if kind==4 else 2 if kind==3 else 1)
		var edge:=i%4
		var lane:=floori((280. if edge<2 else 432.)/ceili((count-edge)/4.))
		var offset:=floori(i/4.)*lane+roll(lane-32)
		var x:=(564 if edge else 36) if edge<2 else 100+offset
		var y:=56+offset if edge<2 else 42 if edge==2 else 318
		var p:=Vector2i(x,y)
		var delay:=22+roll(18 if visited==1 else 30)
		enemies.append({"at":p,"previous":p,"hp":health,"max":health,"kind":kind,"delay":delay,"slow":0,"hit":-100})

func _drop(extra:int) -> void:
	slot=roll(3)
	rank=mini(10,1+floori(threat()/7.)+extra+int(roll(4)==0))

func _offer() -> void:
	draft=SKILL
	options.clear()
	var pool:Array[int]=[]
	for i in CAPS.size():
		if not CAPS[i] or skills[i]<CAPS[i]:pool.append(i)
	if pool.size()<3:
		pool.append(8)
		pool.append(9)
	for i in 3:options.append(pool.pop_at(roll(pool.size())))

func _clear() -> void:
	var room:=rooms[cell]
	if room==WARDEN:sealed=false
	if room==BOSS:_score(480)
	if room in [BOSS,WARDEN,ELITE] or roll(3)==0:_drop(2 if room==BOSS else 0)
	draft=MAP if slot<0 else LOOT
	if xp>=required():
		xp-=required()
		level+=1
		_offer()

func allows(action:int) -> bool:
	if draft==MAP:
		if action==STAIRS:return rooms[cell]==BOSS
		var dest:=action-1
		return dest>=0 and dest<20 and rooms[dest]!=0 and adjacent(cell,dest) and (rooms[dest]!=BOSS or not sealed)
	if draft>=0:return action>=1 and action<=3 and (draft!=MARKET or gold>=[12,5,0][action-1])
	if action==POTION:return tonics>0 and hp<maximum()
	return action>=0 and action<=216001 and (action!=1 or cooldown<=0)

func _choose(action:int) -> void:
	match draft:
		MAP:
			if action==STAIRS:
				hp=mini(maximum(),hp+8)
				_next_floor()
			else:_visit(action-1)
		SKILL:
			var id:=options[action-1]
			if id==8:tonics+=1
			elif id==9:gold+=6
			else:skills[id]+=1
			if id==5:hp+=6
			draft=MAP if slot<0 else LOOT
		LOOT:
			if action==1:
				hp=equipped_hp()
				gear[slot]=rank
			elif action==2:gold+=rank*3
			else:tonics+=1
			slot=-1
			draft=MAP
		MARKET:
			gold-=[12,5,0][action-1]
			if action==1:_offer()
			else:
				if action==2:tonics+=1
				draft=MAP

func _move(at:Vector2i,dest:Vector2i,speed:int) -> Vector2i:
	var delta:=dest-at
	var m:=maxi(speed,maxi(absi(delta.x),absi(delta.y)))
	return at+Vector2i(int(float(delta.x*speed)/m),int(float(delta.y*speed)/m))

func _hit(power:int) -> void:
	if hurt<=0:
		hp-=power
		hurt=18

func _fire() -> void:
	var struck:Array[int]=[]
	for shot in 1+skills[0]:
		var nearest:=reach()*reach()+1
		var victim:=-1
		for i in enemies.size():
			var e:Dictionary=enemies[i]
			var d:=hero.distance_squared_to(e.at)
			if e.hp>0 and i not in struck and d<nearest:
				nearest=d
				victim=i
		if victim<0:break
		if not struck:bolts.clear()
		struck.append(victim)
		var foe:Dictionary=enemies[victim]
		foe.hp-=damage()
		foe.hit=ticks
		foe.slow=skills[6]*9
		strike=9-skills[2]
		fired_at=ticks
		bolts.append(Vector2(foe.at))
		if skills[1]:
			for i in enemies.size():
				if i!=victim and enemies[i].at.distance_squared_to(foe.at)<=65*65:
					enemies[i].hp-=skills[1]
					enemies[i].hit=ticks

func _fight(action:int) -> void:
	if action==POTION:
		tonics-=1
		hp=mini(maximum(),hp+12)
	elif action>=2:target=Vector2i(clampi((action-2)%600,24,576),clampi(floori((action-2)/600.),28,332))
	previous=hero
	hero=_move(hero,target,7)
	cooldown-=1
	strike-=1
	hurt-=1
	if action==1:
		cooldown=90-12*skills[3]
		burst_at=ticks
		burst_center=hero
	while sparks and ticks-sparks[0].time>=12:sparks.pop_front()
	for w in warnings:
		w.delay-=1
		if w.delay==0 and hero.distance_squared_to(w.at)<=w.radius*w.radius:_hit(w.power)
	while warnings and warnings[0].delay==0:warnings.pop_front()
	elapsed+=1
	if area()==1 and elapsed%62==30:
		for dx in [-60,60]:warnings.append({"at":hero+Vector2i(dx,0),"radius":65,"delay":16,"power":4})
	elif area()==2 and elapsed%68==28:
		for x in range(50,600,100):warnings.append({"at":Vector2i(x,hero.y),"radius":58,"delay":16,"power":5})
	for e in enemies:
		var speed:=maxi(1,mini(6,3+floori(threat()/7.))-(1 if e.kind in [2,4] else 0)-(2 if e.slow>0 else 0))
		e.slow-=1
		e.previous=e.at
		if e.kind!=1 or e.at.distance_squared_to(hero)>172*172:e.at=_move(e.at,hero,speed)
		if action==1 and e.at.distance_squared_to(hero)<=155*155:
			e.hp-=damage()+3
			e.hit=ticks
	if strike<=0:_fire()
	var alive:Array[Dictionary]=[]
	for e in enemies:
		if e.hp<=0:
			_score([40,55,70,190,360][e.kind])
			gold+=4 if e.kind>=3 else 1
			xp+=3 if e.kind>=3 else 1
			kills+=1
			if kills%5==0:hp=mini(maximum(),hp+skills[7])
			sparks.append({"at":Vector2(e.at),"time":ticks})
		else:
			alive.append(e)
			if hero.distance_squared_to(e.at)<=(35*35 if e.kind>=3 else 24*24):
				_hit([3,2,4,4,6][e.kind]+floori(threat()/9.))
			if e.kind==1 or e.kind>=3:
				e.delay-=1
				if e.delay<=0:
					var boss:bool=e.kind==4
					warnings.append({"at":hero,"radius":74 if boss else 56 if e.kind==3 else 40,"delay":16,"power":6 if boss else 3})
					e.delay=33 if boss else 48
	enemies=alive
	if hp<=0:ended=true
	elif not enemies:_clear()

func tick(action:int) -> void:
	if ended or not allows(action):return
	if action:
		tape.append(ticks)
		tape.append(action)
	if draft>=0:_choose(action)
	else:_fight(action)
	ticks+=1
	ended=ended or ticks>=limit
