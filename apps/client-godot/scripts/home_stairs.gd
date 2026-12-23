extends "res://scripts/service_props.gd"
## One mesh per level. Both ends of the spiral meet the south landing.
const IRON:="173e46"
const OAK:="b16b3f"
const BRASS:="f6c16b"
const TREADS:=16
const Finish=preload("res://scripts/home_finish.gd")
var slab_size:=Vector2.ZERO
var slab_opening:=Rect2()

func _part(shape:String,at:Vector3,radii:Vector3,tint:String,angles:=Vector3.ZERO) -> void:
	surface.set_uv(Vector2(Finish.ALLOY if tint in [IRON,BRASS] else Finish.WOOD,0.))
	super._part(shape,at,radii,tint,angles)

func _rail(a:Vector3,b:Vector3) -> void:
	_part("box",(a+b)*.5,Vector3(.024,.024,a.distance_to(b)*.5+.008),OAK,Basis.looking_at(b-a).get_euler())

func spiral(above:bool,height:float,cutaway:bool,whole_house:=false,through:=false) -> Mesh:
	var key:="through" if through else "upstairs" if above else "downstairs"
	if cutaway:key+="-plan"
	if whole_house:key+="-through"
	if meshes.has(key):return meshes[key]
	_start()
	var offset:=-height if above else 0.
	var bottom:=-.54 if above and cutaway else offset
	# When the street sees both floors together, the lower run already
	# supplies every tread. The upper level contributes the guard only.
	if whole_house and above:bottom=0.
	var top:=.91 if above and not through else height
	var post_base:=Vector3.UP*bottom
	_part("disk",post_base,Vector3(.14,.044,.14),IRON)
	_part("disk",Vector3.UP*(top+bottom)*.5,Vector3(.052,(top-bottom)*.5,.052),IRON)
	var previous:=Vector3.ZERO
	# A middle landing exposes the last flight below the opening as well
	# as the next one above it. Keep the rail continuous across the join.
	var count:=TREADS*2 if through else TREADS
	for index:int in range(1,count+1):
		var turn:=TAU*index/TREADS
		var rise:=offset+height*index/TREADS
		if rise<bottom+.06:continue
		var outward:=Vector3(sin(turn),0,cos(turn))
		var center:=Vector3.UP*rise
		var angle:=Vector3(0,turn,0)
		_part("box",center+outward*.236-Vector3.UP*.035,Vector3(.097,.035,.225),OAK,angle)
		_part("box",center+outward*.236-Vector3.UP*.02+outward.cross(Vector3.UP)*.097,Vector3(.004,.012,.224),BRASS,angle)
		_part("disk",center,Vector3(.069,.022,.069),BRASS)
		var spindle:=center+outward*.437
		var length:=minf(.86,top-rise)
		if length<=0.:continue
		_part("disk",spindle+Vector3.UP*length*.5,Vector3(.013,length*.5,.013),IRON)
		var end:=spindle+Vector3.UP*length
		if previous!=Vector3.ZERO:_rail(previous,end)
		_part("pearl",end,Vector3.ONE*.036,BRASS)
		previous=end
	if above and not through:
		_part("pearl",Vector3.UP*top,Vector3.ONE*.069,BRASS)
		# Guard the opening on the three sides away from the landing.
		for index in 3:
			var angle:=index*PI*.5
			var edge:=Vector3(cos(angle),0,-sin(angle))*.48
			var along:=edge.cross(Vector3.UP)
			_rail(edge-along+Vector3.UP*.86,edge+along+Vector3.UP*.86)
			for i:int in range(6 if index==2 else 5):
				var p:=edge+along*(1.-i*.4)
				_part("disk",p+Vector3.UP*.43,Vector3(.018,.43,.018),IRON)
				_part("pearl",p+Vector3.UP*.86,Vector3.ONE*.035,BRASS)
		if whole_house:return _finish(key)
	if above and not whole_house:
		# A short shaft behind the steps hides the unloaded floor beneath.
		_part("box",post_base,Vector3(.5,.012,.5),"24232b")
		for index in 4:
			var angle:=index*PI*.5
			var panel:=Vector3(sin(angle)*.5,bottom*.5,cos(angle)*.5)
			_part("box",panel,Vector3(.51,-bottom*.5,.012),"50362d",Vector3(0,angle,0))
	if (not above or through) and not cutaway:
		if not whole_house:_part("box",Vector3.UP*(height-.031),Vector3(.515,.019,.515),"24232b")
		for index in 4:
			var angle:=index*PI*.5
			var trim:=Vector3(sin(angle)*.51,height-.055,cos(angle)*.51)
			_part("box",trim,Vector3(.53,.036,.03),OAK,Vector3(0,angle,0))
	return _finish(key)

func slab(size:Vector2,opening:Rect2) -> Mesh:
	# Keep just the current floor opening. A move replaces the old mesh,
	# while walking between floors can still reuse it.
	if meshes.has("slab") and size==slab_size and opening==slab_opening:return meshes.slab
	slab_size=size
	slab_opening=opening
	_start()
	var a:=opening.position
	var b:=opening.end
	_strip(size,Vector2.ZERO,Vector2(a.x,size.y))
	_strip(size,Vector2(b.x,0),size)
	_strip(size,Vector2(a.x,0),Vector2(b.x,a.y))
	_strip(size,Vector2(a.x,b.y),Vector2(b.x,size.y))
	return _finish("slab")

func _strip(size:Vector2,a:Vector2,b:Vector2) -> void:
	if b.x<=a.x or b.y<=a.y:return
	var p:=(a+b-size)*.5
	var span:=(b-a)*.5
	_part("box",Vector3(p.x,0,p.y),Vector3(span.x,.079,span.y),"ad814a")
