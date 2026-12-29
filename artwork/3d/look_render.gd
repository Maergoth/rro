extends Node3D
## Shared cel surfaces, face pigment lookup and silhouette pass.
# Compiling the same programs for every portrait, vehicle and room can
# stall the render thread. Keep material parameters local to each view.
const Normals=preload("normal_pages.gd")
static var fill_programs:Dictionary={}
static var edge_program:Shader
static var coach_program:Shader
static var glazing:ShaderMaterial
const Coach=preload("coach_finish.gd")
static var supply_recipes:Dictionary={}
static var material_maps:Dictionary={}
# Keep this small set across car swaps within one showroom or street.
# Releasing the renderer releases the cache even when a menu is closed.
var trim_pages:Texture2DArray
var coat_page:Texture2D
var fills:Shader
var strokes := ShaderMaterial.new()
var contours: Array = []
var wardrobe_templates: Dictionary = {}

func refresh_ink() -> void:
	var video: Dictionary = Engine.get_meta("rro_video",{})
	var cel := Vector2(2.,video.get("rim",0))
	var characters:=float(video.get("characters",2))
	var surfaces:=float(video.get("surfaces",2))
	if surfaces<2:trim_pages=null
	if not Engine.has_meta("rro_cel_initialized"):
		RenderingServer.global_shader_parameter_add("rro_cel",RenderingServer.GLOBAL_VAR_TYPE_VEC2,cel)
		RenderingServer.global_shader_parameter_add("rro_characters",RenderingServer.GLOBAL_VAR_TYPE_FLOAT,characters)
		RenderingServer.global_shader_parameter_add("rro_stock_detail",RenderingServer.GLOBAL_VAR_TYPE_FLOAT,surfaces)
		Engine.set_meta("rro_cel_initialized",true)
	else:
		RenderingServer.global_shader_parameter_set("rro_cel",cel)
		RenderingServer.global_shader_parameter_set("rro_characters",characters)
		RenderingServer.global_shader_parameter_set("rro_stock_detail",surfaces)
	if strokes.shader:
		strokes.set_shader_parameter("ink_width",[0.,1.,2.,3.2][video.get("ink",1)])
		strokes.set_shader_parameter("ray_steps",[0,12,28][video.get("rays",0)])
		strokes.set_shader_parameter("occlusion",[0.,.21,.34][video.get("ao",0)])

# The original uniform and hair modules predate tailoring UVs. Fill just
# the missing coordinates on the CPU before skinning or uploading the mesh.
# This also runs in the guest import worker, once per cached cut.
static func prepare_actor(state:GLTFState,path:String) -> void:
	for part in state.meshes:
		var mesh:ImporterMesh=part.mesh
		for i in mesh.get_surface_count():
			var arrays:=mesh.get_surface_arrays(i)
			if arrays[Mesh.ARRAY_TEX_UV]!=null:continue
			var finish:=_finish(mesh.get_surface_material(i).resource_name,path.contains("ed_shirt_"))
			if finish==0.:continue
			var points:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var uv:=PackedVector2Array()
			uv.resize(points.size())
			# Match the diagonal rest-space projection of the tailored shirts.
			# Exposed skin uses the portrait's 160 mm × 1.16 coordinate span.
			var scale:=1./.1856 if finish==-2. else 1.
			for j in points.size():
				var p:=points[j]
				uv[j]=Vector2(p.x-.49*p.z,-p.y+.16*p.z)*scale
			arrays[Mesh.ARRAY_TEX_UV]=uv

static func flat_pigment(name:String) -> bool:
	return name in ["stripe","cheek","stroke","crease","fold","iris","eye","glint","nose","lock","shine","ear","liplight","lips","pleat"]

# Positive finishes are weave strengths. Negative tags also travel in
# UV2 on merged diner meshes. Reserve -1 for the painted portrait.
static func _finish(name:String,uniform_shirt:bool) -> float:
	if name in ["skin","ear"]:return -2.
	if name in ["hair","curl","lock","fade","temple","short","shine"]:return -3.
	if name.ends_with("_e"):return 0.
	if name=="denim" or name.begins_with("cut_indigo_") or name.begins_with("cut_jeans_"):return .14
	if name.begins_with("cut_"):return .075
	if uniform_shirt and name.ends_with("_base"):return .08
	if name in ["waffle","lace","fray","laceup","edge"]:return .093
	if name in ["gold","tray","rim","duct"] or name.ends_with("_metal"):return -4.
	if name in ["leather","rubber","sole","shoe","grip","mucky","vent","faded"] or name.ends_with("_base"):return -5.
	if name in ["glaze","ruby","mint","clover","cupband"] or name.ends_with("_enamel") or name.ends_with("_stone"):return -6.
	if name in ["linen","chalk","cuff","navy","inkblue","fold","apron","bistro","pocket","selvedge","strap","deep","stripe","pants","press","tea","towel","sport"]:return .085
	return 0.

class ArtImport:
	var path:String
	var loader:GLTFDocument
	var state:GLTFState
	var staged:PackedByteArray

	func _init(source:="") -> void:
		path=source

	# The dummy driver uses non-thread-safe shader and material owners.
	# Keep file reads on the worker there, then decode on the scene thread.
	# Both graphics backends support concurrent material allocation.
	func parse() -> void:
		if path.ends_with(".bin"):staged=FileAccess.get_file_as_bytes(path)
		if OS.get_thread_caller_id()!=OS.get_main_thread_id() and DisplayServer.get_name()=="headless":return
		decode()

	func decode() -> void:
		loader=GLTFDocument.new()
		state=GLTFState.new()
		var status:=loader.append_from_buffer(staged,path.get_base_dir(),state) if path.ends_with(".bin") else loader.append_from_file(path,state)
		staged=PackedByteArray()
		if status!=OK:
			state=null
			push_error("Cannot load "+path)

func _model(path: String, parsed:ArtImport=null) -> Node3D:
	# Keep one unpainted template per outfit module in this room. Each
	# instance still owns its skeleton, blend weights and dye overrides.
	if wardrobe_templates.has(path):return wardrobe_templates[path].instantiate()
	if not parsed or parsed.path!=path:
		parsed=ArtImport.new(path)
		parsed.parse()
	if not parsed.loader:parsed.decode()
	if not parsed.state:return Node3D.new()
	if path.contains("wardrobe/") or path.get_file().begins_with("wear-"):prepare_actor(parsed.state,path)
	var model:=parsed.loader.generate_scene(parsed.state) as Node3D
	if path.get_file().begins_with("wear-"):
		var template:=PackedScene.new()
		if template.pack(model)==OK:wardrobe_templates[path]=template
	return model

static func stock_finish(path:String) -> String:
	var code:=path.get_file().get_basename().trim_prefix("supply-").get_slice("-",0)
	# Two-wheelers use enamel. The four-wheel fleet shares the garage clear coat.
	if code>="O001" and code<="O002":return "coat"
	if code<"O011" or code>"O252":return ""
	if supply_recipes.is_empty():
		var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://operations/index.json"))
		# Some items share the same shape recipe but have a different finish.
		for item in catalog.items:
			match item.id:
				"rubber-gloves","window-squeegee":supply_recipes[item.code]="rubber"
				"menu-folder","check-presenter":supply_recipes[item.code]="leather"
				"ticket-printer","rinse-aid","degreaser","dish-soap","hand-soap-pump":supply_recipes[item.code]="resin"
				"mailbox","cash-drawer","pickup-shelf","towel-dispenser":supply_recipes[item.code]="steel"
				"vanity-basin","tea-caddy":supply_recipes[item.code]="glazed"
				_:supply_recipes[item.code]=item.recipe
	match supply_recipes.get(code,""):
		"rubber":return "rubber"
		"leather":return "leather"
		"stripe","access":return "rock"
		"cloth","sack","mop","flatmop","brush","broom","bag","hotbag","banner","parasol","awning","sofa","glove","hamper","stack","sponge","pad","duster":return "woven"
		"pallet","crate","bench","board","boardflat","pin","highchair","booster","drawer","frame","tree","stand","shelf","caddy":return "timber"
		"bowl","wc","plate","cup","jug","mug","glass","pitcher","jar","stem","bottle","vase","dispenser","soap","candle","mirror","pair","glazed":return "glazed"
		"curb","ramp":return "rock"
		"box","carton","menu","paper","roll","ticket","binder","calendar","card","clipboard","wrap":return "paper"
		"fish":return "scales"
		"greens","salad":return "leaf"
		"meat","eggs":return "rind"
		"bread","cake","dish":return "crumb"
		"resin","cooler","timer","printer","alarm","kiosk","stamp","changer","thermo","vacuum","canister","scrubber","panbrush","case","bagbin","bucket","bucketplain","spray","tub","bin","wheelbin","pager","warning","scanner","phone","computer","radio","router","speaker","kit":return "resin"
	return "steel"

