extends RefCounted
## Material IDs occupy UV.x on procedural furniture, stairs and arcade units.
## A whole room can reuse the same texture pages at every quality.
enum {PLAIN,WOOD,ALLOY,CLOTH,ENAMEL,STONE}
const Relief=preload("res://runtime3d/surface_relief.gd")

static func bind_pages(material:ShaderMaterial,relief:Relief=null) -> ShaderMaterial:
	if not relief:
		# Standalone catalog and auction previews have no room library.
		var level:=int(Engine.get_meta("rro_video",{}).get("surfaces",2))
		if material and material.get_shader_parameter("quality")==level:return material
		relief=Relief.new()
		relief.root="res://runtime3d/data/"
		relief.level=level
	if material and material.get_shader_parameter("quality")==relief.level:return material
	if not material:
		material=ShaderMaterial.new()
		material.shader=preload("res://scripts/home_finish.gdshader")
	material.set_shader_parameter("quality",relief.level)
	for page in ["timber","steel","woven","glazed","honed"]:
		material.set_shader_parameter(page,relief.load_map(page) if relief.level>0 else null)
	return material
