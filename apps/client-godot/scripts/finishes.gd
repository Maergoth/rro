extends "res://scripts/finish_catalog.gd"
## Additional finishes reuse existing tile and opening geometry. Each room
## owns a single mesh per combination of geometry/finish, including batches.
const OPENINGS:=["solid","door","service-door","window","arch"]
const PATTERNS:=["plaster","plank","chevron","parquet","checker","star","scallop","penny",
	"marble","chip","glaze","weave","brick","flutes","bead","stripe","trellis","soil","slab"]
# Presentation only. These finishes never enter the catalog, pricing or saves.
const SHELL:={
	"site-earth":["pattern-cement","soil","765038","b48b59","54392b"],
	"site-slab":["pattern-cement","slab","858583","aba99f","656364"],
	"site-plaster":["painted-plaster","plaster","aaa9a6","cecac4","777a7d"]
}
const MAPS:={"plank":"timber","chevron":"timber","parquet":"timber","flutes":"timber","bead":"timber",
	"weave":"woven","brick":"clay","glaze":"glazed","penny":"glazed","marble":"honed","chip":"honed",
	"checker":"glazed","star":"clay","stripe":"paper","trellis":"paper","scallop":"paper"}
const JOINTS:=["plank","chevron","parquet","checker","star","scallop","penny","marble",
	"glaze","weave","brick","flutes","bead","trellis","slab"]
const WALL_LABELS:={"plaster":"Painted plaster","glaze":"Glazed tile","brick":"Brick","flutes":"Fluted wood",
	"bead":"Beadboard","stripe":"Striped wallpaper","trellis":"Trellis wallpaper","scallop":"Fan wallpaper","marble":"Marble"}
var _aliases:={}
var _meshes:={}
var _paint:={}
# The program is identical in every venue. Uniforms, contact masks,
# transforms and texture references stay on each room's own material.
static var _shader:Shader
var _quality:=-1
static var _card:Shader

static func tint(id:String,fallback:Color) -> Color:
	if not STYLES.has(id):return fallback
	var info:Array=STYLES[id]
	return Color(info[2]).lerp(Color(info[3]),.35)

static func wall_label(id:String) -> String:
	if id not in STYLES:return ""
	return WALL_LABELS.get(STYLES[id][1],"")

static func _palette(material:ShaderMaterial,id:String) -> void:
	var info:Array=STYLES[id] if STYLES.has(id) else SHELL[id]
	material.set_shader_parameter("motif",PATTERNS.find(info[1]))
	material.set_shader_parameter("base_tint",Color(info[2]))
	material.set_shader_parameter("second_tint",Color(info[3]))
	material.set_shader_parameter("trim",Color(info[4]))

static func sample(id:String) -> ShaderMaterial:
	if not STYLES.has(id):return null
	if not _card:
		_card=Shader.new()
		_card.code="shader_type canvas_item;\n"+PATTERN+"""
void fragment(){
	vec2 uv=UV*1.0;
	COLOR=vec4(finish(uv),1.0);
}
"""
	var paint:=ShaderMaterial.new()
	paint.shader=_card
	_palette(paint,id)
	return paint

func register(ids:Dictionary,index:Dictionary) -> void:
	for id:String in STYLES:
		var base:String=STYLES[id][0]
		if WALLS.has(id):
			for opening:String in OPENINGS:
				_alias(ids,index,id,"wall-"+id+"-"+opening,"wall-"+base+"-"+opening)
		else:
			_alias(ids,index,id,id,base)

func register_shell(ids:Dictionary,index:Dictionary) -> void:
	for opening:String in ["solid","window","door"]:
		_alias(ids,index,"site-plaster","wall-site-plaster-"+opening,"wall-painted-plaster-"+opening)
	for id:String in ["site-earth","site-slab"]:_alias(ids,index,id,id,SHELL[id][0])

func _alias(ids:Dictionary,index:Dictionary,id:String,label:String,source:String) -> void:
	if not ids.has(source):return
	var key:="Finish-"+label
	var original:String=ids[source]
	ids[label]=key
	_aliases[key]=[original,id]
	index[key]=index[original].duplicate()
	index[key].id=label
	index[key].key=key

func instantiate(library,key:String) -> Node3D:
	if not _aliases.has(key):return library.instantiate(key)
	var alias:Array=_aliases[key]
	var model:Node3D=library.instantiate(alias[0])
	model.name=key
	var parts:=model.find_children("*","MeshInstance3D",true,false)
	if not _meshes.has(key):
		var paint:=_material(library,alias[1])
		var copies:Array[Mesh]=[]
		for part:MeshInstance3D in parts:
			# Do not repaint the donor mesh. Other rooms and base finishes
			# may be sharing the original resource and its surface bindings.
			var mesh:Mesh=part.mesh.duplicate()
			for i in mesh.get_surface_count():
				var original:=mesh.surface_get_material(i)
				if original and (original.resource_name=="Paint" or original.resource_name.begins_with("Tile_")):
					mesh.surface_set_material(i,paint)
			copies.append(mesh)
		_meshes[key]=copies
	for i in parts.size():parts[i].mesh=_meshes[key][i]
	return model

