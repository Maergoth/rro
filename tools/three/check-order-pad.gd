extends SceneTree
## Standalone live-order interaction check. No account or server required.
const Games=preload("res://scripts/floor_games.gd")
const Look=preload("res://runtime3d/appearance.gd")
const Speech=preload("res://scripts/guest_voice.gd")
var station
var pad
var replies: Array=[]
var parent:=Control.new()

func _initialize() -> void:
	run.call_deferred()

func present(part: String,stamp: Dictionary) -> void:
	if station:station.free()
	var data:={"part":part,"table":"Table 8","clue":"","reaction":"They light up.","tone":"Playful",
		"readMs":1820,"laughAtMs":0,"laughWindowMs":1200,"seen":false,"modifiers":[]}
	data.merge(stamp,true)
	replies.clear()
	station=Games.new()
	parent.add_child(station)
	station.size=Vector2(960,460)
	station.guest_style=Look.DEFAULT.duplicate()
	station.guest_style.merge({"head":14,"tone":6,"hair":14,"hair_primary":"231f28","primary":"db7049","top":1,"earrings":false},true)
	station.played.connect(func(values: Array):replies.append(values))
	station.setup({"kind":"order","conversation":data},0)
	pad=station.conversation

func shot(key: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	assert(root.get_texture().get_image().save_png(dir.path_join("career-order-"+key+".png"))==OK)

func wait_until(test: Callable) -> bool:
	var limit:=Time.get_ticks_msec()+4200
	while not test.call() and Time.get_ticks_msec()<limit:await process_frame
	if test.call():return true
	push_error("Order pad did not advance")
	quit(1)
	return false

func one_step(part: String,names: Array,ids: Array) -> void:
	var choice:=names.size()-1
	present(part,{"line":str(names[choice])+", please.","choices":names,"ids":ids,"readMs":1520})
	assert(pad.choices.is_empty() and pad.listening)
	if not await wait_until(func():return not pad.choices.is_empty()):return
	assert(pad.choices.size()==names.size() and pad.modifiers.is_empty() and pad.spoken.is_empty())
	pad.choices[choice].pressed.emit()
	if choice>0:await shot(part)
	pad.send.pressed.emit()
	assert(replies==[[choice,-1,-1]])

func check_audio() -> void:
	for voice in Speech.CAST:
		var line:=Speech.new()
		root.add_child(line)
		var data:={"voice":voice,"table":"Table 4","readMs":4630,
			"line":"Um… House burger… wait, make that Butter-basted steak, medium rare."}
		assert(line.prepare(data))
		assert(line.voice_id==voice and line.tracks.size()==5)
		assert(line.word_starts.size()==10 and line.word_starts[-1]<data.readMs)
		for i in line.tracks.size():
			assert(line.tracks[i].get_length()>.1)
			line.at_time(ceili(line.starts[i]))
			assert(line.playing and line.cursor==i+1)
		line.free()
		var joined:=Speech.new()
		root.add_child(joined)
		assert(joined.prepare({"line":"Just the cola, please.","voice":voice,"readMs":4000,"phraseGaps":[60,60,1000,0]}))
		assert(joined.tracks.size()==4 and joined.word_starts.size()==4)
		assert(absf(joined.starts[2]-joined.starts[1]-joined.tracks[1].get_length()*1000.-60.)<2.)
		joined.free()
		var seen:=Speech.new()
		data.seen=true
		assert(not seen.prepare(data))
		seen.free()
	print("Six local voices, bridges, correction, modifiers and no replay verified.")

func run() -> void:
	check_audio()
	root.content_scale_size=Vector2i(960,460)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(parent)
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	RenderingServer.set_default_clear_color(Color("fbfeff"))
	present("tone",{"choices":["Warm","Playful","Direct","Formal"],"reaction":"","tone":"",
		"clue":"They start with a terrible pun and wait for your reaction."})
	assert(pad.choices.size()==4)
	await create_timer(.35).timeout
	await shot("tone")
	pad.choices[1].pressed.emit()
	assert(replies==[[1,-1,-1]])
	present("main",{"line":"I should’ve looked at the menu sooner. Could I have the butter-basted steak, medium rare, garlic butter, peppercorn sauce on the side, if that’s possible?",
		"voice":"m2","choices":["Butter-basted steak"],"ids":["special"],"readMs":22000})
	assert(pad.speaker and pad.spoken.size()>20)
	for label in pad.spoken:
		assert(label.position.y>=61 and label.position.y+label.size.y<272)
	var seats:=[{"seat":1,"label":"Seat 1","color":"#c47132"},{"seat":2,"label":"Seat 2","color":"#437cc4"},{"seat":3,"label":"Seat 3","color":"#3c9861"}]
	var drink:={"line":"Berry cooler. I’m sharing. With myself.","choices":["Plain soda","Orange fizz","Lime soda","Berry cooler","Sunset cocktail"],
		"voice":"f2","speaker":seats[1],"diners":seats,
		"ids":["soda","orange","lime","berry","sunset"],"readMs":3020,"laughAtMs":3100}
	present("drink",drink)
	assert(pad.quote.text==pad.order.reaction and pad.choices.is_empty())
	if not await wait_until(func():return pad.listening):return
	assert(pad.quote.text=="" and pad.choices.is_empty() and pad.spoken.size()==6)
	if not await wait_until(func():return pad.spoken[0].modulate.a>.85 and pad.spoken[0].visible):return
	assert(pad.speaker and pad.speaker.voice_id=="f2" and pad.speaker.playing)
	assert(pad.spoken[0].text=="“Berry" and pad.spoken[1].text=="")
	if not await wait_until(func():return pad.spoken[1].visible and pad.spoken[1].modulate.a>.85):return
	assert(pad.spoken[0].visible and pad.spoken[1].text=="cooler." and pad.spoken[2].text=="")
	await shot("listen")
	if not await wait_until(func():return pad.spoken[2].visible):return
	assert(pad.spoken[0].text=="" and not pad.spoken[0].visible and pad.choices.is_empty())
	if not await wait_until(func():return pad.spoken[-1].visible and pad.spoken[-1].modulate.a>.95):return
	assert(pad.spoken[-1].text=="myself.”" and pad.choices.is_empty())
	if not await wait_until(func():return pad.laugh.visible):return
	assert(pad.spoken.is_empty() and pad.words.is_empty() and not pad.speaker)
	assert(pad.choices.size()==5 and pad.send.disabled)
	await shot("laugh")
	var space:=InputEventKey.new()
	space.pressed=true
	space.keycode=KEY_SPACE
	root.push_input(space)
	assert(pad.laugh_ms>=3100 and pad.laugh_ms<4300 and not pad.laugh.visible)
	pad.choices[3].pressed.emit()
	pad.send.pressed.emit()
	pad.send.pressed.emit()
	assert(replies==[[3,-1,pad.laugh_ms]])
	await one_step("starter",["Grilled tomato","Garden salad"],["tomato","garden"])
	var main:={"line":"House burger… wait, make that Butter-basted steak, medium rare.","choices":["House burger","Butter-basted steak","Onion steak"],
		"ids":["house","special","tasting"],"modifiers":["Rare","Medium rare","Medium","Medium well","Well done"],"reaction":"They look away.","readMs":3620}
	present("main",main)
	assert(pad.listening and pad.choices.is_empty())
	if not await wait_until(func():return pad.choices.size()==3):return
	pad.choices[1].pressed.emit()
	assert(pad.send.disabled and pad.modifiers.size()==5)
	pad.modifiers[3].pressed.emit()
	pad.modifiers[1].pressed.emit()
	assert(not pad.send.disabled)
	await shot("finish")
	pad.send.pressed.emit()
	assert(replies==[[1,1,-1]])
	main.merge({"seen":true,"modifiers":["Bacon","No tomato"],"prompt":"Which topping did they ask for?","laughAtMs":500},true)
	present("main",main)
	assert(not is_instance_valid(pad.quote) and pad.choices.size()==3 and pad.modifiers.size()==2)
	pad.laugh.pressed.emit()
	assert(pad.laugh_ms==-1)
	pad.modifiers[1].pressed.emit()
	assert(pad.send.disabled)
	pad.choices[2].pressed.emit()
	pad.send.pressed.emit()
	assert(replies==[[2,1,-1]])
	present("side",{"line":"Roasted potatoes, please.","reaction":"They nod politely.","laughAtMs":825,
		"choices":["Fries","Side salad","Roasted potatoes","Seasonal vegetables"],"ids":["fries","salad","potatoes","vegetables"]})
	assert(pad.choices.is_empty())
	if not await wait_until(func():return pad.laugh.visible):return
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	click.position=pad.laugh.get_global_rect().get_center()
	root.push_input(click,true)
	click.pressed=false
	root.push_input(click,true)
	if not await wait_until(func():return pad.choices.size()==4):return
	pad.choices[2].pressed.emit()
	await shot("side")
	pad.send.pressed.emit()
	assert(replies==[[2,-1,pad.laugh_ms]] and pad.laugh_ms>=825)
	# A second drink is equally valid at dinner or after dessert. The
	# same tone carries through without a second greeting.
	await one_step("refill",["Orange fizz","Lime soda"],["orange","lime"])
	await one_step("dessert",["Chocolate cake","Berry sundae"],["cake","sundae"])
	await one_step("refill",["Plain soda"],["soda"])
	# A missed or skipped cue cannot hold up a valid request.
	main.merge({"seen":false,"readMs":650,"laughAtMs":80,"laughWindowMs":320},true)
	present("main",main)
	if not await wait_until(func():return pad.choices.size()==3):return
	pad.laugh.pressed.emit()
	pad.choices[1].pressed.emit()
	pad.modifiers[0].pressed.emit()
	pad.send.pressed.emit()
	assert(replies==[[1,0,-1]])
	station.free()
	station=Games.new()
	parent.add_child(station)
	station.setup({"kind":"order","seed":1,"variant":0,"target":1,"recipe":{"orderPart":"drink","cut":"burger",
		"side":"fries","drink":"Orange fizz","options":["Plain soda","Orange fizz"],"optionIds":["soda","orange"]}},0)
	assert(not station.conversation and station.buttons.size()==2 and station.demand.text.contains("orange fizz"))
	station.free()
	station=Games.new()
	parent.add_child(station)
	station.setup({"kind":"order","seed":1,"variant":0,"target":1,"recipe":{"orderPart":"side","cut":"burger","name":"House burger",
		"side":"Side salad","options":["Fries","Side salad"],"optionIds":["fries","salad"]}},1)
	assert(not station.conversation and station.buttons.size()==2 and station.demand.text.contains("side salad"))
	assert(station.buttons[1].get_child(-1).dish=="salad")
	print("Greeting, word fades, laugh by Space and click, finish and topping edits, replay, starter, sides, dessert, two refills and practice passed.")
	parent.free()
	await process_frame
	quit()
