extends Node3D
## Drive and exit in the same coordinates as the parking court. The ride
## uses production coachwork, steering and tyre dimensions. Ground contacts
## take their heights from the actual triangles under the four tyres.
const Art=preload("res://scripts/vehicle_art.gd")
const Look=preload("res://runtime3d/look_render.gd")
const Preparation=preload("res://scripts/street_preparation.gd")
const Venue=preload("res://scripts/city_venue.gd")
var motion:=preload("res://scripts/car_motion.gd").new()
var body:=preload("res://scripts/street_contacts.gd").new()
var center:Vector2
var yaw:float
var speed:=0.
var steering:=0.
var size:Vector2
var district
var driver:=false
var renderer:Look
var exterior:Node3D
var preview:=false
var incident:Dictionary={}
var wet_contact:=false
var next_impact:=0

# The camera owns the depth/ink pass. A test drive or replacement vehicle
# can coexist with the original car, and the mirrors mask this one pass.
static func renderer_for(camera:Camera3D) -> Look:
	var look:=camera.get_node_or_null("CityRenderer") as Look
	if look:return look
	look=Look.new()
	look.name="CityRenderer"
	camera.add_child(look)
	look.shaders(false,false,true)
	look.strokes.set_shader_parameter("enabled",true)
	look.strokes.set_shader_parameter("choice",0)
	return look

func park(city,camera:Camera3D,saved:Dictionary={}) -> void:
	district=city
	renderer=renderer_for(camera)
	var spec:=Preparation.select_model(Preparation.catalogue().items,saved.get("vehicle","courier-hatchback-00"))
	var data:Array=spec.item.variants[spec.index].size
	size=Vector2(data[0],data[1])
	body.half_length=size.x*.5
	body.half_width=size.y*.5
	var model:=Art.instance(renderer,spec.item.code,spec.index,null,int(saved.get("paintSeed",7)))
	exterior=model
	model.rotation.y=PI*.5
	model.position.y=.027
	add_child(model)
	Art.contact(model,size,-.011)
	if saved:
		Art.damage(model,int(saved.get("damage",0)))
		Art.identify(model,str(saved.id))
		center=Vector2(saved.x,saved.z)
		yaw=saved.yaw
		align()
		return
	# The other five drivers have already sat down. Use the exact same
	# footprints as the full-lot walk and departure checks.
	var lot=district.carpark
	for i in Venue.Parking.count(district.plan.parking):
		if i==district.plan.slot.bay:continue
		var slot:=Venue.Parking.slot(district.plan.parking,i)
		var parked:=Node3D.new()
		lot.add_child(parked)
		parked.position=Vector3(slot.x,.024,slot.z)
		parked.rotation.y=slot.yaw
		var guest:=Art.instance(renderer,spec.item.code,spec.index,null,hash([district.region,i]))
		guest.rotation.y=PI*.5
		guest.position.y=.027
		parked.add_child(guest)
		Art.contact(guest,size,-.011)
		var extent:=size if absf(sin(slot.yaw))>.5 else Vector2(size.y,size.x)
		lot.solids.append(Rect2(Vector2(slot.x,slot.z)-extent*.5,extent))
	center=district.plan.bay
	yaw=district.carpark.rotation.y+district.plan.slot.yaw
	align()

func direction() -> Vector2:
	return Vector2.UP.rotated(-yaw)

func near_door(p:Vector2) -> bool:
	var q:Vector2=(p-center).rotated(yaw).abs()
	return absf(q.x-body.half_width)<1.3 and q.y<1.1 and absf(district.gallery-position.y)<.75

func blocks(p:Vector2) -> bool:
	var q:Vector2=(p-center).rotated(yaw).abs()
	return q.x<body.half_width+.3 and q.y<body.half_length+.3

