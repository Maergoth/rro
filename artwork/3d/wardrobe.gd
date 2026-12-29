extends Node3D
## One live skeleton. Retain the parts that are still equipped during a swap.
## The loader may supply a custom material pass, but must preserve the skin.
const TOPS := ["oxford","chef","denim"]
const CASUAL_TOPS := ["tee","cut_flannel","cut_indigo","cut_henley","cut_regatta","cut_bowling","cut_breton","cut_utility","cut_oxblood","cut_pit","cut_gingham","cut_varsity","cut_diner","cut_ranch","cut_pinstripe","cut_rugby","cut_silk"]
const SHIRT_SOURCES := {"tee":"chef","tee_front":"chef_front"}
const APRONS := ["bib","waist","none"]
const BOTTOMS := ["slacks","cut_sand","cut_fatigue","cut_jeans","cut_herringbone","cut_track","cut_check","cut_gala","cut_painter"]
const SHOES := ["derby","cut_court","cut_runner","cut_loafer","cut_boots","cut_saddle","cut_high"]
const HEADS := ["ines","mara","cleo","lin","nora","zoya","eva","sade","pia","hana","luca","dev","raf","ken","emil","malik","hugo","joel","noel","ash"]
const HAIR := ["hair","taper","quiff","coils","bob","pixie","puff","part","waves","twists",
	"buzz","crew","caesar","curlytop","slick","undercut","flow","locs","hightop","topknot"]
const Appearance=preload("res://appearance.gd")
const Finery=preload("res://finery.gd")
const PATH := "res://wardrobe/%s.glb"
var rig: Skeleton3D
var active := {}
var load_part: Callable
var loaded := {}
var carrying := false
var bind := {}
const STRIDE:=1.08 # metres per full right-to-right cycle
const CADENCE:=110. # steps per minute
const STANCE:=.61
const HEAD_SCALE:=Appearance.HEAD_SIZE/1.16
var rests:={}
var surfaces:={}
var ink_palette: ImageTexture
var grips: Array=[]
var accessory_meshes: Dictionary={}
var garment_trim: Dictionary={}
var jewelry: Dictionary={}
# Keep the four hair paints and the hoop paint alive until the child meshes
# are freed, even when a preview closes before its first OpenGL draw.
var detail_materials: Array[Material]=[]
var hair_piece: MeshInstance3D
var septum: MeshInstance3D
var head_mount: BoneAttachment3D
const SALON_CAPS := ["buzz","taper","pixie"]

static func resolve(top: int, apron: int, legs: int, shoes: int, hair: bool, earrings: bool, towel: bool, tray: bool, head:=0, cut:=0, casual:=false) -> PackedStringArray:
	var shirt: String=CASUAL_TOPS[top] if casual or top>=TOPS.size() else TOPS[top]
	var trouser: String=BOTTOMS[legs]
	var list:=PackedStringArray(["person",HEADS[head],shirt,trouser,SHOES[shoes]])
	if apron==0:list.append_array(["bib","wrap"])
	else:
		list.append(shirt+"_front")
		if apron==1:list.append("waist")
		else:list.append_array([trouser+"_upper",trouser+"_belt"])
	if hair:list.append(HAIR[cut])
	if earrings:list.append("earrings")
	if towel and apron!=2:list.append("towel")
	if tray:list.append("tray")
	return list

static func outfit(data: Dictionary) -> PackedStringArray:
	var cut:=int(data.hair)-int(data.hair>10)
	if data.hair>=Appearance.LIMITS.hair:
		cut=HAIR.find(SALON_CAPS[int(data.hair)-Appearance.LIMITS.hair])
	var ids:=resolve(data.top,data.apron,data.legs,data.shoes,data.hair!=10,data.earrings,data.towel,data.tray,data.head,cut,data.get("casual",false))
	if data.earrings and data.get("single_earring",false):ids.remove_at(ids.find("earrings"))
	if data.get("work_shirt","")!="":
		# Epic uniforms supply the entire torso. Keep leg and waist coverings.
		ids.remove_at(5) # bib or original shirt front
		ids[2]=data.work_shirt
	if data.get("work_shoes","")!="":ids[4]=data.work_shoes
	for piece in data.get("wearables",[]):ids.append(piece)
	if data.towel and data.apron==2 and data.get("belt_towel",false):ids.append("towel")
	return ids

func style(data: Dictionary) -> void:
	var dyes:=Appearance.palette(data)
	var belt: String=data.get("belt","")
	var palette:=Appearance.portrait_colors(dyes,data.get("beard",0))
	if ink_palette:ink_palette.update(palette)
	else:ink_palette=ImageTexture.create_from_image(palette)
	for id in active:
		if not surfaces.has(id):
			var list: Array=active[id].find_children("*","MeshInstance3D",true,false) if id=="person" else active[id]
			var entries: Array=[]
			for m in list:
				for i in m.mesh.get_surface_count():
					var mat: StandardMaterial3D=m.mesh.surface_get_material(i)
					var paint: Material=m.get_surface_override_material(i)
					if paint==null:
						paint=mat.duplicate()
						m.set_surface_override_material(i,paint)
					entries.append([paint,mat.resource_name,mat.albedo_color])
			surfaces[id]=[list,entries]
		for m in surfaces[id][0]:
			var idx: int=m.find_blend_shape_by_name("Broad")
			if idx>=0:m.set_blend_shape_value(idx,1. if data.broad else 0.)
		for entry in surfaces[id][1]:
			if entry[1].begins_with("portrait_") and entry[0] is ShaderMaterial:
				entry[0].set_shader_parameter("ink_palette",ink_palette)
				continue
			var c:=Appearance.garment_color(id,entry[1],entry[2],dyes,belt)
			if entry[0] is ShaderMaterial:entry[0].set_shader_parameter("pigment",c)
			else:entry[0].albedo_color=c
	rig.set_bone_pose_scale(bind["Head"][0],Vector3.ONE*HEAD_SCALE)
	if active.has("towel"):_variant("towel",data.apron==2)
	if active.has("memo"):_variant("memo",true)
	if active.has("crosswords"):_variant("crosswords",true)
	_style_trim(belt if data.apron==2 else "")
	_style_jewelry(data)
	_style_details(data,dyes)