static func surface_map(finish:String,prepared:Image=null) -> Texture2D:
	# Share each page until its last visible material unloads.
	var image:Texture2D=material_maps[finish].get_ref() if material_maps.has(finish) else null
	if not image:
		var relief:=preload("surface_relief.gd").new()
		relief.root="res://models/"
		image=relief.load_map(finish,prepared)
		if image:material_maps[finish]=weakref(image)
	return image

static func vehicle_key(path:String,trim:int) -> String:
	# Family exports contain multiple trims in the same file.
	return path+"#"+str(trim)

func load_art(path: String, idx: int, parsed:ArtImport=null, only_variant:int=-1,traffic:Variant=null) -> Node3D:
	var key:=vehicle_key(path,only_variant) if traffic!=null else ""
	var cached:PackedScene=traffic.get(key) if traffic!=null else null
	var model:=cached.instantiate() as Node3D if cached else _model(path,parsed)
	# A street car can fall back to a six-car file. Discard the other trims
	# before registering materials so tint and brake lights target the chosen car.
	if only_variant>=0 and not cached:
		for variant in model.get_children():
			if variant.name!="V"+str(only_variant):variant.free()
		if traffic!=null and model.get_child_count():
			var shell:=PackedScene.new()
			if shell.pack(model)==OK:traffic[key]=shell
	var coaches:Dictionary={}
	var wearable:=path.contains("wardrobe/") or path.get_file().begins_with("wear-")
	var stock:=path.contains("operations/") or path.contains("supply-")
	var finish:=stock_finish(path) if stock else ""
	var detail:=surface_map(finish) if finish else null
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var base: StandardMaterial3D=part.mesh.surface_get_material(i)
			if base.resource_name=="CoachGlass":
				part.set_surface_override_material(i,coach_glass())
				continue
			if base.resource_name=="Coachwork":
				var trim:String=part.get_parent().name
				if not coaches.has(trim):
					var code:=path.get_file().get_basename().trim_prefix("supply-").get_slice("-",0)
					coaches[trim]=coach_paint(Coach.for_car(code+"-"+trim))
					contours.append(coaches[trim])
				part.set_surface_override_material(i,coaches[trim])
				continue
			var paint:=ShaderMaterial.new()
			paint.shader=fills
			paint.set_shader_parameter("supply",stock)
			if detail:
				paint.set_shader_parameter("detail_map",detail)
				var strength:float={"steel":.18,"woven":.37,"timber":.46,"rock":.28,"glazed":.13,"coat":.17,
					"paper":.21,"leather":.34,"rubber":.32,"scales":.25,"leaf":.30,"rind":.28,"crumb":.42,"resin":.19}[finish]
				paint.set_shader_parameter("grain_strength",strength)
			if base.resource_name.begins_with("portrait_"):
				paint.set_shader_parameter("portrait",true)
				paint.set_shader_parameter("ink_map",base.albedo_texture)
			paint.set_shader_parameter("pigment",base.albedo_color)
			if wearable:
				paint.set_shader_parameter("actor_paint",true)
				var type:=_finish(base.resource_name,path.contains("ed_shirt_"))
				paint.set_shader_parameter("finish",type)
				if type!=0. or base.resource_name.begins_with("portrait_"):Normals.bind(paint,Normals.ACTOR)
				if type<=-4.:paint.set_shader_parameter("accessory_map",surface_map("accessory"))
				elif type!=0. or base.resource_name.begins_with("portrait_"):
					paint.set_shader_parameter("tailor_map",surface_map("tailoring"))
			paint.set_shader_parameter("use_vertex",bool(part.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR))
			paint.set_shader_parameter("look",idx)
			paint.set_shader_parameter("flat_pigment",flat_pigment(base.resource_name))
			contours.append(paint)
			part.set_surface_override_material(i,paint)
	return model

# Only the actual windows blend. One shared thin-glass pass allows a view
# across both sides of a parked car without making its paint translucent.
static func coach_glass() -> ShaderMaterial:
	if glazing:return glazing
	glazing=ShaderMaterial.new()
	glazing.shader=Shader.new()
	glazing.shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment(){
	vec3 n=normalize(NORMAL);
	float edge=pow(1.-clamp(abs(dot(n,VIEW)),0.,1.),3.);
	vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,n);
	float sky=smoothstep(-.15,.38,ray.y);
	float band=1.-smoothstep(.015,.115,abs(ray.y-.21));
	vec3 tint=mix(vec3(.021,.062,.103),vec3(.21,.37,.53),sky)+vec3(.19,.23,.26)*band;
	ALBEDO=OUTPUT_IS_SRGB?pow(tint,vec3(1./2.2)):tint;
	ALPHA=.175+.39*edge+.067*band;
}
"""
	return glazing

# Bodywork, brightwork, seats and optics share the opaque surface.
func coach_paint(profile:Dictionary) -> ShaderMaterial:
	if not coach_program:
		coach_program=Shader.new()
		coach_program.code="""
