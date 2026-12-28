extends SceneTree
## Headless probe for audit-assets.mjs. Observe the same geometry, live material
## bindings and metre coordinates used by the client. No gameplay, input or network.
const Library=preload("res://runtime3d/library.gd")
const Look=preload("res://runtime3d/look_render.gd")
const Exterior=preload("res://scripts/exterior_art.gd")
const Block=preload("res://scripts/commute_block.gd")
const Scenery=preload("res://scripts/scenery.gd")
const Finishes=preload("res://scripts/finishes.gd")
const Outdoor=preload("res://scripts/outdoor_surfaces.gd")
const Room=preload("res://scripts/iso_room.gd")
const Home=preload("res://scripts/window_furniture.gd")
const Serving=preload("res://scripts/service_props.gd")
const Bike=preload("res://scripts/commute_bicycle.gd")
const Stairs=preload("res://scripts/home_stairs.gd")
var records:=[]
var library:Library
var studio:=Look.new()

class Sample:
	# home_finish.gdshader shares its five pages between pieces. Only
	# include the ones actually addressed by each mesh's UV.x finish IDs.
	const HOME_PAGES:=["","timber","steel","woven","glazed","honed"]
	const HOME_PITCH:={"timber":Vector2(1.48,1.96),"steel":Vector2(2.1,3.8),"woven":Vector2(3.78,3.78),"glazed":Vector2(1.4,1.4),"honed":Vector2(1.4,1.4)}
	var box:=AABB()
	var triangles:=0
	var surfaces:=0
	var mapped:=0
	var normals:=0
	var without_normals:={}
	var textures:={}
	var facets:={}
	var world_area:=0.
	var pixel_area:=0.
	var outdoor:ShaderMaterial
	var kind:=-1
	var water:=0

	# Mirror the dominant-axis UV pitch and layer dispatch in
	# outdoor_detail.gdshaderinc. Only count maps bound to this material.
	static func finish_id(alpha:float) -> int:
		var byte:=roundi(alpha*255.)
		if byte in [210,237]:return Outdoor.METAL
		if byte==236:return Outdoor.ROCK
		if byte in [214,215,233,234,241,242]:return Outdoor.CLEAR
		if byte in [209,211,212,213,217]:return byte
		if alpha<.018 or (alpha>.52 and alpha<.54) or (alpha>.85 and alpha<.91):return Outdoor.CLEAR
		return roundi(alpha*255./8.)-1 if alpha<.514 else -1

	func yard_map() -> bool:
		if kind==Outdoor.CLEAR or kind==Outdoor.LAMP:return false
		if kind in [Outdoor.WATER,Outdoor.JET,Outdoor.FOUNTAIN]:
			water+=1
			return false
		var slot:String
		var picture
		var pitch:Vector2
		if kind>=209:
			# Forecourt equipment samples the fine grain of the paving
			# page. Display glass uses only its value, never its normals.
			slot="equipment grain"
			picture=outdoor.get_shader_parameter("outdoor_maps")
			pitch=Vector2.ONE*1.75
		elif kind<0 or (kind>=5 and kind<=8) or kind>=13:
			var layer:=7 if kind<0 else kind-9 if kind>=13 else kind-5
			slot=Outdoor.Normals.SETS[Outdoor.Normals.YARD][layer]
			picture=outdoor.get_shader_parameter("normal_pages")
			if not picture or not outdoor.get_shader_parameter("has_normals") or picture.get_layers()<=layer:return false
			pitch=Vector2(1.34,1.66) if kind==8 else Vector2.ONE*(3.78 if kind==15 else 1.6)
		elif kind==Outdoor.WOOD or kind==Outdoor.METAL:
			slot="wood_map" if kind==Outdoor.WOOD else "metal_map"
			picture=outdoor.get_shader_parameter(slot)
			pitch=Vector2(1.34,1.75)
		else:
			slot="lawn" if kind==0 else "asphalt" if kind==2 else "gravel" if kind==3 else "paving"
			picture=outdoor.get_shader_parameter("outdoor_maps")
			pitch=Vector2.ONE*(2./3. if kind==3 else .5)
		if not picture:return false
		var w:int=picture.get_width()
		var h:int=picture.get_height()
		textures[slot]=[w,h,w*pitch.x,h*pitch.y]
		return true

	func survey(mesh:Mesh,pose:Transform3D,model:MeshInstance3D=null) -> void:
		var bounds:=pose*mesh.get_aabb()
		box=box.merge(bounds) if surfaces else bounds
		if mesh is CylinderMesh or mesh is SphereMesh:
			# Sagitta of a circular profile between adjacent vertices.
			var sides:int=mesh.radial_segments
			var diameter:=maxf(mesh.get_aabb().size.x*pose.basis.x.length(),mesh.get_aabb().size.z*pose.basis.z.length())
			var miss:=.5*diameter*(1.-cos(PI/sides))
			if miss>facets.get("miss",0.):facets={"miss":miss,"diameter":diameter,"sides":sides}
		for i in mesh.get_surface_count():
			surfaces+=1
			var count:int
			if mesh is ArrayMesh:
				count=mesh.surface_get_array_index_len(i)
				if not count:count=mesh.surface_get_array_len(i)
			else:
				var arrays:=mesh.surface_get_arrays(i)
				count=arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size()
			triangles+=floori(count/3.)
			var mat:=model.get_active_material(i) if model else mesh.surface_get_material(i)
			var sampled:=false
			var relief:=false
			if outdoor:
				sampled=yard_map()
				relief=sampled and kind!=212 and outdoor.get_shader_parameter("detail_level")>=2
			elif mat is ShaderMaterial and mat.shader==preload("res://scripts/streetscape.gdshader"):
				# Land art uses one pass with a finish byte per vertex.
				# A pass only counts as mapped if every finish has its page.
				var tags:={}
				for color in mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]:tags[finish_id(color.a)]=true
				sampled=not tags.is_empty()
				outdoor=mat
				for finish:int in tags:
					kind=finish
					sampled=yard_map() and sampled
				relief=sampled and outdoor.get_shader_parameter("detail_level")>=2
				outdoor=null
			elif mat is ShaderMaterial:
				var home:bool=mat.shader==preload("res://scripts/home_finish.gdshader")
				var used:={}
				if home:
					var uv:PackedVector2Array=mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]
					for tag in uv:used[HOME_PAGES[roundi(tag.x)]]=true
				# A bound array is only a normal source when the shader takes
				# its slope path. Flat ink can still have a pigment texture.
				var pages:Texture2DArray=mat.get_shader_parameter("normal_pages")
				if pages and mat.get_shader_parameter("has_normals") and not mat.get_shader_parameter("flat_pigment"):
					relief=true
					sampled=true
					var name:="actor" if pages.get_layers()==3 else "trim"
					textures[name+"_normals"]=[pages.get_width(),pages.get_height()]
				for slot in ["ink_map","albedo_tex","detail_tex","height_tex","detail_map","timber","woven","steel","glazed","coat_map","tailor_map","meal_map","cut_map","leaf_map","accessory_map","honed","resin","wet_map","dish_map","joint_map"]:
					if home and not used.has(slot):continue
					var picture:Texture2D=mat.get_shader_parameter(slot)
					if not picture:continue
					if slot in ["timber","woven","steel","glazed","honed","resin","detail_tex","height_tex","detail_map","joint_map"]:
						relief=true
					if slot=="meal_map" and mat.get_shader_parameter("meal_quality")>=2:
						relief=mat.get_shader_parameter("wet_map")!=null and mat.get_shader_parameter("dish_map")!=null \
							and mat.get_shader_parameter("cut_map")!=null and mat.get_shader_parameter("leaf_map")!=null
					sampled=true
					var w:=picture.get_width()
					var h:=picture.get_height()
					var dims:=[w,h]
					if slot=="ink_map":portrait(mesh.surface_get_arrays(i),pose,w*h)
					# Base UVs in surface_relief, finishes and furniture_finish.
					var pitch:Vector2=Vector2.ZERO
					match slot:
						"timber":pitch=Vector2(1.34,1.73)
						"woven":pitch=Vector2.ONE*4.8
						"steel":pitch=Vector2(2.2,3.9)
						"glazed","honed","resin":pitch=Vector2.ONE*2.
						"detail_map":pitch=mat.get_shader_parameter("pitch") if mat.has_meta("page") else Vector2.ONE*1.6
						"coat_map":pitch=Vector2.ONE*2.2
						"meal_map","wet_map","dish_map","accessory_map":pitch=Vector2.ONE*4.
						"cut_map","leaf_map":
							# The same serving can sample both pitches of the cut texture.
							# Only count those actually used by a triangle in this mesh.
							var finishes:={}
							for uv:Vector2 in mesh.surface_get_arrays(i)[Mesh.ARRAY_TEX_UV]:finishes[roundi(uv.y)]=true
							if slot=="leaf_map":
								if not finishes.has(Serving.Meal.PRODUCE):continue
								pitch=Vector2.ONE*4.
							else:
								if finishes.has(Serving.Meal.FLAKE):textures["cut_map (fish)"]=[w,h,w*4*.84,h*4*1.55]
								if not finishes.has(Serving.Meal.SEARED):continue
								pitch=Vector2(1.31,1.12)*4.
						"tailor_map":pitch=Vector2.ONE/.1856 if mat.get_shader_parameter("finish")==-2. or mat.get_shader_parameter("portrait") else Vector2(1.88,2.45)
						"detail_tex":pitch=Vector2.ONE*(6.3 if mat.get_shader_parameter("albedo_tex") else 1.4)
					if home:pitch=HOME_PITCH[slot]
					if pitch!=Vector2.ZERO:dims.append_array([w*pitch.x,h*pitch.y])
					if slot=="albedo_tex":
						var repeat:Vector2=mat.get_shader_parameter("tiles_per_metre")
						var crop:Vector4=mat.get_shader_parameter("uv_rect")
						var density:=Vector2(w,h)*repeat*Vector2(crop.z,crop.w)
						dims.append_array([density.x,density.y])
					var tag:="home_" if home else ""
					if slot=="detail_map" and mat.has_meta("page"):tag=str(mat.get_meta("page"))+"_"
					textures[tag+slot]=dims
			elif mat is BaseMaterial3D:
				if mat.albedo_texture:
					textures.albedo=[mat.albedo_texture.get_width(),mat.albedo_texture.get_height()]
					sampled=true
				if mat.normal_enabled and mat.normal_texture and mat.normal_scale>0.:
					textures.normal=[mat.normal_texture.get_width(),mat.normal_texture.get_height()]
					sampled=true
					relief=true
			if sampled:mapped+=1
			if relief:normals+=1
			else:
				var name:=mat.resource_name if mat else ""
				if outdoor:name="Window or lamp" if kind==Outdoor.CLEAR else "Water" if kind>=10 and kind<=12 else "Missing outdoor map"
				elif mat is ShaderMaterial and mat==Look.glazing:name="Clear vehicle window"
				elif mat is ShaderMaterial and mat.shader==Look.coach_program:name="Missing vehicle map"
				elif mat is ShaderMaterial and mat.get_shader_parameter("actor_paint"):
					name=mesh.surface_get_material(i).resource_name
				elif not name:
					if model and model.name in ["Receipt","OrderDisplay","Glass","Pool"]:name=model.name
					else:name=mat.get_class() if mat else "Unassigned"
				without_normals[name]=without_normals.get(name,0)+1

	func portrait(data:Array,pose:Transform3D,pixels:int) -> void:
		# Exclude degenerate UVs. The palette indices on a face do not
		# necessarily fill its square image. Count the area actually used.
		var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
		var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
		for i in range(0,indices.size(),3):
			var a:=indices[i]
			var b:=indices[i+1]
			var c:=indices[i+2]
			var area:=absf((uv[b]-uv[a]).cross(uv[c]-uv[a]))
			if area<=0.:continue
			world_area+=(pose.basis*(v[b]-v[a])).cross(pose.basis*(v[c]-v[a])).length()
			pixel_area+=pixels*area

	func collect(node:Node3D,parent:=Transform3D.IDENTITY) -> void:
		var pose:=parent*node.transform
		if node is MeshInstance3D and node.mesh:survey(node.mesh,pose,node)
		for child in node.get_children():
			if child is Node3D:collect(child,pose)

	func record(id:String) -> Dictionary:
		var out:={"key":id,"span":[box.size.x,box.size.y,box.size.z],"triangles":triangles,
			"surfaces":surfaces,"mapped":mapped,"normals":normals,"textures":textures}
		if without_normals:out.without_normals=without_normals
		if facets:out.facets=facets
		if water:out.water=water
		if world_area>0.:out.uv_density=sqrt(pixel_area/world_area)
		return out

