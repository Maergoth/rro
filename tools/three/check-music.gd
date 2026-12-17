extends "res://../../tools/three/check-office-sections.gd"

const Ticker=preload("res://scripts/now_playing.gd")
const Mixer=preload("res://scripts/sound.gd")
const Records=preload("res://scripts/soundtrack.gd")

func shot(title:String) -> void:
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args():return
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(title+".png"))==OK)

func run() -> void:
	create_timer(13.).timeout.connect(quit.bind(1))
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.add_child(desk)
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var speaker:=Mixer.new()
	var songs:=[]
	speaker.track_changed.connect(func(t,g):songs.append([t,g]))
	desk.add_child(speaker)
	data=data.merged({"canSetPlaylist":true,"playlist":"mix"})
	Office.open(desk)
	pc=desk.menu_window
	desk.respond.call(true,data,200)
	await process_frame
	await click(pc.frame.get_node("PageMusic").get_global_rect().get_center())
	await process_frame
	assert(pc.body.get_node("MusicMix").disabled)
	assert(Records.count(7)==100)
	speaker.set_playlist("mix")
	assert(songs.size()==1)
	for name in ["Rock","Ambient","Off","Folk","Mix"]:
		var button=pc.body.get_node("Music"+name)
		assert(not button.disabled)
		await click(button.get_global_rect().get_center())
		assert(desk.sent.back().action=="playlist" and desk.sent.back().playlist==name.to_lower())
		data.playlist=name.to_lower()
		desk.respond.call(true,data,200)
		speaker.set_playlist(data.playlist)
		await process_frame
		assert(pc.body.get_node("Music"+name).disabled)
		if name=="Rock":
			assert(songs.back()[1]=="Rock")
			await shot("office-music")
	assert(songs.back()[0]!="")
	data.canSetPlaylist=false
	await refresh(data)
	assert(pc.body.get_node("MusicJazz").disabled)
	pc.close()
	await process_frame
	var title:=Office.UI.text(desk,Rect2(42,22,318,48),"Destination",19,Color.WHITE)
	var item:=Ticker.new()
	item.display(desk,title,songs.back()[0],songs.back()[1])
	assert(title.self_modulate.a==0.)
	item.animation.custom_step(.6)
	await shot("music-header")
	item.stop()
	assert(title.self_modulate.a==1.)
	item=Ticker.new()
	item.display(desk,null,"Through the Golden Valley","Folk")
	item.animation.custom_step(.62)
	await shot("music-floating")
	item.animation.custom_step(9.)
	await process_frame
	assert(not is_instance_valid(item))
	speaker.set_playlist("")
	desk.queue_free()
	await create_timer(.25).timeout
	print("Verified 100 titles, genres, live mixer, office change, read-only, scrolling header and floating cue.")
	quit()
