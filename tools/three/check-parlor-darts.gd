extends SceneTree
const Darts=preload("res://scripts/parlor_darts.gd")
const Board=preload("res://scripts/parlor_dartboard.gd")
const OUT="res://../../run/diagnostics/dec17/"

func _initialize() -> void:
	run.call_deferred()

func picture(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	var dest:=ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dest)
	assert(root.get_texture().get_image().save_png(dest+"darts-"+label+".png")==OK)

func mouse(game,point:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=point
	e.pressed=down
	game._gui_input(e)

func throw_at(game,point:Vector2) -> void:
	mouse(game,point,true)
	assert(game.phase==Darts.WINDUP)
	game._process(.58/.93)
	game.reticle=point
	mouse(game,point,false)
	assert(game.phase==Darts.FLIGHT)
	game._process(.3)

func run() -> void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size=Vector2i(1280,720)
	var game:=Darts.new()
	root.add_child(game)
	game.set_process(false)
	assert(Board.bed(Board.CENTER)==125 and Board.bed(Board.CENTER+Vector2(15,0))==25)
	for i in 20:
		var angle:=Board.GAP*i-PI*.5
		for ring in [[63.,0],[103.,200],[147.,0],[166.,100],[172.,-1]]:
			var id:=Board.bed(Board.ring_point(angle,ring[0]*Board.MM))
			assert(id==(0 if ring[1]<0 else Board.BEDS[i]+ring[1]))
			assert(Board.score(id)==(0 if ring[1]<0 else Board.BEDS[i]*(1+floori(ring[1]/100.))))
	assert(Darts.checkout(170,3)=="T20  ›  T20  ›  Bull")
	assert(Darts.checkout(169,3)=="" and Darts.checkout(50,1)=="Bull")
	assert(Darts.drop(.2)>100. and Darts.drop(.58)==0. and Darts.drop(.96)< -100.)
	for cue in ["throw","hit","miss","win","bust"]:assert(Darts.make_cue(cue).data.size()>2048)
	await picture("open")
	var treble:=Board.ring_point(-PI*.5,103.*Board.MM)
	var double:=Board.ring_point(-PI*.5,166.*Board.MM)
	var pair:=Darts.PAIR.get_center()
	mouse(game,pair,true)
	assert(game.duo and game.phase==Darts.AIM)
	throw_at(game,treble)
	assert(game.scores==[241,301] and game.hits==[220])
	mouse(game,double,true)
	game._process(.58/.93)
	await picture("game")
	var visitor:=Darts.new()
	visitor.watching=true
	root.add_child(visitor)
	visitor.set_process(false)
	game.visible=false
	visitor.accept_state(JSON.parse_string(JSON.stringify(game.pack_state())))
	visitor._process(.18)
	assert(visitor.hits==[220] and visitor.scores==game.scores)
	var snapshot:=visitor.pack_state()
	mouse(visitor,Board.CENTER,false)
	visitor.accept_state([1,2,3])
	visitor.accept_state(snapshot+[1,2])
	assert(visitor.pack_state()==snapshot)
	var p:=visitor.reticle
	game.reticle=Board.CENTER
	visitor.accept_state(game.pack_state())
	visitor._process(.08)
	assert(visitor.reticle.distance_to(p)>60. and visitor.reticle.distance_to(Board.CENTER)>60.)
	game.cancel_throw()
	assert(game.phase==Darts.AIM and game.scores[0]==241)
	game.visible=true
	visitor.visible=false
	throw_at(game,treble)
	throw_at(game,treble)
	assert(game.scores==[121,301] and game.phase==Darts.TURN and game.darts==[3,0])
	assert(JSON.stringify(game.pack_state()).length()<2000 and game.pack_state().size()==26)
	game.advance()
	assert(game.turn==1 and game.round_no==1 and game.hits.is_empty())
	game.scores[1]=101
	game.begin_turn()
	throw_at(game,treble)
	throw_at(game,double)
	assert(game.phase==Darts.BUST and game.scores[1]==101)
	game.advance()
	assert(game.turn==0 and game.round_no==2)
	game.scores[0]=60
	game.begin_turn()
	throw_at(game,treble)
	assert(game.phase==Darts.BUST and game.scores[0]==60)
	game.advance()
	game.scores[1]=40
	game.begin_turn()
	throw_at(game,double)
	assert(game.phase==Darts.WON and game.scores==[60,0])
	await picture("finish")
	game.advance()
	assert(game.scores==[301,301] and game.darts==[0,0])
	game.scores[0]=50
	game.begin_turn()
	throw_at(game,Board.CENTER)
	assert(game.phase==Darts.WON)
	game.restart(false)
	throw_at(game,Board.CENTER+Vector2(275,0))
	assert(game.scores[0]==301 and game.hits==[0])
	var elapsed:=Time.get_ticks_usec()
	for i in 10000:game._process(1./60.)
	print("DARTS_OK 10000 idle steps in ",Time.get_ticks_usec()-elapsed," us.")
	quit()
