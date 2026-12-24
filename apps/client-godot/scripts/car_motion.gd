extends RefCounted
## Signed speed follows the path of the car. The body can point into a
## corner before the tyres have redirected its momentum. Keep the collision
## footprint on the body heading, even while the path is sliding sideways.
const MAX_SLIP:=.48
const KERB:=.052
var slip:=0.
var handbrake:=false
var chassis:=Vector3.ZERO # pitch, suspension travel, roll
var velocity:=Vector3.ZERO
var previous_speed:=0.
var previous_path:=0.
var sampled:=false
var ground:=Vector3.ZERO

func grip() -> void:
	slip=0.
	handbrake=false

func reset() -> void:
	grip()
	chassis=Vector3.ZERO
	velocity=Vector3.ZERO
	ground=Vector3.ZERO
	sampled=false

func turn(speed:float,steering:float,braking:bool,dt:float) -> float:
	handbrake=braking
	var travel:=absf(speed)
	var sliding:=smoothstep(3.,9.,speed) if braking else 0.
	# Tight manoeuvres at walking speed, gentler steering on a straight
	# at speed. Locking the rear tyres lets the back swing outward.
	var limit:=minf(1.8,15./maxf(1.,travel))
	var rate:=minf(travel/3.9,limit)+sliding*.95
	var delta:=-steering*signf(speed)*rate*dt
	var traction:=lerpf(19.,2.35,sliding)
	slip=clampf((slip-delta)*exp(-traction*dt),-MAX_SLIP,MAX_SLIP)
	slip*=smoothstep(.25,2.8,travel)
	return delta

# Actual tyre contacts on the lane and raised pavement. A kerb meets the
# leading wheels first and the rear wheels only after the wheelbase passes.
func wheel_heights(view) -> Vector3:
	if not view.roads or view.roads.arms.is_empty():return Vector3.ZERO
	var forward:Vector2=view.forward(view.yaw)
	var axle:Vector2=forward*view.car_length*.31
	var track:Vector2=forward.orthogonal()*view.car_width*.41
	var front:Vector2=view.position_2d+axle
	var back:Vector2=view.position_2d-axle
	var fl:=0. if view.roads.contains(front+track,view.ROAD_HALF) else KERB
	var fr:=0. if view.roads.contains(front-track,view.ROAD_HALF) else KERB
	var bl:=0. if view.roads.contains(back+track,view.ROAD_HALF) else KERB
	var br:=0. if view.roads.contains(back-track,view.ROAD_HALF) else KERB
	return Vector3((fl+fr-bl-br)/maxf(2.,view.car_length*1.24),(fl+fr+bl+br)*.25,
		(fr+br-fl-bl)/maxf(1.,view.car_width*1.64))

func suspension(view,dt:float) -> void:
	if view.bicycle or view.arrival or view.in_garage:
		reset()
		return
	if dt<=0.:return
	var speed:=float(view.speed)
	var path:=float(view.yaw)+slip
	var forward:=0.
	var lateral:=0.
	if sampled:
		forward=clampf((speed-previous_speed)/dt,-15.,12.)
		lateral=clampf(wrapf(previous_path-path,-PI,PI)*speed/dt,-15.,15.)
	if not sampled or speed!=0.:ground=wheel_heights(view)
	previous_speed=speed
	previous_path=path
	sampled=true
	var target:=ground+Vector3(forward*.003,-.00065*absf(forward),lateral*.0036)
	# Damped springs, integrated at a bounded step on slow frames. Only
	# the local cabin moves. Tyre collision and saved parking stay level.
	var time:=minf(dt,.12)
	while time>0.:
		var step:=minf(time,1./120.)
		velocity+=((target-chassis)*176.-velocity*17.)*step
		chassis+=velocity*step
		time-=step