func single(id:String,mesh:Mesh) -> void:
	var sample:=Sample.new()
	sample.survey(mesh,Transform3D.IDENTITY)
	records.append(sample.record(id))

func tree(id:String,node:Node3D) -> void:
	var sample:=Sample.new()
	sample.collect(node)
	records.append(sample.record(id))

func yard() -> void:
	var exterior:=Exterior.new()
	# Apply the production material, while keeping unbaked poses readable.
	exterior.bake(exterior)
	for i in Outdoor.PAGES.size():
		var patch:=Sample.new()
		patch.outdoor=exterior.surface
		patch.kind=i
		patch.survey(PlaneMesh.new(),Transform3D.IDENTITY)
		records.append(patch.record("ground/"+Outdoor.PAGES[i]))
	for id in Exterior.PROPS:
		exterior.detail(id,Color("23678d"))
		var sample:=Sample.new()
		sample.outdoor=exterior.surface
		# The headless renderer cannot read MultiMesh instance transforms.
		# Inspect the actual poses queued immediately before bake() instead.
		for key in exterior.rows:
			var mesh:Mesh=exterior.meshes.get(key)
			if not mesh:mesh=exterior.primitive(key)
			for part in exterior.rows[key]:
				var alpha:float=part[1].a
				sample.kind=Sample.finish_id(alpha)
				sample.survey(mesh,part[0])
		records.append(sample.record("garden/"+id))
		exterior.rows.clear()
	exterior.free()
	for i in 6:
		var bike:=Bike.new().setup(i,1.)
		tree("bicycle/"+str(i),bike)
		bike.free()

