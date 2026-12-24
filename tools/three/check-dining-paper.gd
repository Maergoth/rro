extends SceneTree
## Compare a distant menu with its articulated counterpart, including each
## frame of pickup and lowering. No room fixture or graphics driver needed.
const Paper=preload("res://scripts/dining_paper.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(message:String) -> void:
	push_error(message)
	quit(1)

func run() -> void:
	var near:=Paper.new()
	var far:=Paper.new()
	near.detailed_only=true
	for p in [near,far]:
		root.add_child(p)
		p.setup(Transform3D.IDENTITY,.425,"same seat")
		p.update_detail(121.)
		p.place_menu({"x":45.,"z":-15.,"stack":1})
	var title:=near.left.get_child(0) as Label3D
	if not title.is_visible_in_tree() or title.text!="MENU":return fail("Missing nearby title")
	if far.left.is_visible_in_tree() or far.right.is_visible_in_tree():return fail("Closed menu still has extra draws")
	var closed:=far.book.mesh
	var step:=1./60.
	for frame in 180:
		for p in [near,far]:p.animate(step,true,frame*step)
		for side in ["_L","_R"]:
			if not near.hand(side).is_equal_approx(far.hand(side)):return fail("Menu grip moved at frame "+str(frame))
		if far.lift>0. and far.lift<1. and not far.left.is_visible_in_tree():return fail("Pickup lost articulation")
	var held:=far.book.mesh
	if far.lift!=1. or held==closed or held.get_surface_count()!=1 or far.left.visible or far.right.visible:
		return fail("Reading menu did not settle into a single surface")
	var detailed_vertices:=0
	for part in [near.book,near.left,near.right]:detailed_vertices+=part.mesh.surface_get_array_len(0)
	if held.surface_get_array_len(0)>=detailed_vertices:return fail("Distant book did not simplify the geometry")
	var pose:=far.book.transform
	for p in [near,far]:p.animate(step,true,3.)
	if pose==far.book.transform or not far.book.transform.is_equal_approx(near.book.transform):return fail("Lost menu sway")
	var surface:=held.surface_get_arrays(0)
	var vertices:PackedVector3Array=surface[Mesh.ARRAY_VERTEX]
	var colors:PackedColorArray=surface[Mesh.ARRAY_COLOR]
	var normals:PackedVector3Array=surface[Mesh.ARRAY_NORMAL]
	var print_count:=0
	for i in range(0,vertices.size(),3):
		if colors[i].to_html(false)!="ffdf9a":continue
		var face:=(vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i])
		if face.dot(normals[i])>=0.:return fail("Printed title would be backface culled")
		print_count+=3
	if not print_count:return fail("Distant cover lost the printed title")
	far.update_detail(95.)
	if far.book.mesh!=held:return fail("Small camera movement changed the cover")
	far.update_detail(80.)
	if far.book.mesh!=near.book.mesh or not far.left.get_child(0).is_visible_in_tree():return fail("Near cover not restored")
	far.update_detail(121.)
	if far.book.mesh!=held:return fail("Failed to reuse the held surface")
	near.detailed_only=false
	near.update_detail(121.)
	if near.book.mesh!=held:return fail("Surface not shared across seats")
	near.update_detail(0.)
	for p in [near,far]:p.sync({"mode":"menu","ready":true},true,false)
	for frame in 280:
		for p in [near,far]:p.animate(step,true,(180+frame)*step)
		if not near.book.transform.is_equal_approx(far.book.transform):return fail("Lowering changed book placement")
		for side in ["_L","_R"]:
			if not near.hand(side).is_equal_approx(far.hand(side)):return fail("Grip moved during lowering")
	if far.lift!=0. or far.book.mesh in [held,closed,near.book.mesh]:return fail("No flat distant menu")
	var bill:={"partyId":"party","activityId":"server-split-payment","state":"open","stop":{"objectIds":["register"]}}
	assert(not Paper.service({"id":"party"},[bill],10000))
	bill.stop={"objectId":"table"}
	assert(not Paper.service({"id":"party"},[bill],10000))
	bill.state="claimed"
	assert(Paper.service({"id":"party"},[bill],10000).mode=="bill")
	far.sync({"mode":"bill","age":0.},true,false)
	far.animate(step,true,8.)
	if far.book.visible or not far.presenter.visible or far.card.visible:return fail("Lost bill transition")
	far.animate(8.,true,16.)
	if not far.card.visible:return fail("Card never appeared")
	print("Dining paper OK. Distant menu vertices ",held.surface_get_array_len(0)," including title ",print_count,
		". Detailed spine and pages ",detailed_vertices)
	quit()
