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
	var shower:={"id":"rain","definitionId":"shower","x":6,"y":0,"rotation":0}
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
	game.bootstrap={"character":{"id":"local","appearance":profile,"styleShop":{"catalog":catalog}}}
	b.setup(game,data,false,false,{"ownerId":"local","visitId":"visit","access":"owner","version":data.version,"canMove":true,
		"people":[{"id":"local","x":4.,"y":3.,"yaw":0.,"appearance":profile}]})
	b.session.set_process(false)
	var closet:=b.closet
	await process_frame
	var target:=cabinet.merged({"kind":"furniture"})
	b.interactions.aim(target,b.pointer)
	b.interactions.use()
	check(game.transaction.operation=="open","Request wardrobe on use")
	var snapshot:={"appearance":profile,"draftRevision":"1","slots":["top-1","top-2","legs-1","shoes-1","top-14","shoes-4"],"packed":["legs-5","top-6"]}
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
	press(b,KEY_TAB)
	press(b,KEY_F)
	check(game.transaction.operation=="equip" and game.transaction.itemId=="top-1" and game.transaction.revision=="1","Equip displayed piece")
	var updated:=snapshot.duplicate(true)
	updated.appearance.creator.top=1
	updated.draftRevision="2"
	game.response.call(true,updated,200)
	closet.focus.custom_step(.46)
	check(game.bootstrap.character.appearance.creator.top==1,"Appearance refresh")
	var peer:={}
	closet.share_pose(peer)
	check(peer.activity=="change" and not peer.has("appearance"),"Temporary pose only")
	await shot("changing")
	closet._process(1.4)
	await shot("wearing")
	closet._process(1.6)
	check(not closet.activity and closet.prompt.contains("basics"),"Changed back to rail")
	press(b,KEY_R)
	check(game.transaction.operation=="pack","Pack selected piece")
	var packed:=updated.duplicate(true)
	packed.slots[0]=""
	packed.packed.append("top-1")
	game.response.call(true,packed,200)
	press(b,KEY_F)
	check(game.transaction.operation=="hang" and game.transaction.itemId=="top-1","Hang packed piece")
	press(b,KEY_ESCAPE)
	game.response.call(true,updated,200)
	check(not closet.active and b.looking,"Late reply reopened the closet")
	b.interactions.aim(shower.merged({"kind":"furniture"}),b.pointer)
	b.interactions.use()
	closet.focus.custom_step(.46)
	await shot("shower")
	closet.share_pose(peer)
	check(peer.activity=="shower","Share shower pose")
	press(b,KEY_ESCAPE)
	check(not closet.active and not b.view.furnishings.get_node("rain").has_node("InUse"),"Interrupt shower")
	var other:=peer.merged({"id":"other","displayName":"Riley","appearance":updated.appearance})
	b.view.occupants([other],"local")
	b.view.lens.look_at_from_position(Vector3(3.5,1.1,2.),Vector3(3.5,.87,.5))
	await shot("guest")
	for angle in [0.,PI*.5,PI,PI*1.5]:
		var seen:Dictionary=b.view.actors.other
		var pose=seen.private_pose
		var point:Vector3=seen.actor.position+Vector3.UP*.87
		b.view.lens.look_at_from_position(point+Vector3(.49,0,0).rotated(Vector3.UP,angle),point)
		pose.animate(b.view.lens,.01)
		check(pose.bars.size()==2 and pose.bars[0].mesh.material.billboard_mode==BaseMaterial3D.BILLBOARD_ENABLED,"Viewer-relative coverage")
	other.erase("activity")
	other.y=3.
	b.view.occupants([other],"local")
	check(not b.view.actors.other.has("private_pose"),"Remove privacy pose on exit")
	b.view.occupants([],"local")
	b.queue_free()
	await process_frame
	game.queue_free()
	await process_frame
	if not errors:print("Passed in-room rail, fitting, guest privacy and shower checks.")
	quit(int(not errors.is_empty()))
