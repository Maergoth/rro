extends RefCounted
## Phone game rules. Keep integer steps in sync with server/arcade-replay.ts.
## Only the sparse [tick, input] tape leaves the device at the end of play.
const IDS:=["kite","kiln","pearl","crypt"]
const TITLES:=["Kite Post","Glass Kiln","Pearl Tide","Salt Crypt"]
const LIMIT:=4800
const STEP:=.05
const PICKS:=[
	["+1 shield","+6 gate clearance","+16 pickup range","+15 per gate",
	"+50 per gold","+2 shields","Gentle descent","Longer crash protection",
	"+30 for clean gates","Double gold & +2 shields"],
	["Clear bottom row","Slower glass","+65 per clear","+10 per tile",
	"Clear tallest column","Solid next piece","+100 for 6+ tiles","Triple chain bonus","Clear two bottom rows"],
	["+2 pearls","Wider net","+10 per chain hit","+10 per peg"]]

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
	const EVERY:=40
	const RARITIES:=["gray","green","gray","green","blue","blue","purple","green","purple","orange"]
	const WEIGHTS:=[20,13,20,13,8,8,4,10,4,1]
	var options:Array[int]=[]
	var scroll:=0
	var boost:=false
	var gold:=50
	var fall_limit:=11
	var protection:=16
	var clean:=0
	var previous_y:=180
	var previous_scroll:=0
	var previous_dy:=0

	func reward() -> void:
		level+=1
		points+=100
		draft=0
		options.clear()
		var weights:Array=WEIGHTS.duplicate()
		if fall_limit<=6:weights[6]=0
		if wide>=60:weights[1]=0
		for pick in 3:
			var total:=0
			for weight in weights:total+=int(weight)
			var ticket:=roll(total)
			for i in weights.size():
				ticket-=weights[i]
				if ticket<0:
					options.append(i)
					weights[i]=0
					break

	func perk_name(index:int) -> String:
		return PICKS[0][options[index]]

	func _init(initial:int) -> void:
		super(initial,0)
		towers=[Vector2i(335,180),Vector2i(610,110+roll(141)),Vector2i(885,110+roll(141))]

	func gap() -> int:
		return mini(104,maxi(43,74-3*level)+wide)

	func step(action:int) -> void:
		previous_y=y
		previous_scroll=scroll
		previous_dy=dy
		if draft>=0:
			draft=-1
			match options[action-1]:
				0:shield+=1
				1:wide+=6
				2:magnet+=16
				3:bonus+=15
				4:gold+=50
				5:shield+=2
				6:fall_limit=maxi(6,fall_limit-3)
				7:protection+=24
				8:clean+=30
				9:
					gold*=2
					shield+=2
			return
		if action&4:boost=not boost
		var speed:=mini(10,5+level)*(2 if boost else 1)
		scroll+=speed
		dy=-8 if action&1 else mini(fall_limit,dy+1)
		y+=dy
		grace-=1
		var hit:=y<10 or y>350
		for i in towers.size():
			var t:=towers[i]
			t.x-=speed
			var distance:=absi(t.y-y)
			if absi(t.x-105)<=28 and distance+10>gap():hit=true
			if t.x<105 and t.x+speed>=105:
				points+=60+bonus+(gold if distance<=18+magnet else 0)+(clean if not hit and grace<=0 else 0)
				gates+=1
				if gates%EVERY==0:reward()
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
			grace=protection
			dy=0
			y=180
			previous_y=y

