extends RefCounted
## Phone game rules. Keep integer steps in sync with server/arcade-replay.ts.
## Only the sparse [tick, input] tape leaves the device at the end of play.
const IDS:=["kite","kiln","pearl","crypt"]
const TITLES:=["Kite Post","Glass Kiln","Pearl Tide","Salt Crypt"]
const LIMIT:=4800
const STEP:=.05
const PICKS:=[
	["+1 shield","Wider gates","+12 pickup range","+10 per gate"],
	["Clear bottom row","Slower glass","+65 per cascade","+10 per tile"],
	["+2 pearls","Wider net","+10 per chain hit","+10 per peg"],
	["+5 health","+1 damage","+30 bolt range","+10 per guard"]]

class Run:
	var state:=1
	var ticks:=0
	var points:=0
	var level:=1
	var bonus:=0
	var ended:=false
	var draft:=-1
	var tape:Array[int]=[]
	var mode:int

	func _init(initial:int,game:int) -> void:
		state=initial
		mode=game

	func roll(n:int) -> int:
		state=state*48271%2147483647
		return state%n

	func reward() -> void:
		level+=1
		points+=100
		draft=roll(4)

	func perk_name(index:int) -> String:
		return PICKS[mode][(draft+index)%4]

	func choose(action:int) -> int:
		var perk:int=(draft+action-1)%4
		draft=-1
		if perk==3:bonus+=10
		return perk

	func step(_action:int) -> void:
		pass

	func tick(action:int) -> void:
		if ended or (draft>=0 and (action<1 or action>3)):return
		if action:
			tape.append(ticks)
			tape.append(action)
		step(action)
		ticks+=1
		ended=ended or ticks>=LIMIT

class Kite extends Run:
	var y:=180
	var dy:=0
	var shield:=1
	var grace:=0
	var gates:=0
	var wide:=0
	var magnet:=0
	var towers:Array[Vector2i]=[]
	var scroll:=0

	func _init(initial:int) -> void:
		super(initial,0)
		towers=[Vector2i(335,180),Vector2i(610,110+roll(141)),Vector2i(885,110+roll(141))]

	func gap() -> int:
		return mini(104,maxi(43,74-3*level)+wide)

	func step(action:int) -> void:
		if draft>=0:
			match choose(action):
				0:shield+=1
				1:wide+=5
				2:magnet+=12
			return
		var speed:=mini(10,5+level)
		scroll+=speed
		dy=-8 if action else mini(11,dy+1)
		y+=dy
		grace-=1
		var hit:=y<10 or y>350
		for i in towers.size():
			var t:=towers[i]
			t.x-=speed
			var distance:=absi(t.y-y)
			if absi(t.x-105)<=28 and distance+10>gap():hit=true
			if t.x<105 and t.x+speed>=105:
				points+=60+bonus+(50 if distance<=18+magnet else 0)
				gates+=1
				if gates%4==0:reward()
			if t.x< -24:
				t.x+=825
				t.y=110+roll(141)
			towers[i]=t
		if hit:
			if grace<=0:
				if shield<=0:
					ended=true
					return
				shield-=1
			grace=16
			dy=0
			y=180

class Kiln extends Run:
	const DIRECTIONS:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
	var grid:=PackedInt32Array()
	var x:=3
	var y:=0
	var rot:=0
	var fall:=0
	var placed:=0
	var slow:=0
	var chain:=0
	var pair:Array[int]=[]
	var upcoming:Array[int]=[]
	var flashes:Array[int]=[]
	var lit_until:=-1

	func _init(initial:int) -> void:
		super(initial,1)
		grid.resize(96)
		pair=[roll(4)+1,roll(4)+1]
		upcoming=[roll(4)+1,roll(4)+1]
		for i in range(88,96,2):
			grid[i]=1+(int((i-88)*.5)+initial)%4
			grid[i+1]=grid[i]

	func valid(px:int,py:int,r:int) -> bool:
		var b:Vector2i=Vector2i(px,py)+DIRECTIONS[r]
		return px>=0 and px<8 and b.x>=0 and b.x<8 and py<12 and b.y>=0 and b.y<12 and not grid[px+py*8] and not grid[b.x+b.y*8]

	func settle() -> void:
		var combo:=1
		flashes.clear()
		while true:
			for col in 8:
				var dst:=col+88
				for i in range(dst,-1,-8):
					var v:int=grid[i]
					if v:
						grid[i]=0
						grid[dst]=v
						dst-=8
			var seen:={}
			var cleared:=0
			for i in 96:
				if not grid[i] or seen.has(i):continue
				var group:Array[int]=[i]
				seen[i]=true
				var at:=0
				while at<group.size():
					var k:=group[at]
					at+=1
					for j in [k-8,k+8,k-1 if k%8 else -1,k+1 if k%8<7 else -1]:
						if j>=0 and j<96 and grid[j]==grid[i] and not seen.has(j):
							group.append(j)
							seen[j]=true
				if group.size()>=4:
					for j in group:grid[j]=0
					cleared+=group.size()
					flashes.append_array(group)
					lit_until=ticks+6
			if not cleared:break
			points+=cleared*(20+bonus)*combo+chain
			combo+=1

	func step(action:int) -> void:
		if draft>=0:
			match choose(action):
				0:
					for i in range(88,96):grid[i]=0
					settle()
				1:slow+=2
				2:chain+=65
			return
		var px:int=x+(-1 if action==1 else 1 if action==2 else 0)
		var r:int=(rot+(1 if action==3 else 0))%4
		if action and valid(px,y,r):
			x=px
			rot=r
		fall+=1
		if fall<mini(22,maxi(4,16-level)+slow) and action!=4:return
		fall=0
		while valid(x,y+1,rot):
			y+=1
			if action!=4:return
		var index:int=x+y*8
		grid[index]=pair[0]
		grid[index+[1,8,-1,-8][rot]]=pair[1]
		settle()
		x=3
		y=0
		rot=0
		pair=upcoming
		upcoming=[1+roll(4),1+roll(4)]
		if not valid(3,0,0):ended=true
		else:
			placed+=1
			if placed%6==0:reward()