shader_type spatial;
render_mode unshaded, cull_disabled;
"""+Normals.FRAME+"""
uniform vec3 outdoor_tint : source_color = vec3(1.);
uniform float braking=0.;
uniform float clear_coat=.06;
uniform bool rainbow=false;
uniform vec4 paint_reference=vec4(0.);
uniform vec3 body_rgb=vec3(0.);
uniform vec3 upholstery : source_color = vec3(.39,.29,.21);
uniform vec3 piping : source_color = vec3(.85,.73,.56);
uniform vec3 inlay : source_color = vec3(.26,.29,.33);
uniform vec4 deformation=vec4(0.);
uniform float bonnet=0.;
global uniform float rro_stock_detail;
uniform sampler2D coat_map : filter_linear_mipmap_anisotropic,repeat_enable;
varying vec3 shell;
void vertex(){
	shell=VERTEX;
	// Local +X points at the nose. Wheels have separate local origins.
	// The folds stop before the glass, cabin and axles. Paint, bumpers
	// and lamp lenses bend together, even across material seams.
	if(deformation.x>0.){
		float x=shell.x/deformation.y;
		float z=shell.z/deformation.z;
		float severity=deformation.x;
		float front=smoothstep(.64,1.,x);
		float rear=.38*smoothstep(.78,1.,-x);
		float top=smoothstep(.3,.76,shell.y/deformation.w);
		float pleat=sin((x+.061*z)*29.)*.46+sin((x-.046*z)*16.)*.54;
		float arch=smoothstep(.43,.68,abs(z))*(1.-smoothstep(.74,.91,shell.y/deformation.w));
		float crush=severity*(front+rear)*(.86+.12*z)*(1.-arch*(1.-smoothstep(.80,.96,abs(x))));
		VERTEX.x-=sign(x)*deformation.y*.115*crush;
		VERTEX.y+=top*crush*(.044+.115*pleat);
		VERTEX.z-=crush*z*(.061+.047*pleat);
	}
	// Recolor before interpolation. The original linear RGB encodes both
	// pigment and baked shading. Keep the darker panel seams and folds.
	// Only paint (1) and its dark seam ink (0) can follow the base color.
	if(paint_reference.w>0. && COLOR.a*255.<1.5){
		vec3 source=round(COLOR.rgb*255.);
		// coachwork.py uses the same trim on the dark arches and window
		// frames. Its packed bytes can coincide with a shaded navy panel.
		bool trim=source==vec3(8.,10.,17.) || source==vec3(1.,2.,5.);
		float shade=dot(source,paint_reference.xyz)*paint_reference.w;
		vec3 residual=source-paint_reference.xyz*shade;
		bool panel=COLOR.a*255.>.5;
		if(!trim && shade>.275 && shade<(panel?1.02:.46) && dot(residual,residual)<(panel?8.:5.))
			COLOR.rgb=body_rgb*shade;
	}
}
void fragment(){
	int finish=int(round(COLOR.a*255.));
	if(bonnet>0. && (shell.x<bonnet || finish==2 || finish>=7))discard;
	vec3 panel=normalize(NORMAL);
	float distance_m=length(VERTEX);
	float pigment=0.;
	vec2 lacquer=vec2(shell.x+.52*shell.z,shell.y+.78*shell.z)*2.2;
	vec3 vx=dFdx(VERTEX),vy=dFdy(VERTEX);
	if(deformation.x>0. && abs(shell.x)>.64*deformation.y){
		vec3 folded=normalize(cross(vx,vy));
		if(dot(folded,panel)<0.)folded=-folded;
		panel=normalize(mix(panel,folded,deformation.x*.87));
	}
	vec2 dx=dFdx(lacquer),dy=dFdy(lacquer);
	if((finish==1 || finish==3 || finish==6) && rro_stock_detail>.5 && distance_m<7.){
		float fade=1.-smoothstep(2.,7.,distance_m);
		vec3 page=textureGrad(coat_map,lacquer,dx,dy).rgb;
		if(has_normals){
			// Preserve the long polished highlight. Satin paint has a
			// slightly stronger orange peel than the premium clear coat.
			float strength=mix(.071,.018,clear_coat);
			if(finish!=1){
				page=textureGrad(normal_pages,vec3(lacquer,finish==6?1.:0.),dx,dy).rgb;
				strength=finish==6?.46:.075;
			}
			panel=mapped_normal(panel,vx,vy,dx,dy,page.rg,fade*strength);
		}
		pigment=(page.b-.55)*(finish==6?.29:.13)*fade;
	}
	vec3 n=normalize(mat3(INV_VIEW_MATRIX)*panel);
	vec3 eye=mat3(INV_VIEW_MATRIX)*VIEW;
	vec3 ray=reflect(-eye,n);
	float key=dot(n,normalize(vec3(-.41,.82,.47)));
	float lit=.46*smoothstep(-.18,.06,key)+.54*max(key,0.);
	vec3 base=COLOR.rgb*mix(vec3(.38,.445,.59),vec3(1.27,1.18,1.06),lit);
	float up=smoothstep(-.12,.15,ray.y);
	float rim=pow(clamp(1.-dot(eye,n),0.,1.),3.);
	// Tighten the sky band and sun glint only on painted panels. At .5
	// glass and brightwork retain the original reflection profile.
	float gloss=finish==1?clear_coat:.5;
	float blur=(.5-gloss)*.10;
	float strip=smoothstep(.055-blur,.18+blur,ray.y)*(1.-smoothstep(.21-blur,.39+blur,ray.y));
	float sun=pow(max(dot(ray,normalize(vec3(.54,.72,-.43))),0.),16.+128.*gloss*gloss);
	vec3 env=mix(vec3(.032,.025,.029),mix(vec3(.52,.72,.84),vec3(.074,.22,.46),max(ray.y,0.)),up);
	env+=strip*vec3(.5,.5,.45)+sun*vec3(1.2,1.,.69);
	if(finish==1){
		// Matte retains only the diffuse lighting and grain above. Both
		// sky and sun fall to zero together, including grazing angles.
		if(gloss>0.){
			float face=clamp(dot(eye,n),0.,1.);
			if(rainbow){
				// A thin film shifts with incidence, never with time or
				// world position. Preserve the paint beneath the sheen.
				vec3 film=.5+.5*cos(6.283185*(vec3(.04,.707,.373)+1.15*face));
				base*=mix(vec3(1.),.56+.87*film,.47);
				env=mix(env,env*(.23+1.54*film),.83);
				base+=film*(.035+.105*(1.-face))*(.48+.52*lit);
			}
			base*=1.-.14*gloss*(1.-up);
			base+=gloss*(env*(.09+.45*rim)+sun*.36);
		}
	} else if(finish==2){
		base=COLOR.rgb*(.54+.76*lit)+env*(.074+.42*rim)+strip*.027;
	} else if(finish==3){
		base=base*(.19+.91*env)+env*(.098+.28*rim);
	} else if(finish==6){
		base=COLOR.rgb*(.46+.45*lit+.23*rim);
	} else if(finish>=7){
		vec3 fabric=finish==7?upholstery:finish==8?piping:finish==10?mix(upholstery,piping,.28):inlay;
		base=fabric*(.37+.42*lit);
	}
	base*=(1.+pigment)*outdoor_tint;
	if(finish==4)base=COLOR.rgb*(.83+.27*lit);
	if(finish==5)base=COLOR.rgb*(.46+.83*braking)+vec3(.12,.034,.012)*braking;
	if(OUTPUT_IS_SRGB)base=mix(12.92*base,1.055*pow(max(base,vec3(0.)),vec3(1./2.4))-.055,step(vec3(.0031308),base));
	ALBEDO=base;
}
"""
	var paint:=ShaderMaterial.new()
	paint.shader=coach_program
	if not coat_page:coat_page=surface_map("coat")
	paint.set_shader_parameter("clear_coat",profile.gloss)
	paint.set_shader_parameter("rainbow",profile.rainbow)
	paint.set_shader_parameter("coat_map",coat_page)
	Normals.bind(paint,Normals.TRIM)
	trim_pages=paint.get_shader_parameter("normal_pages")
	return paint

func shaders(room_lights:=false,residential:=false,street:=false) -> void:
	add_to_group("cel_passes")
	refresh_ink()
	var variant:=3 if street else 2 if residential else int(room_lights)
	if not fill_programs.has(variant):
		var program:=Shader.new()
		var defines:="#define ROOM_LIGHTS\n" if room_lights else ""
		if residential:defines+="#define HOME_LIGHTS\n"
		if street:defines+="#define STREET_LIGHTS\n"
		program.code="shader_type spatial;\n"+defines+"""