# Each detail follows the same joint as the trouser panel beneath it, including
# when the character sits. Only build a style the first time it is worn.
func _joint_anchor(key: String,bone: String) -> Node3D:
	var holder:=BoneAttachment3D.new()
	holder.name=key
	rig.add_child(holder)
	holder.bone_name=bone
	holder.transform=rig.get_bone_global_pose(rig.find_bone(bone))
	var part:=Node3D.new()
	holder.add_child(part)
	part.transform=rests[bone].affine_inverse()
	return part

func _style_jewelry(data: Dictionary) -> void:
	var single: bool=data.get("single_earring",false)
	var worn_items:={"opal_cuff":data.get("opal_cuff",false),"pocket_watch":data.get("pocket_watch",false),
		"hoop":data.earrings and single,"garnets":data.earrings and not single}
	for key in worn_items:
		var worn: bool=worn_items[key]
		if jewelry.has(key):
			jewelry[key].visible=worn
			continue
		if not worn:continue
		var joint: String={"opal_cuff":"Forearm_L","pocket_watch":"Pelvis"}.get(key,"Head")
		var mount:=_joint_anchor(key,joint)
		var jewel:=MeshInstance3D.new()
		mount.add_child(jewel)
		jewelry[key]=jewel
		jewel.mesh=Finery.piece(key)
		match key:
			"opal_cuff":
				var wrist: Vector3=rests.Hand_L.origin
				var arm: Vector3=rests.Forearm_L.origin-wrist
				jewel.position=wrist+arm*.105
				jewel.basis=Basis(Quaternion(Vector3.UP,arm.normalized()))*Basis(Vector3.UP,.78)
			"pocket_watch":
				jewel.position=Vector3(-.051,.98,.119)
				jewel.rotation.y=-.34
			"hoop":jewel.position=Vector3(-.08352,1.576,.017)
			"garnets":jewel.position=Vector3(0,1.565,.017)
		jewel.scale=Vector3.ONE*(.00082 if key=="opal_cuff" else .001)
		for i in jewel.mesh.get_surface_count():
			_tint_detail(jewel,i,jewel.mesh.surface_get_material(i).albedo_color,false)

func _trim_block(parent: Node3D,position_: Vector3,size_: Vector3,tint: Color) -> MeshInstance3D:
	var piece:=MeshInstance3D.new()
	var block:=BoxMesh.new()
	block.size=size_
	piece.mesh=block
	parent.add_child(piece)
	piece.position=position_
	_tint_detail(piece,0,tint,false)
	return piece

func _star_medallion(part: Node3D) -> void:
	var medallion:=_trim_block(part,Vector3(0,1.042,.115),Vector3(.08,.046,.012),Color("dab267"))
	var disc:=CylinderMesh.new()
	disc.top_radius=.031
	disc.bottom_radius=.034
	disc.height=.011
	disc.radial_segments=16
	medallion.mesh=disc
	medallion.rotation.x=PI/2
	_tint_detail(medallion,0,Color("eac47d"),false)
	var fan:=SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		fan.add_vertex(Vector3(0,1.042,.124))
		for j in [i,i+1]:
			var angle: float=j*TAU/10.
			var r:=.027 if j%2==0 else .012
			fan.add_vertex(Vector3(sin(angle)*r,1.042+cos(angle)*r,.121))
	fan.generate_normals()
	var star:=MeshInstance3D.new()
	star.mesh=fan.commit()
	part.add_child(star)
	_tint_detail(star,0,Color("70412c"),true)

func _style_trim(belt: String) -> void:
	for key in garment_trim:
		garment_trim[key].visible=key==belt
	if belt.is_empty() or garment_trim.has(belt):return
	var part:=_joint_anchor(belt,"Pelvis")
	garment_trim[belt]=part
	var alloy:=Color("c6d9e2") if belt=="canvas-belt" else Color("e5b665")
	if belt=="star-belt":
		_star_medallion(part)
		for i in [-2,-1,1,2]:
			_trim_block(part,Vector3(signi(i)*(.032+absi(i)*.016),1.042,.113-.008*absi(i)),Vector3(.009,.01,.006),alloy)
	elif belt=="canvas-belt":
		_trim_block(part,Vector3(0,1.042,.114),Vector3(.066,.036,.014),alloy)
		_trim_block(part,Vector3(0,1.042,.122),Vector3(.044,.014,.005),Color("223745"))
		for i in [-1,1]:
			_trim_block(part,Vector3(i*.046,1.042,.104),Vector3(.011,.043,.014),Color("27414c"))
	else:
		_trim_block(part,Vector3(0,1.042,.114),Vector3(.076,.039,.014),alloy)
		_trim_block(part,Vector3(0,1.042,.121),Vector3(.06,.025,.008),Color("573025"))
		_trim_block(part,Vector3(.017,1.042,.127),Vector3(.037,.006,.005),alloy)

