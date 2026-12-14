extends SceneTree
## Offline smoke check using the real skeleton, preview materials and draft.
const Draft=preload("res://scripts/character_draft.gd")
const Look=preload("res://runtime3d/appearance.gd")
const Wardrobe=preload("res://runtime3d/wardrobe.gd")
const Render=preload("res://runtime3d/look_render.gd")
const BELTS:=["canvas-belt","leather-belt","star-belt"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var styles:={"owned":[],"equipped":[],"carried":[]}
	var host:={"bootstrap":{"inventory":{"cashCents":10000},"character":{"draftRevision":"offline",
		"name":"Tester","appearance":{},"personalUpkeep":{"totalCents":0,"items":[]},"styleShop":styles}}}
	var draft:=Draft.new(host)
	var store:={"catalog":{}}
	for id in BELTS:
		store.catalog[id]={"label":id,"id":id,"kind":"accessory","worn":true,"slot":"belt","priceCents":100,"monthlyCents":2}
		assert(draft.style(store,{"action":"buy","itemId":id})=="")
		assert(styles.equipped.is_empty() and styles.carried.is_empty())
	for id in BELTS:
		assert(draft.style(store,{"action":"equip","itemId":id})=="")
		assert(styles.equipped==[id] and styles.carried.is_empty())
	assert(draft.style(store,{"action":"unequip","itemId":BELTS.back()})=="")
	assert(styles.equipped.is_empty() and draft.wallet.cashCents==9700)
	var stage:=Render.new()
	root.add_child(stage)
	stage.shaders()
	var lens:=Camera3D.new()
	stage.add_child(lens)
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	lens.keep_aspect=Camera3D.KEEP_WIDTH
	lens.size=2.38
	lens.environment=Environment.new()
	lens.environment.background_mode=Environment.BG_COLOR
	lens.environment.background_color=Color("c1ebee")
	lens.position=Vector3(0,.95,3)
	for i in BELTS.size():
		var body:=Wardrobe.new()
		stage.add_child(body)
		body.position.x=(i-1)*.76
		body.rotation.y=.2*(i-1)
		body.setup(stage.load_art)
		var look:=Look.account({})
		look.legs=i
		look.broad=i==1
		assert(Look.restore(look).legs==i)
		assert(body.equip(Wardrobe.outfit(look)))
		body.style(look)
		assert(body.garment_trim.is_empty())
		if i==2:assert(body.active.has("cut_fatigue"))
		for j in BELTS.size():
			var belt: String=BELTS[(j+i+1)%3]
			Look.apply_accessories(look,[belt,"opal-cuff"] if i==2 else [belt])
			assert(body.equip(Wardrobe.outfit(look)))
			body.style(look)
			body.pose(1,j*.5)
			for key in body.garment_trim:
				assert(body.garment_trim[key].visible==(key==belt))
			assert(body.garment_trim[belt].get_parent().bone_name=="Pelvis")
			var creator:=draft.appearance(look)
			assert(not creator.has("belt") and not creator.has("opal_cuff"))
		body.pose(0,0.)
	for i in 4:await process_frame
	if DisplayServer.get_name()!="headless" and OS.get_cmdline_user_args().size():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])==OK)
	print("Verified purchase without wear, belt replacements, all three trouser styles and attached buckles")
	quit()
