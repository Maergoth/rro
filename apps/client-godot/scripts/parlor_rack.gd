extends RefCounted
## A single table in logical pixels. Only the player at the table runs the
## solver. A spectator receives the positions and velocities of ten balls.
signal impact(kind:int,speed:float)
enum Sound {CUE, CLICK, RAIL, DROP}
enum Phase {AIM, ROLL, HAND, OVER}
enum Result {BREAK, PLAY, POT, SCRATCH, MISS, WRONG, SOFT_BREAK, NO_RAIL, WIN, OUT, THREE}
const FIELD:=Rect2(112,96,1056,528)
const R:=13.5
const TICK:=1./240.
const DRAG:=255.
const FOOT:=Vector2(870,360)
const HEAD:=Vector2(376,360)
const LIMIT:=20
const HOLE:=23.
const POCKETS:=[Vector2(105,89),Vector2(640,87),Vector2(1175,89),Vector2(105,631),Vector2(640,633),Vector2(1175,631)]
var banks:Array[PackedVector2Array]=[]
var p:=PackedVector2Array()
var v:=PackedVector2Array()
var phase:=Phase.AIM
var result:=Result.BREAK
var duo:=false
var turn:=0
var shots:=0
var fouls:=[0,0]
var target:=1
var first:=-1
var railed:=0
var down:=0
var debt:=0.

func _init() -> void:
	# Each rail has the same pair of bevels in the rendering, guide and
	# contact model. Jaw hits can rattle back out of a pocket.
	for s in [-1.,1.]:
		var x:float=FIELD.get_center().x+s*FIELD.size.x*.5
		banks.append(PackedVector2Array([Vector2(x+16*s,115),Vector2(x,129),Vector2(x,591),Vector2(x+16*s,605)]))
		for d in [-1.,1.]:
			var y:float=FIELD.get_center().y+d*FIELD.size.y*.5
			banks.append(PackedVector2Array([Vector2(x-19*s,y+16*d),Vector2(x-33*s,y),Vector2(640+26*s,y),Vector2(640+19*s,y+16*d)]))
	p.resize(10)
	v.resize(10)
	rack(false)

func rack(two:bool) -> void:
	duo=two
	turn=0
	shots=0
	down=0
	fouls=[0,0]
	phase=Phase.AIM
	result=Result.BREAK
	target=1
	debt=0.
	v.fill(Vector2.ZERO)
	p[0]=HEAD
	var colors:=[2,3,4,5,6,7,8]
	colors.shuffle()
	for col in 5:
		var n:=3-absi(col-2)
		for row in n:
			var id:int=1 if col==0 else 9 if col==2 and row==1 else colors.pop_back()
			p[id]=FOOT+Vector2(col*sqrt(3.)*R,(row*2+1-n)*R)

func free_at(x:Vector2) -> bool:
	if not FIELD.grow(-R).has_point(x):return false
	for i in range(1,10):
		if p[i].distance_squared_to(x)<pow(2.*R+.25,2.):return false
	for hole:Vector2 in POCKETS:
		if x.distance_squared_to(hole)<pow(HOLE+2.,2.):return false
	return true

func place(x:Vector2) -> bool:
	if phase!=Phase.HAND or not free_at(x):return false
	p[0]=x
	phase=Phase.AIM
	result=Result.PLAY
	return true

func shot_speed(power:float) -> float:
	return 60.+minf(1.,power)*1660.

func strike(direction:Vector2,power:float) -> void:
	if phase!=Phase.AIM or power<.035 or direction.is_zero_approx():return
	shots+=1
	first=-1
	railed=0
	down=0
	v[0]=direction.normalized()*shot_speed(power)
	phase=Phase.ROLL
	impact.emit(Sound.CUE,v[0].length())

func advance(dt:float) -> void:
	if phase!=Phase.ROLL:return
	debt+=minf(.1,dt)
	while debt>=TICK and phase==Phase.ROLL:
		debt-=TICK
		step()

func step() -> void:
	var moving:=false
	for i in 10:
		if v[i]==Vector2.ZERO:continue
		moving=true
		p[i]+=v[i]*TICK
		v[i]=v[i].move_toward(Vector2.ZERO,DRAG*TICK)
		if not FIELD.grow(-R-2.).has_point(p[i]):edge(i)
	if not moving:
		settle()
		return
	for i in 9:
		if p[i]==Vector2.ZERO:continue
		for j in range(i+1,10):
			if p[j]==Vector2.ZERO:continue
			var gap:=p[j]-p[i]
			var d2:=gap.length_squared()
			if d2>=4.*R*R or d2==0.:continue
			var d:=sqrt(d2)
			var normal:=gap/d
			var shift:=normal*(R-.5*d+.0001)
			p[i]-=shift
			p[j]+=shift
			var speed:=normal.dot(v[i]-v[j])
			if speed<=0.:continue
			if i==0 and first<0:first=j
			var impulse:=normal*(speed*.986)
			v[i]-=impulse
			v[j]+=impulse
			if speed>50.:impact.emit(Sound.CLICK,speed)

