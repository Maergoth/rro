extends SceneTree
## Optional hardware-free integration probe, run by tests/local-guest.test.mjs.
const Voice=preload("res://scripts/guest_voice.gd")
const Floor=preload("res://scripts/floor_games.gd")
const Table=preload("res://scripts/table_service.gd")

func _initialize() -> void:
	create_timer(22.).timeout.connect(func():quit(1))
	run.call_deferred()

func readers(board:Control) -> Array:
	return board.get_children().filter(func(child):return child is Voice)

func run() -> void:
	var bank:=FileAccess.open(OS.get_environment(Voice.LOCAL_BANK),FileAccess.READ)
	var size:=bank.get_32()
	var index:Dictionary=JSON.parse_string(bank.get_buffer(size).get_string_from_utf8())
	var count:=0
	for row in index.values():
		var takes:=[[row[1],row[2]]]
		if row.size()>5:takes.append_array(row[5])
		for span in takes:
			var clip:=Voice.decode_take(bank,4+size,span)
			assert(clip and absf(clip.get_length()*1000.-row[3])<2.)
			count+=1
	bank.close()

	var payload:Dictionary=JSON.parse_string(OS.get_environment("RRO_CHECK_LOCAL_ORDER"))
	var order:Dictionary=payload.conversation
	var station:=Floor.new()
	root.add_child(station)
	station.setup({"kind":"order","conversation":order},0)
	var pad=station.conversation
	var voice:Voice=pad.speaker
	assert(voice and voice.voice_id=="local" and voice.pitch_scale==1.)
	assert(voice.tracks.size()==order.phraseGaps.size())
	assert(voice.word_starts.size()==pad.spoken.size())
	for i in voice.tracks.size():
		var next:float=voice.starts[i+1] if i+1<voice.starts.size() else order.readMs-370.
		assert(absf(next-voice.starts[i]-voice.tracks[i].get_length()*1000.-order.phraseGaps[i])<2.)
	while not voice.playing:await process_frame
	# The server can start entering the order while the guest is speaking.
	assert(pad.listening and not pad.choices.is_empty() and pad.choices[0].is_visible_in_tree())
	var drink_count:int=pad.menu.filter(func(row):return row.category=="drinks").size()
	assert(pad.choices.size()==drink_count)
	pad.choices[0].pressed.emit()
	var selected:int=pad.item
	assert(selected>=0)
	while pad.listening:await process_frame
	assert(pad.choices.size()==drink_count and pad.item==selected and not pad.speaker)
	station.free()

	var board:=Table.new()
	root.add_child(board)
	board.set_meta("party_id",payload.party)
	var seat:=int(order.speaker.seat)
	var service:={"stage":"checkback","seats":[seat,seat%4+1],"guests":4,"main":"House burger"}
	board.setup({"service":service,"sequence":[0,1],"recipe":{"name":"House burger","drink":"Cola"}},0)
	var guests:=readers(board)
	assert(guests.size()==2 and guests[0].voice_id=="local" and guests[1].voice_id in Voice.CAST)
	board.free()

	var drill:=Floor.new()
	root.add_child(drill)
	drill.setup({"kind":"order","seed":2,"variant":0,"target":0,
		"recipe":{"orderPart":"drink","drink":"Cola","options":["Cola"],"optionIds":["soda"]}},2)
	assert(readers(drill)[0].voice_id=="local")
	drill.free()

	OS.unset_environment(Voice.LOCAL_BANK)
	var fallback:=Voice.new()
	root.add_child(fallback)
	assert(fallback.prepare(order) and fallback.voice_id==order.stockVoice)
	fallback.free()
	await process_frame
	print("Local guest verified across %d takes, live order, seat continuity, practice and fallback."%count)
	quit()