func _material(library,id:String) -> ShaderMaterial:
	if _paint.has(id):return _paint[id]
	if not _shader:
		_shader=Shader.new()
		_shader.code="shader_type spatial;\nrender_mode cull_disabled;\n"+library.relief.ROOM+PATTERN+SPATIAL
	var paint:=ShaderMaterial.new()
	paint.resource_name="Finish-"+id
	paint.shader=_shader
	library.relief.bind_room(paint)
	_palette(paint,id)
	paint.set_shader_parameter("wall",WALLS.has(id) or id=="site-plaster")
	var detail:=_detail(id)
	var finish:float={"glazed":.37,"honed":.49,"timber":.61,"woven":.92,"paper":.87,"clay":.81}.get(detail,.74)
	paint.set_shader_parameter("polish",.96 if SHELL.has(id) else finish)
	_bind(paint,detail,library.relief)
	_paint[id]=paint
	return paint

func _detail(id:String) -> String:
	if SHELL.has(id):return "sand" if id=="site-earth" else "rock" if id=="site-slab" else "plaster"
	return MAPS.get(STYLES[id][1],"plaster")

func refresh(library) -> void:
	if _quality==library.relief.level:return
	_quality=library.relief.level
	for id in _paint:_bind(_paint[id],_detail(id),library.relief)

func _bind(paint:ShaderMaterial,detail:String,relief) -> void:
	var motif:String=PATTERNS[paint.get_shader_parameter("motif")]
	var contour:Texture2D=relief.load_map("joint-"+motif) if relief.level>=2 and motif in JOINTS else null
	paint.set_shader_parameter("joint_map",contour)
	paint.set_shader_parameter("has_joint",contour!=null)
	paint.set_shader_parameter("quality",relief.level)
	paint.set_shader_parameter("detail_map",relief.load_map(detail) if relief.level>0 else null)

