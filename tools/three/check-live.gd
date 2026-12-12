extends SceneTree
const Floor=preload("res://scripts/restaurant_floor.gd")
var errors:=0

func _initialize() -> void:
	test.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error(what)
		errors+=1

func test() -> void:
	var base:=ProjectSettings.globalize_path("res://").path_join("../../run/models/").simplify_path()
	if not FileAccess.file_exists(base.path_join("live-fixture.json")):
		push_error("Run node tools/three/live-fixture.mjs")
		quit(1)
		return
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(base.path_join("live-fixture.json")))
	var floor_control:=Floor.new()
	root.add_child(floor_control)
	floor_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	floor_control.set_snapshot(data)
	if not floor_control.toggle_iso():
		push_error("Missing staged client resources")
		quit(1)
		return
	await process_frame
	var iso:=floor_control.iso
	check(iso.placed.size()==data.layout.objects.size(),"Missing placement")
	check(iso.walls.size()==data.layout.walls.size(),"Missing wall")
	check(iso.actors.size()==data.presences.size(),"Missing player")
	var id: String=data.presences[0].characterId
	var player: Node3D=iso.actors[id].actor
	check(player.find_child("Equip_I016_Spine",true,false)!=null,"Missing role pen")
	check(player.rig.get_bone_count()==15 and player.active.has("person"),"Creator rig")
	data.presences[0].x+=1.2
	floor_control.set_snapshot(data)
	for step in 8:iso._process(.015)
	check(iso.actors[id].stride>0. and iso.actors[id].weight>.5,"Distance driven walk")
	check(iso.mounts.size()==7 and iso.mounts.has("2/front") and iso.mounts.has("2/side"),"Missing parking fittings")
	check(iso.parked.has("driver2"),"Missing personal vehicle")
	if iso.parked.has("driver2") and iso.mounts.has("2/front"):
		var stop: Node3D=iso.mounts["2/front"]
		var car: Node3D=iso.parked.driver2
		check(absf(stop.position.x-car.position.x)<.01 and stop.position.z<car.position.z and car.basis.x.z<-.99,"Misaligned stop")
	check(iso.parked.size()==4,"Missing parking bay, display or sign")
	check("dev" in player.active and "undercut" in player.active,"Appearance snapshot")
	var first: Node3D=iso.placed.values()[0]
	floor_control.set_snapshot(data)
	check(iso.placed.values()[0]==first and iso.actors[id].actor==player,"Static layout or player recreated on identical update")
	for j in 4:
		iso.key_input(KEY_E)
		for cell in data.layout.cells:
			var center:=Vector3(cell.x+.5,0,cell.y+.5)*.5
			var pos:=iso.lens.unproject_position(center)
			check(center.distance_to(iso.on_floor(pos))<.001,"Camera projection")
	if DisplayServer.get_name()!="headless":
		for j in 6:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(base.path_join("live-room.png"))
	data.restaurant.frontage.erase("fleet")
	data.presences[0].equippedItemIds=[]
	floor_control.set_snapshot(data)
	check(not iso.parked.has("fleet") and iso.parked.size()==3,"Dispatched vehicle still visible")
	check(iso.actors[id].actor.find_child("Equip_I016_Spine",true,false)==null,"Stale gear")
	data.presences=[]
	floor_control.set_snapshot(data)
	check(iso.actors.is_empty(),"Stale guest")
	check(not floor_control.toggle_iso(),"Overhead restore")
	floor_control.queue_free()
	await process_frame
	print("3D shift errors ",errors,", projection samples ",data.layout.cells.size()*4)
	quit(1 if errors else 0)
