extends RefCounted
## Keep the normal well batched. Separate the pitcher only during a drag
## and let its pour finish independently when the next recipe starts.
const Well=preload("res://scripts/bar_well.gd")
const Tools=preload("res://scripts/bar_implements.gd")
const LIP:=.093
var body:MeshInstance3D
var rack:MeshInstance3D
var base:MeshInstance3D
var combined:Mesh
var contents:Array[MeshInstance3D]=[]
var moving:Array[MeshInstance3D]=[]
var level:=0.
var elapsed:=-1.

func lift(art:Well,assembly:MeshInstance3D,liquid:MeshInstance3D,ice:Array[MeshInstance3D]) -> void:
	if is_instance_valid(body):return
	base=assembly
	rack=base.get_parent().get_node("WellGlass")
	combined=rack.mesh
	rack.mesh=art._glassware(false)
	body=MeshInstance3D.new()
	body.mesh=assembly.mesh
	base.get_parent().add_child(body)
	body.transform=base.transform
	base.hide()
	var wall:=MeshInstance3D.new()
	wall.mesh=art.jug_shell()
	wall.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(wall)
	level=liquid.scale.y if liquid.visible else 0.
	for item:MeshInstance3D in [liquid]+ice:
		if not item.visible:continue
		contents.append(item)
		var clone:=MeshInstance3D.new()
		body.add_child(clone)
		clone.mesh=item.mesh
		clone.material_override=item.material_override
		clone.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		clone.transform=body.transform.affine_inverse()*item.transform
		moving.append(clone)
		item.hide()

func drain() -> void:
	elapsed=0.
	body.mesh=base.get_meta("open_jar")
	update(0.)

func update(dt:float) -> void:
	if elapsed<0.:return
	elapsed+=dt
	if not is_instance_valid(body) or elapsed>=.65:
		reset()
		return
	var pose:=Tools.tipped(LIP,1.11+smoothstep(0.,.17,elapsed)*1.26)
	var back:=smoothstep(.35,.65,elapsed)
	body.transform=pose.interpolate_with(base.transform,back)
	body.position.y+=sin(back*PI)*.164
	if level>0.:
		moving[0].scale.y=maxf(.001,level*(1.-smoothstep(.085,.355,elapsed)))
		moving[0].position.y=-.095+moving[0].scale.y*.5
		moving[0].visible=elapsed<.355
	for i in range(int(level>0.),moving.size()):moving[i].visible=elapsed<.19+i*.016

func reset() -> void:
	if is_instance_valid(body):
		if elapsed<0.:
			for item in contents:
				if is_instance_valid(item):item.show()
		body.hide()
		body.queue_free()
	if is_instance_valid(rack):rack.mesh=combined
	if is_instance_valid(base):base.show()
	rack=null
	base=null
	body=null
	combined=null
	contents.clear()
	moving.clear()
	elapsed=-1.
