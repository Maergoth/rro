extends SceneTree
## Exercise all housing options, including purchases beyond the initial wallet.
const Draft=preload("res://scripts/character_draft.gd")
const Picker=preload("res://scripts/starting_home.gd")
var bootstrap:Dictionary
var character_draft:Draft
var picker:Picker
var car_picker
var response:Dictionary
var next_step:=""

func _initialize() -> void:
	car_picker=self
	run.call_deferred()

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
						"description":"Lot only. Finish floors from $41 per tile before furnishing. Walls and openings cost extra.",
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
	print("PASS family / rent / buy / build, region, area, pricing, retry and step out")
	quit()
