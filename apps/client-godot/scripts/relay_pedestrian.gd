extends RefCounted
## Detail pass for the pedestrians around Relay. Preserve the original
## skeleton, foot IK, identity and apparel as walkers cross the boundary.
const Actor=preload("res://runtime3d/wardrobe.gd")
const Kit=preload("res://scripts/relay_fittings.gd")
const PATH:="res://runtime3d/data/relay-tailoring.bin"
const ARMS:=1
const HEAD:=2
const LOCKS:=3
const SHIRT:=4
const TROUSERS:=5
const SHOES:=6
const NECK:=7
const FRINGE:=8
const TRIM:=9
const BRASS:=10
const UNIFORM:={"cut_sand_a":"e9d8bc","cut_sand_b":"997456","cut_sand_c":"e0caad",
	"cut_sand_d":"f3e0c3","cut_court_a":"962b3e","cut_court_b":"612134","cut_court_c":"f8dfbf"}
static var pieces:Array[ArrayMesh]=[]
var extra:Array[MeshInstance3D]=[]
var paints:Array[ShaderMaterial]=[]
var tags:=PackedInt32Array()
var enabled:=false
var turn:=0.
var sleeves:Array[MeshInstance3D]=[]
var civilian:=false

static func prepare() -> void:
	if pieces:return
	var file:=FileAccess.open(PATH,FileAccess.READ)
	if not file or file.get_buffer(4).get_string_from_ascii()!="RTW1":
		push_error("Missing Relay tailoring. Run node tools/three/stage.mjs.")
		return
	for i in 5:
		var count:=file.get_32()
		var indices:=file.get_32()
		var arrays:=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=Kit.channel(file,count,TYPE_PACKED_VECTOR3_ARRAY,12)
		arrays[Mesh.ARRAY_NORMAL]=Kit.channel(file,count,TYPE_PACKED_VECTOR3_ARRAY,12)
		arrays[Mesh.ARRAY_TEX_UV]=Kit.channel(file,count,TYPE_PACKED_VECTOR2_ARRAY,8)
		arrays[Mesh.ARRAY_COLOR]=Kit.channel(file,count,TYPE_PACKED_COLOR_ARRAY,16)
		arrays[Mesh.ARRAY_INDEX]=file.get_buffer(indices*4).to_int32_array()
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(0,StandardMaterial3D.new())
		pieces.append(mesh)

func attach(actor:Actor,joint:String,index:int,scale:Vector3,shift:Vector3,dye:Color) -> void:
	if not pieces:return
	var mount:=actor._joint_anchor("RelayDetail"+str(index),joint)
	var detail:=MeshInstance3D.new()
	detail.mesh=pieces[index]
	detail.hide()
	detail.position=shift
	detail.scale=scale
	if index==4:
		var forearm:Vector3=actor.rests[joint].origin
		var direction:=forearm.direction_to(shift)
		var outer:=Vector3.DOWN if joint=="Forearm_R" else Vector3.RIGHT
		var across:=direction.cross(outer).normalized()
		detail.basis=Basis(across,direction,across.cross(direction))
	detail.visibility_range_end=24. if index==0 else 16.
	detail.visibility_range_end_margin=2.
	var paint:=paints[0].duplicate() as ShaderMaterial
	paint.set_shader_parameter("actor_paint",true)
	paint.set_shader_parameter("portrait",false)
	paint.set_shader_parameter("pigment",dye)
	paint.set_shader_parameter("use_vertex",index!=0)
	paint.set_shader_parameter("flat_pigment",false)
	paint.set_shader_parameter("relay_cut",FRINGE if index==0 else TRIM)
	paint.set_shader_parameter("finish",-3. if index==0 else .09)
	# Keep the override alive until its child mesh has released its RID,
	# including in the dummy backend before the actor's first draw.
	actor.detail_materials.append(paint)
	detail.set_surface_override_material(0,paint)
	mount.add_child(detail)
	extra.append(detail)

# Player-chosen garments and the market clerk use only the lighting and
# portrait pass. Never hide authored gear, recolor owned clothes or change
# the movement of a player-controlled character.
static func dress(actor:Actor,look:Dictionary,nearby:bool,sun,under_roof:=false) -> void:
	var profile=actor.get_meta(&"relay_profile") if actor.has_meta(&"relay_profile") else null
	if not profile:
		if not nearby:return
		profile=new(actor,look,false)
		actor.set_meta(&"relay_profile",profile)
	profile.set_area(actor,nearby,sun,under_roof)