#ifdef ROOM_LIGHTS
render_mode cull_disabled,specular_disabled;
uniform bool outside=false;
#else
#ifdef STREET_LIGHTS
render_mode cull_disabled,specular_disabled,ambient_light_disabled;
uniform float street_power=-1.;
// Civilian tailoring and player-owned clothing share the same lighting.
// Only the civilian profile can substitute garment dyes.
uniform int relay_cut=0;
uniform vec4 relay_swatch : source_color = vec4(0.);
uniform bool relay_male=false;
#else
render_mode unshaded,cull_disabled;
#endif
#endif
"""+Normals.FRAME+"""
global uniform vec2 rro_cel;
global uniform float rro_characters;
global uniform float rro_stock_detail;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D tailor_map : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D accessory_map : filter_linear_mipmap_anisotropic,repeat_enable;
uniform float grain_strength=0.;
varying vec3 stock_pos;
void vertex(){
	stock_pos=VERTEX;
}
uniform vec4 pigment: source_color;
uniform bool use_vertex;
uniform bool supply;
uniform vec3 outdoor_tint : source_color = vec3(1.);
uniform int look;
uniform bool flat_pigment;
uniform bool actor_paint=false;
uniform float finish=0.;
uniform bool crop;
uniform vec2 window_x = vec2(0.0,1.0);
uniform vec2 window_y = vec2(0.0,1.0);
uniform bool portrait;
// Immutable NPC garments combine their textile panels into one surface.
// UV2.x selects a dye plus the flat ink flag. UV2.y retains the finish.
uniform bool guest_fabric = false;
uniform vec4 dyes[32];
uniform float displeasure = 0.0;
uniform sampler2D ink_map : filter_nearest, repeat_disable;
uniform sampler2D ink_palette : source_color, filter_nearest, repeat_disable;
vec4 ink(vec2 uv){
	int pigment_id=int(round(textureLod(ink_map,uv,0.).r*255.0));
	return texelFetch(ink_palette,ivec2(pigment_id,0),0);
}
// Filter details before they become subpixel.
float thread(float phase){
	return (1.-smoothstep(.18,.46,fwidth(phase)))*sin(phase*6.283185);
}
float grain(vec2 cell){
	vec2 p=fract(floor(cell)*vec2(.1031,.11369));
	p+=dot(p,p.yx+19.19);
	float seed=fract((p.x+p.y)*p.x)-.5;
	vec2 d=fract(cell)-.5;
	float radius=dot(d,d);
	vec2 footprint=fwidth(cell);
	return seed*(1.-smoothstep(.01,.25,radius))*(1.-smoothstep(.28,.65,max(footprint.x,footprint.y)));
}
#ifdef STREET_LIGHTS
float portrait_plane(vec2 mm,vec2 center,vec2 radius){
	vec2 p=(mm-center)/radius;
	return 1.-smoothstep(.025,1.,dot(p,p));
}
// Turn the relief in metres into a surface normal on animated geometry.
// Posed derivatives keep the correct direction on mirrored legs and arms.
vec3 relief_normal(vec3 n,vec3 dx,vec3 dy,float height){
	vec3 a=cross(dy,n),b=cross(n,dx);
	float det=dot(dx,a);
	vec3 slope=(a*dFdx(height)+b*dFdy(height))*sign(det)/max(abs(det),1e-10);
	return normalize(n-slope*inversesqrt(1.+6.*dot(slope,slope)));
}
#endif
void fragment(){
	if(SCREEN_UV.x < window_x.x || SCREEN_UV.x > window_x.y){discard;}
	if(SCREEN_UV.y < window_y.x || SCREEN_UV.y > window_y.y){discard;}
	if(crop && int(floor(SCREEN_UV.x*3.0))!=look){discard;}
	vec3 rgb=pigment.rgb;
	bool actor=actor_paint || guest_fabric;
	bool face_ink=portrait;
	float fabric=finish;
	float flat_color=flat_pigment?1.:0.;
	if(guest_fabric){
		flat_color=step(31.5,UV2.x);
		rgb=dyes[clamp(int(UV2.x+0.5-32.*flat_color),0,31)].rgb;
		fabric=UV2.y;
		face_ink=abs(fabric+1.)<.25;
	}
	if(face_ink){
		vec2 a=dFdx(UV)*.26;
		vec2 b=dFdy(UV)*.26;
		vec2 face=UV;
#ifdef STREET_LIGHTS
		if(relay_cut==2){
			// Millimetres in portrait bind space. Open up the painted eye
			// aperture, lift each brow and turn up the corners of the smile.
			vec2 mm=vec2(UV.x-.5,.375-UV.y)*160.;
			float x=abs(mm.x);
			float socket=smoothstep(4.,18.,x)*(1.-smoothstep(41.,66.,x));
			float eye=socket*(1.-smoothstep(6.,16.,abs(mm.y-3.7)));
			float brow=socket*smoothstep(7.,15.,mm.y)*(1.-smoothstep(27.,39.,mm.y));
			// Keep the pupil round while widening the eyelids. Preserve
			// the existing sclera, dark outer line and painted glint.
			float aperture=mix(.044,.148,smoothstep(4.,14.,abs(x-30.)));
			face.x-=(x-30.)*sign(mm.x)*aperture*eye/160.;
			face.y+=((mm.y-3.7)*(relay_male?.335:.234)*eye+brow*(4.4-.12*(x-30.)))/160.;
			float mouth=(1.-smoothstep(9.,21.,abs(mm.y+51.)))*(1.-smoothstep(26.,41.,x));
			face.y+=mouth*(3.6*smoothstep(1.,27.,x)-.78)/160.;
		}
#endif
		if(displeasure!=0.){
			// All twenty portrait maps share the same millimetre coordinates.
			// Positive values lower the mouth corners and inner brows. Negative values lift them.
			float x=abs(UV.x-.5)*160.;
			float z=(.375-UV.y)*160.;
			float mouth=(1.-smoothstep(9.,26.,abs(z+53.)))*(1.-smoothstep(27.,44.,x));
			float brow=smoothstep(2.,13.,z)*(1.-smoothstep(31.,43.,z));
			float curl=mouth*(13.*smoothstep(2.,28.,x)-2.);
			float scowl=brow*(5.5-7.*smoothstep(14.,45.,x));
			face.y-=displeasure*(curl+scowl)/160.;
		}
		vec4 paint=(ink(face+a+b)+ink(face-a+b)+ink(face+a-b)+ink(face-a-b))*.25;
		rgb=paint.rgb;
		flat_color=paint.a;
	}
	if(use_vertex){
		rgb=COLOR.rgb;
		if(OUTPUT_IS_SRGB){rgb=mix(rgb*12.92,1.055*pow(max(rgb,vec3(0.0)),vec3(1.0/2.4))-.055,step(vec3(.0031308),rgb));}
	}
#ifdef STREET_LIGHTS
	if(relay_cut>0){
		rgb=mix(rgb,relay_swatch.rgb,relay_swatch.a);
		if(relay_cut==8){
			// The swept locks split at the underside and carry a continuous
			// comb direction. Let the copper tones collect at the tips.
			vec2 flow=UV/vec2(.18,.137);
			float flute=flow.x*7.+.09*sin(flow.y*5.+COLOR.r*13.);
			float strands=.21*thread(flute)+.105*thread(flute*3.+.19*flow.y);
			float bend=.43+.17*sin(6.28*flow.x+COLOR.r*7.);
			float stripe=1.-smoothstep(.012,.167,abs(flow.y-bend));
			vec3 lock=vec3(.47+1.21*COLOR.r)*(.39+.63*COLOR.g+.24*COLOR.b);
			lock*=1.+strands*.78+stripe*vec3(.51,.63,.72)+vec3(.15,.068,.015)*flow.y;
			rgb*=OUTPUT_IS_SRGB?sqrt(lock):lock;
		}
	}
#endif
	bool skin=face_ink || abs(fabric+2.)<.25;
	// OpenGL compatibility shades in display space. Approximate the
	// linear renderer's pigment changes without doubling the contrast.
	float pigment_scale=OUTPUT_IS_SRGB?.5:1.;
	vec3 vx=dFdx(VERTEX),vy=dFdy(VERTEX);
	vec2 tx=dFdx(UV),ty=dFdy(UV);
	float fade=1.-smoothstep(1.35,5.,length(VERTEX));
	// Use bind-pose UVs for both pigment and slope, including the combined
	// guest mesh. The portrait ink and flat details stay perfectly smooth.
	if(actor && has_normals && fade>0. && (fabric!=0. || face_ink)){
		bool gear=fabric< -3.5;
		float layer=gear?clamp(-fabric-4.,0.,2.):(skin?2.:fabric< -2.5?1.:0.);
		vec2 pitch=gear?vec2(4.):skin?vec2(1.):vec2(1.88,2.45);
		vec4 fields=textureGrad(normal_pages,vec3(UV*pitch,layer),tx*pitch,ty*pitch);
		float weight=gear?(layer==1.?.39:.145):skin?.052:fabric>0.?1.85*fabric:.16;
		NORMAL=mapped_normal(normalize(NORMAL),vx,vy,tx*pitch,ty*pitch,gear?fields.ba:fields.rg,weight*fade*(1.-flat_color));
	}
	if(actor && rro_characters>1.5 && fabric< -3.5){
		vec3 detail=texture(accessory_map,UV*4.).rgb-.5;
		float fleck=fabric< -5.5?detail.b*.15:(fabric< -4.5?detail.g*.23:detail.r*.17);
		rgb*=1.+pigment_scale*fleck;
	} else if(actor && rro_characters>1.5 && (fabric!=0. || face_ink)){
		// Garment UVs are in metres, skin uses a 185.6 mm swatch.
		// The merged guest cut and the separate wardrobe use this same pass.
		vec2 cloth_uv=skin?UV:UV*vec2(1.88,2.45);
		vec3 fibers=texture(tailor_map,cloth_uv).rgb-.5;
		if(fabric>0.){
			rgb*=1.+pigment_scale*fabric*(fibers.r+.15*grain(cloth_uv*43.));
		} else if(fabric< -2.5){
			float lock=UV.x+.0025*sin(UV.y*46.+UV.x*21.);
			rgb*=1.+pigment_scale*(.019*thread(lock*93.)+.16*fibers.g);
		} else if(skin){
			rgb*=1.+pigment_scale*(1.-flat_color)*(.045*grain(UV*48.)+.057*fibers.b);
		}
	}
	vec3 cel_normal=normalize(NORMAL);
#ifdef ROOM_LIGHTS
	// Avoid a bright band sliding across a face when the player turns.
	if(actor) cel_normal=mat3(INV_VIEW_MATRIX)*cel_normal;
#endif
#ifdef STREET_LIGHTS
	float crease=0.;
	if(relay_cut>0){
		if(relay_cut==1){
			// The arms are skinned in two pieces. Shade through the elbow
			// with one continuous roll instead of lighting the cap seam.
			vec2 p=UV*vec2(.1856,-.1856);
			vec2 bend=p-(p.x<0.?vec2(-.290,1.081):vec2(.276,1.092));
			float blend=1.-smoothstep(.056,.129,length(bend));
			vec3 n=mat3(INV_VIEW_MATRIX)*cel_normal;
			n.y*=1.-.948*blend;
			NORMAL=mat3(VIEW_MATRIX)*normalize(n);
		} else if(relay_cut==8){
			vec2 flow=UV/vec2(.18,.137);
			float wave=flow.x*7.+.09*sin(flow.y*5.+COLOR.r*13.);
			float height=.00061*thread(wave)+.00019*thread(3.*wave+.19*flow.y);
			NORMAL=relief_normal(cel_normal,vx,vy,height);
		} else if(relay_cut==4 || relay_cut==5){
			// Keep the creases on the grain of the actual cut. Broad folds
			// converge on the buttons and the knee. Only the cuffs bunch.
			vec2 p=vec2(UV.x,1.-UV.y);
			float x=abs(p.x-.054);
			if(relay_cut==4){
				float tuck=exp(-abs(p.y-1.112)*23.);
				crease=tuck*thread((p.y-.41*x+.012*sin(x*42.))*18.);
				float roll=exp(-abs(p.y-1.234)*29.)*smoothstep(.153,.208,x);
				crease+=.68*roll*thread((p.y+.071*abs(p.x)+.009*sin(41.*p.x))*27.);
				float dart=exp(-abs(p.y-1.183-.46*x)*32.)*smoothstep(.029,.114,x);
				crease+=.58*dart*thread((p.y-.46*x)*16.);
			} else {
				float leg=abs(p.x)-.089;
				crease=.94*exp(-abs(p.y-.46)*18.)*thread((p.y-.295*leg+.013*sin(32.*p.x))*14.);
				crease+=.88*exp(-abs(p.y-.183)*18.)*thread((p.y+.018*sin(36.*p.x))*22.);
				crease+=.49*exp(-abs(p.y-.878)*21.)*thread((p.y-.54*leg)*15.);
			}
			NORMAL=relief_normal(cel_normal,vx,vy,.00186*crease);
		}
		cel_normal=mat3(INV_VIEW_MATRIX)*normalize(NORMAL);
	}
#endif
	float v=dot(cel_normal,normalize(vec3(-.5,.79,.44)));
	float w=max(.012,fwidth(v)*.65);
	if(actor) w=max(w,skin?.47:.22);
	float light=smoothstep(.11-w,.11+w,v);
	float dark=1.0-smoothstep(-.48-w,-.48+w,v);
	vec3 base=mix(mix(rgb*vec3(.49,.47,.60),rgb,light),rgb*.4,dark);
	if(actor && rro_characters<.5){
		base=rgb;
	} else if(actor && skin){
		// A warm terminator and broad diffuse planes keep the painted
		// eyes and lips crisp without putting white highlights on skin.
		float contrast=1.5;
		vec3 tint=vec3(.15,.22,.20)*(1.-light)+vec3(.12,.12,.095)*dark;
		base=rgb*(1.-pigment_scale*contrast*tint);
		if(face_ink){
			vec2 mm=vec2(abs(UV.x-.5),.375-UV.y)*160.;
			vec2 cheek=(mm-vec2(36.,-21.))/vec2(26.,18.);
			float flush=1.-smoothstep(.0,1.,dot(cheek,cheek));
			base*=1.+pigment_scale*vec3(.046,-.062,-.038)*flush;
			if(rro_characters>1.5){
				// Soft orbital shade, warm bridge and faint variations in
				// pigment. Keep these registered to the portrait at every LOD.
				vec2 socket=(mm-vec2(29.,-4.))/vec2(27.,14.);
				vec2 bridge=(mm-vec2(0.,-25.))/vec2(14.,18.);
				float lid=1.-smoothstep(.08,1.,dot(socket,socket));
				float warmth=1.-smoothstep(.0,1.,dot(bridge,bridge));
				base*=1.+pigment_scale*(vec3(.08,-.045,-.03)*warmth-vec3(.09,.115,.10)*lid);
				base*=1.+pigment_scale*(.035+.06*flush)*grain(UV*21.);
			}
		}
	}
	if(supply){
		vec3 n=normalize(cross(vx,vy));
		if(n.z<0.) n=-n;
		float a=dot(n,normalize(vec3(-.55,.8,.25)));
		float tone=smoothstep(-.22,-.16,a)*.165+smoothstep(.29,.35,a)*.20+smoothstep(.64,.68,a)*.10;
		base=rgb*(vec3(.648,.655,.706)+vec3(tone,tone*.98,tone*.88));
		// Keep the cel boundaries broad. Fine normals affect the light
		// within each band and the actual room light response.
		if(grain_strength>0. && rro_stock_detail>.5){
			vec3 dx=dFdx(stock_pos), dy=dFdy(stock_pos);
			vec3 face=abs(cross(dx,dy));
			bool top=face.y>=max(face.z,face.x);
			vec3 u=!top && face.x>face.z?vec3(0.,0.,1.):vec3(1.,0.,0.);
			vec3 v=top?vec3(0.,0.,1.):vec3(0.,-1.,0.);
			vec2 uv=vec2(dot(u,stock_pos),dot(v,stock_pos))*1.6;
			vec2 du=vec2(dot(u,dx),dot(v,dx))*1.6;
			vec2 dv=vec2(dot(u,dy),dot(v,dy))*1.6;
			vec3 map=textureGrad(detail_map,uv,du,dv).rgb;
			float fleck=map.b-.55;
			float strength=grain_strength*(1.-smoothstep(4.,13.,length(VERTEX)));
			if(rro_stock_detail>1.5){
				// Many stock solids have only positions and pigment.
				NORMAL=mapped_normal(n,vx,vy,du,dv,map.rg,strength);
				base*=1.+pigment_scale*.64*dot(NORMAL-n,normalize(vec3(-.55,.8,.25)));
			}
			base*=1.+fleck*strength*pigment_scale;
		}
	}
	// Actors keep the silhouette pass but never get a moving surface rim.
	if(rro_cel.y>.5 && !actor && !face_ink && !supply){
		vec3 normal=normalize(NORMAL);
		float facing=abs(dot(normal,normalize(VIEW)));
		float backlight=smoothstep(.04,.70,dot(normal,vec3(.8,.6,0.)));
		float strength=rro_cel.y>1.5?.54:.25;
		float rim=(1.-smoothstep(.24,.6,facing))*backlight;
		base+=max(vec3(1.,.87,.62)-base,vec3(0.))*strength*rim;
	}
	ALBEDO=mix(base,rgb,flat_color)*outdoor_tint;
#ifdef STREET_LIGHTS
	// The street key carries visibility. Keep the original paint on
	// previews and cockpit parts outside the pedestrian lighting mask.
	vec3 fill=street_power<0.?vec3(1.):mix(vec3(.49,.53,.62),vec3(.68,.74,.86),max(0.,(mat3(INV_VIEW_MATRIX)*NORMAL).y));
	if(relay_cut>0){
		// Use sky and pavement on opposite sides of the form. Skin gets
		// warm soft shadow, whilst cloth and leather keep cooler recesses.
		float sky=smoothstep(-.78,.93,cel_normal.y);
		fill=mix(vec3(.176,.126,.157),vec3(.49,.63,.94),sky);
		if(skin)fill=mix(vec3(.306,.188,.173),vec3(.59,.555,.632),sky);
		vec3 dye=mix(base,rgb,skin?.76:.59);
		float contact=1.;
		if(face_ink){
			vec2 mm=vec2(abs(UV.x-.5),.375-UV.y)*160.;
			float cheek=portrait_plane(mm,vec2(36.,-18.),vec2(31.,21.));
			float lid=portrait_plane(mm,vec2(30.,9.),vec2(28.,17.));
			float ridge=portrait_plane(mm,vec2(6.,-12.),vec2(10.,21.));
			float dimple=portrait_plane(mm,vec2(26.,-48.),vec2(8.,9.));
			float lip=portrait_plane(mm,vec2(0.,-60.),vec2(22.,7.));
			float nose=portrait_plane(mm,vec2(3.,-30.),vec2(16.,9.));
			float chin=portrait_plane(mm,vec2(0.,-73.),vec2(33.,13.));
			vec3 warmth=vec3(.046,-.044,-.029)*cheek-vec3(.12,.168,.173)*lid;
			warmth+=vec3(.12,.046,.024)*ridge+vec3(.134,.068,.052)*chin;
			warmth-=vec3(.118,.194,.177)*(.64*dimple+lip+.93*nose);
			dye*=1.+pigment_scale*warmth*(1.-flat_color);
			contact=1.-.34*smoothstep(19.,57.,mm.y)-.22*smoothstep(41.,72.,mm.x);
			contact-=.075*portrait_plane(mm,vec2(55.,-39.),vec2(22.,19.));
			// Clear whites, lid shadow and reflected sky on the upper iris.
			dye=mix(dye,rgb,flat_color);
			float eye=flat_color*portrait_plane(mm,vec2(30.,4.),vec2(23.,12.));
			fill=mix(fill,vec3(.858,.858,.89),eye*.82);
			dye*=1.+eye*(.23-.44*smoothstep(2.,11.,mm.y));
		} else if(relay_cut==1){
			contact=1.-.36*smoothstep(1.078,1.18,stock_pos.y);
			dye*=1.+pigment_scale*vec3(.049,-.052,-.061);
		} else if(relay_cut==7){
			float jaw=smoothstep(1.476,1.551,-UV.y*.1856);
			contact=.91-.54*jaw;
			dye*=1.+pigment_scale*vec3(.11,-.035,-.071);
		} else if(relay_cut==3 || relay_cut==8){
			contact=relay_cut==3?.68:.95;
			dye*=vec3(1.03,.93,.925);
		} else if(relay_cut==4 || relay_cut==5){
			vec2 p=vec2(UV.x,1.-UV.y);
			dye*=1.+.174*pigment_scale*crease;
			if(relay_cut==5){
				contact-=.365*exp(-abs(p.y-1.019)*38.);
				contact-=.189*(1.-smoothstep(.015,.083,abs(stock_pos.x)));
			} else {
				contact-=.34*smoothstep(1.33,1.46,p.y)*(1.-smoothstep(.035,.171,abs(p.x-.054)));
				contact-=.27*smoothstep(.112,.177,abs(stock_pos.x))*(1.-smoothstep(.179,.219,abs(stock_pos.x)));
			}
		} else if(relay_cut==6){
			contact=.70+.29*smoothstep(.0,.115,1.-UV.y);
		}
		if(street_power<0.){
			// Market ceiling strips sit 2.64 m to either side of the till.
			// Use their inner ends and soft light from the front window.
			vec3 n=normalize(transpose(mat3(MODEL_MATRIX))*cel_normal);
			vec3 left=normalize(vec3(-2.64,3.199,1.56)-stock_pos);
			vec3 right=normalize(vec3(2.64,3.199,1.56)-stock_pos);
			float strip=smoothstep(-.08,.96,dot(n,left))+.79*smoothstep(-.08,.96,dot(n,right));
			float glass=smoothstep(-.42,.96,dot(n,normalize(vec3(.24,.18,.94))));
			fill=fill*.45+strip*vec3(.65,.572,.452)+glass*vec3(.331,.413,.57);
		}
		ALBEDO=dye*outdoor_tint*mix(1.,contact,pigment_scale);
	}
	EMISSION=ALBEDO*(OUTPUT_IS_SRGB?sqrt(fill):fill);
	ALBEDO*=max(0.,street_power);
	SPECULAR=0.;
	ROUGHNESS=1.;
#endif
#ifdef ROOM_LIGHTS
	// Keep cel paint out of the shiny-surface passes on every LOD.
	ROUGHNESS=1.;
	SPECULAR=0.;
	// Preserve a soft base for readable expressions between fixtures.
	// Street props already carry their own sky color.
#ifdef HOME_LIGHTS
	vec3 fill=vec3(0.);
#else
	vec3 fill=OUTPUT_IS_SRGB?vec3(.47,.435,.410):vec3(.18,.155,.14);
#endif
	EMISSION=ALBEDO*(outside?vec3(1.):fill);
	if(outside){ ALBEDO=vec3(0.); }
#endif
}
#ifdef STREET_LIGHTS
void light(){
	if(LIGHT_IS_DIRECTIONAL && dot(LIGHT_COLOR,LIGHT_COLOR)<.000001){
		if(relay_cut>0){
			float nl=dot(NORMAL,LIGHT);
			bool flesh=relay_cut==1 || relay_cut==2 || relay_cut==7;
			float wrap=flesh?.047+.887*smoothstep(-.35,.97,nl):smoothstep(-.096,.98,nl);
			vec3 sun=vec3(1.177,.888,.628);
			vec3 term=flesh?vec3(.107,.049,.028)*max(0.,1.-abs(nl+.02)*2.05):vec3(0.);
			float half_angle=max(0.,dot(NORMAL,normalize(VIEW+LIGHT)));
			bool hair=relay_cut==8||relay_cut==3;
			float sheen=relay_cut==10?1.07:(hair?1.524:(flesh?.047:.054));
			float glint=sheen*pow(half_angle,relay_cut==10?32.:(hair?13.:19.));
			DIFFUSE_LIGHT+=ATTENUATION*(sun*(wrap+glint)+term)*(OUTPUT_IS_SRGB?.47:1.);
		} else {
			float wrap=smoothstep(-.2,.94,dot(NORMAL,LIGHT));
			DIFFUSE_LIGHT+=ATTENUATION*wrap*(OUTPUT_IS_SRGB?vec3(.37,.32,.24):vec3(.72,.597,.447));
		}
	}
}
#endif
#ifdef ROOM_LIGHTS
void light(){
	// The cel bands supply the contours. Let light wrap around faces and
	// gently roll off as someone walks directly underneath a shade.
	float wrap=.54+.36*max(0.,dot(NORMAL,LIGHT));
	if(actor_paint || guest_fabric){
		// Retain fixture direction and falloff even with flat pigments.
		float diffuse=smoothstep(-.45,1.,dot(NORMAL,LIGHT));
		wrap=rro_characters<.5?.70:.52+.36*diffuse;
	}
	DIFFUSE_LIGHT+=LIGHT_COLOR*(wrap/PI)*(ATTENUATION/(1.+1.4*ATTENUATION));
}
#endif
"""
		fill_programs[variant]=program
	fills=fill_programs[variant]
	if not edge_program:
		edge_program=Shader.new()
		edge_program.code="""
