extends RefCounted
## One replay command per combat tick or paused choice. Mirror all scoring
## and random draws in server/salt-crypt.ts. Visual effects use no rolls.
const MAP:=-2 # Free movement after a fight or inside a peaceful room.
const SKILL:=1
const LOOT:=2
const MARKET:=3
const CLASS:=4
const LAMP:=0
const BASTION:=1
const FROST:=2
const CLASSES:=["Lamplighter","Bastion","Frostbinder"]
const POWERS:=["Burst","Bulwark","Whiteout"]
const HEALTH:=[28,38,22]
const POWER:=[3,5,2]
const RANGE:=[146,98,188]
const SPEED:=[7,6,8]
const PERIOD:=[9,11,7]
const RADIUS:=[155,131,185]
const CRAB:=0
const MAGE:=1
const GUARD:=2
const KEEPER:=3
const LORD:=4
const RAM:=5
const MOTH:=6
const EEL:=7
# Centre and half extents in playfield pixels. The last entry is a powder keg.
const LAYOUTS:=[
	[[204,132,21,21],[396,228,21,21],[395,111,12,12]],
	[[196,104,62,14],[404,256,62,14],[224,237,18,18],[376,123,18,18],[300,106,12,12]],
	[[152,180,19,65],[448,180,19,65],[300,99,36,14],[300,261,36,14],[216,182,12,12]],
	[[196,113,20,20],[404,113,20,20],[196,247,20,20],[404,247,20,20],[300,261,12,12]],
	[[238,180,14,51],[362,180,14,51],[134,104,21,14],[466,256,21,14],[468,122,12,12]],
	[[181,180,40,19],[419,180,40,19],[300,103,19,19],[300,257,19,19],[129,102,12,12]]]
const HALLS:=["The Gate","Vault","Cistern","Colonnade","Floodgate","Bell tower"]
const HUNT:=1
const CHEST:=2
const TRADER:=3
const WARDEN:=4
const BOSS:=5
const ELITE:=6
const SPRING:=7
const FORGE:=8
const CENTER:=Vector2i(300,180)
const DOORS:={-5:Vector2i(300,28),1:Vector2i(576,180),5:Vector2i(300,332),-1:Vector2i(24,180)}
const DIRECTIONS:={-5:"North",1:"East",5:"South",-1:"West"}
const PACK:=216004
const POTION:=216003
const CAPS:=[2,3,3,3,6,0,3,2]
const AREAS:=["Salt Quay","Glass Garden","Ember Works"]
const ROOMS:=["","Patrol","Chest","Trader","Warden","Guardian","Elite","Spring","Forge"]
const SKILLS:=["Forked bolt","Shatter","Quick draw","Short fuse","Keen edge","Heartwood","Cold snap","Siphon","Tonic","Bounty"]
const EFFECTS:=["Bolts hit one more target.","Bolts deal +1 damage to nearby foes.","Fire bolts 0.05 seconds faster.",
	"Recharge your power 0.6 seconds faster.","Deal +1 damage with bolts and powers.","Gain 6 health and raise the limit by 6.",
	"Slow each bolt target for 0.45 seconds longer.","Heal 1 more HP every fifth kill.","Carry another healing tonic.","Collect 6 gold."]
const SLOTS:=["Lantern","Mantle","Prism"]
enum {FORCE,LIFE,DISTANCE,HASTE,PACE,FOCUS,SPLASH,CHILL,LEECH}
const BASES:=["Kiln Bell","Swiftwick","Cinder Cage","Iron Hull","Windcloak","Leechskin","Far Glass","Rime Lens","Starburst"]
const AFFIXES:=["Fierce","Vital","Keen","Quick","Fleet","Lucid","Volatile","Glacial","Hungry"]
const QUALITIES:=["Starter","Fine","Rare","Relic"]
var mode:=3
var archetype:=LAMP
var guard:=0
var layout:=0
var blocks:Array[Dictionary]=[]
var corners:Array[Vector2i]=[]
var paths:Array[PackedInt32Array]=[]
var blast_at:=-100
var blast_center:=Vector2.ZERO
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
var gear:Array[Dictionary]=[]
var stash:Array[Dictionary]=[]
var pending:Dictionary={}
var from_pack:=-1
var totals:Array[int]=[0,0,0,0,0,0,0,0,0]
var event:=false
var walking:=false
var halls:Dictionary={}
var room_change:=0
var skills:Array[int]=[0,0,0,0,0,0,0,0]
var options:Array[int]=[]
var enemies:Array[Dictionary]=[]
var warnings:Array[Dictionary]=[]
var bolts:Array[Vector2]=[]
var sparks:Array[Dictionary]=[]
var fired_at:=-100
var burst_at:=-100
var burst_center:=Vector2.ZERO