# Variants keep the authored skin, UVs and material overrides. The top of a
# belt towel tucks inside the belt while the end keeps its thigh weights.
func _variant(id: String, use_variant: bool) -> void:
	var part: MeshInstance3D=active[id][0]
	if not accessory_meshes.has(id):
		if not use_variant:return
		var source:=part.mesh
		var copy:=ArrayMesh.new()
		for i in source.get_surface_count():
			var arrays:=source.surface_get_arrays(i)
			var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			if id in ["memo","crosswords"]:
				# Follow the curve of the hip, leaving room for the buckle
				# above the books and a watch between them.
				var memo:=id=="memo"
				var pivot:=Vector3(-.114,.983,.096) if memo else Vector3(.013,.983,.123)
				var center:=Vector3(-.115,.973,.094) if memo else Vector3(.018,.973,.124)
				var turn:=Basis(Vector3.UP,-.62 if memo else .08)
				var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
				for n in points.size():
					points[n]=center+turn*(points[n]-pivot)*.76
					normals[n]=turn*normals[n]
				arrays[Mesh.ARRAY_VERTEX]=points
				arrays[Mesh.ARRAY_NORMAL]=normals
			else:
				for n in points.size():
					var v:=points[n]
					var tuck:=1.0-.145*smoothstep(1.02,1.057,v.y)
					points[n]=Vector3(v.x*tuck,v.y,v.z*tuck)
				arrays[Mesh.ARRAY_VERTEX]=points
			copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			copy.surface_set_material(i,source.surface_get_material(i))
		accessory_meshes[id]=[source,copy]
	var selected: Mesh=accessory_meshes[id][int(use_variant)]
	if part.mesh==selected:return
	part.mesh=selected
	for i in selected.get_surface_count():
		part.set_surface_override_material(i,surfaces[id][1][i][0])

# Blender's shared face coordinates in portrait millimetres, converted into
# rest space. A single Head attachment carries both the hoop and salon mesh.
const PORTRAIT_ORIGIN:=Vector3(0,1.618,.009)
const PORTRAIT_MM:=.00116
func _head_detail(id: String) -> MeshInstance3D:
	if not head_mount:
		head_mount=BoneAttachment3D.new()
		head_mount.name="StyleHead"
		rig.add_child(head_mount)
		head_mount.bone_name="Head"
	var node:=MeshInstance3D.new()
	node.name=id
	head_mount.add_child(node)
	node.transform=rests.Head.affine_inverse()*Transform3D(Basis.IDENTITY,PORTRAIT_ORIGIN)
	return node

func _tint_detail(node: MeshInstance3D, slot: int, shade: Color, flat: bool) -> void:
	var mat:=node.get_surface_override_material(slot)
	if not mat:
		var template: Material=surfaces.person[1][0][0]
		mat=template.duplicate()
		if mat is ShaderMaterial:
			mat.set_shader_parameter("flat_pigment",flat)
			mat.set_shader_parameter("portrait",false)
			mat.set_shader_parameter("use_vertex",false)
			mat.set_shader_parameter("finish",-3. if node==hair_piece else 0.)
			if node==hair_piece:
				const Normals=preload("normal_pages.gd")
				Normals.bind(mat,Normals.ACTOR)
			else:
				mat.set_shader_parameter("normal_pages",null)
				mat.set_shader_parameter("has_normals",false)
		else:
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		detail_materials.append(mat)
		node.set_surface_override_material(slot,mat)
	if mat is ShaderMaterial:mat.set_shader_parameter("pigment",shade)
	else:mat.albedo_color=shade

func _style_details(data: Dictionary,dyes: Dictionary) -> void:
	var ring: bool=data.get("nose_ring",false)
	if ring and not septum:
		septum=_head_detail("Septum")
		var hoop:=TorusMesh.new()
		hoop.inner_radius=4.9*PORTRAIT_MM
		hoop.outer_radius=7.7*PORTRAIT_MM
		hoop.rings=32
		hoop.ring_segments=8
		septum.mesh=hoop
		septum.transform*=Transform3D(Basis(Vector3.RIGHT,PI*.5-.22),Vector3(0,-32.5,92)*PORTRAIT_MM)
		_tint_detail(septum,0,Color("d2d7e8"),false)
	if septum:septum.visible=ring
	var style_id:=int(data.hair)-int(Appearance.LIMITS.hair)
	if hair_piece:hair_piece.visible=style_id>=0
	if style_id<0:return
	if not hair_piece:hair_piece=_head_detail("Salon")
	var shape:=Salon.shape(style_id)
	if hair_piece.mesh!=shape:hair_piece.mesh=shape
	var tints: Array=[dyes.hair,dyes.curl,dyes.lock,dyes.shine]
	for i in tints.size():_tint_detail(hair_piece,i,tints[i],i==3)

