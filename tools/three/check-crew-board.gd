extends SceneTree
const Board=preload("res://scripts/crew_board.gd")
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Appearance=preload("res://runtime3d/appearance.gd")

var payload:={"name":"Pier","budget":20,"remaining":15,"covers":5,"seconds":210,"open":true,
	"challenge":{"record":null},"roles":[],"rivals":[{"name":"Quay","covers":3,"home":false,"share":42,"full":false}]}

func get_json(endpoint:String,receive:Callable) -> void:
	assert(endpoint=="/v1/restaurants/pier/crew")
	receive.call(true,payload,200)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
	root.gui_embed_subwindows=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size=Vector2i(3840,2160)
	root.size=Vector2i(3840,2160)
	var player:={"name":"River","npc":false,"roleId":"cook","primaryColor":"#a99653",
		"hairStyle":"short","equippedItemIds":[],"accessories":["earring-pair"]}
	var people:=[player]
	for n in ["Kai","Morgan","Ari","Parker","Jules","Theo"]:
		people.append({"name":n,"npc":true,"roleId":"cook","homeRoleId":"server" if n=="Kai" else "cook"})
	payload.roles.append({"label":"Cook","team":["River"],"working":["River"],"faces":people,"vacancies":0})
	var board:=Board.new()
	root.add_child(board)
	board.open_board(self,"pier")
	while board.pending:await process_frame
	await process_frame
	assert(not board.is_processing())
	var strip:HFlowContainer=board.grid.get_child(5)
	assert(strip.get_child_count()==people.size())
	for i in people.size():
		var p:Dictionary=people[i]
		var badge=strip.get_child(i)
		assert(badge.tooltip_text.contains(p.name) and badge.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		assert(badge._has_point(badge.size*.5) and not badge._has_point(Vector2.ZERO))
		assert(badge.position.x+badge.size.x<=strip.size.x+1. and badge.position.y+badge.size.y<=strip.size.y+1.)
		var photo=badge.photo
		assert(photo and not photo.is_processing() and photo.surface.render_target_update_mode!=SubViewport.UPDATE_WHEN_VISIBLE)
		var look:=Appearance.employee("pier"+str(p.name),p.homeRoleId) if p.npc else Appearance.account(p)
		for piece in Wardrobe.outfit(look):assert(photo.actor.active.has(piece),piece)
		var rig:Skeleton3D=photo.actor.rig
		var point:=rig.to_global(rig.get_bone_global_pose(rig.find_bone("Head")).origin)
		var lens:Camera3D=photo.surface.get_camera_3d()
		var px:=lens.unproject_position(point)/Vector2(photo.surface.size)
		assert(Rect2(.23,.15,.54,.63).has_point(px),str(px))
	assert(strip.get_child(1).tooltip_text.contains("Server"))
	for area in [Vector2i(3840,2160),Vector2i(800,450),Vector2i(1280,720)]:
		root.size=area
		root.content_scale_size=area
		for i in 4:await process_frame
		var badge=strip.get_child(0)
		assert(badge.photo.mouse_filter==Control.MOUSE_FILTER_IGNORE)
		var motion:=InputEventMouseMotion.new()
		motion.position=Vector2(board.position)+badge.get_global_rect().get_center()
		motion.global_position=motion.position
		root.push_input(motion,true)
		await process_frame
		assert(board.gui_get_hovered_control()==badge and badge.hovered)
		assert(Rect2i(Vector2i.ZERO,area).encloses(Rect2i(board.position,board.size)))
		assert(Rect2(Vector2.ZERO,Vector2(board.size)).encloses(board.get_ok_button().get_global_rect()))
		assert(board.heading.tooltip_text==board.heading.text and board.heading.mouse_filter!=Control.MOUSE_FILTER_IGNORE)
		motion.position=Vector2(board.position)+badge.global_position
		motion.global_position=motion.position
		root.push_input(motion,true)
		await process_frame
		assert(not badge.hovered)
	var portrait=strip.get_child(0).photo
	root.content_scale_size=Vector2i(1600,900)
	root.size=Vector2i(3840,2160)
	for i in 4:await process_frame
	assert(portrait.surface.size==portrait.pixels(portrait) and portrait.surface.size.x>=100,str(portrait.surface.size))
	payload.rivals[0].covers+=1
	board.refresh()
	assert(board.grid.get_child(5).get_child(0).photo==portrait and board.pending.is_empty())
	payload.roles[0].faces=[]
	payload.roles[0].vacancies=4
	board.refresh()
	assert(board.grid.get_child(5).get_child(0).text=="4 open")
	payload.open=false
	board.refresh()
	assert(board.grid.get_child(5).text=="Closed" and board.pending.is_empty())
	payload.open=true
	payload.roles[0].faces=people
	board.refresh()
	board.hide()
	await process_frame
	await process_frame
	assert(not is_instance_valid(board))
	print("PASS Crew board identity, outfits, camera framing, hover targets, wrapping, refresh and dismissal")
	quit()