func _init(initial:int,duration:int) -> void:
	state=initial
	for i in 3:gear.append(_plain(i))
	limit=duration
	_next_floor()
	draft=CLASS

func roll(n:int) -> int:
	state=state*48271%2147483647
	return state%n

func maximum() -> int:return HEALTH[archetype]+totals[LIFE]+skills[5]*6
func damage() -> int:return POWER[archetype]+totals[FORCE]+skills[4]
func reach() -> int:return RANGE[archetype]+totals[DISTANCE]
func speed() -> int:return SPEED[archetype]+totals[PACE]
func period() -> int:return maxi(3,PERIOD[archetype]-skills[2]-totals[HASTE])
func radius() -> int:return RADIUS[archetype]
func power_name() -> String:return POWERS[archetype]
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
	halls.clear()
	sealed=true
	var row:=1+roll(2)
	var start:=row*5
	rooms[start]=HUNT
	for x in range(1,4):
		rooms[x+row*5]=HUNT
		row+=1 if row==0 else -1 if row==3 else 1 if roll(2) else -1
		rooms[x+row*5]=[0,CHEST,WARDEN,TRADER][x]
	rooms[4+row*5]=BOSS
	for room in [HUNT,CHEST,TRADER,ELITE,HUNT,SPRING,FORGE]:
		var branches:Array[int]=[]
		for i in 20:
			if not rooms[i] and i%5<4 and _attached(i):branches.append(i)
		var branch:=state%branches.size() if room in [SPRING,FORGE] else roll(branches.size())
		rooms[branches[branch]]=room
	_visit(start)

func _visit(dest:int,entry:=0) -> void:
	cell=dest
	room_change+=1
	var room:=rooms[cell]
	var gate:Vector2i=DOORS.get(-entry,CENTER)
	hero=Vector2i(300 if gate.x==300 else 64 if gate.x<300 else 536,180 if gate.y==180 else 58 if gate.y<180 else 302)
	walking=false
	previous=hero
	target=hero
	warnings.clear()
	enemies.clear()
	bolts.clear()
	sparks.clear()
	hurt=23 if entry else 0
	guard=0
	strike=0
	elapsed=0
	cooldown=mini(cooldown,30)
	burst_at=-100
	fired_at=-100
	blast_at=-100
	draft=MAP
	event=false
	if halls.has(cell):
		layout=halls[cell].layout
		blocks=halls[cell].blocks
	else:
		blocks=[]
		layout=0
	if seen.has(cell):
		_navigation()
		return
	seen[cell]=true
	visited+=1
	if room in [SPRING,FORGE,TRADER,CHEST]:
		event=true
		_navigation()
		return
	draft=-1
	var chief:=4 if room==BOSS else 3 if room in [WARDEN,ELITE] else 0
	# A patrol always has a caster beyond starter range and a slow guard.
	# Stagger each wall's entrances so foes cannot stack on the first tick.
	var count:=mini(14,6+floori(threat()/3.))-(1 if chief else 0)
	var caster:=-1 if chief else roll(2)
	for i in count:
		var kind:=CRAB
		if i==0 and chief:kind=chief
		elif i==caster:kind=MAGE
		elif not chief and i==3:kind=GUARD
		elif visited>1:kind=RAM+roll(3) if i==4 else [CRAB,CRAB,GUARD,RAM,MOTH,EEL][roll(6)]
		var health:int=[7,9,13,32,60,12,7,8][kind]+floori(threat()*.5)*(5 if kind==LORD else 3 if kind==KEEPER else 1)
		health+=floori(threat()*threat()/55.)*(3 if kind==LORD else 2 if kind==KEEPER else 1)
		var edge:=i%4
		var lane:=floori((280. if edge<2 else 432.)/ceili((count-edge)/4.))
		var offset:=floori(i/4.)*lane+roll(lane-32)
		var x:=(564 if edge else 36) if edge<2 else 100+offset
		var y:=56+offset if edge<2 else 42 if edge==2 else 318
		var p:=Vector2i(x,y)
		var delay:=22+roll(18 if visited==1 else 30)
		enemies.append({"at":p,"previous":p,"hp":health,"max":health,"kind":kind,"delay":delay,"slow":0,"hit":-100,
			"push":Vector2i.ZERO,"aim":p,"wind":0,"dash":0,"stun":0,"turn":1 if i%2 else -1,"id":i})
	layout=0 if visited==1 else 1+roll(LAYOUTS.size()-1)
	var shape:Array=LAYOUTS[layout]
	var flip:=roll(2)
	blocks.clear()
	for i in shape.size():
		var b:Array=shape[i]
		blocks.append({"at":Vector2i(600-b[0] if flip else b[0],b[1]),"half":Vector2i(b[2],b[3]),"powder":i==shape.size()-1})
	halls[cell]={"layout":layout,"blocks":blocks}
	_navigation()

