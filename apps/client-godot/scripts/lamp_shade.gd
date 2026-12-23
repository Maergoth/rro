extends RefCounted
## One unlit and one lit material per design. Switching a lamp swaps the
## instance override, so two copies of a nightstand can be used independently.
var mesh:ArrayMesh
var on:ShaderMaterial
var off:ShaderMaterial

static func glass(power:float) -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scripts/lamp_shade.gdshader")
	mat.set_shader_parameter("power",power)
	return mat

func _init(shell:ArrayMesh,bulb:Vector3,tint:Color,fabric:=false) -> void:
	mesh=shell
	off=glass(0.)
	off.set_shader_parameter("bulb",bulb)
	off.set_shader_parameter("extent",mesh.get_aabb().size*.5)
	off.set_shader_parameter("tint",tint)
	off.set_shader_parameter("fabric",fabric)
	on=off.duplicate()
	on.set_shader_parameter("power",1.)
	mesh.surface_set_material(0,off)

func refresh(paint:ShaderMaterial) -> void:
	if not off.get_shader_parameter("fabric"):return
	for mat in [on,off]:
		mat.set_shader_parameter("quality",paint.get_shader_parameter("quality"))
		mat.set_shader_parameter("woven",paint.get_shader_parameter("woven"))

func mount(model:MeshInstance3D) -> void:
	var shade:=MeshInstance3D.new()
	shade.name="Shade"
	shade.mesh=mesh
	shade.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(shade)
	model.set_meta("light_point",off.get_shader_parameter("bulb"))
	model.set_meta("light_tint",off.get_shader_parameter("tint"))
	model.set_meta("shade_lit",on)
	model.set_meta("top",maxf(model.get_aabb().end.y,shade.get_aabb().end.y))