func streets() -> void:
	for mode in ["street","restaurant"]:
		var block:Scenery=Block.new() if mode=="street" else Scenery.new()
		block._rng.seed=14
		if mode=="street":Block.Grove.tree(block,0.,0.,1.,"us-mid-atlantic")
		else:block._tree(0.,0.,1.)
		measure_block(block,"tree/"+mode)
	for form:String in Block.Architecture.Form:
		var block:=Block.new()
		var lot:={"x":10,"z":10,"facing":-1,"kind":"scenery","name":"","style":0,"stories":3}
		while Block.Architecture.profile(lot,"us-mid-atlantic")!=Block.Architecture.Form[form]:lot.style+=1
		block.facade(lot,"us-mid-atlantic")
		measure_block(block,"building/"+form)

func measure_block(block:Scenery,id:String) -> void:
	var sample:=Sample.new()
	sample.outdoor=ShaderMaterial.new()
	sample.outdoor.shader=preload("res://scripts/commute_surface.gdshader") if block is Block else preload("res://scripts/streetscape.gdshader")
	Outdoor.bind(sample.outdoor)
	for rows in [block._boxes,block._foliage]:
		var mesh:=BoxMesh.new() if is_same(rows,block._boxes) else block._foliage_mesh()
		for i in rows.size():
			var pigment:String=rows[i][1]
			sample.kind=Outdoor.LEAVES if is_same(rows,block._foliage) else Sample.finish_id(Color(pigment).a)
			sample.survey(mesh,rows[i][0])
	records.append(sample.record(id))
	block.free()