# Fitted buzz, taper and pixie caps define the actual hairline. Salon styles
# add swept, tapered locks over those caps. Geometry is shared, dyes are local.
class Salon:
	const SIDES:=9
	const RINGS:=10
	static var shapes: Dictionary={}
	var bands: Array=[]

	static func shape(index: int) -> ArrayMesh:
		if not shapes.has(index):
			var sculpt:=Salon.new()
			shapes[index]=sculpt.build(index)
		return shapes[index]

	func build(index: int) -> ArrayMesh:
		for k in 4:
			bands.append({"points":PackedVector3Array(),"normals":PackedVector3Array(),"uv":PackedVector2Array(),"indices":PackedInt32Array()})
		match index:
			0:crest()
			1:peaks()
			2:burst()
		var result:=ArrayMesh.new()
		for band in bands:
			var arrays: Array=[]
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=band.points
			arrays[Mesh.ARRAY_NORMAL]=band.normals
			arrays[Mesh.ARRAY_TEX_UV]=band.uv
			arrays[Mesh.ARRAY_INDEX]=band.indices
			result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return result

	func blade(start: Vector3,mid: Vector3,end: Vector3,width: float,depth: float,shade: int) -> void:
		var band: Dictionary=bands[shade]
		var offset: int=band.points.size()
		var axis:=Vector3.RIGHT if absf(start.direction_to(end).x)<.84 else Vector3.BACK
		for j in RINGS+1:
			var t: float=float(j)/RINGS
			var point:=start.lerp(mid,t).lerp(mid.lerp(end,t),t)
			var tangent: Vector3=(mid-start).lerp(end-mid,t).normalized()
			var normal:=tangent.cross(axis).normalized()
			axis=normal.cross(tangent).normalized()
			var s:=maxf(.014,(.72+.48*sin(t*PI))*pow(1.-t,.62))
			for k in SIDES:
				var a: float=TAU*k/SIDES
				var u:=axis*cos(a)
				var v:=normal*sin(a)
				band.points.append((point+(width*u+depth*v)*s)*PORTRAIT_MM)
				# The fibre pattern follows the sweep of this lock.
				band.uv.append(Vector2(width*cos(a)*s,t*120.)*PORTRAIT_MM)
				band.normals.append((u*depth+v*width).normalized())
				if j==RINGS:continue
				var first: int=offset+j*SIDES+k
				var next: int=offset+j*SIDES+(k+1)%SIDES
				band.indices.append_array(PackedInt32Array([first,first+SIDES,next,next,first+SIDES,next+SIDES]))

	func crest() -> void:
		# From forehead to nape, turn the ridge backward with the skull.
		for j in 11:
			var a: float=-.88+j*.239
			var dir:=Vector3(0,cos(a),-sin(a))
			var sweep:=Vector3(0,-sin(a),-cos(a))
			var lift: float=174.-absf(j-3.0)*4.5
			var base:=Vector3(0,0,-10)+dir*97.
			var middle:=Vector3(0,0,-10)+dir*(lift-24.)+sweep*6.
			var peak:=Vector3(0,0,-10)+dir*lift+sweep*40.+Vector3.RIGHT*(5.*sin(2.*j))
			blade(base,middle,peak,28.,26.,j%2)
			for side in [-1.,1.]:
				var edge: Vector3=Vector3.RIGHT*side
				blade(base+edge*18.,middle+edge*27.,peak+edge*4.,7.,11.,2 if j%3 else 1)
				if j%2==0:blade(base+edge*24.,middle+edge*37.,peak+edge*4.,1.8,2.3,3)

	func peaks() -> void:
		# Coiled crest on each temple with a narrow contrasting ribbon.
		for side in [-1.,1.]:
			var root:=Vector3(48.*side,78.,-18.)
			var tip:=Vector3(113.*side,174.,-54.)
			blade(root,Vector3(95.*side,144.,-16.),tip,43.,55.,0)
			for j in 10:
				var a:=TAU*j/10.
				var offset:=Vector3(cos(a)*side,0,sin(a))
				var twist:=Vector3(cos(a+.89)*side,0,sin(a+.89))
				var knot:=Vector3(86.*side,124.,-16.)
				blade(root+offset*15.,knot+twist*56.,tip+offset*7.,17.,18.,j%3)
				if j%3==0:blade(root+offset*24.,knot+twist*74.,tip+offset*4.,2.2,2.8,3)
			blade(Vector3(32.*side,103.,43.),Vector3(99.*side,76.,72.),Vector3(79.*side,8.,27.),11.,12.,2)

	func burst() -> void:
		# Separate forward and rear fans break the silhouette in profile.
		for layer in 2:
			for j in 13:
				var a: float=(j-6.)*.242+layer*.1
				var ray:=Vector3(sin(a),cos(a),0)
				var start:=Vector3(60.*ray.x,44.+48.*ray.y,18.-layer*68.)
				var end:=Vector3(ray.x*(128.+11.*sin(j*4.)),45.+ray.y*(121.+16.*cos(j*3.+layer)),-44.-layer*81.)
				var middle:=start+ray*61.+Vector3(-12.,10.,9.-layer*19.)
				blade(start,middle,end,24.,36.,(j+layer)%2)
				if j%3!=1:
					blade(start,middle+Vector3(0,12,21),end+Vector3(0,0,8),9.,23.,2)
					blade(start,middle+Vector3(0,16,38),end+Vector3(0,0,8),2.,4.,3)
		for j in 5:
			var x: float=-36.+j*18.
			blade(Vector3(x,74.,40.),Vector3(x+27.,127.,109.),Vector3(x-16.,55.+j*6.,89.),17.,22.,j%3)