func connected(step:int) -> bool:
	var dest:=cell+step
	return DOORS.has(step) and dest>=0 and dest<20 and rooms[dest]!=0 and adjacent(cell,dest)

func can_exit(step:int) -> bool:
	return draft==MAP and not event and connected(step) and (rooms[cell+step]!=BOSS or not sealed)

func _explore(action:int) -> void:
	previous=hero
	if action>=PACK:
		from_pack=action-PACK
		pending=stash[from_pack]
		draft=LOOT
		walking=false
		target=hero
		return
	if action:
		target=CENTER if action==1 else _destination(Vector2i((action-2)%600,floori((action-2)/600.)))
		walking=true
	if not walking:return
	hero=_walk(hero,target,speed())
	var room:=rooms[cell]
	if (event or room==BOSS) and target.distance_squared_to(CENTER)<=40*40 and hero.distance_squared_to(CENTER)<=38*38:
		walking=false
		target=hero
		if room==BOSS:
			hp=mini(maximum(),hp+8)
			_next_floor()
			return
		event=false
		if room==CHEST:_drop(1)
		else:draft=MARKET if room==TRADER else room
		return
	for step:int in DOORS:
		if not can_exit(step):continue
		var door:Vector2i=DOORS[step]
		if target.distance_squared_to(door)<=32*32 and hero.distance_squared_to(door)<=29*29:
			_visit(cell+step,step)
			return
	if hero==target:walking=false

func _plain(slot:int) -> Dictionary:
	return {"slot":slot,"base":-1,"quality":0,"stats":[0,0,0,0,0,0,0,0,0],"value":0,"name":"Plain "+SLOTS[slot]}

func _drop(extra:int,slot:=-1) -> void:
	if slot<0:slot=roll(3)
	var item:=_plain(slot)
	var s:Array=item.stats
	var base:=slot*3+roll(3)
	var luck:=roll(100)+extra*12
	var quality:=3 if luck>=95 else 2 if luck>=65 else 1
	var strength:=1+mini(5,floori(threat()/9.))+roll(2)
	match base:
		0:
			s[FORCE]=strength+2
			s[HASTE]=-2
		1:
			s[HASTE]=2
			s[DISTANCE]=-18
		2:
			s[FORCE]=strength
			s[SPLASH]=1
		3:
			s[LIFE]=strength*5+6
			s[PACE]=-1
		4:
			s[LIFE]=strength*2
			s[PACE]=2
		5:
			s[LIFE]=strength*3
			s[LEECH]=1
		6:s[DISTANCE]=strength*14+20
		7:
			s[FOCUS]=16
			s[CHILL]=6
		8:
			s[SPLASH]=2
			s[DISTANCE]=-12
	var pool:Array[int]=[]
	for i in s.size():
		if not s[i]:pool.append(i)
	for i in quality:
		var stat:int=pool.pop_at(roll(pool.size()))
		s[stat]=[1,4,14,1,1,8,1,7,1][stat]+(roll(3) if stat<=DISTANCE else 0)
		if i==0:item.name=AFFIXES[stat]+" "+BASES[base]
	item.base=base
	item.quality=quality
	item.value=2*quality+strength
	pending=item
	draft=LOOT