func edge(i:int) -> void:
	for hole:Vector2 in POCKETS:
		if p[i].distance_squared_to(hole)<HOLE*HOLE:
			impact.emit(Sound.DROP,v[i].length())
			p[i]=Vector2.ZERO
			v[i]=Vector2.ZERO
			if i>0:down+=1
			return
	for bank:PackedVector2Array in banks:
		for k in 3:
			var delta:=p[i]-Geometry2D.get_closest_point_to_segment(p[i],bank[k],bank[k+1])
			if delta.length_squared()>=R*R:continue
			var normal:=delta.normalized()
			p[i]+=(R-delta.length())*normal
			var speed:=-v[i].dot(normal)
			if speed<=0.:continue
			v[i]+=normal*(speed*1.81)
			if first>=0:railed|=1<<i
			if speed>30.:impact.emit(Sound.RAIL,speed)

func settle() -> void:
	var fault:=Result.PLAY
	if p[0]==Vector2.ZERO:fault=Result.SCRATCH
	elif first<0:fault=Result.MISS
	elif first!=target:fault=Result.WRONG
	elif down==0:
		var count:=0
		for number in range(1,10):
			if railed&(1<<number):count+=1
		if shots==1 and count<4:fault=Result.SOFT_BREAK
		elif not railed:fault=Result.NO_RAIL
	debt=0.
	var foul:=fault!=Result.PLAY
	if not foul and p[9]==Vector2.ZERO:
		result=Result.WIN
		phase=Phase.OVER
		return
	if foul:
		p[0]=Vector2.ZERO
		# Re-spot the nine, keeping other object balls down after a foul.
		if p[9]==Vector2.ZERO:
			for offset in range(0,260):
				if free_at(FOOT+Vector2(offset,0)):
					p[9]=FOOT+Vector2(offset,0)
					break
		fouls[turn]+=1
	else:fouls[turn]=0
	for i in range(1,10):
		if p[i]!=Vector2.ZERO:
			target=i
			break
	if duo and (foul or not down):turn=1-turn
	if duo and fouls[1-turn]>=3:
		result=Result.THREE
		phase=Phase.OVER
	elif not duo and shots>=LIMIT:
		result=Result.OUT
		phase=Phase.OVER
	else:
		phase=Phase.HAND if foul else Phase.AIM
		result=fault if foul else Result.POT if down else Result.PLAY

# Find the first centre-line impact. Sweep the cue ball's radius against
# both edges and endpoints at the mouths of the six pockets.
func ray_circle(axis:Vector2,x:Vector2,r:float) -> float:
	var offset:=x-p[0]
	var cross:=offset.cross(axis)
	var along:=offset.dot(axis)
	if along<=0. or absf(cross)>r:return INF
	return maxf(0.,along-sqrt(maxf(0.,r*r-cross*cross)))

func guide(axis:Vector2) -> Dictionary:
	var length:=INF
	var id:=-1
	var normal:=Vector2.ZERO
	for i in range(1,10):
		if p[i]==Vector2.ZERO:continue
		var hit:=ray_circle(axis,p[i],R*2.)
		if hit<length:
			length=hit
			id=i
			normal=(p[0]+axis*hit-p[i]).normalized()
	for hole:Vector2 in POCKETS:
		var hit:=ray_circle(axis,hole,HOLE)
		if hit<length:
			length=hit
			id=0
			normal=Vector2.ZERO
	for bank:PackedVector2Array in banks:
		for k in 3:
			var segment:=bank[k+1]-bank[k]
			var n:=segment.orthogonal().normalized()
			if axis.dot(n)>0.:n=-n
			if axis.dot(n)>=-.0001:continue
			var hit:=(bank[k]+R*n-p[0]).dot(n)/axis.dot(n)
			if hit<-.001 or hit>=length:continue
			var slide:=(p[0]+axis*hit-bank[k]).dot(segment)
			if slide<0. or slide>segment.length_squared():continue
			length=maxf(0.,hit)
			id=-1
			normal=n
		for tip in bank:
			var hit:=ray_circle(axis,tip,R)
			if hit<length:
				id=-1
				length=hit
				normal=(p[0]+axis*hit-tip).normalized()
	return {"number":id,"point":p[0]+axis*minf(length,1300.),"normal":normal}
