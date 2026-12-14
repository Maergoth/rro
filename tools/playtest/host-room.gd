extends SceneTree
const UI=preload("res://scripts/atlas_ui.gd")
var room:=preload("res://scripts/iso_room.gd").new()
var path:String

func _initialize() -> void:
	run.call_deferred()

func save(title:String,angle:float,zoom:float,focus:Vector3) -> void:
	room.angle=angle
	room.zoom=zoom
	room.pan=focus-Vector3(room.map_size.x*.5,room.focus.y,room.map_size.y*.5)
	room.refresh_camera()
	for i in 5:
		room._process(.016)
		await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(path.path_join(title+".png"))==OK)

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	path=args[1]
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var page:=Control.new()
	root.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.playable=true
	UI.place(page,room,Rect2(0,0,1600,900))
	room.set_process(false)
	room.update_snapshot(data.start)
	assert(room.dressing.has_node("Restroom/HandSink"))
	assert(room.dressing.has_node("Restroom/Toilet"))
	for i in 50:room.diners.animate(room,.05)
	for g in room.diners.guests.values():assert(not g.table and not g.plate)
	room.update_snapshot(data.seated)
	for i in 520:room.diners.animate(room,.05)
	var used:=[]
	for g in room.diners.guests.values():
		if g.get("queued"):continue
		assert(g.sit==1.)
		assert([g.table,g.seat] not in used)
		used.append([g.table,g.seat])
	assert(used.size()==16)
	await save("joined",-PI*.25,.68,Vector3(5.5,1.,3.95))
	await save("restroom",-PI*.21,.29,Vector3(8.,1.04,1.3))
	await save("access",-PI*.75,.31,Vector3(8.,1.04,1.6))
	await save("kitchen",PI*.25,.37,Vector3(8.,.77,2.3))
	var lead:Dictionary=data.seated.presences[0]
	lead.x=6.6
	lead.y=10.4
	lead.directionX=0.
	lead.directionY=1.
	var worker:Dictionary=room.actors[lead.characterId]
	data.seated.busTubs=[{"workerId":lead.characterId,"pieces":6}]
	room.update_snapshot(data.seated)
	for i in 65:room._process(.04)
	assert(worker.has("tub") and worker.tub.visible)
	await save("carrying",PI*.23,.186,Vector3(3.3,.91,5.2))
	data.seated.busTubs=[]
	room.update_snapshot(data.seated)
	assert(not worker.has("tub"))
	print("Verified 16 diners in 16 physical seats, joined aisle and restroom models.")
	quit()