func _decide(action:int) -> void:
	var item_slot:int=pending.slot
	var old:Dictionary=gear[item_slot]
	if from_pack>=0:stash.remove_at(from_pack)
	if action==1:
		if old.quality:stash.append(old)
		gear[item_slot]=pending
		for i in totals.size():totals[i]+=pending.stats[i]-old.stats[i]
		hp=mini(hp,maximum())
	elif action==2:gold+=pending.value
	elif action==3:tonics+=1
	elif from_pack>=0:stash.insert(from_pack,pending)
	else:stash.append(pending)
	pending={}
	from_pack=-1
	draft=MAP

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
	target=hero
	walking=false
	warnings.clear()
	_drop(2 if room==BOSS else 1 if room in [WARDEN,ELITE] else 0)
	if xp>=required():
		xp-=required()
		level+=1
		_offer()

func allows(action:int) -> bool:
	if draft==MAP:
		if action>=PACK:return action-PACK<stash.size()
		if action==1:return event or rooms[cell]==BOSS
		return action>=0 and action<=216001
	if draft==LOOT:return action>=1 and action<=4 and not pending.is_empty()
	if draft==SPRING:return (action==1 and hp<maximum()) or action==2 or (action==3 and hp>6)
	if draft>=0:return action>=1 and action<=3 and (draft!=MARKET or gold>=[12,5,0][action-1])
	if action==POTION:return tonics>0 and hp<maximum()
	return action>=0 and action<=216001 and (action!=1 or cooldown<=0)

func _choose(action:int) -> void:
	match draft:
		CLASS:
			archetype=action-1
			hp=maximum()
			draft=-1
		SPRING:
			if action==3:
				hp-=6
				_offer()
				return
			if action==1:hp=mini(maximum(),hp+16)
			else:tonics+=1
			draft=MAP
		FORGE:_drop(2,action-1)
		SKILL:
			var id:=options[action-1]
			if id==8:tonics+=1
			elif id==9:gold+=6
			else:skills[id]+=1
			if id==5:hp+=6
			draft=MAP if pending.is_empty() else LOOT
		LOOT:_decide(action)
		MARKET:
			gold-=[12,5,0][action-1]
			if action==1:_offer()
			else:
				if action==2:tonics+=1
				draft=MAP

func _velocity(at:Vector2i,dest:Vector2i,pace:int) -> Vector2i:
	var delta:=dest-at
	var m:=maxi(pace,maxi(absi(delta.x),absi(delta.y)))
	return Vector2i(int(float(delta.x*pace)/m),int(float(delta.y*pace)/m))

func _clamp(p:Vector2i) -> Vector2i:
	return p.clamp(Vector2i(24,28),Vector2i(576,332))

# Integer segment vs expanded box. The perpendicular separating axis
# keeps charges from clipping corners and bolts from crossing a pillar.
func _blocked(a:Vector2i,b:Vector2i,pad:=10) -> Dictionary:
	var d:=b-a
	var span:=d.abs()
	for wall in blocks:
		var h:Vector2i=wall.half+Vector2i.ONE*pad
		var r:Vector2i=a-wall.at
		if absi(2*r.x+d.x)>2*h.x+span.x or absi(2*r.y+d.y)>2*h.y+span.y:continue
		if absi(r.x*d.y-r.y*d.x)<=h.x*span.y+h.y*span.x:return wall
	return {}

func _length(a:Vector2i,b:Vector2i) -> int:
	return floori(sqrt(a.distance_squared_to(b)))

func _navigation() -> void:
	corners.clear()
	paths.clear()
	for b in blocks:
		for dx in [-1,1]:
			for dy in [-1,1]:corners.append(b.at+(b.half+Vector2i(13,13))*Vector2i(dx,dy))
	for a in corners:
		var row:=PackedInt32Array()
		for b in corners:row.append(100000 if _blocked(a,b) else _length(a,b))
		paths.append(row)
	for k in paths.size():
		var via:=paths[k]
		for row in paths:
			var leg:=row[k]
			for j in row.size():row[j]=mini(row[j],leg+via[j])