shader_type spatial;
render_mode unshaded,cull_disabled,depth_test_disabled,depth_draw_never;
global uniform vec2 rro_cel;
uniform sampler2D screen_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int choice;
uniform bool enabled;
uniform float ink_width = 1.0;
uniform vec3 ink_color : source_color = vec3(.096,.067,.107);
uniform float rim_gain = 1.0;
uniform int ray_steps = 0;
uniform float occlusion = 0.0;
uniform bool street_ink = false;

uniform vec3 key_direction = vec3(-.52,.8,.49);
uniform float key_energy = 1.;

// Convert a raw depth difference to metres before testing the silhouette
// or a contact. In an orthographic view curve.z is zero and pitch is fixed.
float depth_delta(float diff,vec3 curve){
	return diff*curve.y/max(.000001,1.+diff*curve.z);
}
vec3 sample_delta(sampler2D depths,vec2 uv,vec3 curve,vec2 pixels,vec2 pitch,vec2 cone){
	float dz=depth_delta(textureLod(depths,uv,0.).r-curve.x,curve);
	// Off centre, a shift in depth also moves the point along its view ray.
	return vec3(pixels*pitch-(uv-.5)*cone*dz,dz);
}
vec3 slope(vec3 left,vec3 right){
	// A central difference across the edge of a chair would tilt the floor.
	return abs(left.z)<abs(right.z)?-left:right;
}
// A plant, wire or bolt should not get the same stroke as the silhouette
// of a building. Check the size of the foreground surface in metres.
// Measure support behind the boundary. A single missing sample at a
// cuff or a turning silhouette must not punch a hole in the stroke.
float contour_support(sampler2D depths,vec2 uv,vec2 texel,vec2 axis,float z,float pitch,vec2 coeff,float value,float radius){
	float width=clamp(.064/max(.0001,pitch),1.5,7.);
	vec2 inset=uv+axis*texel*(radius+width*.65);
	vec2 span=vec2(-axis.y,axis.x)*texel*width*.65;
	float limit=.135+pitch*width;
	float support=0.;
	for(int i=-1;i<=1;i++){
		float d=textureLod(depths,inset+span*float(i),0.).r-value;
		float sample_z=abs((-z+d*coeff.x)/max(.000001,1.+d*coeff.y));
		support+=1.-smoothstep(limit*.66,limit*1.4,abs(sample_z-z));
	}
	return smoothstep(.42,2.1,support);
}
// Filter coverage, never depth. Sample two columns across the coverage
// boundary and three rows along it. Axis-aligned contours keep a solid
// core, while sloped edges can cover part of a pixel. No history buffer.
float ink_coverage(sampler2D depths,vec2 uv,vec2 texel,vec2 axis,float radius,float rear,float span,float center){
	bool horizontal=abs(axis.x)>=abs(axis.y);
	vec2 across=horizontal?vec2(texel.x,0.):vec2(0.,texel.y);
	vec2 along=horizontal?vec2(0.,texel.y):vec2(texel.x,0.);
	vec2 offset=(horizontal?axis:axis.yx)*radius;
	vec2 base=floor(offset+vec2(0.,.5));
	vec2 f=offset-base;
	vec2 p=uv+across*base.x+along*base.y;
	vec3 weights=vec3(.5*(.5-f.y)*(.5-f.y),.75-f.y*f.y,.5*(.5+f.y)*(.5+f.y));
	float coverage=0.;
	for(int i=0;i<3;i++){
		vec2 tap=p+along*float(i-1);
		float a=clamp((textureLod(depths,tap,0.).r-rear)/span,0.,1.);
		float b=clamp((textureLod(depths,tap+across,0.).r-rear)/span,0.,1.);
		coverage+=weights[i]*mix(a,b,f.x);
	}
	// An MSAA-resolved pixel can contain both surfaces. Ink covers only
	// the exposed portion of the expanded silhouette. Compensate for
	// linear blending on Forward+ so a half-covered mark stays legible.
	float alpha=clamp(coverage-center,0.,1.);
	return OUTPUT_IS_SRGB?alpha:alpha*(2.-alpha);
}
vec3 surface_normal(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone){
	vec2 x=vec2(1.,0.);
	vec2 y=vec2(0.,1.);
	vec3 dx=slope(sample_delta(depths,uv-texel*x,curve,-x,pitch,cone),sample_delta(depths,uv+texel*x,curve,x,pitch,cone));
	vec3 dy=slope(sample_delta(depths,uv-texel*y,curve,-y,pitch,cone),sample_delta(depths,uv+texel*y,curve,y,pitch,cone));
	return normalize(cross(dx,dy));
}
float trace_shadow(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone,vec3 normal,vec3 light){
	// A back-facing receiver is already in shade. The same plane must
	// never block its own ray, even at a shallow angle or reduced resolution.
	float facing=smoothstep(.04,.32,dot(normal,light));
	if(facing<=0.)return 0.;
	float shade=0.;
	vec2 step_xy=light.xy+(uv-.5)*cone*light.z;
	float bias=max(.003,pitch.y*.42);
	// Limit the screen-space stride at arm's length. Sparse rays otherwise
	// print a separate copy of a thin prop at every sample on the counter.
	float reach=min(.20,1.5*float(ray_steps)/max(1.,length(step_xy/pitch)));
	for(int i=1;i<=28;i++){
		if(i>ray_steps)break;
		float t=float(i)/float(ray_steps);
		float distance_m=reach*t;
		vec2 ray_pitch=pitch-texel*cone*light.z*distance_m;
		if(ray_pitch.x<=0.)break;
		vec2 offset=round(step_xy*distance_m/ray_pitch);
		vec2 probe=uv+texel*offset;
		if(any(lessThan(probe,vec2(0.)))||any(greaterThan(probe,vec2(1.))))break;
		vec3 delta=sample_delta(depths,probe,curve,offset,pitch,cone);
		float gap=delta.z-light.z*distance_m;
		float above=dot(normal,delta);
		float hit=smoothstep(bias,bias+.009,min(above,gap))*(1.-smoothstep(.04,.105,gap));
		shade=max(shade,hit*(1.-t*t));
	}
	return shade*facing;
}
float contact(sampler2D depths,vec2 uv,vec3 curve,vec2 texel,vec2 pitch,vec2 cone,vec3 normal){
	// Samples on or below the tangent plane contribute nothing. Distance
	// rejects detached silhouettes, the sky and objects on a different wall.
	float sum=0.;
	float radius=clamp(.115/pitch.y,2.,12.);
	for(int i=0;i<16;i++){
		float t=(float(i)+.5)/16.;
		float a=float(i)*2.399963;
		vec2 offset=round(vec2(cos(a),sin(a))*(1.+(radius-1.)*t));
		vec2 probe=uv+texel*offset;
		if(any(lessThan(probe,vec2(0.)))||any(greaterThan(probe,vec2(1.))))continue;
		vec3 delta=sample_delta(depths,probe,curve,offset,pitch,cone);
		float dist=length(delta);
		float cosine=(dot(delta,normal)-.0015)/max(.001,dist);
		sum+=smoothstep(.06,.60,cosine)*(1.-smoothstep(.035,.145,dist))*(1.-t*t);
	}
	return sum/16.;
}
void vertex(){
	POSITION=vec4(VERTEX.xy,1.0,1.0);
}
void fragment(){
	int look=choice<0 ? int(floor(3.0*SCREEN_UV.x)) : choice;
	// A 4K or supersampled viewport should not double the width of the ink.
	float density=1.+.25*smoothstep(900.,2160.,VIEWPORT_SIZE.y);
	// Keep the standard style's 1/2/3-pixel cores at reference resolution.
	// Only the higher-resolution and perspective adjustments are fractional.
	float weight=look==0?round(.8*ink_width):(look==1?1.58:1.1)*ink_width;
	float px=max(1.,weight*density);
	// Sample beyond a partially covered pixel to find both true depths.
	// The drawn width is independent of this detection radius.
	vec2 d=max(2.,ceil(px))/VIEWPORT_SIZE;
	float here=textureLod(screen_depth,SCREEN_UV,0.).r;
	// Inverse projection gives view z = h.x / h.y. Use its exact finite
	// difference, avoiding a subtraction of two almost equal distances.
	float range_z=OUTPUT_IS_SRGB?2.:1.;
	vec2 h=INV_PROJECTION_MATRIX[2].zw*((here-1.)*range_z+1.)+INV_PROJECTION_MATRIX[3].zw;
	vec2 coeff=INV_PROJECTION_MATRIX[2].zw*range_z/h.y;
	vec3 curve=vec3(here,abs(coeff.x-coeff.y*h.x/h.y),coeff.y);
	vec2 texel=1./VIEWPORT_SIZE;
	vec2 proj=vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y);
	bool perspective=abs(PROJECTION_MATRIX[3].w)<.5;
	vec2 cone=perspective?2./abs(proj):vec2(0.);
	vec2 pitch=2.*texel/abs(proj)/h.y;
	float shade=0.;
	if(here>0. && (ray_steps>0 || occlusion>0.)){
		vec3 n=surface_normal(screen_depth,SCREEN_UV,curve,texel,pitch,cone);
		vec3 light=normalize(key_direction)*vec3(sign(proj.x),-sign(proj.y),1.);
		if(ray_steps>0 && key_energy>.001)shade=.16*key_energy*trace_shadow(screen_depth,SCREEN_UV,curve,texel,pitch,cone,n,light);
		if(occlusion>0.)shade+=occlusion*contact(screen_depth,SCREEN_UV,curve,texel,pitch,cone,n);
	}
	float farther=0.;
	float nearest_step=0.;
	float back_step=0.;
	vec2 frontier=vec2(0.);
	vec2 gradient=vec2(0.);
	if(enabled && ink_width>0.){
		// Opposite raw depth changes cancel on a flat surface. In first
		// person this keeps distant floors clear even at grazing angles.
		for(int i=0;i<4;i++){
			vec2 v=i==0?vec2(0.,1.):normalize(vec2(1.,float(i-2)));
			float a=textureLod(screen_depth,SCREEN_UV+d*v,0.).r-here;
			float b=textureLod(screen_depth,SCREEN_UV-d*v,0.).r-here;
			float step_depth=max(a,b);
			// A half-covered street silhouette also has opposing depth
			// changes. Allow it through to the surface support test.
			float back=min(0.,min(a,b));
			if(perspective)step_depth+=back*(street_ink?.67:1.);
			gradient+=v*(max(a,0.)-max(b,0.));
			if(step_depth>farther){
				farther=step_depth;
				nearest_step=max(a,b);
				back_step=back;
				frontier=(a>b)?v:-v;
			}
		}
	}
	// Preserve solid ink on nearby silhouettes even as its width shrinks.
	float edge_z=abs((h.x/h.y+nearest_step*coeff.x)/(1.+nearest_step*coeff.y));
	float visibility=perspective?1.-smoothstep(18.,70.,edge_z):1.;
	float line=smoothstep(.026,.114,depth_delta(farther,curve));
	if(line>0.){
		float width=perspective?max(1.,px*8./max(8.,edge_z)):round(px);
		if(dot(gradient,frontier)>.15*nearest_step)frontier=normalize(gradient);
		if(street_ink && perspective){
			// A depth break in distant haze must not draw the square end
			// of the terrain. Convert optical depth to radial metres so
			// the edge softens equally at the corners of a wide view.
			vec2 sky_ray=(SCREEN_UV-.5)*cone;
			line*=1.-smoothstep(360.*360.,460.*460.,edge_z*edge_z*(1.+dot(sky_ray,sky_ray)));
			float pitch_m=edge_z*cone.y*texel.y;
			line*=smoothstep(.13,.24,depth_delta(farther,curve)-pitch_m*3.);
			vec2 near_coeff=coeff/(1.+nearest_step*coeff.y);
			if(line>0.)line*=contour_support(screen_depth,SCREEN_UV,texel,frontier,edge_z,pitch_m,near_coeff,here+nearest_step,width);
		}
		float span=max(.0000001,nearest_step-back_step);
		if(line>0.)line*=ink_coverage(screen_depth,SCREEN_UV,texel,frontier,width,here+back_step,span,-back_step/span);
	}
	// Hard-edged equipment rarely has grazing normals. Catch the lit
	// INSIDE edge of a depth break, leaving space for the outside ink.
	float glint=0.;
	if(here>0. && rro_cel.y>.5 && rim_gain>0.){
		vec2 ray=vec2(.82,-.70)*texel*max(1.,VIEWPORT_SIZE.y/630.);
		float first=textureLod(screen_depth,SCREEN_UV+ray,0.).r-here;
		float next=textureLod(screen_depth,SCREEN_UV+ray*2.,0.).r-here;
		if(perspective){
			first+=max(0.,textureLod(screen_depth,SCREEN_UV-ray,0.).r-here);
			next+=max(0.,textureLod(screen_depth,SCREEN_UV-ray*2.,0.).r-here);
		}
		float inner=smoothstep(.075,.28,-depth_delta(first,curve));
		float falloff=smoothstep(.12,.4,-depth_delta(next,curve));
		glint=rro_cel.y>1.5?.40*inner+.18*falloff:.22*inner+.06*falloff;
	}
	// Composite ink over rim over a neutral black contact shadow. A fixed
	// shadow pigment can brighten dark wood, especially in linear HDR.
	float stroke=line*(look==0?1.:look==1?.97:.87);
	float highlight=visibility*glint*rim_gain*(1.-stroke);
	float detail=stroke+highlight;
	ALPHA=detail+shade*(1.-detail);
	ALBEDO=(ink_color*stroke*mix(.15,1.,rim_gain)+vec3(1.,.89,.67)*highlight)/max(ALPHA,.0001);
}
"""
	strokes.shader=edge_program
	refresh_ink()
	var edge:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	quad.size=Vector2(2,2)
	edge.mesh=quad
	edge.material_override=strokes
	edge.extra_cull_margin=100
	edge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(edge)