func setup(loader: Callable) -> void:
	load_part=loader
	var skin: Node3D=load_part.call(PATH%"person",0)
	add_child(skin)
	rig=skin.find_children("*","Skeleton3D",true,false).front() as Skeleton3D
	assert(rig!=null and rig.get_bone_count()==15)
	for i in rig.get_bone_count():
		var joint:=rig.get_bone_name(i)
		rests[joint]=rig.get_bone_global_rest(i)
		bind[joint]=[i,rig.get_bone_global_rest(i).basis,rig.get_bone_rest(i).basis]
	active["person"]=skin
	for m in skin.find_children("*","MeshInstance3D",true,false):
		var idx: int=m.find_blend_shape_by_name("Grip")
		if idx>=0:grips.append([m,idx])

func hold(amount: float) -> void:
	for pair in grips:pair[0].set_blend_shape_value(pair[1],amount)

func cache_part(id: String) -> bool:
	if loaded.has(id):return true
	var source: Node3D=load_part.call(PATH%SHIRT_SOURCES.get(id,id),0)
	var other:=source.find_children("*","Skeleton3D",true,false).front() as Skeleton3D
	var valid:=other!=null and other.get_bone_count()==rig.get_bone_count()
	if valid:
		for i in rig.get_bone_count():
			valid=valid and rig.get_bone_name(i)==other.get_bone_name(i) and rig.get_bone_parent(i)==other.get_bone_parent(i) and rig.get_bone_global_rest(i).is_equal_approx(other.get_bone_global_rest(i))
	var pieces: Array=[]
	# load_part returns a private instance of the cut. Keep its meshes
	# and their fitted materials, then discard only the temporary rig.
	for piece:MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		valid=valid and piece.skin!=null and piece.skin.get_bind_count()==rig.get_bone_count()
		piece.get_parent().remove_child(piece)
		if id in ["tee","tee_front"]:_remove_trim(piece,["gold","inkblue"])
		if id.ends_with("_belt"):_remove_trim(piece,["gold","leather"])
		pieces.append(piece)
	source.free()
	if not valid or pieces.is_empty():
		for m in pieces:m.free()
		push_error("Incompatible skin or rest pose in "+id)
		return false
	loaded[id]=pieces
	return true

# During import the vertices and every blend shape are still CPU arrays.
# Keep one stripped version beside its source cut, avoiding a synchronous
# readback of the skinned mesh each time someone dresses for a ride.
static func prepare_panels(state:GLTFState,path:String) -> void:
	var id:=path.get_file().get_basename().trim_prefix("wear-")
	var trim:Array
	if id in ["chef","chef_front"]:trim=["gold","inkblue"]
	elif id.ends_with("_belt"):trim=["gold","leather"]
	else:return
	for part in state.meshes:
		var source:ImporterMesh=part.mesh
		var keep:Array[int]=[]
		for i in source.get_surface_count():
			if source.get_surface_material(i).resource_name not in trim:keep.append(i)
		if keep.is_empty() or keep.size()==source.get_surface_count():continue
		var panels:=ImporterMesh.new()
		panels.set_blend_shape_mode(source.get_blend_shape_mode())
		for j in source.get_blend_shape_count():panels.add_blend_shape(source.get_blend_shape_name(j))
		for i in keep:
			var shapes:Array[Array]=[]
			for j in source.get_blend_shape_count():shapes.append(source.get_surface_blend_shape_arrays(i,j))
			var lods:={}
			for j in source.get_surface_lod_count(i):lods[source.get_surface_lod_size(i,j)]=source.get_surface_lod_indices(i,j)
			panels.add_surface(source.get_surface_primitive_type(i),source.get_surface_arrays(i),shapes,lods,
				source.get_surface_material(i),source.get_surface_name(i),source.get_surface_format(i))
		source.get_mesh().set_meta(&"plain_panels",panels.get_mesh())

func _remove_trim(piece: MeshInstance3D,materials: Array) -> void:
	var source:=piece.mesh
	var paints: Array[Material]=[]
	for i in source.get_surface_count():
		if source.surface_get_material(i).resource_name not in materials:
			paints.append(piece.get_surface_override_material(i))
	if paints.size()==source.get_surface_count():return
	if not source.has_meta(&"plain_panels"):
		# Direct GLB previews and older templates skip the street importer.
		var panels:=source.duplicate() as ArrayMesh
		for i in range(panels.get_surface_count()-1,-1,-1):
			if panels.surface_get_material(i).resource_name in materials:panels.surface_remove(i)
		source.set_meta(&"plain_panels",panels)
	piece.mesh=source.get_meta(&"plain_panels")
	for i in paints.size():piece.set_surface_override_material(i,paints[i])

func equip(ids: PackedStringArray) -> bool:
	# Verify the entire replacement first so a missing module keeps the old outfit.
	for id in ids:
		if id!="person" and not cache_part(id):return false
	for id in active.keys():
		if id not in ids and id!="person":
			for m in active[id]:rig.remove_child(m)
			active.erase(id)
	for id in ids:
		if active.has(id):continue
		for m in loaded[id]:
			m.skeleton=NodePath("..")
			rig.add_child(m)
		active[id]=loaded[id]
	carrying="tray" in active
	return true

func _exit_tree() -> void:
	for id in loaded:
		if id not in active:
			for m in loaded[id]:m.free()

func bend(joint: StringName, axis: Vector3, radians: float) -> void:
	# Convert the model-space axis to the rest basis of this joint.
	var b: Array=bind[joint]
	var basis: Basis=b[1]
	var local: Basis=b[2]
	var spin:=Basis((basis.inverse()*axis).normalized(),radians)
	rig.set_bone_pose_rotation(b[0],(local*spin).get_rotation_quaternion())

