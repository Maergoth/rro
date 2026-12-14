extends SceneTree
## Run headless with --audio-driver Dummy. Exercises the installed cast only.
const Voice=preload("res://scripts/guest_voice.gd")
const Floor=preload("res://scripts/floor_games.gd")
const Table=preload("res://scripts/table_service.gd")

func _initialize() -> void:
	create_timer(14.).timeout.connect(func():quit(1))
	run.call_deferred()

func readers(board:Control) -> Array:
	return board.get_children().filter(func(child):return child is Voice)

func task(stage:String,sequence:Array,extra:Dictionary={}) -> Control:
	var board:=Table.new()
	root.add_child(board)
	board.set_meta("party_id","voice-probe")
	var service:={"stage":stage,"seats":[1,2],"main":"House burger","guests":16,"checkCents":8320}
	board.setup({"service":service.merged(extra,true),"sequence":sequence,
		"recipe":{"name":"House burger","drink":"Cola"}},0)
	return board

func run() -> void:
	# Each tablemate gets the same voice as their order, once per request.
	var board:=task("checkback",[0,2])
	var people:=readers(board)
	assert(people.size()==2 and people[0].voice_id=="f2" and people[1].voice_id=="m3")
	assert(people[0].tracks.size()==1 and people[1].tracks.size()==1)
	while people[0].cursor==0:await process_frame
	assert(people[0].playing and people[1].cursor==0)
	board.queue_redraw()
	assert(readers(board)==people)
	while people[1].cursor==0:await process_frame
	assert(not is_instance_valid(people[0]) and people[1].playing)
	board.hide()
	assert(not people[1].playing)
	board.show()
	await process_frame
	assert(readers(board).is_empty())
	board.free()
	for count in range(1,17):
		board=task("payment",[count,count%2])
		assert(readers(board).size()==1)
		assert(readers(board)[0].tracks.size()==(3 if count==1 else 5))
		board.free()
	board=task("payment",[1,7,10,1],{"checks":[{"from":1,"to":1},{"from":2,"to":7},
		{"from":8,"to":10},{"from":11,"to":16}]})
	assert(board.message.contains("11–16") and readers(board)[0].tracks.size()==12)
	board.free()
	for choice in [[1,0],[1,1],[2,0],[2,1]]:
		board=task("dessert",choice)
		assert(readers(board).size()==1 and readers(board)[0].tracks.size()==3)
		board.free()
	for index in 3:
		var drill:=Floor.new()
		root.add_child(drill)
		drill.setup({"kind":"order","seed":index,"variant":0,"target":0},0)
		assert(readers(drill).size()==1 and readers(drill)[0].tracks.size()==1)
		drill.free()
		var old:=Floor.new()
		root.add_child(old)
		old.setup({"kind":"order","seed":index,"variant":0,"target":0,
			"recipe":{"side":["Tomato","Herb butter","Caramelized onion"][index]}},1)
		assert(readers(old).size()==1 and readers(old)[0].tracks.size()==4)
		old.free()
	for drink in ["Espresso","Cola","Still water"]:
		var station:=Floor.new()
		root.add_child(station)
		station.setup({"kind":"order","seed":2,"variant":0,"target":0,
			"recipe":{"orderPart":"drink","drink":drink,"options":[drink],"optionIds":["soda"]}},2)
		var article:String={"Espresso":"an","Cola":"a","Still water":"some"}[drink]
		assert(station.demand.text.contains("have "+article+" "+drink.to_lower()))
		var reader=readers(station)[0]
		assert(reader.tracks.size()==4)
		assert(absf(reader.starts[2]-reader.starts[1]-reader.tracks[1].get_length()*1000.-60.)<2.)
		station.played.emit([0])
		assert(reader.is_queued_for_deletion())
		station.free()
	var panel:=Table.new()
	root.add_child(panel)
	panel.setup({"seating":{"guests":2,"capacity":2,"table":"T1"}},0)
	assert(readers(panel).size()==1)
	assert(Voice.request(panel,"Unrecorded special",1)==0)
	assert(Voice.request(panel,"What can I get you?",1)==0)
	assert(readers(panel).size()==1)
	panel.free()
	print("Guest requests verified across checkback, receipts, seat splits, clearing, drinks and seating.")
	quit()