class InteriorView:
	const parlor_art=Home.Parlor
	var library:Library
	var ids:Dictionary={}

	func place_furniture(parent:Node3D,id:String,point:Vector3,_entry:Dictionary) -> Node3D:
		if id in parlor_art.SIZES:return parlor_art.new().place(parent,point,id)
		var key:String=ids[id]
		var model:=library.instantiate(key)
		model.set_meta("model_key",key)
		parent.add_child(model)
		return model

func interiors(catalog:Dictionary) -> void:
	var kit:=Home.Furniture.new()
	kit.refresh_surfaces(library.relief)
	# The staircase material is an instance override in HomeRoom.
	var spiral:=MeshInstance3D.new()
	spiral.mesh=Stairs.new().spiral(false,Room.WALL_HEIGHT,false)
	spiral.material_override=kit.paint
	tree("house/spiral",spiral)
	spiral.free()
	var root_node:=Node3D.new()
	var view:=InteriorView.new()
	view.library=library
	for entry in library.data.models:
		if entry.key==entry.code:view.ids[entry.id]=entry.key
	for def in catalog.furniture:
		var model:=kit.place(view,root_node,def)
		tree("home/"+def.id,model)
		model.free()
	var finishes:=Finishes.new()
	finishes.register(view.ids,library.index)
	finishes.register_shell(view.ids,library.index)
	for key in finishes._aliases:
		var model:=finishes.instantiate(library,key)
		tree("finish/"+library.index[key].id,model)
		model.free()
	var tables:=preload("res://scripts/dining_tables.gd").new()
	tables.register(view.ids,library.index)
	var seats:=preload("res://scripts/bar_seating.gd").new()
	seats.register(view.ids,library.index)
	for key in library.index:
		var entry:Dictionary=library.index[key]
		if not entry.has("top_radius") and not entry.get("counter",false):continue
		var model:=tables.place(root_node,Vector3.ZERO,library,entry) if entry.has("top_radius") else seats.place(root_node,Vector3.ZERO,entry)
		if entry.get("counter",false):library.finish_counter(model.mesh)
		tree("service/"+key,model)
		model.free()
	var bar:=preload("res://scripts/bar_well.gd").new()
	for rank in [1,4]:
		var model:=bar.place(root_node,Vector3.ZERO,rank)
		library.finish_counter(model.mesh)
		tree("service/bar-"+str(rank),model)
		model.free()
	var counter:=preload("res://scripts/hot_hold.gd").new().counter()
	library.finish_counter(counter)
	single("service/hot-hold",counter)
	root_node.free()
	var kitchen:=Serving.new()
	for dish in catalog.menu:
		var mesh:ArrayMesh
		match dish.kind:
			"drink":mesh=kitchen._glass(dish.id)
			"side":mesh=kitchen.serving({"side":dish.id},0,false,true)
			_:mesh=kitchen.serving({"menuId":dish.id})
		single("plate/"+dish.id,mesh)