# Room-space patterns align across half-metre patches and across cutaways.
# Distances are in metres. Filter mortar lines over a pixel to avoid sparkle.
const PATTERN:="""
uniform int motif;
uniform vec4 base_tint : source_color;
uniform vec4 second_tint : source_color;
uniform vec4 trim : source_color;

float dice(vec2 seed){
	vec3 q=fract(seed.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float mottling(vec2 p){
	vec2 q=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(dice(q),dice(q+vec2(1.,0.)),f.x),
		mix(dice(q+vec2(0.,1.)),dice(q+vec2(1.)),f.x),f.y);
}
float joint(float d,float radius,float pixel){
	return 1.-smoothstep(radius-pixel,radius+pixel,d);
}
float grid_seam(vec2 p,vec2 tile_size){
	vec2 d=abs(fract(p/tile_size+.5)-.5)*tile_size;
	return min(d.x,d.y);
}
vec3 finish(vec2 p){
	vec3 a=base_tint.rgb;
	vec3 b=second_tint.rgb;
	vec3 c=trim.rgb;
	vec2 dx=fwidth(p);
	float aa=max(.0002,max(dx.x,dx.y)*.65);
	vec3 color=mix(a,b,.25);
	if(motif==1 || motif==2 || motif==3){
		vec2 size=vec2(1.,.125);
		if(motif==2){
			p.y+=abs(mod(p.x,.75)-.375);
			size.x=.375;
		}else if(motif==3){
			size.x=.5;
			if(mod(dot(floor(p*2.),vec2(1.)),2.)>.5)p=p.yx;
		}else{
			p.x+=floor(p.y/size.y)*.38196;
		}
		float n=dice(floor(p/size));
		float grain=p.y*140.+sin(p.x*9.+n*15.)*.8;
		float flow=sin(grain+sin(2.*grain)*.3)*.06;
		color=mix(a,b,.1+.8*n+flow*(1.-smoothstep(.005,.03,aa)));
		color=mix(color,c,joint(grid_seam(p,size),.002,aa));
	}else if(motif==4){
		p=vec2(p.x+p.y,p.y-p.x)*.707107;
		color=mix(a,b,mod(dot(floor(p*3.),vec2(1.)),2.));
		color=mix(color,c,joint(grid_seam(p,vec2(1./3.)),.0028,aa));
	}else if(motif==5){
		vec2 d=abs(fract(p*2.)-.5);
		float point=max(d.x,d.y);
		float corner=(d.x+d.y)*.707107;
		float star=min(point,corner);
		float t=aa*2.;
		color=mix(a,b,joint(star,.268,t));
		color=mix(color,c,joint(star,.184,t));
		color=mix(color,a,joint(star,.135,t));
		color=mix(color,c,joint(length(d),.061,t));
		color=mix(color,b,joint(length(.5-d),.16,t));
		color=mix(color,c,joint(grid_seam(p,vec2(.5)),.002,aa));
	}else if(motif==6){
		vec2 uv=p*vec2(3.,6.);
		vec2 d=vec2(fract(uv.x+floor(uv.y)*.5)-.5,fract(uv.y)*.5);
		if(length(d)>.5)d=vec2(.5-abs(d.x),d.y-.5);
		float r=length(d);
		color=mix(a,b,smoothstep(.2,.5,r));
		color=mix(color,c,joint(abs(r-.472),.02,3.*aa));
		color=mix(color,c,.53*joint(abs(r-.386),.012,3.*aa));
	}else if(motif==7){
		p.x+=floor(p.y/.08)*.045;
		vec2 tile=p/vec2(.09,.08);
		float d=length((fract(tile)-.5)*vec2(.09,.08));
		color=mix(c,mix(a,b,dice(floor(tile))),joint(d,.041,aa));
	}else if(motif==8){
		float vein=p.y*7.+p.x*4.+sin(p.x*9.+p.y*2.)*.8+sin(p.y*31.+p.x*24.)*.09;
		color=mix(a,b,.5+.48*sin(vein*.91));
		color=mix(color,c,.52*joint(abs(sin(vein)),.055,aa*11.));
		float fine=abs(sin(vein*1.94+.35*sin(vein+p.x*16.)));
		color=mix(color,c,.18*joint(fine,.03,aa*20.));
		color=mix(color,c,.67*joint(grid_seam(p,vec2(1.)),.002,aa));
	}else if(motif==9){
		vec2 q=p*16.;
		float n=dice(floor(q));
		vec2 d=fract(q)-.5;
		d+=.36*(vec2(n,fract(n*7.))-.5);
		float chip=max(abs(d.x),max(abs(d.y+n*d.x),abs(d.y-.5*d.x)));
		color=mix(a,n>.5?b:c,joint(chip,.06+.18*fract(n*14.),aa*16.));
	}else if(motif==10 || motif==12){
		vec2 tile=vec2(.166667);
		if(motif==12){
			tile=vec2(.25,.1);
			p.x+=floor(p.y/tile.y)*.125;
		}
		float n=dice(floor(p/tile));
		float dist=grid_seam(p,tile);
		color=mix(a,b,n);
		color*=1.-.18*joint(dist,.009,aa);
		color=mix(color,c,joint(dist,motif==12?.004:.002,aa));
	}else if(motif==11){
		vec2 grid=p*vec2(32.,8.);
		float n=dice(floor(grid));
		color=mix(a,b,n);
		float stitch=joint(grid_seam(p,vec2(.03125,.125)),.002,aa);
		color=mix(color,c,.43*stitch);
	}else if(motif==13 || motif==14){
		float pitch=motif==13?.0625:.125;
		float d=abs(fract(p.x/pitch+.5)-.5);
		color=mix(a,b,motif==13?sin(d*3.14):.3+.5*d);
		color=mix(color,c,joint(d*pitch,motif==13?.005:.002,aa));
	}else if(motif==15){
		float d=abs(fract(p.x*4.)-.5);
		color=mix(a,b,joint(d,.257,4.*aa));
		color=mix(color,c,joint(abs(d-.32),.018,4.*aa));
	}else if(motif==16){
		vec2 uv=vec2(p.x*2.+p.y*1.6,p.x*2.-p.y*1.6);
		vec2 d=abs(fract(uv+.5)-.5);
		float radius=length(d);
		color=mix(a,b,joint(min(d.x,d.y),.049,aa*3.));
		color=mix(color,c,joint(min(d.x,d.y),.012,aa*3.));
		color=mix(color,a,joint(radius,.087,aa*3.));
		color=mix(color,c,joint(abs(radius-.087),.013,aa*3.));
		color=mix(color,c,joint(radius,.03,aa*3.));
	}else if(motif==17 || motif==18){
		// World-space soil patches, fine aggregate and occasional pebbles.
		float shade=.62*mottling(p*1.8)+.26*mottling(p*8.)+.12*mottling(p*36.);
		color=mix(a,b,smoothstep(.15,.86,shade));
		vec2 gravel=p*21.;
		float n=dice(floor(gravel));
		float size=.018+.19*n*n;
		float stone=joint(length((fract(gravel)-.5)*vec2(.94,1.33)),size,aa*21.);
		color=mix(color,n>.7?b:c,stone*(motif==17?.76:.24)*(1.-smoothstep(.004,.022,aa)));
		if(motif==18)color=mix(color,c,.38*joint(grid_seam(p,vec2(1.5)),.003,aa));
	}
	return mix(color,mix(a,b,.43),smoothstep(.03,.1,aa));
}
"""
const SPATIAL:="""
uniform bool wall;
uniform int quality;
uniform float polish;
uniform bool has_joint=false;
uniform sampler2D joint_map : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic,repeat_enable;
varying vec2 point;
varying vec3 across;
varying vec3 down;

// Match the pattern's physical pitch. Parquet rotates by quarter-turns,
// chevrons bend at their apex and staggered boards shift by row.
vec2 bevel(vec2 p,vec2 dx,vec2 dy){
	vec2 scale=vec2(1.);
	if(motif==1)p.x+=floor(p.y*8.)*.38196;
	if(motif==2)scale.x=1./.75;
	bool turn=motif==3 && mod(dot(floor(p*2.),vec2(1.)),2.)>.5;
	mat2 frame=mat2(1.);
	if(turn)frame=mat2(vec2(0.,1.),vec2(1.,0.));
	if(motif==4)frame=mat2(vec2(.707107,-.707107),vec2(.707107,.707107));
	if(motif==7)scale=1./vec2(.72,.64);
	if(motif==16)scale=vec2(2.,1.6);
	if(motif==18)scale=vec2(1./1.5);
	vec2 rg=textureGrad(joint_map,(frame*p)*scale,(frame*dx)*scale,(frame*dy)*scale).rg;
	return transpose(frame)*((rg*255.-128.)/127.);
}

void vertex(){
	mat4 local_model=room_from_world*MODEL_MATRIX;
	vec3 pos=(local_model*vec4(VERTEX,1.)).xyz;
	vec3 u=wall?abs(normalize(local_model[0].xyz)):vec3(1.,0.,0.);
	room_point=vec4(pos,u.x);
	vec3 v=wall?vec3(0.,-1.,0.):vec3(0.,0.,1.);
	point=vec2(dot(pos,u),dot(pos,v));
	mat3 basis=mat3(VIEW_MATRIX)*transpose(mat3(room_from_world));
	across=normalize(basis*u);
	down=normalize(basis*v);
}
void fragment(){
	vec3 color=finish(point);
	vec3 plane=cross(across,down);
	float face_weight=1.;
	float grain_height=0.;
	if(wall){
		// Keep frame details on painted-plaster openings. The green lower
		// panel uses the new trim pigment, preserving its moulding contrast.
		vec3 original=COLOR.rgb;
		if(OUTPUT_IS_SRGB){
			original=mix(original*12.92,1.055*pow(original,vec3(1./2.4))-.055,step(vec3(.0031308),original));
		}
		if(COLOR.g>COLOR.r && COLOR.g>COLOR.b){
			color=mix(base_tint.rgb,trim.rgb,.54)*(.51+COLOR.g*1.74);
		}else if(COLOR.r<.65 || COLOR.r>.85 || COLOR.g<.54){
			color=original;
			face_weight=0.;
		}
		vec3 face=cross(dFdx(VERTEX),dFdy(VERTEX));
		if(abs(dot(face,plane))>.9999*length(face))NORMAL=plane*sign(dot(plane,VIEW));
	}
	if(quality>0){
		vec2 dx=dFdx(point),dy=dFdy(point);
		mat2 grain_dir=mat2(1.);
		if(motif==3 && mod(dot(floor(point*2.),vec2(1.)),2.)>.5 || motif==13 || motif==14){
			grain_dir=mat2(vec2(0.,1.),vec2(1.,0.));
		}else if(motif==2){
			float side=mod(point.x,.75)<.375?-1.:1.;
			grain_dir=mat2(vec2(.707107,side*.707107),vec2(-side*.707107,.707107));
		}
		vec3 grain=textureGrad(detail_map,grain_dir*point*1.6,grain_dir*dx*1.6,grain_dir*dy*1.6).rgb;
		grain_height=grain.b-.5;
		color*=1.+.22*grain_height;
		if(quality>1){
			vec2 bump=transpose(grain_dir)*(grain.rg-vec2(128./255.))*(quality>2?.75:.45);
			float strength=smoothstep(.7,.97,abs(dot(NORMAL,plane)));
			float fade=1.-smoothstep(.008,.04,max(length(dx),length(dy)));
			if(has_joint && fade>0.)bump+=bevel(point,dx,dy)*face_weight*(quality>2?.9:.68);
			vec3 slope=across*bump.x+down*bump.y;
			NORMAL=normalize(NORMAL+strength*fade*(slope-NORMAL*dot(slope,NORMAL)));
		}
	}
	ALBEDO=color;
	AO=1.-contact_shade(wall);
	AO_LIGHT_AFFECT=.32;
	ROUGHNESS=clamp(polish-.17*grain_height,.28,1.);
	SPECULAR=polish<.5?.46:.17;
}
"""
