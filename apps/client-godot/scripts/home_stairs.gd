extends "res://scripts/service_props.gd"
## One mesh per level. Both ends of the spiral meet the south landing.
const IRON:="173e46"
const OAK:="b16b3f"
const BRASS:="f6c16b"
const TREADS:=16
const Finish=preload("res://scripts/home_finish.gd")
# Metres. A 2 x 2 opening and the reserved row immediately south of it
# remain the whole footprint, including the approach and the step off.
const START:=PI*.3125
const SWEEP:=TAU-START*2.
const RADIUS:=.326
const RUN_IN:=.16
const RUN_OUT:=1.-RUN_IN
const FIRST_RISER:=.09
const LENGTH:=4.05
const HOME_EYE:=preload("res://scripts/local_walk.gd").EYE
var lower:=-1
var opening:=Rect2i()
var progress:=0.
var facing:=0.
var low_entry:=Vector2.ZERO
var high_entry:=Vector2.ZERO

func walking() -> bool:
	return lower>=0

func leave() -> void:
	lower=-1

func start(steps:Rect2i,level:int,count:int,at:Vector2,north:float,reach:float) -> bool:
	if count<2 or not steps.has_area() or north<.3:return false
	var offset:=at-Vector2(steps.get_center())
	if offset.y<1.32 or offset.y>1.+reach or absf(offset.x)>.72:return false
	# At a through landing the lower treads rise on the right and the last
	# treads of the flight below meet the landing on the left.
	var up:=level==0 or (level<count-1 and offset.x>=0.)
	opening=steps
	lower=level if up else level-1
	progress=0. if up else 1.
	facing=0. if up else PI
	low_entry=offset if up else Vector2(.50,1.5)
	high_entry=Vector2(-.50,1.5) if up else offset
	return true

func turn() -> float:
	# Follow the curve. Mouse-look remains a separate, reversible offset.
	var t:=clampf(inverse_lerp(RUN_IN,RUN_OUT,progress),0.,1.)
	var curve:=START+SWEEP*t-PI*.5
	if progress<RUN_IN:return lerpf(0.,curve,smoothstep(0.,RUN_IN,progress))
	if progress>RUN_OUT:return lerpf(curve,PI,smoothstep(RUN_OUT,1.,progress))
	return curve

static func flight_offset(distance:float,low:Vector2,high:Vector2) -> Vector2:
	var t:=clampf(inverse_lerp(RUN_IN,RUN_OUT,distance),0.,1.)
	var angle:=START+SWEEP*t
	var arc:=Vector2(sin(angle),cos(angle))*(2.*RADIUS)
	if distance<RUN_IN:return low.lerp(arc,distance/RUN_IN)
	if distance>RUN_OUT:return arc.lerp(high,(distance-RUN_OUT)/RUN_IN)
	return arc

func point() -> Vector2:
	return Vector2(opening.get_center())+flight_offset(progress,low_entry,high_entry)

static func rise(t:float) -> float:
	# Smooth continuous walking surface immediately above the tread noses.
	return clampf(inverse_lerp(FIRST_RISER,1.-FIRST_RISER,t),0.,1.)

# A checkpoint stores the actual feet and height, including on the curved
# steps. Recover the tangent separately from the player's saved look angle.
func resume_flight(steps:Rect2i,count:int,at:Vector2,level:float) -> bool:
	if count<2 or not steps.has_area() or level<-.0001 or level>count-1+.0001:return false
	var offset:=at-Vector2(steps.get_center())
	if absf(offset.x)>.74 or offset.y<-.67 or offset.y>=1.32:return false
	var index:=floori(level)
	var t:=lerpf(FIRST_RISER,1.-FIRST_RISER,level-index)
	if absf(level-roundf(level))<.0001:
		# Both ends have a short flat run. Height alone cannot identify
		# which flight meets a through landing.
		var floor_index:=roundi(level)
		var up:=floor_index==0 or (floor_index<count-1 and offset.x>=0.)
		index=floor_index if up else floor_index-1
		t=remap(offset.y,1.5,cos(START)*RADIUS*2.,0.,RUN_IN)
		if t>FIRST_RISER+.016:return false
		t=minf(t,FIRST_RISER)
		if not up:t=1.-t
	var low:=Vector2(.5,1.5)
	var high:=Vector2(-.5,1.5)
	# An approach may start off-centre. Recover its endpoint while there
	# is still a measurable straight segment, then check the fitted path.
	var weight:=1.-minf(t,1.-t)/RUN_IN
	if weight>.015:
		var correction:=(offset-flight_offset(t,low,high))/weight
		if t<RUN_IN:low+=correction
		else:high+=correction
		var edge:=low if t<RUN_IN else high
		if absf(edge.x)>.78 or edge.y<1.26 or edge.y>1.65:return false
	if flight_offset(t,low,high).distance_to(offset)>.025:return false
	opening=steps
	progress=t
	low_entry=low
	high_entry=high
	lower=index
	facing=turn()
	return true

func elevation(level:int,height:float) -> float:
	return (lower-level+rise(progress))*height

func storey(height:float) -> int:
	return lower+int(rise(progress)*height+HOME_EYE>=height)