func swing_joint(joint: String, spin: Basis) -> void:
	# Apply the rotation in the original model axes, after the parent motion.
	var b: Array=bind[joint]
	rig.set_bone_pose_rotation(b[0],(b[2]*b[1].inverse()*spin*b[1]).get_rotation_quaternion())

func orient(joint: String, spin: Basis) -> void:
	# Cancel the ancestor rotations for world-space targets like the tray.
	var i: int=bind[joint][0]
	var parent:=rig.get_bone_global_pose(rig.get_bone_parent(i)).basis
	rig.set_bone_pose_rotation(i,(parent.inverse()*spin*rests[joint].basis).get_rotation_quaternion())

func leg(side: String, s: float, phase: float, weight: float) -> void:
	var foot: String="Foot"+side
	var ankle: Vector3=rests[foot].origin
	# Positive Z is forward. A planted foot moves backward at exactly the
	# ground speed. During recovery the cubic meets that speed at both ends.
	var swing:=clampf((phase-STANCE)/(1.-STANCE),0.,1.)
	var advance:=STRIDE*(STANCE*.5-phase+smoothstep(0.,1.,swing))
	var pitch:=-.225*(1.-smoothstep(0.,.105,phase))+.48*smoothstep(.405,.64,phase)
	pitch-=.705*smoothstep(.66,.965,phase)
	var toe:=.181 if pitch>=0 else -.099
	var height:=.103*cos(pitch)+toe*sin(pitch)+.003
	var arc:=sin(PI*swing)
	var target:=Vector3(s*(.078+.015*arc),height+arc*arc*(.069+.038*cos(PI*swing)),advance)
	target=ankle.lerp(target,weight)
	_place_leg(side,s,target,pitch*weight)

# Keep the navigation root on the continuous ramp and solve the two shoes
# against the actual treads. One stays planted while the other rises before
# clearing the nosing. Traversing the same arc backwards lowers the shoe
# after its heel has cleared the higher step.
func stair_feet(distance:float,rise:float,tread:float) -> void:
	var row:=floori(distance/tread)
	var phase:=distance/tread-row
	var direction:=1. if basis.z.z<0. else -1.
	var back:=(.181 if direction>0. else .099)*scale.y+.035
	var floor_y:=clampf(distance,0.,rise)
	for s:float in [-1.,1.]:
		var support:=bool(row&1)==(s>0.)
		var along:=1. if support else 2.*smoothstep(.36,.96,phase)
		var lift:=1. if support else 2.*smoothstep(0.,.63,phase)+.20*sin(phase*PI)
		var height:=clampf((row+lift)*tread,0.,rise+.04)
		var advance:=((row+along)*tread-back-distance)*direction
		var target:=Vector3(.078*s,.108+(height-floor_y)/scale.y,advance/scale.y)
		_place_leg("_R" if s<0. else "_L",s,target,0.)

func _place_leg(side:String,s:float,target:Vector3,pitch:float) -> void:
	var thigh: String="Thigh"+side
	var shin: String="Shin"+side
	var foot: String="Foot"+side
	var hip: Vector3=rig.get_bone_global_pose(bind[thigh][0]).origin
	var first: Vector3=rests[shin].origin-rests[thigh].origin
	var second: Vector3=rests[foot].origin-rests[shin].origin
	# Two-link IK. Keep an anatomical knee pole even when the leg extends.
	var delta:=target-hip
	var d:=minf(delta.length(),first.length()+second.length()-.00016)
	var along:=(first.length_squared()-second.length_squared()+d*d)/(2.*d)
	var axis:=delta.normalized()
	var pole:=Vector3(.055*s,0,1).slide(axis).normalized()
	var knee:=hip+axis*along+pole*sqrt(maxf(0.,first.length_squared()-along*along))
	orient(thigh,Basis(Quaternion(first.normalized(),(knee-hip).normalized())))
	orient(shin,Basis(Quaternion(second.normalized(),(hip+axis*d-knee).normalized())))
	orient(foot,Basis(Vector3.RIGHT,pitch))

# The right arm was bound palm-up to support a tray. For a free arm,
# match its elbow, wrist direction and palm to the relaxed left arm.
# Compute these relative joint rotations once for all actors and frames.
static var free_upper:=Basis.IDENTITY
static var free_forearm:=Basis.IDENTITY
static var free_wrist:=Basis.IDENTITY

static func palm_frame(fingers:Vector3, thumb:Vector3) -> Basis:
	var axis:=fingers.normalized()
	var side:=thumb.slide(axis).normalized()
	return Basis(axis,side,axis.cross(side))

func relaxed_arm() -> void:
	var mirror:=Vector3(-1.,1.,1.)
	var upper:Vector3=rests.Forearm_R.origin-rests.UpperArm_R.origin
	var fore:Vector3=rests.Hand_R.origin-rests.Forearm_R.origin
	# The tray arm has a longer forearm. Put its elbow a little farther
	# back so both wrists hang level without rescaling the skeleton.
	var reach:Vector3=rests.Hand_L.origin*mirror-rests.UpperArm_R.origin
	var axis:=reach.normalized()
	var pole:Vector3=(rests.Forearm_L.origin*mirror-rests.UpperArm_R.origin).slide(axis).normalized()
	var along:=(upper.length_squared()-fore.length_squared()+reach.length_squared())/(2.*reach.length())
	var desired_upper:=axis*along+pole*sqrt(maxf(0.,upper.length_squared()-along*along))
	var desired_fore:=reach-desired_upper
	# Wrist-to-fingers and wrist-to-thumb axes for the two authored meshes.
	var tray:=palm_frame(Vector3(-.138,.034,.052),Vector3(-.067,.039,.087))
	var relaxed:=palm_frame(Vector3(.023,-.156,.016),Vector3(.012,-.091,.059))
	var hand:=relaxed*tray.transposed()
	var lower:=Basis(Quaternion((hand*fore).normalized(),desired_fore.normalized()))*hand
	free_upper=Basis(Quaternion(upper.normalized(),desired_upper.normalized()))
	free_forearm=free_upper.transposed()*lower
	free_wrist=lower.transposed()*hand

