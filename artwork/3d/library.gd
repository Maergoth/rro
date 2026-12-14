extends RefCounted
## Game-space helpers shared by the viewer and the gameplay integration.
## Blender (x,y,z) in cells maps to (x,z,-y) in Godot, in metres.

const ROOT := "res://models/"
const Motion = preload("motion.gd")
const Relief = preload("surface_relief.gd")
var relief := Relief.new()
var data: Dictionary
var index: Dictionary = {}
var templates: Dictionary = {}
var pigment := Shader.new()
var base_path: String

func _init(location: String=ROOT) -> void:
	base_path=location
	relief.root=location
	refresh_surfaces()
	# The compatibility renderer lights in sRGB, glTF stores linear vertex colors.
	pigment.code = """
shader_type spatial;
uniform float metal = 0.0;
uniform float finish = 0.65;
uniform float glow = 0.0;
void fragment(){
	vec3 base = max(COLOR.rgb, vec3(0.0));
	if (OUTPUT_IS_SRGB) {
		base = mix(base * 12.92, 1.055 * pow(base, vec3(1.0/2.4)) - 0.055, step(vec3(0.0031308), base));
	}
	ALBEDO = base;
	ROUGHNESS = finish;
	METALLIC = metal;
	EMISSION = base * glow;
}
"""
	data = JSON.parse_string(FileAccess.get_file_as_string(base_path + "catalog.json"))
	for entry in data.models:
		index[entry.key] = entry

func refresh_surfaces() -> void:
	relief.refresh(int(Engine.get_meta("rro_video",{}).get("surfaces",2)))

func instantiate(key: String, cache := true) -> Node3D:
	if cache and templates.has(key):
		return templates[key].instantiate()
	var importer := GLTFDocument.new()
	var state := GLTFState.new()
	var path := base_path + str(index[key].file)
	var status := importer.append_from_buffer(FileAccess.get_file_as_bytes(path),path.get_base_dir(),state) if path.ends_with(".bin") else importer.append_from_file(path,state)
	if status != OK:
		push_error("Could not load " + path)
		return null
	var scene := importer.generate_scene(state) as Node3D
	scene.name = key
	for obj in scene.find_children("*","MeshInstance3D",true,false):
		for i in obj.mesh.get_surface_count():
			var original: StandardMaterial3D = obj.mesh.surface_get_material(i)
			if original.resource_name.begins_with("Tile_"):
				var picture := original.albedo_texture.get_image()
				if picture and not picture.has_mipmaps():
					picture.generate_mipmaps()
					original.albedo_texture = ImageTexture.create_from_image(picture)
				original.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				relief.track(obj.mesh,i,index[key].id,original)
			elif original.resource_name.begins_with("Dye_"):
				original.vertex_color_use_as_albedo = false
			# Some glTF loaders leave the first material's color flag off.
			# The vertex stream is authoritative for these baked finishes.
			elif obj.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR:
				var paint := ShaderMaterial.new()
				paint.shader = pigment
				paint.resource_name = original.resource_name
				paint.set_shader_parameter("metal", original.metallic * .7)
				paint.set_shader_parameter("finish", original.roughness)
				paint.set_shader_parameter("glow", .35 if original.resource_name == "Glow" else 0.0)
				obj.mesh.surface_set_material(i, paint)
				# Window panes and lit displays keep their emissive shader.
				if original.resource_name=="Glow":continue
				if key.begins_with("B") and str(index[key].id).begins_with("wall-"):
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
	return Vector3(seat.x, 0, -seat.y) * 0.5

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
				var dye := mat.duplicate() as StandardMaterial3D
				dye.albedo_color = primary if mat.resource_name == "Dye_Primary" else secondary
				part.set_surface_override_material(i, dye)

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
