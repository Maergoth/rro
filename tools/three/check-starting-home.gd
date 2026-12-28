extends SceneTree
## The first address is a family residence or a physical viewing, never remote checkout.
const Draft=preload("res://scripts/character_draft.gd")
const Picker=preload("res://scripts/starting_home.gd")
const Block=preload("res://scripts/commute_block.gd")
const Preparation=preload("res://scripts/street_preparation.gd")
var bootstrap:Dictionary
var character_draft:Draft
var picker:Picker
var car_picker
var response:Dictionary
var next_step:=""
var api
var pending:Array[Callable]=[]
var entering_career:=false
var force_residence:=true
var reloaded:=false

func post_json(path:String,payload:Dictionary,callback:Callable) -> void:
	assert(path=="/v1/character/starting-home" and payload.parcel.id==response.parcel.id and payload.revision=="sample")
	callback.call(true,{},200)

func load_bootstrap() -> void:
	reloaded=true

func _initialize() -> void:
	car_picker=self
	api=self
	run.call_deferred()

func get_json(path:String,callback:Callable) -> void:
	assert(path.begins_with("/v1/housing?regionId=") and path.ends_with("&city=true&starting=true") and not "area=" in path)
	pending.append(callback)

func answer(extra:=0) -> void:
	var types:=["studio","house","house","manor","plot","plot"]
	var locations:=["city","suburb","country","suburb","suburb","country"]
	var offers:=[]
	for i in types.size():
		var sku:String=types[i]
		var site:={"name":"20 × 70 m","lot":100000+i,"id":"street/"+str(i),"shape":"single","revision":"test"}
		offers.append({"id":sku,"area":locations[i],"parcel":site,"address":"%d Violet Street"%(11+i),"name":sku,
			"terms":{"downCents":1400000},"priceCents":7000000,"rentCents":30000 if sku!="plot" else 0})
	for i in extra:
		var flat:Dictionary=offers[0].duplicate(true)
		flat.parcel.id="tower/"+str(i)
		flat.parcel.tower=true
		flat.name="Studio apartment"
		flat.address="%d Cedar Avenue"%(101+i)
		flat.stories=20 if i==extra-1 else 6
		offers.append(flat)
	pending.pop_front().call(true,{"cityListings":offers},200)

func check_grounds() -> void:
	for shape in ["wide","deep","corner","block"]:
		for design in ["lawn","orchard","terrace","flowers"]:
			for x in [10.,30.]:
				for z in [10.,30.]:
					var place:={"id":"test","x":x,"z":z,"facing":-1 if z<20 else 1,
						"parcelShape":shape,"exterior":{"grounds":design}}
					var block:=Block.new()
					block._rng.seed=4821
					block._rng.randf()
					var before:int=block._rng.state
					var occupied:={}
					block.extra_grounds(place,occupied)
					assert(block._rng.state==before and block._rng.seed==4821)
					assert(occupied.size()==(3 if shape=="block" else 2 if shape=="corner" else 1) and not occupied.has(Vector2(x,z)))
					if shape=="corner":assert(not occupied.has(Vector2(40.-x,40.-z)))
					var corners:=[{"x":10,"z":10},{"x":30,"z":10},{"x":10,"z":30},{"x":30,"z":30}]
					var sites:=Preparation.partition({"chunks":[{"x":0,"z":0,"buildings":corners}]},[place])
					assert(sites[Vector2i.ZERO].size()==4-occupied.size())
					assert(not block._boxes.is_empty())
					for solid in block.solids:
						assert(Rect2(6,6,28,28).encloses(solid))
						assert(solid.get_center().distance_to(Vector2(x,z))>8.)
					block.free()

func enter_bike() -> void:
	next_step="housing"
	picker=Picker.new()
	root.add_child(picker)
	picker.setup(self)

func step_out() -> void:
	next_step="curb"

func move_in(intent:Dictionary) -> void:
	response=intent
	next_step="home"

func capture(id:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 4:await process_frame
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("user://home-"+id+".png")==OK)

