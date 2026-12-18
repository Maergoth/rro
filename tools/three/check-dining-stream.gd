extends SceneTree

const Client=preload("res://scripts/realtime_client.gd")

func _initialize() -> void:
	var c=Client.new()
	c.subscribed_shift_id="house"
	var first={"layout":{"width":2,"crewPositions":[1]},"presences":[{"characterId":"g","x":1},{"characterId":"s","poseKey":9,"x":2,"name":"Mai","movePath":[1]}]}
	c._restore_layout(first)
	c._restore_people(first)
	var seen:=[]
	c.look_received.connect(func(id,angles):seen.append([id,angles]))
	c._poses([9.,12100.,-5200.,987.,1.,1.])
	assert(seen.size()==1 and seen[0][0]=="s" and seen[0][1].is_equal_approx(Vector2(1.21,-.52)))
	var room:={"type":"dining","data":{"shift":{"id":"house"},"serverTime":9001,
		"liveLayout":{},"rosterRemoved":[],"presences":[{"poseKey":9,"x":4}],
		"parties":[{"id":"other"},{"id":"my","order":{}}],"tasks":[{"id":"tray"}]}}
	var packet=Client.Packet.new(JSON.stringify(room).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	packet.decode()
	assert(packet.valid)
	var data:Dictionary=packet.message.data
	var patch:={"type":"diner","shiftId":"house","serverTime":9001,"data":{"parties":[{"id":"my","order":{"drink":"tea"}}],
		"tasks":[{"id":"request"}],"visit":{"balance":200},"social":{"mutedIds":["muted"]}}}
	assert(not c._merge_dining(data,patch.merged({"shiftId":"different"},true)))
	assert(not c._merge_dining(data,patch.merged({"serverTime":9000},true)))
	assert(c._merge_dining(data,patch))
	c._restore_layout(data)
	c._restore_people(data)
	assert(data.visit.balance==200 and data.social.mutedIds==["muted"])
	assert(data.parties.size()==2 and data.parties[1].order.drink=="tea" and data.tasks.size()==2)
	assert(data.layout.width==2 and not data.layout.has("crewPositions"))
	assert(data.presences.size()==2 and data.presences[1].x==4 and first.presences[1].x==2)
	assert(data.presences[1].name=="Mai" and not data.presences[1].has("movePath") and first.presences[1].movePath==[1])
	var departed={"presences":[],"rosterRemoved":["s"]}
	c._restore_people(departed)
	c._poses([9,5000,5000])
	assert(seen.size()==1)
	assert(not c._restore_people({"presences":[{"poseKey":9,"x":2}],"rosterRemoved":[]}))
	assert(departed.presences.size()==1 and departed.presences[0].characterId=="g")
	var full={"presences":[{"characterId":"new"}]}
	c._restore_people(full)
	assert(c.roster.has("new") and c.roster.size()==1)
	var base:={"shift":{"id":"house"},"serverTime":9001,"generation":5,
		"parties":[{"id":"my","order":{}},{"id":"other"}],"tasks":[],"dutySlots":[{"id":"s"}]}
	assert(c._merge_dining(base,patch))
	assert(base.parties[0].order.drink=="tea")
	var delta:={"shift":{"id":"house"},"serverTime":9002,"base":5,"generation":6,
		"parties":[null,{"id":"fresh"}],"tasks":[],"dutySlots":[null]}
	var empty:={"shiftId":"house","serverTime":9002,"data":{"parties":[],"tasks":[]}}
	assert(not c._merge_dining(delta.merged({"base":4},true),empty))
	assert(c._merge_dining(delta,empty))
	assert(delta.parties[0].order.is_empty() and delta.parties[1].id=="fresh")
	assert(delta.dutySlots[0].id=="s" and not delta.has("social") and not delta.has("visit"))
	assert(base.parties[0].order.drink=="tea" and base.parties[1].id=="other")
	var quote:={"partyId":"A","menu":[{"id":"tea","priceCents":250}],"balance":500,"stage":"drink"}
	var personal:={"shiftId":"house","serverTime":9002,"data":{"parties":[],"tasks":[],"visit":quote}}
	var fresh:={"shift":{"id":"house"},"serverTime":9002,"parties":[],"tasks":[]}
	assert(c._merge_dining(fresh.duplicate(),personal))
	personal.data.visit={"partyId":"B","reuseMenu":true}
	assert(not c._merge_dining(fresh.duplicate(),personal))
	personal.data.visit={"partyId":"A","reuseMenu":true,"balance":250,"stage":"waiting"}
	assert(c._merge_dining(fresh,personal))
	assert(fresh.visit.menu==quote.menu and fresh.visit.balance==250 and fresh.visit.stage=="waiting")
	assert(not fresh.visit.has("reuseMenu"))
	c.subscribe("house")
	assert(c.dining_rows.is_empty() and c.visit_menu.is_empty())
	personal.data.visit={"partyId":"A","reuseMenu":true}
	assert(not c._merge_dining(fresh,personal))
	c.free()
	print("Dining stream passed • gzip, roster baseline, move, departure, private party, stale pair, resync")
	quit()
