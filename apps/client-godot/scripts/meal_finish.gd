extends RefCounted
## Plates, food and drinks share a material. Pores, droplets, liquid and
## glazed dishes use separate slopes. Only bites and aging need overrides.
const Look=preload("res://runtime3d/look_render.gd")
const SERVED=preload("res://scripts/held_food.gdshader")
enum {BASE,CHILLED,LIQUID,FOAM,GARNISH,SEARED,FLAKE,BAKED,PRODUCE,GLAZE,CERAMIC}
static var common:WeakRef
static var live:Dictionary={}

static func pages(level:int) -> Array:
	if level>=2:return ["meal","cuts","leaf","beads","glazed"]
	return ["meal","cuts"] if level>0 else []

static func served() -> ShaderMaterial:
	var paint:ShaderMaterial=common.get_ref() if common else null
	if not paint:
		paint=ShaderMaterial.new()
		paint.shader=SERVED
		paint.set_shader_parameter("browning",0.)
		bind(paint)
		common=weakref(paint)
	return paint

static func apply(paint:ShaderMaterial,level:int) -> void:
	var page:=Look.surface_map("meal") if level>0 else null
	paint.set_shader_parameter("meal_map",page)
	paint.set_shader_parameter("cut_map",Look.surface_map("cuts") if level>0 else null)
	paint.set_shader_parameter("leaf_map",Look.surface_map("leaf") if level>=2 else null)
	paint.set_shader_parameter("wet_map",Look.surface_map("beads") if level>=2 else null)
	paint.set_shader_parameter("dish_map",Look.surface_map("glazed") if level>=2 else null)
	paint.set_shader_parameter("meal_quality",level if page else 0)

static func bind(paint:ShaderMaterial) -> void:
	if live.size()%32==31:prune()
	live[paint.get_instance_id()]=weakref(paint)
	apply(paint,int(Engine.get_meta("rro_video",{}).get("surfaces",2)))

static func prune() -> void:
	for id in live.keys():
		if not live[id].get_ref():live.erase(id)

static func refresh(level:int) -> void:
	prune()
	for ref:WeakRef in live.values():apply(ref.get_ref(),level)