class Pearl extends Run:
	var x:=300
	var y:=26
	var vx:=0
	var vy:=0
	var balls:=6
	var age:=0
	var cleared:=0
	var wide:=0
	var combo:=0
	var clock:=0
	var streak:=0
	var pegs:Array[Vector2i]=[]
	var trail:Array[Vector2]=[]
	var sparkle:=Vector2.ZERO
	var lit_until:=-1

	func _init(initial:int) -> void:
		super(initial,2)
		rack()

	func rack() -> void:
		pegs.clear()
		for i in 45:
			pegs.append(Vector2i(50+62*(i%9)+roll(21)-10,86+51*floori(i/9.)+roll(13)-6))

	func net() -> int:
		return 70+absi(clock*5%920-460)

	func target() -> int:
		return mini(24,6+2*level)

	func step(action:int) -> void:
		if draft>=0:
			match choose(action):
				0:balls+=2
				1:wide+=18
				2:combo+=10
			return
		clock+=1
		if not age:
			if not action:return
			vx=action-15
			vy=4
			balls-=1
			streak=0
			trail.clear()
		trail.append(Vector2(x,y))
		if trail.size()>7:trail.pop_front()
		age+=1
		if age%3==0:vy=mini(15,vy+1)
		x+=vx
		y+=vy
		if x<8 or x>592:
			x=clampi(x,8,592)
			vx=-vx
		if y<9:
			y=9
			vy=absi(vy)
		for i in pegs.size():
			var delta:=Vector2i(x,y)-pegs[i]
			var d:=delta.length_squared()
			if d>400:continue
			var k:int=2*(vx*delta.x+vy*delta.y)
			if d and k<0:
				vx-=int(float(k*delta.x)/d)
				vy-=int(float(k*delta.y)/d)
			sparkle=pegs[i]
			lit_until=ticks+5
			pegs.remove_at(i)
			cleared+=1
			points+=35+bonus+streak*(6+combo)
			streak+=1
			break
		if y<348 and age<220:return
		if y>=348 and absi(x-net())<=42+wide:
			balls+=1
			points+=25
		age=0
		x=300
		y=26
		if cleared>=target():
			reward()
			cleared=0
			balls+=4
			rack()
		elif not balls:ended=true

class Crypt extends Run:
	var hero:=Vector2i(300,180)
	var target:=Vector2i(300,180)
	var hp:=10
	var damage:=1
	var reach:=115
	var cooldown:=0
	var strike:=0
	var hurt:=0
	var enemies:Array[Dictionary]=[]
	var bolt:=Vector2.ZERO

	func _init(initial:int) -> void:
		super(initial,3)
		wave()

	func wave() -> void:
		enemies.clear()
		for i in mini(15,3+level):
			var boss:=i==0 and level%3==0
			var health:=(2+floori(level*.5))*(3 if boss else 1)
			enemies.append({"at":Vector2i(575 if i%2 else 25,26+roll(309)),"hp":health,"max":health,"boss":boss})

	func move(at:Vector2i,dest:Vector2i,speed:int) -> Vector2i:
		var delta:=dest-at
		var m:=maxi(speed,maxi(absi(delta.x),absi(delta.y)))
		return at+Vector2i(int(float(delta.x*speed)/m),int(float(delta.y*speed)/m))

	func step(action:int) -> void:
		if draft>=0:
			match choose(action):
				0:hp+=5
				1:damage+=1
				2:reach+=30
			wave()
			return
		if action>=2:target=Vector2i(clampi((action-2)%600,20,580),clampi(floori((action-2)/600.),20,340))
		hero=move(hero,target,7)
		cooldown-=1
		strike-=1
		hurt-=1
		if action==1:cooldown=90
		var nearest:int=reach*reach+1
		var victim:=-1
		for i in enemies.size():
			var e:Dictionary=enemies[i]
			e.at=move(e.at,hero,mini(6,2+floori(level/3.))-(1 if e.boss else 0))
			var d:int=hero.distance_squared_to(e.at)
			if action==1 and d<=155*155:e.hp-=damage+2
			if e.hp>0 and d<nearest:
				victim=i
				nearest=d
		if strike<=0 and victim>=0:
			enemies[victim].hp-=damage
			bolt=enemies[victim].at
			strike=9
		var survivors:Array[Dictionary]=[]
		for e in enemies:
			if e.hp<=0:points+=(200 if e.boss else 40)+bonus
			else:
				survivors.append(e)
				if hurt<=0 and hero.distance_squared_to(e.at)<=(1296 if e.boss else 625):
					hurt=18
					hp-=3 if e.boss else 1
		enemies=survivors
		if hp<=0:ended=true
		elif enemies.is_empty():reward()

static func create(game:int,initial:int) -> Run:
	match game:
		0:return Kite.new(initial)
		1:return Kiln.new(initial)
		2:return Pearl.new(initial)
	return Crypt.new(initial)
