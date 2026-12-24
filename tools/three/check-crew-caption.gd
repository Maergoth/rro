extends SceneTree
## Exercise the same floor caption and spatial voice without touching a career.
const Caption=preload("res://scripts/crew_caption.gd")
const Chatter=preload("res://scripts/table_chatter.gd")

class Floor extends Control:
	var room:Dictionary
	var clear:=true
	func _reachable(where:Vector2,limit:float) -> bool:
		return clear and where.length()<=limit
	func level(_bus:String,_factor:float) -> float:return -8.

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(6.).timeout.connect(quit.bind(1))
	var hud:=Floor.new()
	root.add_child(hud)
	hud.size=Vector2(960,540)
	var caption:=Caption.new()
	hud.add_child(caption)
	var actor:=Node3D.new()
	hud.add_child(actor)
	actor.position=Vector3.RIGHT*1.3
	var worker:={"actor":actor,"intent":"coach","partner":"someone","weight":0.}
	var chatter:=Chatter.new()
	chatter.mixer=hud
	hud.room={"iso":{"coworkers":{"crew":{"slot":worker}},"chatter":chatter},"local_id":"player"}
	var state:={"serverTime":1000,"crewRequest":{"id":"one","slotId":"slot","speaker":"Erin",
		"text":"Table 8’s been waiting a while. Can you check their entree?","until":8000}}
	caption.sync(state)
	caption.update(hud,false,.1)
	assert(not caption.visible)
	worker.partner="player"
	hud.clear=false
	caption.update(hud,false,.1)
	assert(not caption.visible)
	hud.clear=true
	caption.update(hud,false,.2)
	assert(caption.visible and caption.speaker.text=="Erin" and caption.words.text.contains("Table 8"))
	await process_frame
	assert(caption.words.get_visible_line_count()==caption.words.get_line_count() and caption.words.get_visible_line_count()>0)
	hud.size=Vector2(420,540)
	await process_frame
	assert(caption.words.get_line_count()>1 and caption.words.get_visible_line_count()==caption.words.get_line_count())
	assert(caption.get_rect().end.y<hud.size.y-74. and caption.mouse_filter==Control.MOUSE_FILTER_IGNORE)
	var voice:=caption.voice
	assert(voice and voice.get_parent()==actor)
	caption.sync(state)
	assert(caption.voice==voice and caption.left<7.)
	caption.update(hud,true,.1)
	assert(not caption.visible)
	caption.sync(state)
	assert(not caption.pending)
	state.crewRequest.id="two"
	caption.sync(state)
	caption.update(hud,false,.2)
	assert(caption.visible)
	caption.update(hud,false,8.)
	assert(not caption.visible and not caption.pending)
	state.crewRequest={"id":"new","slotId":"slot","speaker":"Erin · Manager",
		"text":"Table 8 is still waiting. At the pass, choose Load tray, then Deliver food at the table.","until":8000}
	caption.sync(state)
	caption.update(hud,false,.2)
	await process_frame
	assert(caption.visible and caption.speaker.text.contains("Manager") and caption.words.text.contains("Deliver food"))
	assert(caption.words.get_line_count()==caption.words.get_visible_line_count())
	caption.sync({"serverTime":2000})
	assert(not caption.visible and not caption.pending and not caption.voice)
	hud.queue_free()
	# Allow the dummy audio mixer to release the interrupted spatial voice.
	await create_timer(.12).timeout
	print("PASS private crew caption, audibility, wall, timing, deduplication, dismissal")
	quit()