func leave() -> Vector2:
	if absf(speed)>.2:return Vector2.INF
	for d:float in [-1.,0.,1.]:
		if district.ground.road_distance(center+direction()*d*body.half_length)<4.+body.half_width:return Vector2.INF
	var along:=direction()
	var side:=along.orthogonal()
	for sign_side:float in [1.,-1.]:
		for offset:float in [0.,-.6,.6,-1.,1.]:
			var p:=center+sign_side*side*(body.half_width+.65)+along*offset
			if not district.clear_at(p,p):continue
			if absf(district.floor_at(p,position.y)-position.y)>.3:continue
			driver=false
			speed=0.
			motion.reset()
			return p
	return Vector2.INF

func free_space(p:Vector2,heading:Vector2) -> bool:
	wet_contact=false
	if district.traffic and district.traffic.blocks_car(p,heading,size,center):return false
	var side:=heading.orthogonal()
	# Use the server's full footprint at bridge approaches and concave banks.
	for f:float in [-1.,-.5,0.,.5,1.]:
		for s:float in [-1.,0.,1.]:
			if district.ground.water_at(p+heading*body.half_length*f+side*body.half_width*s):
				wet_contact=true
				return false
	var reach:float=body.half_length+body.half_width
	for block in district.buildings:
		if block.city_bounds.has_area() and not block.city_bounds.grow(reach).has_point(p):continue
		var local:Transform3D=block.transform.affine_inverse()
		body.at=district.flat(local*district.world(p))
		body.facing=district.flat(local.basis*district.world(heading))
		body.reach=body.facing.abs()*body.half_length+body.facing.orthogonal().abs()*body.half_width
		for solid:Rect2 in block.solids:
			if body.touches(solid.get_center(),solid.size*.5):return false
	return true

func deep_water() -> bool:
	var along:=direction()*signf(speed)
	for side:float in [-.5,0.,.5]:
		var wheel:=center+along.orthogonal()*size.y*side
		var deep:=true
		for f:float in [.5,.75,1.,1.25,1.5]:
			if not district.ground.water_at(wheel+along*(size.x*f+.38)):
				deep=false
				break
		if deep:return true
	return false

func drive(controls:Vector2,brake:bool,dt:float) -> void:
	var target:float=-controls.y*(27. if controls.y<0 else 7.)
	var throttle:=13. if brake or speed*target<0. else 5.6 if target else 1.5+absf(speed)*.13
	speed=move_toward(speed,0. if brake else target,dt*throttle)
	steering=move_toward(steering,controls.x,6.4*dt)
	var angle:=yaw+motion.turn(speed,steering,brake,dt)
	var next:=center+Vector2.UP.rotated(-angle-motion.slip)*speed*dt
	if not free_space(next,Vector2.UP.rotated(-angle)):
		if not preview and driver and not incident and absf(speed)>=2.:
			if wet_contact:
				if absf(speed)>=7. and deep_water():incident={"speed":speed,"flood":true}
			elif Time.get_ticks_msec()>=next_impact:
				next_impact=Time.get_ticks_msec()+1800
				incident={"speed":speed,"flood":false}
		speed=0.
		motion.grip()
		return
	center=next
	yaw=angle
	align()

func align() -> void:
	ground_car(self,district.ground,center,direction(),size)

static func ground_car(root:Node3D,ground,at:Vector2,forward:Vector2,span:Vector2,contacts:Array=[]) -> void:
	var axle:=forward*span.x*.31
	var track:=forward.orthogonal()*span.y*.41
	var heights:Vector4
	if contacts:
		heights=Vector4(contacts[0].sample(ground,at+axle+track),contacts[1].sample(ground,at+axle-track),
			contacts[2].sample(ground,at-axle+track),contacts[3].sample(ground,at-axle-track))
	else:
		heights=Vector4(ground.height_at(at+axle+track),ground.height_at(at+axle-track),
			ground.height_at(at-axle+track),ground.height_at(at-axle-track))
	var pitch:float=(heights.x+heights.y-heights.z-heights.w)/(span.x*1.24)
	var roll:float=(heights.y+heights.w-heights.x-heights.z)/(span.y*1.64)
	root.rotation=Vector3(atan(pitch),-Vector2.UP.angle_to(forward),atan(roll))
	root.position=Vector3(at.x,(heights[0]+heights[1]+heights[2]+heights[3])*.25,at.y)
