# Headless import and motion checks. Exit 1 on a missing or misaligned asset.
extends SceneTree
const Library = preload("res://library.gd")
const Work = preload("res://work.gd")
var lib = Library.new()
var errors: Array[String] = []
var meshes := 0
var seats := 0
var characters := 0
var gear := 0
var max_drift := 0.0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	if not ok:
		errors.append(label)
		push_error(label)

func check_rig(actor: Node3D) -> void:
	characters += 1
	var player := actor.get_node("AnimationPlayer") as AnimationPlayer
	var skel := actor.find_child("Skeleton3D", true, false) as Skeleton3D
	expect(skel.get_bone_count() == 16, "Bone count")
	for clip in ["Idle", "Sit", "Seated", "Stand", "Walk"]:
		expect(player.has_animation(clip), "Missing clip " + clip)
		lib.sample(actor, clip, 0)
	for p in 6:
		lib.tint(actor, p)
	for clip in ["Sit", "Stand"]:
		for i in 33:
			lib.sample(actor, clip, i / 24.0)
			for side in ["_L", "_R"]:
				var idx := skel.find_bone("Foot" + side)
				var drift := skel.get_bone_global_pose(idx).origin.distance_to(skel.get_bone_global_rest(idx).origin)
				max_drift = max(max_drift, drift)
				expect(drift < 0.001, str(actor.name) + " drifting foot " + str(drift))
	lib.sample(actor, "Seated", 0.8)
	var hip := skel.get_bone_global_pose(skel.find_bone("Pelvis")).origin
	expect(abs(hip.y - 0.495) < 0.001 and abs(hip.z + float(lib.data.hipBackMetres)) < 0.001, str(actor.name) + " pelvis " + str(hip))

func run() -> void:
	var guest: Node3D = lib.instantiate("C004")
	root.add_child(guest)
	lib.sample(guest, "Seated", 0)
	var rig := guest.find_child("Skeleton3D", true, false) as Skeleton3D
	var pelvis := rig.get_bone_global_pose(rig.find_bone("Pelvis")).origin
	for m in lib.data.models:
		var key: String = m.key
		expect(FileAccess.get_sha256(Library.ROOT + m.file) == m.sha256, key + " checksum")
		var scene: Node3D = lib.instantiate(key, false)
		if not scene:
			expect(false, key + " import failed")
			continue
		root.add_child(scene)
		var pieces := scene.find_children("*", "MeshInstance3D", true, false)
		meshes += pieces.size()
		expect(pieces.size() > 0, key + " no geometry")
		for obj in pieces:
			expect(obj.mesh.get_surface_count() > 0 and obj.get_aabb().has_volume(), key + " empty mesh")
		if m.kind == "Crew":
			check_rig(scene)
		if m.get("wearable", false):
			gear += 1
			lib.attach(guest, key)
			for socket in m.mounts:
				var link := rig.get_node_or_null("Equip_" + key + "_" + socket) as BoneAttachment3D
				expect(link != null and link.get_bone_idx() >= 0 and link.get_child_count() == 1, key + " socket " + socket)
		for i in m.get("seats", []).size():
			var point := scene.find_child(key + "_Seat%02d" % (i + 1), true, false) as Node3D
			expect(point != null, key + " marker")
			seats += 1
			var slot: Dictionary = m.seats[i]
			if slot.type != "bench":
				expect(scene.find_child(key + "_" + slot.tag, true, false) != null, key + " moving chair")
			for j in 4:
				scene.rotation.y = j * PI * 0.5
				lib.place_guest(scene, m, guest, i, 1.0)
				var target := point.global_position + Vector3.UP * 0.085
				expect((guest.global_transform * pelvis).distance_to(target) < 0.001, key + " marker " + str(i))
				expect(guest.global_basis.z.dot(point.global_basis.z) > 0.999, key + " facing")
		scene.free()
		if errors.size() > 10:
			break
	guest.free()
	await verify_actions()
	expect(lib.index.size() == 607 and characters == 20 and seats == 310 and gear == 32, "Incomplete catalog")
	print(JSON.stringify({"errors":errors.size(), "models":lib.index.size(), "meshes":meshes, "rigs":characters, "equipment":gear, "seats":seats,"quarterTurns":4*seats,"maximumFootDriftMetres":max_drift}))
	quit(0 if errors.is_empty() else 1)

func verify_actions() -> void:
	var peaks: Dictionary={}
	var count:=0
	for m in lib.data.models:
		if m.kind!="Furniture":continue
		for action in Work.for_key(m.key):
			var work:=Work.new()
			root.add_child(work)
			work.start(lib,m.key,action,"C%03d"%(1+count%20),count%6)
			for j in 49:
				work.sample(work.time_seconds*j/48.0)
				peaks[action]=maxf(peaks.get(action,0.0),work.reach_error)
				for idx in 16:
					expect(work.rig.get_bone_global_pose(idx).is_finite(),m.key+" "+action)
			work.free()
			count+=1
			if count%16==0:await process_frame
	print("Station cycles ",count," contact errors in metres ",peaks)
	expect(peaks.size()==7 and count==106,"Missing station cycle")
	for action in peaks:
		expect(peaks[action]<.001,action+" missed the station target")
