extends RefCounted
## Translate approved role item IDs into skinned replacements or rigid anchors.
const Library=preload("res://library.gd")
const Motion=preload("res://motion.gd")
const BELT_TIN="manager-morale-candy-tin"
var library
var ids:={}
static var editions: Dictionary={}

func _init(shared=null) -> void:
	library=shared if shared else Library.new()
	if editions.is_empty():
		editions=JSON.parse_string(FileAccess.get_file_as_string("res://wardrobe/index.json")).editions
	for entry in library.data.models:
		if entry.key.begins_with("I") and entry.get("wearable",false):ids[entry.id]=entry.key

func prepare(look: Dictionary, kit: Array) -> void:
	look.work_shoes=""
	look.work_shirt=""
	if "economy-nonslip-shoes" in kit:look.work_shoes="clogs"
	if "compression-service-shoes" in kit:look.work_shoes="work_sneakers"
	var pieces: Array=look.get("wearables",[]).filter(func(k):return not k.begins_with("ed_") and not k.begins_with("band_"))
	var groups: Dictionary={}
	for item in kit:
		if not editions.has(item):continue
		var entry: Dictionary=editions[item]
		if entry.slot=="shoes":look.work_shoes=entry.model
		elif entry.slot=="shirt":look.work_shirt=entry.model
		elif entry.model not in pieces:pieces.append(entry.model)
		if entry.set:
			if not groups.has(entry.theme):groups[entry.theme]={}
			groups[entry.theme][item]=true
	# Stable ordering for two mixed pairs regardless of the order of equip.
	var themes:=groups.keys()
	themes.sort()
	var bands:=0
	for key in themes:
		for pair in floori(groups[key].size()/2.):
			if bands>=2:break
			pieces.append("band_"+key+("_l" if bands==0 else "_r"))
			bands+=1
	look.wearables=pieces
	if "server-cork-tray" in kit:look.tray=true
	elif kit.size()>0:look.tray=false

func fit(body, kit: Array) -> void:
	if body.get_meta("kit",[])==kit:return
	body.set_meta("kit",kit.duplicate())
	var rig: Skeleton3D=body.rig
	for link in rig.get_children():
		if link is BoneAttachment3D and link.name.begins_with("Equip_"):link.free()
	for item in kit:
		if item==BELT_TIN:
			_mount_keepsake(body)
			continue
		var key: String=ids.get(item,"")
		if key in ["","I001","I002","I019"]:continue
		library.attach(body,key)
		for socket in library.index[key].mounts:
			var link:=rig.get_node("Equip_"+key+"_"+socket)
			var piece:=link.get_child(0) as MeshInstance3D
			var rest: Transform3D=body.rests[socket]
			var delta:=Transform3D.IDENTITY
			var sign_x:=1. if socket.ends_with("_L") else -1.
			if socket=="Spine":
				delta.origin=Vector3(0,.157,.063)
				if key=="I043":delta.origin=Vector3(0,.14,-.12)
			elif socket=="Head":
				delta.origin=Vector3(.036,.155,-.005)
			else:
				var palm:=Vector3(.312,.757,.046) if sign_x>0 else Vector3(-.473,1.307,.247)
				var basis:=Basis.IDENTITY if sign_x>0 else (Basis(Vector3.BACK,.424)*Basis(Vector3.RIGHT,2.07)*Basis(Vector3.UP,.66)).inverse()
				if socket.begins_with("Forearm"):
					basis=Basis.IDENTITY if sign_x>0 else (Basis(Vector3.BACK,.424)*Basis(Vector3.RIGHT,2.07)).inverse()
					palm=body.rests["Hand"+socket.right(2)].origin
					delta=Transform3D(basis,palm-basis*Vector3(sign_x*.202,.85,.1015))
				else:delta=Transform3D(basis,palm-basis*Motion.palm(sign_x))
			piece.transform=rest.affine_inverse()*delta*rest*piece.transform

# The keepsake uses the existing tin model. Its original is an inventory
# prop, so mount a reduced copy at the belt without changing the source GLB.
func _mount_keepsake(body) -> void:
	var link:=BoneAttachment3D.new()
	link.name="Equip_I008_Pelvis"
	body.rig.add_child(link)
	link.bone_name="Pelvis"
	# A paused preview can swap equipment between skeleton updates.
	link.transform=body.rig.get_bone_global_pose(body.rig.find_bone("Pelvis"))
	var tin: Node3D=library.instantiate("I008")
	link.add_child(tin)
	var apron: bool=body.active.has("wrap") or body.active.has("waist")
	var center:=Vector3(.104,.999,.148 if apron else .113)
	var basis:=Basis(Vector3.UP,.37)*Basis(Vector3.RIGHT,PI/2.)*Basis.from_scale(Vector3(.28,.18,.26))
	var rest: Transform3D=body.rests.Pelvis
	tin.transform=rest.affine_inverse()*Transform3D(basis,center-basis*Vector3(.036,.071,-.033))