func pose(action: int, t: float, weight:=1., breath:=0.) -> void:
	if free_upper==Basis.IDENTITY:relaxed_arm()
	rig.reset_bone_poses()
	var w:=clampf(weight,0.,1.) if action==1 else 0.
	var reach:=.5-.5*cos(t) if action==2 else 0.
	var wave:=cos(t)*w
	var support:=sin(t-.33)*w
	var sway:=-.029*support
	var bob:=(-.043-.017*cos(2.*t-.92))*w
	var yaw:=.116*cos(t+.19)*w
	var roll:=.052*support
	var pelvis:=Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,roll)
	var hip_id: int=bind.Pelvis[0]
	rig.set_bone_pose_position(hip_id,rests.Pelvis.origin+Vector3(sway,bob,.005*sin(2*t)*w))
	swing_joint("Pelvis",pelvis)
	if w>0.:
		leg("_R",-1.,fposmod(t/TAU,1.),w)
		leg("_L",1.,fposmod(t/TAU+.5,1.),w)
	# A delayed counter-turn through the rib cage and a quieter eye line.
	var turn:=-.133*cos(t-.17)*w*(.60 if carrying else 1.)-.19*reach
	var lean:=(.052+.011*sin(2.*t-.45))*w+.009*breath
	var chest:=Basis(Vector3.UP,turn)*Basis(Vector3.BACK,-.034*sin(t-.56)*w)*Basis(Vector3.RIGHT,lean)
	orient("Spine",chest)
	orient("Head",Basis(Vector3.UP,.10*reach-.027*wave)*Basis(Vector3.RIGHT,.013*w*sin(2.*t-1.1)-.005*breath)*Basis(Vector3.BACK,-.013*support))
	rig.set_bone_pose_scale(bind.Head[0],Vector3.ONE*HEAD_SCALE)
	for s in [-1.,1.]:
		var side: String="_R" if s<0 else "_L"
		if s<0 and carrying:
			orient("UpperArm_R",Basis(Vector3.RIGHT,.034*wave+.037*sin(2*t-.9)*w))
			orient("Forearm_R",Basis(Vector3.RIGHT,-.026*wave+.026*sin(2*t-.82)*w))
			orient("Hand_R",Basis(Vector3.UP,turn*.33))
			continue
		var swing: float=-s*.311*cos(t-.12)*w
		var elbow: float=(-.121-s*.096*cos(t-.55))*w
		var trailing: float=s*.092*sin(t-.43)*w
		var abduction: float=s*(.029+.031*cos(2*t-.2))*w
		var lifted: float=reach if s>0 else 0.
		var upper:=Basis(Vector3.BACK,abduction)*Basis(Vector3.RIGHT,swing-.77*lifted)
		swing_joint("UpperArm"+side,upper*(free_upper if s<0 else Basis.IDENTITY))
		swing_joint("Forearm"+side,Basis(Vector3.RIGHT,elbow-.7*lifted)*(free_forearm if s<0 else Basis.IDENTITY))
		swing_joint("Hand"+side,Basis(Vector3.RIGHT,trailing+.2*lifted)*(free_wrist if s<0 else Basis.IDENTITY))


## Creator reactions run after pose(0, ...) each frame. Timing is in seconds.
## The feet stay planted. Motion travels through the chest, head and free arm.
func react(kind: String, elapsed: float) -> void:
	if elapsed<=0. or elapsed>=1.5:return
	var t:=elapsed
	if kind in ["salute","wave","thumbs_up"]:
		# Never raise a held tool toward the face.
		for item in rig.get_children():
			if item is BoneAttachment3D and item.name.begins_with("Equip_") and item.bone_name in ["Hand_L","Forearm_L"]:
				kind="nod"
				break
	var lift:=_beat(t,.06,.45,.89,1.44)
	var accent:=_beat(t,.33,.53,.55,.83)
	var chest:=Vector3.ZERO
	var head:=Vector3.ZERO
	var open_arm:=0.
	match kind:
		"nod":
			# A small anticipatory chin lift, downbeat and softer rebound.
			var dip:=_beat(t,.14,.39,.43,.74)
			chest.x=.057*_beat(t,.18,.47,.52,.94)
			head.x=.212*dip-.065*_beat(t,0.,.14,.15,.28)-.072*_beat(t,.57,.77,.8,1.14)
			head.z=.051*_beat(t,.31,.78,.83,1.32)
		"turn":
			# The eye line leads the shoulders through two three-quarter views.
			var glance:=_beat(t,0.,.3,.38,.81)-.68*_beat(t,.56,.94,1.03,1.44)
			var follow:=_beat(t,.06,.42,.49,.93)-.68*_beat(t,.68,1.03,1.12,1.5)
			chest.y=.195*follow
			head=Vector3(-.045*lift,.52*glance-chest.y,.065*glance)
		"proud":
			var gather:=_beat(t,0.,.16,.17,.32)
			chest=Vector3(.052*gather-.082*lift,-.128*lift,.053*lift)
			head=Vector3(.071*gather-.058*lift+.061*accent,.18*lift,-.113*lift)
			open_arm=.18*lift+.046*accent
		"salute":
			chest=Vector3(-.027*lift,.042*lift,.018*lift)
			head=Vector3(.133*_beat(t,.36,.59,.62,.93)-.034*lift,-.112*lift,-.039*lift)
		"wave","thumbs_up":
			# This rig has a shared finger curl. Use an open-palm greeting.
			chest=Vector3(.033*lift,-.089*lift,.058*lift)
			head=Vector3(.091*accent,.124*lift,-.169*lift)
		_:return
	_add_rotation("Spine",Basis.from_euler(chest))
	_add_rotation("Head",Basis.from_euler(head))
	if carrying:
		# Keep the tray horizontal even while the shoulders turn.
		orient("UpperArm_R",Basis.IDENTITY)
	elif open_arm>0.:
		_add_rotation("UpperArm_R",Basis(Vector3.BACK,-open_arm))
	if open_arm>0.:
		_add_rotation("UpperArm_L",Basis(Vector3.BACK,open_arm))
	if kind in ["salute","wave","thumbs_up"]:_greet(t,kind=="salute")

