extends SceneTree
## Exercise all housing options, including purchases beyond the initial wallet.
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

func _initialize() -> void:
	car_picker=self
	api=self
	run.call_deferred()

func get_json(path:String,callback:Callable) -> void:
	assert(path.begins_with("/v1/housing/parcels?"))
	pending.append(callback)

func check_parcels() -> void:
	var sizes:=[{"shape":"single","name":"Standard","across":1,"back":1,"acres":.77,"widthM":56,"depthM":56},
		{"shape":"block","name":"Full block","across":2,"back":2,"acres":3.1,"widthM":112,"depthM":112}]
	bootstrap.housingOptions.parcelSizes=sizes
	enter_bike()
	picker.controls.build.pressed.emit()
	picker.controls.confirm.pressed.emit()
	var map:=picker.picker
	assert(not picker.page.visible and map.controls.confirm.disabled)
	assert(map.shape=="block" and map.choices.block.text.contains("28 × 28 m"))
	assert(map.choices.single.text.contains("14 × 14 m"))
	picker.back()
	assert(picker.page.visible and not picker.parcel)
	pending.pop_back().call(false,{},409)
	picker.controls.parcel.pressed.emit()
	map=picker.picker
	map.choices.block.pressed.emit()
	pending.pop_front().call(false,{"error":{"message":"Stale reply"}},409)
	assert(not map.status.text.contains("Stale"))
	var quote:=picker.selected.duplicate(true)
	quote.width=36
	quote.height=28
	quote.priceCents+=100000
	var data:={"size":sizes[1],"cols":4,"rows":2,"rowAddresses":["101 Alder Street","102 Bay Street"],
		"vacant":[],"listings":[quote]}
	pending.pop_front().call(true,data,200)
	assert(map.controls.confirm.disabled and map.status.text.contains("No lots"))
	map.choices.block.pressed.emit()
	pending.pop_front().call(false,{"error":{"message":"Interrupted"}},409)
	assert(map.status.text.contains("retry"))
	map.choices.block.pressed.emit()
	data.vacant=[0.,1.,4.,5.]
	pending.pop_front().call(true,data,200)
	assert(map.dimensions.text.contains("28 × 28 m usable") and map.dimensions.text.contains("3.10 acres on map"))
	map.controls.more.pressed.emit()
	assert(map.zoom==2.)
	map.controls.fit.pressed.emit()
	var event:=InputEventMouseButton.new()
	event.position=Vector2(14.,14.)
	event.pressed=true
	event.button_index=MOUSE_BUTTON_LEFT
	map.map_input(event)
	assert(map.address.text=="101 Alder Street")
	map.controls.next.pressed.emit()
	assert(map.address.text=="103 Alder Street")
	map.controls.confirm.pressed.emit()
	assert(picker.selected.width==36 and picker.selected.height==28 and picker.due()==quote.priceCents)
	picker.controls.confirm.pressed.emit()
	assert(response.parcel=={"lot":1,"shape":"block"} and response.expectedCents==quote.priceCents)
	picker.failed("Choose another address")
	picker.controls.parcel.pressed.emit()
	map=picker.picker
	pending.pop_front().call(true,data,200)
	assert(map.shape=="block" and map.current==1 and map.address.text=="103 Alder Street")
	map.choices.single.pressed.emit()
	var standard:Dictionary=data.merged({"size":sizes[0]},true)
	pending.pop_front().call(true,standard,200)
	assert(map.current==1 and map.dimensions.text.contains("14 × 14 m usable"))
	map.controls.confirm.pressed.emit()
	picker.controls.parcel.pressed.emit()
	map=picker.picker
	assert(map.shape=="single" and map.current==1,"A chosen lot overrides a larger build default")
	pending.pop_front().call(true,standard,200)
	assert(map.current==1 and map.address.text=="103 Alder Street")
	picker.back()
	picker.controls.areas.city.pressed.emit()
	assert(not picker.parcel and not picker.quoted)
	picker.free()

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
	var offers:=[]
	var kinds:=["studio","loft","cottage","townhouse","estate","plot"]
	for country in countries:
		for region in country.regions:
			for area in Picker.AREAS:
				for i in kinds.size():
					var rate:=(i+1)*10000*(2 if area=="city" else 1)
					offers.append({"regionId":region.id,"area":area,"id":kinds[i],"width":15,"height":10,
						"name":["Market Studio","Foundry Loft","Garden Cottage","Terrace House","Hillcrest Estate","Custom Build"][i],
						"description":"Includes land and a two-storey shell. Floors cost $1–$5 per tile. Interior walls and openings cost extra.",
						"floorCount":2 if i>=3 else 1,"objectLimit":20,"bonusSlots":2,"priceCents":rate*100,
						"terms":{"downCents":rate*20,"principalCents":rate*80,"feeCents":rate*6.4,"paymentCents":rate*3.6,
							"months":24,"finalCents":rate*3.6,"totalCents":rate*106.4},
						"rentCents":0 if i==5 else roundi(rate*12./52.),"monthlyCents":0 if i==5 else rate})
	for action in ["family","rent","buy","build"]:
		var cash:=100000 if action=="family" else 14600000
		bootstrap={"housingOptions":{"incomePercent":2,"listings":offers},"world":{"countries":countries},
			"inventory":{"cashCents":cash},"character":{"name":"Avery","draftRevision":"sample","cashCents":cash}}
		character_draft=Draft.new(self)
		enter_bike()
		assert(next_step=="housing" and picker.cash==cash)
		assert(picker.starting_price("rent")=="From $100 / month")
		if action=="family":
			await capture("choices")
			picker.controls.buy.pressed.emit()
			assert(picker.controls.confirm.disabled and not picker.rows.has("plot"))
			picker.back()
			picker.back()
			assert(next_step=="curb" and bootstrap.inventory.cashCents==cash)
			picker.free()
			enter_bike()
		picker.controls[action].pressed.emit()
		if action=="rent":
			assert(picker.rows.size()==5 and not picker.rows.has("plot"))
			picker.rows.cottage.pressed.emit()
			await capture(action)
		picker.flags.jp.pressed.emit()
		assert(picker.region.id=="jp-kanto" and picker.globe.region_id=="jp-kanto")
		if action!="family":picker.controls.areas.city.pressed.emit()
		if action=="build":assert(picker.selected.id=="plot")
		if action=="rent":assert(picker.selected.id=="cottage" and picker.due()==13846)
		var due:=picker.due()
		assert(not picker.controls.confirm.disabled)
		picker.controls.confirm.pressed.emit()
		assert(next_step=="home" and response.action==action and response.regionId=="jp-kanto")
		assert(bootstrap.inventory.cashCents==cash and picker.busy)
		if action=="family":assert(not response.has("listingId") and not response.has("expectedCents"))
		else:assert(response.expectedCents==due and response.area=="city")
		picker.failed("Price changed.")
		assert(not picker.busy and picker.controls.status.text=="Price changed.")
		if action in ["buy","build"]:
			picker.controls.loan.pressed.emit()
			assert(is_instance_valid(picker.quote) and not picker.page.visible)
			picker.back()
			assert(not picker.quote and picker.page.visible and not picker.busy)
			picker.controls.loan.pressed.emit()
			picker.controls.finance.pressed.emit()
			assert(picker.busy and response.payment=="loan" and response.action==action)
			assert(response.expectedCents==picker.selected.terms.downCents and response.loanTotalCents==picker.selected.terms.totalCents)
			picker.failed("Balance changed.")
			assert(not picker.quote and not picker.busy and picker.controls.status.text=="Balance changed.")
		picker.free()
	check_parcels()
	check_grounds()
	print("PASS starting homes, address map, zoom, stale quotes, retry, landscaping, collision bounds and RNG")
	quit()