func run() -> void:
	root.unfocusable=true
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	create_timer(18.).timeout.connect(quit.bind(1))
	var countries:=[{"id":"us","name":"United States","regions":[{"id":"us-mid-atlantic","name":"Mid-Atlantic"},{"id":"us-gulf-coast","name":"Gulf Coast"},{"id":"us-pacific-northwest","name":"Pacific Northwest"}]},
		{"id":"jp","name":"Japan","regions":[{"id":"jp-kanto","name":"Kanto"}]}]
	for action in ["family","rent","buy","build"]:
		var cash:=100000
		bootstrap={"housingOptions":{"incomePercent":2},"world":{"countries":countries},
			"inventory":{"cashCents":cash},"character":{"name":"Avery","draftRevision":"sample","cashCents":cash}}
		character_draft=Draft.new(self)
		enter_bike()
		assert(next_step=="housing" and picker.cash==cash)
		if action=="family":
			await capture("choices")
			picker.controls.rent.pressed.emit()
			answer(300)
			assert(picker.listings.size()==304 and picker.rows.size()==Picker.PAGE_SIZE)
			picker.rows["street/0"].pressed.emit()
			picker.controls.later.pressed.emit()
			assert(not picker.selected and picker.controls.confirm.disabled)
			assert(not picker.rows.has("street/0") and not picker.controls.earlier.disabled)
			await capture("dense")
			picker.controls.earlier.pressed.emit()
			assert(picker.rows.has("street/0"))
			picker.controls.search.text="20 floors"
			picker.controls.search.text_changed.emit("20 floors")
			assert(picker.rows.keys()==["tower/299"] and picker.controls.later.disabled)
			picker.rows["tower/299"].pressed.emit()
			await capture("tower")
			picker.controls.search.text_changed.emit("no such address")
			assert(not picker.rows and not picker.selected and picker.controls.confirm.disabled)
			picker.controls.search.text_changed.emit("400 cEdAr")
			assert(picker.rows.keys()==["tower/299"])
			picker.back()
			picker.controls.buy.pressed.emit()
			assert(picker.controls.confirm.disabled)
			picker.back()
			picker.back()
			assert(next_step=="curb" and bootstrap.inventory.cashCents==cash)
			answer()
			picker.free()
			enter_bike()
		picker.controls[action].pressed.emit()
		picker.flags.jp.pressed.emit()
		assert(picker.region.id=="jp-kanto" and picker.globe.region_id=="jp-kanto")
		pending.pop_front().call(false,{"error":{"message":"Stale reply"}},409)
		assert(picker.controls.confirm.disabled and not picker.controls.status.text.contains("Stale"))
		pending.pop_front().call(false,{"error":{"message":"Interrupted"}},409)
		assert(picker.controls.status.text=="Interrupted")
		picker.controls.confirm.pressed.emit()
		answer()
		assert(not picker.controls.has("areas") and pending.is_empty())
		assert(picker.controls.confirm.disabled and picker.selected.is_empty())
		picker.confirm()
		assert(not picker.busy,"Never choose an address automatically")
		if action=="family":
			assert(picker.rows.size()==2)
			picker.rows["street/2"].pressed.emit()
			assert(picker.selected.parcel.lot==100002 and picker.selected.area=="country")
		elif action=="rent":
			assert(picker.rows.size()==4)
			picker.rows["street/0"].pressed.emit()
			assert(picker.selected.id=="studio")
		elif action=="buy":
			assert(picker.rows.size()==4)
			picker.rows["street/3"].pressed.emit()
			assert(picker.selected.id=="manor")
		else:
			assert(picker.rows.size()==2)
			picker.rows["street/5"].pressed.emit()
			assert(picker.selected.area=="country")
		assert(pending.is_empty())
		await capture(action)
		assert(not picker.controls.confirm.disabled)
		picker.controls.confirm.pressed.emit()
		assert(next_step=="home" and response.action==("family" if action=="family" else "visit"))
		assert(response.regionId=="jp-kanto" and response.parcel.revision=="test")
		assert(response.area==picker.selected.area and response.parcel.id==picker.selected.parcel.id)
		assert(bootstrap.inventory.cashCents==cash and picker.busy)
		assert(not response.has("listingId") and not response.has("expectedCents"))
		picker.failed("Address taken.")
		assert(not picker.busy and picker.controls.status.text=="Address taken.")
		picker.controls.confirm.pressed.emit()
		answer()
		assert(picker.controls.confirm.disabled and picker.selected.is_empty())
		var seller:=preload("res://scripts/starting_car.gd").new()
		seller.game=self
		force_residence=true
		reloaded=false
		entering_career=false
		seller.move_in(response.duplicate(true))
		assert(reloaded and entering_career and not force_residence,"Preserve the chosen doorstep on first load")
		seller.free()
		picker.free()
	check_grounds()
	print("PASS starting homes, region-wide listings, surveyed addresses, stale replies, retry, landscaping, collision bounds and RNG")
	quit()