func _init(actor:Actor,look:Dictionary,walker:=true) -> void:
	civilian=walker
	var casual:bool=look.get("casual",false) or look.top>=Actor.TOPS.size()
	var top:String=Actor.CASUAL_TOPS[look.top] if casual else Actor.TOPS[look.top]
	var trousers:String=Actor.BOTTOMS[look.legs]
	if civilian and look.broad:
		for item:MeshInstance3D in actor.active[top]:
			if item.find_blend_shape_by_name("Broad")>=0 and absf(item.mesh.get_aabb().get_center().x)>.1:
				sleeves.append(item)
	for id:String in actor.surfaces:
		var tag:=TRIM
		if id=="person":tag=ARMS
		elif id in Actor.HEADS:tag=HEAD
		elif id in Actor.HAIR:tag=LOCKS
		elif id in [top,top+"_front","bib","wrap","waist",look.get("work_shirt","")]:tag=SHIRT
		elif id.begins_with(trousers):tag=TROUSERS
		elif id in Actor.SHOES:tag=SHOES
		var limbs:={}
		if tag==ARMS:
			# The body node also contains the whole equipped outfit. Its
			# cached material list therefore includes the other modules.
			for mesh:MeshInstance3D in actor.surfaces[id][0]:
				if mesh.name.begins_with("person__"):
					limbs[mesh.get_surface_override_material(0)]=NECK if mesh.mesh.get_aabb().position.y>1.42 else ARMS
		for entry in actor.surfaces[id][1]:
			var paint:=entry[0] as ShaderMaterial
			if not paint:continue
			var name:String=entry[1]
			var kind:=tag
			if tag==ARMS:
				if not limbs.has(paint):continue
				kind=limbs[paint]
			elif name.ends_with("_e") or name=="gold":kind=BRASS
			paints.append(paint)
			tags.append(kind)
			if tag==HEAD and name.begins_with("portrait_"):
				paint.set_shader_parameter("relay_male",look.head>=10)
			# Use coordinated court uppers and light linen on the street.
			# Preserve all of the original clothing choices and dyes elsewhere.
			if civilian and UNIFORM.has(name):
				var swatch:=Color(UNIFORM[name])
				if top!="cut_oxblood" and name=="cut_court_a":swatch=Color(look.primary).lightened(.08)
				paint.set_shader_parameter("relay_swatch",swatch)
	turn=.35 if look.head%2==0 else -.30
	# Salon styles are overlays, independent of the underlying short cut.
	if actor.hair_piece:
		for i in actor.hair_piece.get_surface_override_material_count():
			var paint:=actor.hair_piece.get_surface_override_material(i) as ShaderMaterial
			if paint:
				paints.append(paint)
				tags.append(LOCKS)
	if not civilian or not paints:return
	prepare()
	# Use the cap beneath the locks. Keep tight cuts, curls, braids, long
	# styles and bald heads intact rather than hiding them under one wig.
	if not actor.hair_piece and (actor.active.has("caesar") or actor.active.has("crew") or actor.active.has("quiff") or actor.active.has("pixie")):
		var shape:=Vector3(.952,1.,1.)
		if actor.active.has("crew"):shape=Vector3(.9,.86,.94)
		if actor.active.has("pixie"):shape=Vector3(.89,.93,1.)
		if actor.active.has("quiff"):shape=Vector3(.97,1.07,1.04)
		attach(actor,"Head",0,shape,Actor.PORTRAIT_ORIGIN,Color(look.hair_primary).lerp(Color(look.hair_secondary),.09))
	if top=="cut_oxblood":
		attach(actor,"Spine",1,Vector3(1.14,1.,.86) if look.broad else Vector3.ONE,Vector3.ZERO,Color.WHITE)
		attach(actor,"Forearm_R",4,Vector3.ONE,actor.rests.Hand_R.origin,Color.WHITE)
	if trousers=="cut_sand":
		attach(actor,"Thigh_R",2,Vector3.ONE,Vector3.ZERO,Color.WHITE)
		attach(actor,"Thigh_L",3,Vector3.ONE,Vector3.ZERO,Color.WHITE)

func set_area(actor:Actor,inside:bool,sun,under_roof:=false) -> void:
	if enabled==inside:return
	enabled=inside
	if inside:sun.dress(actor,under_roof)
	else:sun.undress(actor)
	for i in paints.size():
		paints[i].set_shader_parameter("relay_cut",tags[i] if inside else 0)
	for item in extra:item.visible=inside
	for item in sleeves:item.set_blend_shape_value(item.find_blend_shape_by_name("Broad"),.16 if inside else 1.)
	if civilian:actor.hold(.22 if inside else 0.)

func walk(actor:Actor,t:float,w:float) -> void:
	# A loose arm swing and a glance down the block with the chin lifted.
	# Leave the actual stride solver in charge of floor contact.
	var glance:=turn*(.68+.32*cos(t*.25))
	actor._add_rotation("Spine",Basis(Vector3.UP,-.089*cos(t-.33)*w)*Basis(Vector3.BACK,-.046*w*sin(t-.86)))
	actor.orient("Head",Basis(Vector3.UP,glance-.046*w*cos(t))*
		Basis(Vector3.RIGHT,-.032+.017*w*sin(2.*t-.84))*Basis(Vector3.BACK,.067*signf(turn)-.037*sin(t-.26)*w))
	actor.rig.set_bone_pose_scale(actor.bind.Head[0],Vector3(.963,.915,.988)*Actor.HEAD_SCALE)
	for s in [-1.,1.]:
		var side:String="_R" if s<0 else "_L"
		# Keep the forearm and watch at the same inherited radius across
		# the bend. Rescaling the child separately leaves a lip at the elbow.
		actor.rig.set_bone_pose_scale(actor.bind["UpperArm"+side][0],Vector3(.907,1.,.907))
		var ahead:float=maxf(0.,s*cos(t-.22)*w)
		actor._add_rotation("UpperArm"+side,Basis(Vector3.BACK,-s*(.028+.081*ahead))*Basis(Vector3.RIGHT,-.052*s*cos(t-.22)*w))
		actor._add_rotation("Forearm"+side,Basis(Vector3.RIGHT,-.089-.033*w*sin(t))*Basis(Vector3.BACK,-.031*s*ahead))
		actor._add_rotation("Hand"+side,Basis(Vector3.UP,s*.21))