func _destination(p:Vector2i) -> Vector2i:
	var t:=_clamp(p)
	var b:=_blocked(t,t)
	if not b:return t
	var d:Vector2i=t-b.at
	if absi(d.x)-b.half.x>absi(d.y)-b.half.y:t.x=b.at.x+(-1 if d.x<0 else 1)*(b.half.x+11)
	else:t.y=b.at.y+(-1 if d.y<0 else 1)*(b.half.y+11)
	return t

func _waypoint(a:Vector2i,b:Vector2i) -> Vector2i:
	if not _blocked(a,b):return b
	var best:=100000
	var next:=a
	var legs:=PackedInt32Array()
	for q in corners:legs.append(100000 if _blocked(q,b) else _length(q,b))
	for i in corners.size():
		var p:=corners[i]
		if a==p or _blocked(a,p):continue
		var first:=_length(a,p)
		for j in legs.size():
			var cost:=first+paths[i][j]+legs[j]
			if cost<best:
				best=cost
				next=p
	return next

func _walk(a:Vector2i,b:Vector2i,pace:int) -> Vector2i:
	var goal:=_waypoint(a,b)
	var v:=_velocity(a,goal,pace)
	var next:=_clamp(a+v)
	if not _blocked(a,next):return next
	if not v.x:next.x+=signi(goal.x-a.x)
	if not v.y:next.y+=signi(goal.y-a.y)
	var side:=Vector2i(next.x,a.y)
	if not _blocked(a,side):a.x=side.x
	if not _blocked(a,Vector2i(a.x,next.y)):a.y=next.y
	return a

func _detonate(keg:Dictionary) -> void:
	blocks.erase(keg)
	_navigation()
	blast_center=keg.at
	blast_at=ticks
	for e in enemies:
		if keg.at.distance_squared_to(e.at)<=97*97:
			e.hp-=8
			e.hit=ticks
			e.stun=12
			e.wind=0
			e.dash=0
			e.push=_velocity(keg.at,e.at,14)

func _rush(e:Dictionary,v:Vector2i) -> void:
	var next:=_clamp(e.at+v)
	var wall:=_blocked(e.at,next)
	if not wall and next==e.at+v:
		e.at=next
		return
	e.dash=0
	e.push=Vector2i.ZERO
	e.stun=13
	e.hp-=3
	e.hit=ticks
	if wall and wall.powder:_detonate(wall)

func charge_end(e:Dictionary) -> Vector2i:
	# Preview exactly how far this creature can travel before it hits cover.
	var at:Vector2i=e.at
	for i in 16:
		if at==e.aim:break
		var next:=at+_velocity(at,e.aim,17 if e.kind==RAM else 13)
		if _blocked(at,next):break
		at=next
	return at

func _enemy_step(e:Dictionary) -> void:
	var kind:int=e.kind
	var chief:=kind in [KEEPER,LORD]
	var pace:=maxi(1,mini(6,3+floori(threat()/7.))-(1 if kind in [GUARD,LORD] else 0)-(2 if e.slow>0 else 0))
	e.slow-=1
	if e.push!=Vector2i.ZERO:
		var v:Vector2i=e.push
		e.push=Vector2i(int(v.x*2./3.),int(v.y*2./3.))
		_rush(e,v)
		return
	if e.stun>0:
		e.stun-=1
		return
	if e.wind>0:
		e.wind-=1
		if e.wind==0:e.dash=16
		return
	if e.dash>0:
		e.dash-=1
		_rush(e,_velocity(e.at,e.aim,17 if kind==RAM else 13))
		if e.at==e.aim:e.dash=0
		return
	var d:=hero.distance_squared_to(e.at)
	e.delay-=1
	if e.delay<=0:
		e.turn=1 if roll(2) else -1
		e.delay=25+roll(22)
		if kind==RAM or (kind==GUARD and elapsed>55) or (chief and elapsed>64 and roll(2)):
			e.aim=hero
			e.wind=13 if kind==RAM else 17
			return
		if kind==MAGE or chief or kind==MOTH:
			var boss:=kind==LORD
			warnings.append({"at":hero,"radius":74 if boss else 56 if chief else 33 if kind==MOTH else 40,"delay":16,"power":6 if boss else 3})
			e.delay=33 if boss else 48
	var aim:=hero
	if kind==MAGE and d<=(210*210 if archetype==FROST else 172*172):return
	if (kind==MOTH and d<143*143) or kind==EEL or (kind==CRAB and e.delay<16 and d>75*75):
		var side:=91 if kind==MOTH else 54 if kind==EEL else 35
		var offset:=_velocity(e.at,hero,side)
		var t:Vector2i=e.at if kind==MOTH else hero
		aim=_destination(t+Vector2i(-offset.y,offset.x)*int(e.turn))
	e.at=_walk(e.at,aim,pace+2 if kind==EEL else pace)

