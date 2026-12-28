extends SceneTree
## Compare the incremental colour, mip and ground-elevation buffers against
## the cold path with overlapping reflectors, unloading and fast travel.
const Lighting=preload("res://scripts/city_lighting.gd")
const Radiance=Lighting.Radiance
var cold:=Lighting.new()
var streamed:=Lighting.new()

func _initialize() -> void:
	check.call_deferred()

func compare(at:Vector2) -> void:
	cold.light.field.last_upload=0
	cold.update(at)
	var limit:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<limit:
		streamed.light.field.last_upload=0
		streamed.update(at,true)
		if not streamed.batch and not streamed.pending:break
		await process_frame
	assert(not streamed.batch and not streamed.pending)
	assert(streamed.light.field.pages==cold.light.field.pages)
	assert(streamed.light.field.map.get_data()==cold.light.field.map.get_data())
	assert(streamed.levels.get_data()==cold.levels.get_data())

func check() -> void:
	var building:=Node3D.new()
	root.add_child(building)
	for light:Lighting in [cold,streamed]:
		var sun:=DirectionalLight3D.new()
		root.add_child(sun)
		var sky:=Lighting.Weather.new()
		sky.sun=Vector3(1.,.7,.6).normalized()
		light.install(ShaderMaterial.new(),ShaderMaterial.new(),sky,sun)
		for i in 2:
			var shell:=MultiMeshInstance3D.new()
			building.add_child(shell)
			shell.set_meta(Radiance.META,[[AABB(Vector3(35.,i,25.),Vector3(20.,3.+i,25.)),Color.RED if i else Color.BLUE,false]])
		building.position.y=4.
		light.register(building)
		for shell in building.get_children():shell.free()
	await compare(Vector2.ZERO)
	assert(streamed.light.field.pages.size()==4)
	var away:=Vector2(Radiance.GRID*Radiance.SPAN,0.)
	streamed.update(away,true)
	assert(streamed.batch)
	building.free()
	await compare(Vector2.ZERO)
	assert(streamed.light.field.pages.is_empty())
	print("City light field matched cold buffers after worker delivery, cancellation and removal.")
	quit()