# Invert the path using the existing visitor pose. Observers never need
# a new network field or altitude messages for each step.
static func visitor(point:Vector2,steps:Rect2i,level:int,count:int,height:float) -> Vector2:
	if count<2 or not steps.has_area():return Vector2(level,0.)
	var offset:=point-Vector2(steps.get_center())
	if offset.y>=1.32 or absf(offset.x)>1. or offset.y< -1.:return Vector2(level,0.)
	var angle:=fposmod(atan2(offset.x,offset.y),TAU)
	var t:=lerpf(RUN_IN,RUN_OUT,clampf((angle-START)/SWEEP,0.,1.))
	if angle<START:t=remap(offset.y,1.5,cos(START)*RADIUS*2.,0.,RUN_IN)
	elif angle>TAU-START:t=remap(offset.y,1.5,cos(START)*RADIUS*2.,1.,RUN_OUT)
	var feet:=rise(t)*height
	var base:=clampi(level-int(feet+HOME_EYE>=height),0,count-2)
	return Vector2(base,feet)

var slab_size:=Vector2.ZERO
var slab_opening:=Rect2()

func _part(shape:String,at:Vector3,radii:Vector3,tint:String,angles:=Vector3.ZERO) -> void:
	surface.set_uv(Vector2(Finish.ALLOY if tint in [IRON,BRASS] else Finish.WOOD,0.))
	super._part(shape,at,radii,tint,angles)

func _rail(a:Vector3,b:Vector3) -> void:
	_part("box",(a+b)*.5,Vector3(.024,.024,a.distance_to(b)*.5+.008),OAK,Basis.looking_at(b-a).get_euler())

# Taper the inner end into the spine without leaving rectangular gaps
# between successive noses. Retain wood and metal finish tags in the batch.
func _winder(angle:float,y:float) -> void:
	_prepare_shape("box")
	var box:Array=parts.box
	var basis:=Basis(Vector3.UP,angle)
	var slope:=tan(SWEEP/(TREADS-2)*.5)
	surface.set_color(Color(OAK))
	surface.set_uv(Vector2(Finish.WOOD,0.))
	for i in box[Mesh.ARRAY_INDEX]:
		var v:Vector3=box[Mesh.ARRAY_VERTEX][i]
		var n:Vector3=box[Mesh.ARRAY_NORMAL][i]
		var z:=.26+v.z*.215
		surface.set_normal(basis*Vector3(n.x,n.y,n.z-absf(n.x)*slope).normalized())
		surface.add_vertex(basis*Vector3(v.x*(z*slope+.004),y+.032*(v.y-1.),z))
	var edge:=angle-SWEEP/(TREADS-2)*.5
	var out:=Vector3(sin(edge),0,cos(edge))
	_part("box",Vector3.UP*(y-.012)+out*.267,Vector3(.005,.012,.213),BRASS,Vector3(0,edge,0))

func spiral(above:bool,height:float,cutaway:bool,whole_house:=false,through:=false) -> Mesh:
	var key:="through" if through else "upstairs" if above else "downstairs"
	if cutaway:key+="-plan"
	if whole_house:key+="-through"
	if meshes.has(key):return meshes[key]
	_start()
	var bottom:=-.54 if above and cutaway else -height if above and not whole_house else 0.
	var top:=.91 if above and not through else height
	_part("disk",Vector3.UP*bottom,Vector3(.14,.044,.14),IRON)
	_part("disk",Vector3.UP*(top+bottom)*.5,Vector3(.052,(top-bottom)*.5,.052),IRON)
	# Both flights use the exact same geometry when crossing the slab.
	# The south entry and exit remain clear. No false ceiling or shaft cap.
	for flight in range(-1 if above and not whole_house else 0,1 if through or not above else 0):
		var base:float=height*flight
		var previous:=Vector3.ZERO
		var stringer:=Vector3.ZERO
		for index in TREADS:
			var y:float=base+height*(index+1)/TREADS
			if y<bottom:continue
			var angle:=START+SWEEP*(index-.5)/(TREADS-2)
			var spindle:=Vector3(sin(angle)*.456,y,cos(angle)*.456)
			if index==0 or index==TREADS-1:
				var side:=1. if index==0 else -1.
				var p:=Vector3(.25*side,y,.368)
				spindle=p+Vector3(.204*side,0,.081)
				_part("box",p-Vector3.UP*.032,Vector3(.235,.032,.135),OAK)
				_part("box",p+Vector3(0,-.01,.135*side),Vector3(.235,.01,.005),BRASS)
			else:_winder(angle,y)
			_part("disk",Vector3.UP*y,Vector3(.069,.022,.069),BRASS)
			var joint:=spindle-Vector3.UP*.06
			if stringer!=Vector3.ZERO:
				_part("box",(joint+stringer)*.5,Vector3(.022,.031,joint.distance_to(stringer)*.5+.012),IRON,Basis.looking_at(joint-stringer).get_euler())
			stringer=joint
			var end:=spindle+Vector3.UP*.86
			_part("button",spindle+Vector3.UP*.43,Vector3(.013,.43,.013),IRON)
			if previous!=Vector3.ZERO:_rail(previous,end)
			_part("pearl",end,Vector3.ONE*.032,BRASS)
			previous=end
		if not cutaway:
			for index in 4:
				var angle:=index*PI*.5
				var trim:=Vector3(sin(angle)*.51,base+height-.055,cos(angle)*.51)
				_part("box",trim,Vector3(.53,.036,.03),OAK,Vector3(0,angle,0))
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
				_part("button",p+Vector3.UP*.43,Vector3(.018,.43,.018),IRON)
				_part("pearl",p+Vector3.UP*.86,Vector3.ONE*.035,BRASS)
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