func _hit(power:int) -> void:
	if hurt<=0 and guard<=0:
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
			if e.hp>0 and i not in struck and d<nearest and not _blocked(hero,e.at,0):
				nearest=d
				victim=i
		if victim<0:break
		if not struck:bolts.clear()
		struck.append(victim)
		var foe:Dictionary=enemies[victim]
		foe.hp-=damage()
		foe.hit=ticks
		foe.slow=maxi(foe.slow,skills[6]*9+totals[CHILL]+(9 if archetype==FROST else 0))
		strike=period()
		fired_at=ticks
		bolts.append(Vector2(foe.at))
		var splash:=skills[1]+totals[SPLASH]+int(archetype==BASTION)
		if splash:
			for i in enemies.size():
				if i!=victim and enemies[i].at.distance_squared_to(foe.at)<=65*65:
					enemies[i].hp-=splash
					enemies[i].hit=ticks

func _fight(action:int) -> void:
	if action==POTION:
		tonics-=1
		hp=mini(maximum(),hp+12)
	elif action>=2:target=_destination(Vector2i((action-2)%600,floori((action-2)/600.)))
	previous=hero
	hero=_walk(hero,target,speed())
	cooldown-=1
	strike-=1
	hurt-=1
	if guard>0:guard-=1
	if action==1:
		cooldown=maxi(24,90-12*skills[3]-totals[FOCUS])
		burst_at=ticks
		burst_center=hero
		if archetype==BASTION:guard=24
		for b in blocks:
			if b.powder and hero.distance_squared_to(b.at)<=radius()*radius():
				_detonate(b)
				break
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
		if e.hp<=0:continue
		e.previous=e.at
		_enemy_step(e)
		if action==1 and e.at.distance_squared_to(hero)<=radius()*radius():
			e.hp-=damage()+3
			e.hit=ticks
			e.dash=0
			e.wind=0
			if archetype==FROST:
				e.stun=23
				e.slow=38
			else:e.push=_velocity(hero,e.at,18 if archetype==LAMP else 13)
	if strike<=0:_fire()
	var alive:Array[Dictionary]=[]
	for e in enemies:
		var chief:bool=e.kind in [KEEPER,LORD]
		if e.hp<=0:
			_score([40,55,70,190,360,75,60,55][e.kind])
			gold+=4 if chief else 1
			xp+=3 if chief else 1
			kills+=1
			if kills%5==0:hp=mini(maximum(),hp+skills[7]+totals[LEECH])
			sparks.append({"at":Vector2(e.at),"time":ticks})
		else:
			alive.append(e)
			if not e.stun and not e.wind and hero.distance_squared_to(e.at)<=(35*35 if chief else 24*24):
				_hit([3,2,4,4,6,5,2,3][e.kind]+floori(threat()/9.))
	enemies=alive
	if hp<=0:ended=true
	elif not enemies:_clear()

func tick(action:int) -> void:
	if ended or not allows(action):return
	if action:
		tape.append(ticks)
		tape.append(action)
	if draft==MAP:_explore(action)
	elif draft>=0:_choose(action)
	else:_fight(action)
	ticks+=1
	ended=ended or ticks>=limit
