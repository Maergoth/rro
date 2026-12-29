extends RefCounted
## Game-space helpers shared by the viewer and the gameplay integration.
## Blender (x,y,z) in cells maps to (x,z,-y) in Godot, in metres.

const ROOT := "res://models/"
const Motion = preload("motion.gd")
const Relief = preload("surface_relief.gd")
const Steel = preload("brushed_steel.gd")
# One parsed catalogue per model root and one stock vertex-color program.
# Rooms keep private materials, mutable index entries and surface settings.
static var catalogues:Dictionary={}
static var _stock_program:Shader
var relief := Relief.new()
var data: Dictionary
var index: Dictionary = {}
var templates: Dictionary = {}
var prepared_geometry:Callable
var resource_time:Callable
var pigment:Shader
var base_path: String

static func read_catalogue(location:String=ROOT) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(location+"catalog.json"))

func _init(location: String=ROOT,registry:Dictionary={}) -> void:
	base_path=location
	relief.root=location
	refresh_surfaces()
	# The compatibility renderer lights in sRGB, glTF stores linear vertex colors.
	if not _stock_program:
		_stock_program=Shader.new()
		_stock_program.code="shader_type spatial;\n"+Steel.CODE+"""
uniform float metal = 0.0;
uniform float finish = 0.65;
uniform bool porous = false;
uniform float glow = 0.0;
void vertex(){
	steel_grade=steel_pigment(COLOR.rgb);
	if(worktop) COLOR.rgb=worktop_linear(COLOR.rgb);
}
void fragment(){
	vec3 base = max(COLOR.rgb, vec3(0.0));
	if (OUTPUT_IS_SRGB) {
		base = mix(base * 12.92, 1.055 * pow(base, vec3(1.0/2.4)) - 0.055, step(vec3(0.0031308), base));
	}
	ALBEDO = base;
	ROUGHNESS = porous ? max(.76,finish) : finish;
	SPECULAR = porous ? .16 : .5;
	METALLIC = metal;
	polish_steel(steel_grade,0.,METALLIC,ROUGHNESS);
	EMISSION = base * glow + steel_bounce(steel_grade,VERTEX,NORMAL,VIEW,INV_VIEW_MATRIX);
}
"""
	pigment=_stock_program
	if not catalogues.has(base_path):
		catalogues[base_path]=read_catalogue(base_path)
	data=catalogues[base_path]
	# The second room on a street inherits the complete registered index,
	# including aliases. Only a terminal's measured bounds change on setup.
	# Start those from authored dimensions, never a previous room's kiosk.
	if registry:
		index=registry.models.duplicate()
		for entry:Dictionary in registry.terminals:index[entry.key]=entry.duplicate(true)
		return
	for entry in data.models:
		index[entry.key]=entry.duplicate(true) if entry.id=="pos-terminal" else entry

func refresh_surfaces() -> void:
	var video:Dictionary=Engine.get_meta("rro_video",{})
	Steel.refresh(int(video.get("reflections",0)))
	relief.refresh(int(video.get("surfaces",2)))

# The bar and warming station each use one cached SurfaceTool mesh. Only
# register it once, even if the layout contains several of the same counter.
func finish_counter(mesh: Mesh) -> void:
	if mesh.surface_get_material(0) is ShaderMaterial:return
	var paint:=ShaderMaterial.new()
	paint.shader=pigment
	paint.resource_name="Worktop"
	paint.set_shader_parameter("worktop",true)
	paint.set_shader_parameter("metal",0.)
	paint.set_shader_parameter("finish",.72)
	relief.track(mesh,0,"furniture-counter",paint)

# The bevel export leaves a 0.42 mm inset along each wall edge. Join the
# skins on the half-metre grid before caching, including the lintels and
# sills on openings. Keep the mouldings, reveals and frame dimensions.
static func wall_arrays(source:Mesh) -> Array:
	var arrays:=[]
	for i in source.get_surface_count():
		var data:=source.surface_get_arrays(i)
		var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
		var faces:PackedInt32Array=data[Mesh.ARRAY_INDEX]
		for j in points.size():
			var p:=points[j]
			if absf(absf(p.x)-.25)<.0005:p.x=signf(p.x)*.25
			if absf(p.y)<.0005:p.y=0.
			points[j]=p
		# The plain material at minimum surface quality uses baked normals.
		# Corner averages make a flat sheet look like repeated half-cylinders.
		# The source has separate vertices for the bevels and planar faces.
		for j in range(0,faces.size(),3):
			var a:=faces[j]
			var b:=faces[j+1]
			var c:=faces[j+2]
			if points[a].z!=points[b].z or points[a].z!=points[c].z:continue
			var n:=Vector3.BACK*signf(normals[a].z)
			if n!=Vector3.ZERO:
				normals[a]=n
				normals[b]=n
				normals[c]=n
		data[Mesh.ARRAY_VERTEX]=points
		data[Mesh.ARRAY_NORMAL]=normals
		arrays.append(data)
	return arrays

