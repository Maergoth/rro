extends SceneTree
## No renderer, synthetic input sent directly to the control. Test the
## first-person projection around a booth joined to a two-top.
class Appearance:
	const SKIN=["b89576"]
	func account(_actor) -> Dictionary:
		return {"tone":0,"primary":"123abc","secondary":"d4d4df","apron":2}

func _initialize() -> void:
	run.call_deferred()

func drag(screen,from:Vector2,to:Vector2) -> void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=from if down else to
		screen._gui_input(event)

func run() -> void:
	for i in 8:
		var screen:=preload("res://scripts/table_delivery.gd").new()
		root.add_child(screen)
		screen._right=Vector2.RIGHT.rotated(i*PI/4.)
		for seat in range(1,7):
			var front:=seat%2==0
			var chair:=Transform3D(Basis(Vector3.UP,PI if front else 0.),Vector3((seat-1)/2*.54,0,.68 if front else -.68))
			screen._chairs[seat]={"at":chair,"reach":.4,"look":{"skin":"a57856"}}
			screen.guests.append({"seat":seat})
		assert(screen._seat_map())
		for seat in range(1,7):
			assert(screen._at(screen.mat(seat))==seat)
			assert(screen._at(screen.by_seat[seat].face)==seat)
			assert(screen.by_seat[seat].person.skin=="a57856")
		if i==0:assert(screen.mat(1).x<screen.mat(5).x)
		if i==4:assert(screen.mat(1).x>screen.mat(5).x)
		screen.food=[{"kind":"drink","id":"root-beer","label":"Root beer"}]
		screen.carry=Button.new()
		screen.add_child(screen.carry)
		screen.placements.assign([0])
		var receipts:=[]
		screen.played.connect(func(placed):receipts.append(placed))
		drag(screen,screen.source_at(0),Vector2(0,0))
		assert(not receipts and screen.placements==[0])
		drag(screen,screen.source_at(0),screen.mat(5))
		drag(screen,screen.source_at(0),screen.mat(3))
		assert(receipts==[[5]])
		screen.free()
	var board:=preload("res://scripts/kitchen_games.gd").new()
	root.add_child(board)
	board.setup({"seed":1,"variant":0,"kind":"prep","ingredients":[1,2],"sequence":[0,1,2,3]},0)
	assert(board.guide_age==0.)
	board._process(2.)
	assert(not board.is_processing())
	drag(board,Vector2(8,8),Vector2(8,8))
	assert(not board.cuts)
	drag(board,Vector2(8,8),Vector2(15,8))
	assert(board.guide_age==0. and board.cuts.size()==1)
	drag(board,Vector2(760,230),Vector2(619,172))
	assert(board._picks.size()==66 and board._done)
	board.free()
	var wash:=preload("res://scripts/hand_wash.gd").new()
	var lens:=Camera3D.new()
	root.add_child(lens)
	var view:={"lens":lens,"appearance":Appearance.new(),"serving_trays":preload("res://scripts/service_props.gd").new()}
	assert(not wash.sync({"serverTime":1000,"hygiene":{"washingUntil":6000}}))
	wash.animate({"local_actor":{}},view)
	assert(wash.rig.visible and wash.palms.size()==2)
	assert(wash.sync({"serverTime":3500,"hygiene":{"washingUntil":0}}))
	assert(not wash.rig.visible)
	wash.sync({"serverTime":6000,"hygiene":{"washingUntil":11000}})
	assert(not wash.sync({"serverTime":11000,"hygiene":{"washingUntil":0}}))
	lens.free()
	print("Eight approach angles, root beer handoffs, fading prep cuts and interrupted hand washing passed")
	quit()
