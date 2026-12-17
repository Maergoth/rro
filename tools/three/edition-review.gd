extends SceneTree
## Render actual skinned items with the in-game materials to portable WebP thumbnails.
const View=preload("res://scripts/gear_view.gd")
const UI=preload("res://scripts/atlas_ui.gd")

func _initialize() -> void:
	run.call_deferred()

func capture(filename: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var file:=ProjectSettings.globalize_path("res://../../run/models/"+filename+".png").simplify_path()
	assert(root.get_texture().get_image().save_png(file)==OK)

func run() -> void:
	root.content_scale_size=Vector2i(1800,1200)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var view:=View.new()
	var canvas:=Control.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.place(canvas,view,Rect2(0,0,512,512))
	view.refresh_quality()
	view.surface.msaa_3d=Viewport.MSAA_4X
	var defs: Dictionary=view.gear.editions
	var groups:={}
	var gold:=[]
	var portraits:={}
	var dir:=ProjectSettings.globalize_path("res://../../artwork/3d/wardrobe/").simplify_path()
	var requested:=OS.get_cmdline_user_args()
	for id in defs:
		var entry: Dictionary=defs[id]
		if requested and entry.theme not in requested:continue
		if not entry.set:gold.append(id)
		else:
			if not groups.has(entry.set):groups[entry.set]={}
			groups[entry.set][entry.slot]=id
		view.show_piece(id)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var pixel:=view.surface.get_texture().get_image()
		var bounds:=pixel.get_used_rect()
		assert(bounds.size.x>24 and bounds.size.y>24,id+" is invisible")
		if not Rect2i(Vector2i.ONE,pixel.get_size()-Vector2i.ONE*2).encloses(bounds):print("Cropped ",id," ",bounds)
		pixel.resize(320,320,Image.INTERPOLATE_LANCZOS)
		assert(pixel.save_webp(dir.path_join(id+".webp"),false,.95)==OK)
		portraits[id]=ImageTexture.create_from_image(pixel)
	view.free()
	if requested:
		quit()
		return
	var paper:=UI.block(canvas,Rect2(0,0,1800,1200),Color("092039"))
	UI.text(paper,Rect2(48,17,850,63),"The limited collections",42,Color("fff5df"),780,0,true)
	UI.text(paper,Rect2(885,20,859,59),"EPIC    /    BORROW THE TOOL    /    ANY 2 ACTIVATE     +     LEGENDARY    /    STANDALONE",18,Color("9bdad2"),725,2,false,1)
	var i:=0
	for set_name in groups:
		var col: Dictionary=groups[set_name]
		var x:=44+i*215
		var panel:=Panel.new()
		UI.place(paper,panel,Rect2(x,90,204,825))
		panel.add_theme_stylebox_override("panel",UI.box(Color("eef9fa"),Color("9c6ce6"),23,3))
		UI.text(panel,Rect2(3,9,198,45),set_name,23,Color("54208a"),830,1)
		for j in 5:
			var id: String=[col.shirt,col.tool,col.charm,col.shoes,gold[i]][j]
			var tile:=TextureRect.new()
			tile.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			tile.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tile.texture=portraits[id]
			var y:=145+191*j+(22 if j==4 else 0)
			if j==4:
				var pad:=Panel.new()
				UI.place(paper,pad,Rect2(x,935,204,244))
				pad.add_theme_stylebox_override("panel",UI.box(Color("fff2d4"),Color("ffa643"),23,3))
			UI.place(paper,tile,Rect2(x+8,y+(16 if j==4 else 0),188,155 if j!=4 else 180))
			UI.text(paper,Rect2(x+4,y+(154 if j!=4 else 198),196,28),defs[id].title,16,Color("12314d"),750,1)
		i+=1
	await capture("career-rare-catalog")
	for child in paper.get_children():child.free()
	UI.text(paper,Rect2(53,26,1550,94),"On shift    /    Complete sets",49,Color("fff5df"),790,0,true)
	i=0
	for set_name in groups:
		var actor:=View.new()
		var x:=28+i*218
		var look:=View.Look.DEFAULT.duplicate()
		look.head=[1,12,6,16,9,15,2,7][i]
		look.hair=[4,12,0,14,3,1,6,9][i]
		look.tone=[5,7,3,11,4,6,8,2][i]
		look.primary="47556b"
		look.secondary="e3cfba"
		look.broad=bool(i%2)
		UI.place(paper,actor,Rect2(x,112,216,803))
		actor.refresh_quality()
		actor.show_person({"creator":look,"equippedItemIds":groups[set_name].values()})
		actor.camera.size=2.38
		UI.text(paper,Rect2(x,895,216,50),set_name,24,Color("e1c0ff"),810,1)
		var shoe:=TextureRect.new()
		shoe.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		shoe.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shoe.texture=portraits[gold[i]]
		UI.place(paper,shoe,Rect2(x,941,216,195))
		UI.text(paper,Rect2(x,1128,216,48),defs[gold[i]].title,20,Color("ffce8a"),760,1)
		i+=1
	await capture("career-rare-lineup")
	print("Rendered ",portraits.size()," edition models on the shift rig.")
	quit()
