extends SceneTree
## Replay the same corner, braking and signal loss through the passenger
## camera with both cadences. Traffic is JSON only (no HTTP or TLS headers).
const Street=preload("res://scripts/commute_street.gd")
const Ride=preload("res://scripts/ride_session.gd")
const STEP:=1./60.

class Seat:
	var yaw:=0.
	var speed:=0.
	var steering:=0.
	var position_2d:=Vector2(1130.,700.)
	var car:=Node3D.new()
	var cockpit:={"cabin_view":{"open":[false,false]}}
	var hud
	func _init() -> void:hud=self
	func update_camera(_dt:float) -> void:pass
	func refresh(_dt:float) -> void:pass
	func point(p:Dictionary) -> Vector2:return Street.point(p)
	func forward(angle:float) -> Vector2:return Street.forward(angle)

func simulate(period:int,lossy:bool,legacy:bool) -> bool:
	var ride:=Ride.new()
	var seat:=Seat.new()
	ride.street=seat
	var source:=seat.position_2d
	var peak:=0.
	var next:=0
	var packet:=0
	var bytes:=0
	var sequence:=0
	var prior_delta:=Vector2.ZERO
	var jitter:=0.
	var wire:={"action":"ride","operation":"sync","regionId":"us-mid-atlantic","token":"a".repeat(24),"revision":1}
	for tick in 600:
		var ms:=roundi(tick*STEP*1000.)
		var angle:=-PI*.5*smoothstep(2.,4.,tick*STEP)
		var speed:=14.*(1.-smoothstep(6.,7.25,tick*STEP))
		source+=Street.forward(angle)*speed*STEP
		if ms>=next:
			next+=period
			sequence+=1
			if not lossy or sequence%9!=2 and (ms<3370 or ms>3650):
				var pose:={"x":source.x,"z":source.y,"yaw":angle,"speed":speed,"steer":angle*.25,"locked":false,"at":1700000000000+ms}
				var report:=pose.duplicate()
				report.erase("at")
				for message in [wire.merged({"pose":report}),{},wire.merged({"lastPose":packet}),{"pose":pose}]:
					bytes+=JSON.stringify(message).to_utf8_buffer().size()
				packet=pose.at
				ride.receive({"pose":pose},ms)
		var prior:=seat.position_2d
		if legacy:
			var sample:Dictionary=ride.packet
			var point:Vector2=Street.point(sample)+Street.forward(sample.yaw)*sample.speed*minf(.2,(ms-ride.sampled)*.001)
			seat.position_2d=prior.lerp(point,1.-exp(-STEP*14.))
		else:ride.follow(STEP,ms)
		var delta:=seat.position_2d-prior
		if tick>60:
			jitter+=delta.distance_to(prior_delta)
			peak=maxf(peak,delta.length())
		prior_delta=delta
	var stopped:=source.distance_to(seat.position_2d)
	print("Ride ",period,"ms ","legacy" if legacy else "buffered"," loss=",lossy," JSON B/s=",bytes/10,
		" mean speed change m/s=%.3f peak step m=%.3f stopped error m=%.4f"%[jitter/(539*STEP),peak,stopped])
	seat.hud=null
	seat.car.free()
	ride.free()
	return stopped<.01 and peak<1.5

func _initialize() -> void:
	var ok:=true
	for loss in [false,true]:
		simulate(105,loss,true)
		if not simulate(105,loss,false):ok=false
		if not simulate(80,loss,false):ok=false
	quit(0 if ok else 1)
