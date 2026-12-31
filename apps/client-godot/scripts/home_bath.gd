extends Node3D
## Local to an occupied room. No idle processing or server timers.
const Tub=preload("res://scripts/collection_tub.gd")
const Water=preload("res://scripts/home_water.gd")
var pool:=MeshInstance3D.new()
var tap:=Node3D.new()
var basin:Dictionary
var wet:=ShaderMaterial.new()
var animation:Tween
var fill:=0.
var draining:=false
var full:=false
var faucet:Node
signal changed

func run(profile:Dictionary,occupied:=false) -> void:
	basin=profile
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_normal(Vector3.UP)
	for i in Tub.N:
		mesh.add_vertex(Vector3.ZERO)
		for point in [i,i+1]:
			mesh.add_vertex(Tub.point(Vector2.ONE,basin.power,point,1.,0.))
	pool.mesh=mesh.commit()
	wet.shader=preload("res://scripts/home_bath.gdshader")
	wet.set_shader_parameter("jets",basin.jets)
	wet.set_shader_parameter("pour",1.)
	pool.material_override=wet
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)
	add_child(tap)
	if occupied:
		full=true
		tap.hide()
		wet.set_shader_parameter("pour",0.)
		_level(1.)
		return
	Water.mount(tap,false)
	faucet=Node.new()
	add_child(faucet)
	var sound=get_tree().get_first_node_in_group("rro_audio")
	if sound:sound.fixture("bath_fill",faucet)
	_level(0.)
	animation=create_tween()
	animation.tween_method(_level,0.,1.,4.)
	animation.tween_callback(func():
		full=true
		tap.hide()
		wet.set_shader_parameter("pour",0.)
		changed.emit())

func hint() -> String:
	if draining:return "Draining…"
	return "Soak in bath" if full else "Filling   ·   Click to drain"

func drain() -> void:
	if draining:return
	draining=true
	if animation:animation.kill()
	if is_instance_valid(faucet):faucet.free()
	var sound=get_tree().get_first_node_in_group("rro_audio")
	if sound:sound.fixture("bath_drain",self)
	tap.hide()
	wet.set_shader_parameter("pour",0.)
	animation=create_tween()
	animation.tween_method(_level,fill,0.,maxf(.15,fill*2.4))
	animation.tween_callback(func():
		name="Drained"
		changed.emit()
		queue_free())

func _level(amount:float) -> void:
	fill=amount
	var low:float=basin.base+.003
	var high:float=basin.height-.074
	var y:=lerpf(low,high,fill)
	var ratio:=clampf(inverse_lerp(basin.base+.025,basin.height-.023,y),0.,1.)
	var radius:Vector2=basin.r*lerpf(.63,.87,ratio)
	pool.scale=Vector3(radius.x,1.,radius.y)
	pool.position.y=y
	# Keep the impact rings at the waterline and the top of the stream
	# registered with the spout, even on the extra-deep soaking tubs.
	tap.scale.y=(basin.height+.143-y)/(Water.TAP.y-.737)
	tap.position=Vector3(basin.r.x*.54,y-.737*tap.scale.y,-Water.TAP.z)
