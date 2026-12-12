extends Node3D
## One live skeleton. Retain the parts that are still equipped during a swap.
## The loader may supply a custom material pass, but must preserve the skin.
const TOPS := ["oxford","chef","denim"]
const APRONS := ["bib","waist","none"]
const BOTTOMS := ["slacks","chinos"]
const SHOES := ["derby","trainers"]
const HEADS := ["ines","mara","cleo","lin","nora","zoya","eva","sade","pia","hana","luca","dev","raf","ken","emil","malik","hugo","joel","noel","ash"]
const HAIR := ["hair","taper","quiff","coils","bob","pixie","puff","part","waves","twists",
	"buzz","crew","caesar","curlytop","slick","undercut","flow","locs","hightop","topknot"]
const Appearance=preload("res://appearance.gd")
const PATH := "res://wardrobe/%s.glb"
var rig: Skeleton3D
var active := {}
var load_part: Callable
var loaded := {}
var carrying := false
var bind := {}
var head_scale:=1.5
var surfaces:={}
var ink_palette: ImageTexture

static func resolve(top: int, apron: int, legs: int, shoes: int, hair: bool, earrings: bool, towel: bool, tray: bool, head:=0, cut:=0) -> PackedStringArray:
	var shirt: String=TOPS[top]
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
	return resolve(data.top,data.apron,data.legs,data.shoes,data.hair!=10,data.earrings,data.towel,data.tray,data.head,cut)

func style(data: Dictionary) -> void:
	head_scale=data["size"]
	var dyes:=Appearance.palette(data)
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
			var c:=Appearance.pigment(id,entry[1],entry[2],dyes)
			if entry[0] is ShaderMaterial:entry[0].set_shader_parameter("pigment",c)
			else:entry[0].albedo_color=c
	rig.set_bone_pose_scale(bind["Head"][0],Vector3.ONE*head_scale/1.16)

func setup(loader: Callable) -> void:
	load_part=loader
	var skin: Node3D=load_part.call(PATH%"person",0)
	add_child(skin)
	rig=skin.find_children("*","Skeleton3D",true,false).front() as Skeleton3D
	assert(rig!=null and rig.get_bone_count()==15)
	for i in rig.get_bone_count():
		var joint:=rig.get_bone_name(i)
		bind[joint]=[i,rig.get_bone_global_rest(i).basis,rig.get_bone_rest(i).basis]
	active["person"]=skin

func cache_part(id: String) -> bool:
	if loaded.has(id):return true
	var source: Node3D=load_part.call(PATH%id,0)
	var other:=source.find_children("*","Skeleton3D",true,false).front() as Skeleton3D
	var valid:=other!=null and other.get_bone_count()==rig.get_bone_count()
	if valid:
		for i in rig.get_bone_count():
			valid=valid and rig.get_bone_name(i)==other.get_bone_name(i) and rig.get_bone_parent(i)==other.get_bone_parent(i) and rig.get_bone_global_rest(i).is_equal_approx(other.get_bone_global_rest(i))
	var pieces: Array=[]
	for mesh in source.find_children("*","MeshInstance3D",true,false):
		valid=valid and mesh.skin!=null and mesh.skin.get_bind_count()==rig.get_bone_count()
		pieces.append(mesh.duplicate())
	source.free()
	if not valid or pieces.is_empty():
		for m in pieces:m.free()
		push_error("Incompatible skin or rest pose in "+id)
		return false
	loaded[id]=pieces
	return true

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

func pose(action: int, t: float) -> void:
	rig.reset_bone_poses()
	rig.set_bone_pose_scale(bind["Head"][0],Vector3.ONE*head_scale/1.16)
	var step:=sin(t) if action==1 else 0.
	var reach:=.5-.5*cos(t) if action==2 else 0.
	var turn:=.08*step-.19*reach
	bend("Spine",Vector3.UP,turn)
	bend("Head",Vector3.UP,-turn*.55+.29*reach)
	for s in [-1,1]:
		var side: String="_R" if s<0 else "_L"
		var swing: float=step*s
		bend("Thigh"+side,Vector3.RIGHT,-swing*.26)
		bend("Shin"+side,Vector3.RIGHT,.31*maxf(0.,-swing))
		bend("Foot"+side,Vector3.RIGHT,-.05*maxf(0.,-swing))
	bend("UpperArm_L",Vector3.RIGHT,.22*step-.77*reach)
	bend("Forearm_L",Vector3.RIGHT,-.7*reach)
	bend("Hand_L",Vector3.RIGHT,.2*reach)
	if not carrying:
		bend("UpperArm_R",Vector3.RIGHT,-.23*step)
		var lowered:=Basis(Vector3.BACK,.424)*Basis(Vector3.RIGHT,2.07)
		var q:=lowered.get_rotation_quaternion()
		bend("Forearm_R",q.get_axis(),q.get_angle())
		bend("Hand_R",Vector3.UP,.66)