func packed() -> void:
	var district:=ShaderMaterial.new()
	district.shader=preload("res://scripts/streetscape.gdshader")
	Outdoor.bind(district)
	for key:String in library.index:
		var instance:=library.instantiate(key,false)
		tree(key,instance)
		instance.free()
	for file in DirAccess.get_files_at(Library.ROOT):
		if not file.begins_with("supply-") and not file.begins_with("wear-") and not file.begins_with("land-"):continue
		if not file.ends_with(".bin"):continue
		var name:=file.get_basename()
		if name.begins_with("land-"):
			var cache:Dictionary={}
			for i in 2:
				var model:=Room.landform(studio,district,cache,name.trim_prefix("land-"),i)
				tree(name+"/V"+str(i),model)
				model.free()
			continue
		var model:=studio.load_art(Library.ROOT+file,0)
		if name.begins_with("supply-"):
			# The six alternatives in a family GLB are colocated by design.
			# Count each separately and also check the split car payloads.
			var finish:=Look.stock_finish(Library.ROOT+file)
			for variant in model.get_children():
				if variant is Node3D:
					tree(name+"/"+str(variant.name),variant)
					if finish:records.back().stock=finish
		else:tree(name,model)
		studio.contours.clear()
		studio.wardrobe_templates.clear()
		model.free()

# Staged standalone images have no model-space footprint. Keep their physical
# dimensions separate from UV densities inferred from the bound material.
func images(folder:String) -> void:
	var sizes:={}
	for file in DirAccess.get_files_at(Library.ROOT):
		if not file.ends_with(".bin") or file.get_slice("-",0) not in ["icon","style","thumb","event","relief"]:continue
		var buffer:=FileAccess.get_file_as_bytes(Library.ROOT+file)
		var image:=Image.new()
		var result:=image.load_png_from_buffer(buffer) if file.begins_with("event-") else image.load_webp_from_buffer(buffer)
		if result!=OK:push_error("Failed to decode "+file)
		sizes[file]=[image.get_width(),image.get_height()]
	var output:=FileAccess.open(folder.path_join("images.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(sizes))
	output.close()

func _initialize() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	Engine.set_meta("rro_video",{"surfaces":3,"characters":3})
	library=Library.new()
	studio.shaders()
	var folder:=OS.get_cmdline_user_args()[0]
	images(folder)
	packed()
	yard()
	streets()
	interiors(JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("definitions.json"))))
	studio.free()
	var output:=FileAccess.open(folder.path_join("geometry.json"),FileAccess.WRITE)
	output.store_string(JSON.stringify(records))
	output.close()
	quit()