class Kiln extends Run:
	const DIRECTIONS:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
	var grid:=PackedInt32Array()
	var x:=3
	var y:=0
	var rot:=0
	var fall:=0
	const RARITIES:=["green","gray","blue","gray","green","blue","purple","orange","purple"]
	var options:Array[int]=[]
	var big:=0
	var multiplier:=1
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

	func reward() -> void:
		# Level progress and score are separate. Only clearing glass scores.
		level+=1
		draft=0
		options.clear()
		var weights:=[12,20 if slow<18 else 0,8,20,12,8,4,1,4]
		for pick in 3:
			var ticket:=roll(int(weights.reduce(func(a,b):return a+b)))
			for i in weights.size():
				ticket-=weights[i]
				if ticket<0:
					options.append(i)
					weights[i]=0
					break

	func perk_name(index:int) -> String:
		return PICKS[1][options[index]]

	func valid(px:int,py:int,r:int) -> bool:
		for i in pair.size():
			var p:Vector2i=Vector2i(px,py)+DIRECTIONS[r]*i
			if p.x<0 or p.x>=8 or p.y<0 or p.y>=12 or grid[p.x+p.y*8]:return false
		return true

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
			points+=cleared*(20+bonus)*(1+(combo-1)*multiplier)+chain+(big if cleared>=6 else 0)
			combo+=1

	func step(action:int) -> void:
		if draft>=0:
			draft=-1
			var perk:=options[action-1]
			match perk:
				0,4,8:
					var col:=-1
					if perk==4:
						var highest:=Array(grid).find_custom(func(v):return v!=0)
						if highest>=0:col=highest%8
					for i in 96:
						if not grid[i] or (i%8!=col if perk==4 else i<(80 if perk==8 else 88)):continue
						grid[i]=0
						points+=20+bonus
					settle()
				1:slow+=2
				2:chain+=65
				3:bonus+=10
				5:upcoming.fill(upcoming[0])
				6:big+=100
				7:multiplier+=2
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
		for i in pair.size():grid[index+[1,8,-1,-8][rot]*i]=pair[i]
		settle()
		x=3
		y=0
		rot=0
		pair=upcoming
		upcoming=[1+roll(4),1+roll(4)]
		# Preview the first long piece one drop before level three.
		if placed+2>=12:upcoming.append(1+roll(4))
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
	var orange:Dictionary={}
	var previous_net:=530
	var trail:Array[Vector2]=[]
	var sparkle:=Vector2.ZERO
	var lit_until:=-1

	func _init(initial:int) -> void:
		super(initial,2)
		rack()

	func rack() -> void:
		pegs.clear()
		orange.clear()
		var rows:=mini(7,4+level)
		# Open lanes first, then staggered reefs, chevrons and split waves.
		for row in rows:
			for col in 9:
				var dx:=roll(21)-10
				var dy:=roll(13)-6
				var px:int=50+62*col+dx
				var py:int=86+int(204.*row/(rows-1))+dy
				if level>1:
					px=60+60*col+dx/2
					var bend:=absi(col-4)
					var reef:=(level-2)%3
					match reef:
						0:px+=16 if row%2 else -16
						1:py+=9*(bend-2)
						2:
							px+=8*(row%3-1)
							py+=[0,18,24,18,0,-18,-24,-18,0][col]
					py=py-dy+int(dy*.5)
				pegs.append(Vector2i(px,py))
		for i in target():
			var row:int=(i*3+floori(i/3.))%rows
			var col:int=[4,1,7,3,6,2,5,0,8][i]
			orange[pegs[row*9+col]]=true

	func net() -> int:
		return 70+absi(clock*5%920-460)

	func target() -> int:
		return mini(9,2+level)

	func step(action:int) -> void:
		if draft>=0:
			match choose(action):
				0:balls+=2
				1:wide+=18
				2:combo+=10
			return
		previous_net=net()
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
			if orange.erase(pegs[i]):cleared+=1
			pegs.remove_at(i)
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
		if orange.is_empty():
			reward()
			cleared=0
			balls+=4
			rack()
		elif not balls:ended=true

const Crypt=preload("res://scripts/salt_crypt.gd")

static func create(game:int,initial:int) -> RefCounted:
	match game:
		0:return Kite.new(initial)
		1:return Kiln.new(initial)
		2:return Pearl.new(initial)
	return Crypt.new(initial,LIMIT)
