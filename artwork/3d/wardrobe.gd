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
const STRIDE:=1.08 # metres per full right-to-right cycle
const CADENCE:=110. # steps per minute
const STANCE:=.61
const HEAD_SCALE:=Appearance.HEAD_SIZE/1.16
var rests:={}
var surfaces:={}
var ink_palette: ImageTexture
var grips: Array=[]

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
	rig.set_bone_pose_scale(bind["Head"][0],Vector3.ONE*HEAD_SCALE)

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
	var thigh: String="Thigh"+side
	var shin: String="Shin"+side
	var foot: String="Foot"+side
	var hip: Vector3=rig.get_bone_global_pose(bind[thigh][0]).origin
	var ankle: Vector3=rests[foot].origin
	var first: Vector3=rests[shin].origin-rests[thigh].origin
	var second: Vector3=ankle-rests[shin].origin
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
	# Two-link IK. Keep an anatomical knee pole even when the leg extends.
	var delta:=target-hip
	var d:=minf(delta.length(),first.length()+second.length()-.00016)
	var along:=(first.length_squared()-second.length_squared()+d*d)/(2.*d)
	var axis:=delta.normalized()
	var pole:=Vector3(.055*s,0,1).slide(axis).normalized()
	var knee:=hip+axis*along+pole*sqrt(maxf(0.,first.length_squared()-along*along))
	orient(thigh,Basis(Quaternion(first.normalized(),(knee-hip).normalized())))
	orient(shin,Basis(Quaternion(second.normalized(),(hip+axis*d-knee).normalized())))
	orient(foot,Basis(Vector3.RIGHT,pitch*weight))

func pose(action: int, t: float, weight:=1., breath:=0.) -> void:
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
		swing_joint("UpperArm"+side,Basis(Vector3.BACK,abduction)*Basis(Vector3.RIGHT,swing-.77*lifted))
		var lowered:=Basis(Vector3.BACK,.424)*Basis(Vector3.RIGHT,2.07) if s<0 else Basis.IDENTITY
		swing_joint("Forearm"+side,Basis(Vector3.RIGHT,elbow-.7*lifted)*lowered)
		swing_joint("Hand"+side,Basis(Vector3.RIGHT,trailing+.2*lifted)*Basis(Vector3.UP,.66 if s<0 else 0.))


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