static func joined_wall(source:Mesh,arrays:Array) -> ArrayMesh:
	var panel:=ArrayMesh.new()
	for i in arrays.size():
		panel.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays[i])
		panel.surface_set_material(i,source.surface_get_material(i))
	panel.set_meta(&"rro_wall_joined",true)
	return panel

# Street windows reuse the actual prefab geometry with a shared street
# material. Importing it doesn't need a second room shader or relief atlas.
static func geometry(path: String,cloth:=false) -> Node3D:
	var importer := GLTFDocument.new()
	var state := GLTFState.new()
	var status := importer.append_from_buffer(FileAccess.get_file_as_bytes(path),path.get_base_dir(),state) if path.ends_with(".bin") else importer.append_from_file(path,state)
	if status != OK:
		push_error("Could not load " + path)
		return null
	if cloth:preload("world_finish.gd").prepare_cloth(state)
	return importer.generate_scene(state) as Node3D

# Shared construction models keep their immutable texture. Read back and
# mip the first image once, even though each room needs a private material.
static func prepare_tile(tile:StandardMaterial3D) -> void:
	if not tile.albedo_texture.has_meta(&"rro_tile_ready"):
		var picture:=tile.albedo_texture.get_image()
		if picture and not picture.has_mipmaps():
			picture.generate_mipmaps()
			tile.albedo_texture=ImageTexture.create_from_image(picture)
		if picture:tile.albedo_texture.set_meta(&"rro_tile_ready",true)
	tile.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

func instantiate(key: String, cache := true) -> Node3D:
	if cache and templates.has(key):
		return templates[key].instantiate()
	var path:=base_path+str(index[key].file)
	var scene:Node3D
	if cache and prepared_geometry.is_valid():scene=prepared_geometry.call(path)
	if not scene:
		var start:=Time.get_ticks_usec()
		scene=geometry(path,key.begins_with("C"))
		if resource_time.is_valid():resource_time.call(&"model_import",start)
	if not scene:return null
	scene.name = key
	var wall:=key.begins_with("B") and str(index[key].id).begins_with("wall-")
	var prop:=key.left(1) in ["I","T","P"] or str(index[key].id).begins_with("utility-")
	for obj in scene.find_children("*","MeshInstance3D",true,false):
		if wall and not obj.mesh.has_meta(&"rro_wall_joined"):
			obj.mesh=joined_wall(obj.mesh,wall_arrays(obj.mesh))
		for i in obj.mesh.get_surface_count():
			var original: StandardMaterial3D = obj.mesh.surface_get_material(i)
			if original.resource_name.begins_with("Tile_"):
				prepare_tile(original)
				relief.track(obj.mesh,i,index[key].id,original)
			elif original.resource_name.begins_with("Dye_") or (key.begins_with("C") and original.resource_name in ["Alloy","Glaze"]):
				obj.mesh.surface_set_material(i,relief.props.material(relief,index[key].id,original,true))
			# Some glTF loaders leave the first material's color flag off.
			# The vertex stream is authoritative for these baked finishes.
			elif obj.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				if prop and original.resource_name!="Glow":
					obj.mesh.surface_set_material(i,relief.props.material(relief,index[key].id,original))
					continue
				var paint := ShaderMaterial.new()
				paint.shader = pigment
				paint.resource_name = original.resource_name
				paint.set_shader_parameter("alloy",original.resource_name=="Alloy")
				var absorbent:=str(index[key].get("category",""))=="Dining" or (wall and not str(index[key].id).begins_with("wall-glass-"))
				paint.set_shader_parameter("porous",absorbent and original.resource_name!="Alloy")
				paint.set_shader_parameter("metal", original.metallic * .7)
				paint.set_shader_parameter("finish", original.roughness)
				paint.set_shader_parameter("glow", .35 if original.resource_name == "Glow" else 0.0)
				obj.mesh.surface_set_material(i, paint)
				# Window panes and lit displays keep their emissive shader.
				if original.resource_name=="Glow":continue
				if wall:
					relief.track(obj.mesh,i,index[key].id,paint)
				elif key.begins_with("F"):
					relief.track(obj.mesh,i,"furniture-"+str(index[key].category),paint)
	if cache:
		var packed := PackedScene.new()
		if packed.pack(scene) == OK:
			if templates.size() >= 22:
				templates.erase(templates.keys()[0])
			templates[key] = packed
	return scene

