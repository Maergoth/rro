extends "check-home-builder.gd"

class Resident extends Node:
	var api=self
	var transaction:Dictionary
	var response:Callable
	var bootstrap:Dictionary
	var calls:=0
	func post_json(route:String,body:Dictionary,reply_action:Callable) -> void:
		if route=="/v1/character/household":
			assert(body.action=="view")
			reply_action.call(true,{"expired":0,"stale":false},200)
			return
		assert(route=="/v1/housing/visits")
		if body.action=="leave":return
		assert(body.action=="wardrobe")
		transaction=body
		response=reply_action
		calls+=1

func check_form(actor,pose) -> void:
	var form:=actor.rig.get_node_or_null("Mannequin") as MeshInstance3D
	check(form and form.skin and form.skin.get_bind_count()==actor.rig.get_bone_count(),"Missing skinned form")
	check(form and form.material_override==actor.surfaces.person[1][0][0],"Skin dye must match the neck")
	check(actor.active.size()==3 and actor.active.has("person") and not actor.active.has("towel"),"Only head, hair and base rig should remain")
	check(pose.bars.size()==2 and pose.bars.all(func(bar):return bar.get_child(0).text=="[CENSORED]"),"Both privacy bars must remain")

func check_coverage(actor,pose,lens:Camera3D) -> void:
	var original:=lens.transform
	var projection:=lens.projection
	var lower:MeshInstance3D=pose.bars[1]
	var mesh:ArrayMesh=actor.rig.get_node("Mannequin").mesh
	var join:=PackedVector3Array()
	for point:Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(point.x)<.001 and point.y>.773 and point.y<.817:join.append(point)
	check(join.size()>=17,"Missing shared leg seam")
	var target:Vector3=actor.to_global(Vector3.UP*.8)
	for mode in [Camera3D.PROJECTION_ORTHOGONAL,Camera3D.PROJECTION_PERSPECTIVE]:
		lens.projection=mode
		for elevation in [-.4,0.,.67,1.19,1.51]:
			for angle in [0.,PI*.25,PI*.5,PI,PI*1.5]:
				lens.look_at_from_position(target+Vector3(0,0,.39).rotated(Vector3.RIGHT,-elevation).rotated(Vector3.UP,angle),target)
				pose.animate(lens,.01)
				var origin:=lens.unproject_position(lower.global_position)
				var extent:=lens.unproject_position(lower.global_position+lens.global_basis.y*lower.global_basis.y.length()*lower.mesh.size.y*.5)
				for point in join:
					var screen:=lens.unproject_position(actor.to_global(point))
					check(absf(screen.y-origin.y)<absf(extent.y-origin.y),"Lower bar misses leg seam at elevation "+str(elevation))
	lens.projection=projection
	lens.transform=original

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var b:=Offline.new()
	var game:=Resident.new()
	root.add_child(game)
	root.add_child(b)
	var data:=fixture("furnished")
	var cabinet:={"id":"closet","definitionId":"wardrobe","x":3,"y":0,"rotation":0}
	# The cottage's wall runs between columns six and seven. Give the
	# two-tile shower a clear footprint and a real approach on one side.
	var shower:={"id":"rain","definitionId":"shower","x":8,"y":0,"rotation":0}
	data.home.layout.objects=[cabinet,shower]
	var look:={"head":3,"hair":1,"tone":5,"broad":false,"beard":0,"top":0,"legs":0,"shoes":0,
		"apron":2,"earrings":false,"towel":false,"primary":"394331","secondary":"6f726f","hair_primary":"56321a","hair_secondary":"694923"}
	var profile:={"creator":look,"accessories":[]}
	var catalog:=[]
	var supply:=JSON.parse_string(FileAccess.get_file_as_string("res://../../packages/game-data/core/tailoring.json")) as Dictionary
	for kind in supply:
		for i in supply[kind].size():
			var cut:Dictionary=supply[kind][i]
			catalog.append({"id":kind+"-"+str(i+1),"kind":"clothes","label":cut.label,"field":kind,"value":i+1,"effect":"+0.4 "+str(cut.stat).capitalize()})
	var capacities:={"capacity":6,"used":8,"free":0}
	var shop:={"catalog":catalog,"wardrobe":capacities,"resaleCents":{"top-1":775,"legs-5":975}}
	game.bootstrap={"character":{"id":"local","appearance":profile,"styleShop":shop,"cashCents":500},"inventory":{"cashCents":500}}
	b.setup(game,data,false,false,{"ownerId":"local","visitId":"visit","access":"owner","version":data.version,"canMove":true,
		"people":[{"id":"local","x":4.,"y":3.,"yaw":0.,"appearance":profile}]})
	b.session.set_process(false)
	var closet:=b.closet
	await process_frame
	var target:=cabinet.merged({"kind":"furniture"})
	b.session.update_residence({"isResident":false})
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	check(game.calls==0 and b.notice.contains("where you sleep"),"Owner living away cannot change here")
	b.guest=true
	b.admission="invite"
	b.interactions.use()
	check(game.calls==0 and b.notice.contains("house key"),"Visitors cannot access clothes")
	b.admission="key"
	b.interactions.use()
	check(game.calls==0 and b.notice.contains("move in"),"Keyholder must be a resident")
	b.session.update_residence({"isResident":true,"wardrobe":capacities})
	check(closet.can_use(),"Roommate has access after setting a spawn bed")
	b.session.owner_id="friend"
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	check(game.transaction.operation=="open" and game.transaction.ownerId=="friend","Request roommate's personal wardrobe on use")
	var snapshot:={"appearance":profile,"draftRevision":"1","slots":["top-1","top-2","legs-1","shoes-1","top-14","shoes-4"],
		"packed":["legs-5","top-6"],"styleShop":shop,"cashCents":500}
	game.response.call(true,snapshot,200)
	closet.focus.custom_step(.46)
	closet.cabinet.get_meta("motion").custom_step(.46)
	for i in 8:closet.rail.next_load()
	closet.rail.glide.custom_step(.46)
	await shot("rail")
	for i in 3:
		press(b,KEY_RIGHT)
		closet.rail.glide.custom_step(.46)
		await shot("hanger-"+str(i))
	press(b,KEY_TAB)
	check(closet.packed,"Browse packed items")
	press(b,KEY_F)
	check(game.calls==1,"Full rails cannot accept more items")
	var prior_cash:int=b.draft.state.cashCents
	press(b,KEY_X)
	check(closet.prompt.contains("$9.75") and game.calls==1,"Exact server resale offer with no immediate sale")
	press(b,KEY_ESCAPE)
	check(closet.active and game.calls==1 and not closet.sale_key,"Cancel sale and keep browsing")
	press(b,KEY_X)
	press(b,KEY_TAB)
	press(b,KEY_ENTER)
	press(b,KEY_ENTER)
	check(game.calls==2 and game.transaction.operation=="sell" and game.transaction.itemId=="legs-5" and game.transaction.revision=="1","Confirm the quoted packed item exactly once")
	snapshot=snapshot.duplicate(true)
	snapshot.packed.erase("legs-5")
	snapshot.styleShop.resaleCents.erase("legs-5")
	snapshot.styleShop.wardrobe.used=7
	snapshot.saleCents=975
	snapshot.cashCents=1475
	snapshot.draftRevision="sold"
	game.response.call(true,snapshot,200)
	check(game.bootstrap.character.cashCents==1475 and game.bootstrap.inventory.cashCents==1475 and game.bootstrap.character.styleShop.wardrobe.used==7,"Sale updates seller wallet and storage")
	check(b.draft.state.cashCents==prior_cash and closet.items==["top-6"],"Roommate sale leaves host balance alone and stays in packed clothes")
	press(b,KEY_TAB)
	press(b,KEY_F)
	check(game.transaction.operation=="equip" and game.transaction.itemId=="top-1" and game.transaction.revision=="sold","Equip displayed piece")
	var updated:=snapshot.duplicate(true)
	updated.appearance.creator.top=1
	updated.draftRevision="2"
	game.response.call(true,updated,200)
	closet.focus.custom_step(.46)
	check(game.bootstrap.character.appearance.creator.top==1,"Appearance refresh")
	var peer:={}
	closet.share_pose(peer)
	check(peer.activity=="change" and not peer.has("appearance"),"Temporary pose only")
	check_form(closet.subject,closet.cover)
	check_coverage(closet.subject,closet.cover,b.view.lens)
	await shot("changing")
	closet._process(1.4)
	check(not closet.subject.rig.has_node("Mannequin") and not closet.cover,"Remove form on outfit change")
	await shot("wearing")
	closet._process(1.6)
	check(not closet.activity and closet.prompt.contains("basics"),"Changed back to rail")
	press(b,KEY_R)
	press(b,KEY_X)
	check(not closet.sale_key and game.calls==3,"Worn pieces cannot be sold or packed")
	press(b,KEY_F)
	check(game.transaction.operation=="unequip","Remove garment at wardrobe")
	var basics:=snapshot.duplicate(true)
	basics.draftRevision="3"
	game.response.call(true,basics,200)
	closet._process(1.4)
	closet._process(1.6)
	press(b,KEY_R)
	check(game.transaction.operation=="pack","Pack selected piece")
	var packed:=basics.duplicate(true)
	packed.slots[0]=""
	packed.packed.append("top-1")
	game.response.call(true,packed,200)
	press(b,KEY_F)
	check(game.transaction.operation=="hang" and game.transaction.itemId=="top-1","Hang packed piece")
	press(b,KEY_ESCAPE)
	game.response.call(true,basics,200)
	check(not closet.active and b.looking,"Late reply reopened the closet")
	b.guest=false
	b.admission="owner"
	b.session.owner_id="local"
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	game.response.call(true,basics,200)
	press(b,KEY_X)
	press(b,KEY_F)
	check(game.transaction.operation=="sell" and game.transaction.itemId=="top-1","Sell hanging piece")
	press(b,KEY_ESCAPE)
	var sold:=basics.duplicate(true)
	sold.saleCents=775
	sold.cashCents=2250
	sold.slots[0]=""
	sold.styleShop.wardrobe.used=6
	sold.styleShop.resaleCents.erase("top-1")
	sold.draftRevision="4"
	game.response.call(true,sold,200)
	check(not closet.active and b.draft.state.cashCents==2250 and game.bootstrap.character.draftRevision=="4","Late sale updates homeowner wallet without reopening rail")
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	var legacy:=sold.duplicate(true)
	legacy.appearance.creator.top=6
	game.response.call(true,legacy,200)
	press(b,KEY_TAB)
	press(b,KEY_F)
	check(game.transaction.operation=="unequip" and game.transaction.itemId=="top-6","Remove packed worn piece after moving")
	game.response.call(true,sold,200)
	b.session.update_residence({"isResident":false})
	check(not closet.active and b.looking,"Close fitting on loss of residence")
	b.session.update_residence({"isResident":true})
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	sold.styleShop.resaleCents["top-2"]=825
	game.response.call(true,sold,200)
	press(b,KEY_X)
	press(b,KEY_ENTER)
	press(b,KEY_ESCAPE)
	game.response.call(false,{"error":{"message":"Your outfit changed. Reopen the wardrobe."}},409)
	check(not closet.active and b.notice.contains("Reopen") and game.bootstrap.character.cashCents==2250,"Failed sale reports a conflict without credit")
	b.interactions.aim(shower.merged({"kind":"furniture"}),b.pointer)
	b.interactions.use()
	closet.focus.custom_step(.46)
	await shot("shower")
	closet.share_pose(peer)
	check(peer.activity=="shower","Share shower pose")
	check_form(closet.subject,closet.cover)
	press(b,KEY_ESCAPE)
	check(not closet.active and not b.view.furnishings.get_node("rain").has_node("InUse"),"Interrupt shower")
	var outfit:Dictionary=updated.appearance.duplicate(true)
	outfit.creator.broad=true
	outfit.accessories=["towel","socks","charm","leather-belt"]
	var other:=peer.merged({"id":"other","displayName":"Riley","appearance":outfit})
	b.view.occupants([other],"local")
	check_form(b.view.actors.other.actor,b.view.actors.other.private_pose)
	check_coverage(b.view.actors.other.actor,b.view.actors.other.private_pose,b.view.lens)
	var center:Vector3=b.view.furnishings.get_node("rain").position
	b.view.lens.look_at_from_position(center+Vector3(0,1.1,1.5),center+Vector3.UP*.87)
	await shot("guest")
	for angle in [0.,PI*.5,PI,PI*1.5]:
		var seen:Dictionary=b.view.actors.other
		var pose=seen.private_pose
		var point:Vector3=seen.actor.position+Vector3.UP*.87
		b.view.lens.look_at_from_position(point+Vector3(.49,0,0).rotated(Vector3.UP,angle),point)
		pose.animate(b.view.lens,.01)
		check(pose.bars.size()==2 and pose.bars[0].mesh.material.billboard_mode==BaseMaterial3D.BILLBOARD_ENABLED,"Viewer-relative coverage")
		for bar in pose.bars:
			check(bar.get_child(0).global_basis.z.normalized().dot(b.view.lens.global_basis.z)>.999,"Bar turned away from viewer")
	other.activity="change"
	b.view.occupants([other],"local")
	check_form(b.view.actors.other.actor,b.view.actors.other.private_pose)
	other.erase("activity")
	other.y=3.
	b.view.occupants([other],"local")
	check(not b.view.actors.other.has("private_pose"),"Remove privacy pose on exit")
	check(b.view.actors.other.actor.active.has("towel") and b.view.actors.other.actor.active.has("socks"),"Restore the actual equipped accessories")
	b.view.occupants([],"local")
	b.queue_free()
	await process_frame
	game.queue_free()
	await process_frame
	if not errors:print("Passed household access, rail and packed sales, fitting, guest privacy and shower checks.")
	quit(int(not errors.is_empty()))
