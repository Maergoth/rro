extends RefCounted
## Road and headlight materials already supply their own light. Project
## short, soft footprints into those pools without extra scene draws.
const Video=preload("res://scripts/video_settings.gd")
const CAP:=8
const REACH:=16.

class Projections:
	var ids:=PackedInt64Array()
	var axes:=PackedVector4Array()
	var widths:=PackedVector4Array()
	var strength:=PackedFloat32Array()
	var count:=0
	var dirty:=false

	func _init() -> void:
		ids.resize(CAP)
		axes.resize(CAP)
		widths.resize(CAP)
		strength.resize(CAP)

	func begin() -> void:
		strength.fill(0.)

	func offer(id:int,source:float,at:Vector2,axis:Vector2,width:float,growth:float,gain:float) -> void:
		if gain<=.001:return
		var i:int=ids.find(id)
		if i<0:
			i=ids.find(0)
			if i<0:return
			ids[i]=id
			count=maxi(count,i+1)
		var p:=Vector4(at.x,at.y,axis.x,axis.y)
		var w:=Vector4(width,widths[i].y,source,growth)
		if p!=axes[i] or w!=widths[i]:dirty=true
		axes[i]=p
		widths[i]=w
		strength[i]=gain

	func finish(material:ShaderMaterial,dt:float) -> void:
		for i in count:
			if not ids[i]:continue
			var shape:Vector4=widths[i]
			if shape.y==strength[i] and shape.y>0.:continue
			shape.y=move_toward(shape.y,strength[i],minf(.05,dt)*5.)
			if shape.y==0.:
				ids[i]=0
				shape=Vector4.ZERO
			widths[i]=shape
			dirty=true
		if not dirty:return
		while count>0 and not ids[count-1]:count-=1
		if material:
			material.set_shader_parameter("projected_count",count)
			if count:
				material.set_shader_parameter("projected_axis",axes)
				material.set_shader_parameter("projected_width",widths)
		dirty=false

var road:=Projections.new()
var beam:=Projections.new()
var posts:Array[Vector2]=[]
var headlights:=false
var mount:=Transform3D.IDENTITY
var spacing:=0.
var throw_m:=0.
var eye:=Vector2.ZERO

func update(view,dt:float,window:=false) -> void:
	if not view.get("asphalt"):return
	view.sunlight.update(view,window)
	var ultra:bool=Video.values.get("shadows",2)==3
	var night:bool=ultra and view.paint.get_shader_parameter("day")<.98
	var pair=view.lamps
	headlights=ultra and not window and view.driving and is_instance_valid(pair) and pair.visible and pair.last_spacing>0.
	if not night and not headlights and not road.count and not beam.count:return
	road.begin()
	beam.begin()
	posts.clear()
	eye=view.position_2d
	if night:
		# At most the two opposing lamp posts along this stretch of road.
		# Use the built lamps, avoiding water, absent roads or unloaded lots.
		var key:=Vector2i(floori(eye.x/40.),roundi(eye.y/40.))
		for edge in [key,key+Vector2i.UP]:
			var block=view.batches.get(edge)
			if not block:continue
			for post:Vector2 in block.lamp_points:
				if post.distance_squared_to(eye)<REACH*REACH:posts.append(post)
	if headlights:
		mount=pair.beam.get_shader_parameter("world_to_lamps")
		spacing=pair.last_spacing*.5
		throw_m=50. if pair.last_high else 27.
	if posts or headlights:
		if view.car:
			var p:Vector3=view.car.position
			project(view.car,Vector2(p.x,p.z),view.car_width*.5,view.car_length*.5,-view.car.rotation.y,view.driving)
		if not view.driving:project(view,eye,.24,.24,0.,true)
		for g in view.activity.cars:
			if g.node.visible:project(g.node,g.point,g.width*.5,g.length*.5,0.,false,g.dir)
		for g in view.activity.customers.cars:
			if g.node.visible:project(g.node,g.point,g.width*.5,g.length*.5,0.,false,g.dir)
		for g in view.activity.walkers:
			if g.node.visible:project(g.node,g.point,.24,.24)
		var trip=view.get_parent()
		var players=trip.get("players") if trip else null
		if is_instance_valid(players):
			var budget:=16
			for key in players.others:
				var g:Dictionary=players.others[key]
				if not is_instance_valid(g.get("node")) or not g.node.visible:continue
				if g.mode=="car":project(g.node,g.point,.95,2.15,-g.heading)
				else:project(g.node,g.point,.24,.24)
				budget-=1
				if not budget:break
	road.finish(view.asphalt,dt)
	beam.finish(pair.beam if is_instance_valid(pair) else null,dt)

func project(body:Node,at:Vector2,width:float,half:float,yaw:=0.,own:=false,direction:=Vector2.ZERO) -> void:
	var heading:=direction if direction else Vector2.UP.rotated(yaw)
	var key:=body.get_instance_id()
	for post in posts:
		var away:=at-post
		var radius:=away.length()
		if radius>6.6 or radius<.01:continue
		var side:=absf(away.cross(heading))/radius
		var span:=lerpf(width,half,side)
		var gain:=(1.-smoothstep(10.,REACH,eye.distance_to(post)))*(1.-smoothstep(4.7,6.6,radius))
		# A 3.8 m lamp projects a 1.6 m silhouette about 73% farther.
		road.offer(key if fposmod(post.y,40.)<20. else -key,post.y,at,away*.73,span,.73,gain*.86)
	if own or not headlights:return
	var local:=mount*Vector3(at.x,0.,at.y)
	var d:=-local.z
	if d<.4 or d>throw_m or absf(local.x)>2.5+.46*d:return
	var front:=mount.basis*Vector3(heading.x,0.,heading.y)
	var span:=lerpf(width,half,absf(front.x))
	var tail:=lerpf(half,width,absf(front.x))
	var power:=(1.-smoothstep(.75*throw_m,throw_m,d))*(1.-smoothstep(1.2+.35*d,2.5+.46*d,absf(local.x)))
	for side in [-1.,1.]:
		var axis:=Vector2(local.x-side*spacing,-d)/d
		var start:=Vector2(local.x,-d)+axis*tail
		var length:=minf(14.,throw_m-d)
		beam.offer(key if side>0. else -key,side,start,axis*length,span,minf(2.,length/d),power*.94)