static func facing(seat: Dictionary) -> Basis:
	return Basis(Vector3.UP, float(seat.yaw))

static func hip(seat: Dictionary) -> Vector3:
	# Authored x/y are half-metre cells. The stool's footrest height is
	# already in metres and also lifts the hand, lens and place setting.
	return Vector3(seat.x*.5,float(seat.get("lift",0.)),-seat.y*.5)

# A chair translates independently from the table. For a booth, the diner
# enters from the aisle end and slides along the cushion instead.
func place_guest(model: Node3D, entry: Dictionary, guest: Node3D, seat_number: int, slide: float) -> void:
	var seat: Dictionary = entry.seats[seat_number]
	var basis := facing(seat)
	var offset := Vector3(float(seat.access), 0, -float(seat.pull)) * (0.5 * (1.0 - slide))
	var origin := hip(seat) + basis * (Vector3.BACK * float(data.hipBackMetres) + offset)
	guest.transform = model.transform * Transform3D(basis, origin)
	if seat.type != "bench":
		var chair := model.find_child(entry.key + "_" + seat.tag, true, false) as MeshInstance3D
		if chair:
			chair.position = basis * Vector3.FORWARD * (0.5 * (float(seat.park) + float(seat.pull) * (1.0 - slide)))

func attach(actor: Node3D, key: String) -> void:
	var skel := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	var item := instantiate(key)
	for socket in index[key].mounts:
		var bone := skel.find_bone(socket)
		var part := item.find_child(key + "_" + socket, true, false) as MeshInstance3D
		if bone < 0 or not part:
			push_error("Missing socket on " + key + " " + socket)
			continue
		var link := BoneAttachment3D.new()
		link.name = "Equip_" + key + "_" + socket
		skel.add_child(link)
		link.bone_name = socket
		part.owner = null
		part.get_parent().remove_child(part)
		link.add_child(part)
		# Each item was modelled against the same neutral character.
		Motion.bind(actor,key,socket,part,skel.get_bone_global_rest(bone))
	item.free()

func tint(actor: Node3D, palette: int) -> void:
	var colors: Dictionary = data.palettes[palette]
	dye(actor,Color(colors.primary),Color(colors.secondary))

func dye(actor: Node3D, primary: Color, secondary: Color) -> void:
	for part in actor.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var mat: Material = part.mesh.surface_get_material(i)
			if mat.resource_name == "Dye_Primary" or mat.resource_name == "Dye_Trim":
				relief.props.dye(part,i,mat,primary if mat.resource_name=="Dye_Primary" else secondary)

static func sample(actor: Node3D, clip: String, seconds: float) -> void:
	var player := actor.get_node("AnimationPlayer") as AnimationPlayer
	if player.current_animation != clip:
		player.play(clip)
		player.pause()
	player.seek(clampf(seconds, 0, player.get_animation(clip).length), true)
	Motion.carry(actor,clip,seconds)

func perform(time: float, actor: Node3D, model: Node3D, entry: Dictionary, seat: int) -> String:
	var frame := fposmod(time * 24.0, 168.0)
	var slide := 0.0
	var clip := "Idle"
	var start := 0.0
	if frame >= 136.0:
		clip = "Stand"
		start = 136.0
	elif frame >= 80.0:
		clip = "Seated"
		start = 80.0
		slide = smoothstep(80.0, 98.0, frame) * (1.0 - smoothstep(118.0, 136.0, frame))
	elif frame >= 48.0:
		clip = "Sit"
		start = 48.0
	if entry.seats[seat].type == "bench":
		# Move over the outer cushion while bending, then scoot to the final seat.
		slide = smoothstep(51.0, 86.0, frame) * (1.0 - smoothstep(130.0, 165.0, frame))
	place_guest(model, entry, actor, seat, slide)
	sample(actor, clip, (frame - start) / 24.0)
	return clip
