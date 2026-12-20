extends SceneTree
## Run Godot --headless --path apps/client-godot
## --script ../../tools/three/check-greeting-handoffs.gd.
const Caption=preload("res://scripts/crew_caption.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(5.).timeout.connect(quit.bind(1))
	var hud:=Control.new()
	root.add_child(hud)
	hud.size=Vector2(480,540)
	var caption:=Caption.new()
	hud.add_child(caption)
	var first:={"partyId":"lunch","serverId":"me","tableLabel":"T8","greeterId":null,"greetedBy":null}
	var second:={"partyId":"joined","serverId":"me","tableLabel":"T12+T15+T17"}
	var outside:={"partyId":"other","serverId":"someone","tableLabel":"T3"}
	var human:={"partyId":"helper","serverId":"me","tableLabel":"T9"}
	var state:={"shift":{"id":"day","state":"open","serviceMode":"open"},"serverTime":1000,
		"presences":[{"characterId":"me","kind":"employee","roleId":"server"}],
		"hostStand":{"tables":[first,second,outside,human]}}
	caption.sync(state,"me")
	assert(not caption.pending)
	for row in [first,second,outside]:
		row.greeterId="npc/manager"
		row.greetedBy="Ivy"
	second.greeterId="npc/west"
	second.greetedBy="Jon"
	human.greeterId="guest-worker"
	human.greetedBy="Kit"
	# Hide ambient advice, preserve direct handoffs even with competing speech.
	caption.configure({"width":420.,"bottom":false,"inset":94.,"factor":1.4},true)
	state.crewRequest={"slotId":"slot","id":"coach","speaker":"Pat","text":"Need any help?","until":8000}
	var original:=state.duplicate(true)
	caption.sync(state,"me")
	assert(caption.handoffs.pending.size()==3)
	caption.update(hud,true,9.)
	assert(not caption.visible)
	caption.update(hud,false,.1)
	assert(caption.visible and caption.speaker.text=="Ivy" and not caption.voice)
	assert(caption.words.text=="I greeted Table 8 for you.")
	caption.sync(state,"me")
	caption.update(hud,false,5.)
	caption.sync(state,"me")
	caption.update(hud,false,.1)
	assert(caption.visible and caption.speaker.text=="Jon")
	assert(caption.position.y==94.)
	assert(caption.words.text=="I greeted Tables 12, 15 and 17 for you.")
	await process_frame
	assert(caption.words.get_visible_line_count()==caption.words.get_line_count())
	caption.update(hud,false,5.)
	caption.sync(state,"me")
	caption.update(hud,false,.1)
	assert(caption.visible and caption.speaker.text=="Table service")
	assert(caption.words.text=="Kit greeted Table 9 for you.")
	caption.update(hud,false,5.)
	caption.sync(state,"me")
	assert(not caption.pending and state==original)
	# A new visit at the same table gets its own line, but a reconnect,
	# reassignment, stale queue or departure cancels the pending message.
	for change in ["reconnect","reassign","section","depart","stale","role","shift"]:
		first={"partyId":change,"serverId":"me","tableLabel":"T8"}
		state.hostStand.tables=[first]
		caption.sync(state,"me")
		first.greeterId="npc/west"
		first.greetedBy="Jon"
		caption.sync(state,"me")
		assert(caption.pending.partyId==change)
		match change:
			"reconnect":caption.reset()
			"reassign":first.serverId="someone"
			"section":state.hostStand.floorTables=[{"partyId":change,"label":"T8","serverId":"someone"}]
			"depart":state.hostStand.tables=[]
			"stale":state.serverTime+=31000
			"role":state.presences[0].roleId="cook"
			"shift":state.shift.id="night"
		caption.sync(state,"me")
		assert(not caption.pending and not caption.visible)
		state.presences[0].roleId="server"
		first.serverId="me"
		caption.sync(state,"me")
		assert(not caption.pending)
	hud.queue_free()
	await process_frame
	print("PASS NPC and player handoffs, recipient, joined tables, queue, duplicates, reconnect and reassignment")
	quit()