static func _beat(t: float, start: float, peak: float, release: float, end: float) -> float:
	return smoothstep(start,peak,t)*(1.-smoothstep(release,end,t))

func _add_rotation(joint: String, spin: Basis) -> void:
	var i: int=bind[joint][0]
	var axes: Basis=bind[joint][1]
	var delta: Quaternion=(axes.inverse()*spin*axes).get_rotation_quaternion()
	rig.set_bone_pose_rotation(i,rig.get_bone_pose_rotation(i)*delta)

func _greet(t: float, salute: bool) -> void:
	# Lead with the elbow. Express the three directions in chest space, then
	# remove the parent's rotation so the wrist can follow its own arc.
	var raise_arm:=_beat(t,.02,.43,.94,1.43)
	var curl:=_beat(t,.07,.47,.9,1.38)
	var palm:=_beat(t,.11,.51,.89,1.42)
	var flick:=sin((t-.45)*TAU*2.45)*_beat(t,.36,.51,.91,1.12)
	var upper: Basis
	var lower: Basis
	var hand: Basis
	if salute:
		upper=Basis(Vector3.BACK,1.29*raise_arm)*Basis(Vector3.RIGHT,-.385*raise_arm)
		lower=Basis(Vector3.BACK,.91*curl)*Basis(Vector3.RIGHT,-2.755*curl)
		hand=Basis(Vector3.BACK,.91*palm)*Basis(Vector3.RIGHT,-2.988*palm)
	else:
		upper=Basis(Vector3.BACK,.665*raise_arm)*Basis(Vector3.RIGHT,-.56*raise_arm)
		lower=Basis(Vector3.BACK,.08*curl+.094*flick)*Basis(Vector3.RIGHT,-2.58*curl)
		hand=Basis(Vector3.BACK,.078*palm+.41*flick)*Basis(Vector3.RIGHT,-2.95*palm)
		# Spread the twist along the forearm instead of bending the wrist sideways.
		var fore_axis: Vector3=rests.Hand_L.origin-rests.Forearm_L.origin
		lower*=Basis(fore_axis.normalized(),1.14*curl)
		hand*=Basis(Vector3(-.023,-.156,.026).normalized(),1.47*palm)
	swing_joint("UpperArm_L",upper)
	swing_joint("Forearm_L",upper.inverse()*lower)
	swing_joint("Hand_L",lower.inverse()*hand)


## Place the palm centre on the grip. Keep an outward elbow pole, allowing
## the chest to turn independently of the implement.
func grip(side: String, target: Vector3, direction: Vector3) -> float:
	var upper: String="UpperArm"+side
	var lower: String="Forearm"+side
	var hand: String="Hand"+side
	var sign_x:=1. if side=="_L" else -1.
	var palm:=Vector3(.312,.757,.046) if sign_x>0 else Vector3(-.473,1.307,.247)
	var offset: Vector3=palm-rests[hand].origin
	var spin:=Basis(Quaternion(offset.normalized(),direction.normalized()))
	var shoulder:=rig.get_bone_global_pose(bind[upper][0]).origin
	var a: Vector3=rests[lower].origin-rests[upper].origin
	var b: Vector3=rests[hand].origin-rests[lower].origin
	var reach:=target-spin*offset-shoulder
	var axis:=reach.normalized()
	var dist:=clampf(reach.length(),absf(a.length()-b.length())+.001,a.length()+b.length()-.001)
	var along:=(a.length_squared()-b.length_squared()+dist*dist)/(2.*dist)
	var pole:=Vector3(sign_x*.67,-.82,-.55).slide(axis).normalized()
	var bend_point:=axis*along+pole*sqrt(maxf(0.,a.length_squared()-along*along))
	orient(upper,Basis(Quaternion(a.normalized(),bend_point.normalized())))
	orient(lower,Basis(Quaternion(b.normalized(),(axis*dist-bend_point).normalized())))
	orient(hand,spin)
	return (rig.get_bone_global_pose(bind[hand][0]).origin+spin*offset).distance_to(target)
