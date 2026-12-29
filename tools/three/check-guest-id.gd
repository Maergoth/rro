extends "check-tableside.gd"
## Exercise the real conversation and posed restaurant models with disposable
## shift receipts. Dates in these receipts are world calendar labels (ISO).
const Card=preload("res://scripts/guest_id.gd")
const Wardrobe=preload("res://runtime3d/wardrobe.gd")

func run() -> void:
	create_timer(18.).timeout.connect(fail.bind("ID check timeout"))
	await prepare_room()
	var group:={"parties":[{"id":"pair","guestCharacterId":"a","guestSeats":[{"seat":2,"characterId":"b"}]}],
		"presences":[{"characterId":"a","name":"Ari Park"},{"characterId":"b","name":"Nico Tran"}]}
	assert(Card.Reaction.seated_player(group,"pair",1).name=="Ari Park")
	assert(Card.Reaction.seated_player(group,"pair",2).name=="Nico Tran")
	assert(Card.Reaction.seated_player(group,"pair",3).is_empty())
	game.line.merge({"part":"drink","verifyIds":true,"reaction":"","line":"A lager please."},true)
	for tablets in [false,true]:
		await _open(tablets)
		if tablets:await _look(true)
		await present_ids(tablets)
		game.activity_window.close()
		await _settle()
	game.free()
	await _settle()
	print("PASS Guest portraits, world dates, mismatched and replacement IDs, seat changes, order input and cancellation")
	quit()

func ask(tablets:bool) -> void:
	if tablets:await _tap(pad.check_ids)
	else:_push(station.advance.get_global_rect().get_center())
	assert(game.realtime.messages.back()=={"taskId":"ticket","phase":0,"checkIds":true})
	assert(pad.pending)

func verify_face(model,key:String) -> void:
	assert(model.get_meta("identity")==key)
	assert(not model.is_processing() and model.surface.render_target_update_mode!=SubViewport.UPDATE_WHEN_VISIBLE)
	var outfit:Dictionary=view.diners.guests[key].style
	assert(model.actor.active.has(Wardrobe.HEADS[int(outfit.head)]))
	assert(model.actor.active.has(Wardrobe.CASUAL_TOPS[int(outfit.top)]))
	var rig:Skeleton3D=model.actor.rig
	var point:=rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
	var lens:Camera3D=model.surface.get_camera_3d()
	var px:=lens.unproject_position(point)/Vector2(model.surface.size)
	assert(not lens.is_position_behind(point) and Rect2(.16,.1,.68,.8).has_point(px),str(px))

func present_ids(tablets:bool) -> void:
	var wire:Array=game.realtime.messages
	var round_view=game.activity_window
	var card:={"partyId":"party","seat":1.0,"number":"4F109B2EC806","today":"2026-12-27",
		"born":"2005-12-27","expires":"2027-01-03","photoKey":"party/1"}
	await ask(tablets)
	round_view.acknowledge(str(wire.size()),{"idCard":card})
	await _settle()
	var check:Card=round_view.inspection
	assert(check.is_visible_in_tree() and check.card==card)
	var labels:=check.desk.find_children("*","Label",true,false).map(func(l):return l.text)
	var holder:String=view.diners.guests["party/0"].display_name
	var printed:String=view.diners.guests["party/1"].display_name
	assert(printed in labels and holder!=printed)
	assert(Card.Appearance.visitor_name("party_test/1")==Card.Appearance.visitor_name(Card.Appearance.public_party("party_test")+"/1"))
	assert("Dec 27, 2005" in labels and "Jan 3, 2027" in labels and labels.any(func(l):return "Dec 27, 2026" in l))
	assert(Card._date("2024-02-29")=="Feb 29, 2024")
	verify_face(check.desk.find_child("Guest",true,false),"party/0")
	verify_face(check.desk.find_child("Photo",true,false),"party/1")
	game.key(KEY_N)
	assert(not station.paper and not game.notebook)
	game.key(KEY_ESCAPE)
	assert(not round_view.inspection and not pad.pending and pad.needs_ids and not game.realtime.releases)
	await _settle()
	await ask(tablets)
	round_view.acknowledge(str(wire.size()),{"idCard":card})
	await _settle()
	check=round_view.inspection
	var count:=wire.size()
	game.click(check.accept)
	game.click(check.refuse)
	game.key(KEY_ESCAPE)
	assert(check.pending and wire.size()==count+1 and wire.back()=={"taskId":"ticket","phase":0,
		"seat":1,"checkIds":true,"idNumber":card.number,"idDecision":"accept"})
	round_view.reject_input(str(wire.size()))
	assert(not round_view.inspection and not pad.pending and pad.needs_ids)
	await _settle()
	await ask(tablets)
	round_view.acknowledge(str(wire.size()),{"idCard":card})
	await _settle()
	check=round_view.inspection
	game.click(check.accept)
	var original:=check.desk
	round_view.acknowledge(str(wire.size()),{"idCard":card,"idResult":{"message":"Photo does not match. Check again."}})
	assert(check.desk==original and "Check again" in check.message.text and not check.pending)
	game.key(KEY_LEFT)
	game.key(KEY_E)
	assert(wire.back().idDecision=="refuse")
	var replacement:=card.merged({"photoKey":"party/0","number":"0E7BFDC89163"},true)
	round_view.acknowledge(str(wire.size()),{"idCard":replacement,"idResult":{"message":"Check the replacement ID."}})
	await _settle()
	verify_face(check.desk.find_child("Photo",true,false),"party/0")
	assert(check.desk.find_children("*","Label",true,false).any(func(l):return l.text==holder))
	game.click(check.accept)
	assert(wire.back().idNumber==replacement.number)
	var next:=card.merged({"seat":2,"born":"2005-12-28","number":"E202173BE2A9"},true)
	round_view.acknowledge(str(wire.size()),{"idCard":next,"idResult":{"message":"ID verified."}})
	await _settle()
	verify_face(check.desk.find_child("Guest",true,false),"party/1")
	game.click(check.refuse)
	assert(wire.back().seat==2 and wire.back().idNumber==next.number and wire.back().idDecision=="refuse")
	round_view.acknowledge(str(wire.size()),{"idsChecked":true,"idResult":{"message":"Under 21. Offer a nonalcoholic drink."}})
	assert(not round_view.inspection and not pad.pending and not pad.needs_ids and station.is_processing_input())
	assert("Under 21" in round_view.help.text)
