extends SceneTree
## After stage.mjs, run Godot --headless --path apps/client-godot
## --script ../../tools/three/check-relief.gd. check-graphics covers GPU output.
const Library=preload("res://runtime3d/library.gd")

func _initialize() -> void:
	Engine.set_meta("rro_video",{"surfaces":0})
	var library:=Library.new()
	var models: Array[Node3D]=[]
	var originals: Array[Array]=[]
	var furniture:=0
	for key in library.index:
		var prop:bool=key.begins_with("F")
		if not prop and not key.begins_with("B"):continue
		var name:String=library.index[key].id
		if prop or name.begins_with("wall-") or name in Library.Relief.FLOOR:
			if prop:furniture+=1
			var model:=library.instantiate(key)
			models.append(model)
			for part in model.find_children("*","MeshInstance3D",true,false):
				for i in part.mesh.get_surface_count():
					originals.append([part.mesh,i,part.mesh.surface_get_material(i),prop,key])
	# All meshes remain live while the smaller template cache is rolling.
	var ok:=models.size()==42+furniture and furniture==458 and originals.size()>=models.size() and library.relief._maps.is_empty()
	print(models.size()," meshes, ",furniture," furniture, ", originals.size()," surfaces. Initial ",ok)
	for quality in [1,2,3,0]:
		Engine.set_meta("rro_video",{"surfaces":quality})
		library.refresh_surfaces()
		for row in originals:
			var material:Material=row[0].surface_get_material(row[1])
			if quality==0 or row[2].resource_name=="Glow":
				if material!=row[2]:
					push_error("Original material changed "+str(row[4]))
					ok=false
				continue
			if row[3]:
				for kind in ["timber","steel","woven","glazed","honed","resin"]:
					if not material.get_shader_parameter(kind):
						print("Missing ",kind," on ",row[4],"/",row[2].resource_name)
						ok=false
				if material.shader.code.contains("#define NORMALS")!=(quality>=2):ok=false
				continue
			if not material is ShaderMaterial or not material.get_shader_parameter("detail_tex"):
				push_error("Missing textured material on "+str(row[2].resource_name))
				ok=false
				continue
			if quality>1 and not material.get_shader_parameter("height_tex"):ok=false
			if material.shader.code.contains("#define USE_PARALLAX")!=(quality==3):ok=false
		if quality>0:
			var expected:=["timber","steel","woven","glazed","plaster","clay","rock","honed","resin","rubber"]
			if quality>=2:expected.append_array(Library.Relief.FLOOR.keys())
			if not library.relief._maps.has_all(expected) or library.relief._maps.size()!=expected.size():ok=false
		if quality==0 and not library.relief._maps.is_empty():ok=false
		print("Level ",quality," maps ",library.relief._maps.size()," status ",ok)
	for model in models:model.free()
	if ok:print("Passed 42 floor and wall variants, ",furniture," furniture variants, 22 maps, live switching and restoration")
	else:push_error("Surface material coverage failed")
	quit(0 if ok else 1)
