extends SceneTree
## Isolated builder replay. No network, saves or transactions.
var site:=preload("res://scripts/site_editor.gd").new()
var palette:=preload("res://scripts/builder_palette.gd").new()
var sent:Dictionary={}
var supplies:=false
var updates:=0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1600,900)
	for id in ["mop-bucket","vacuum","broom","bain-marie"]:
		assert(palette.get_icon({"id":id}) is Texture2D)
	site.size=Vector2(1100,720)
	root.add_child(site)
	site.hide()
	site.iso.lens.position=Vector3(6,8,9)
	site.iso.lens.look_at(Vector3(3,0,3))
	site.iso.lens.size=12.
	site.edit.connect(func(command,payload):sent={"command":command,"data":payload})
	var tool:={"name":"Mop & wringer bucket","id":"mop-bucket","category":"Utility","costCents":8400,"width":1,"height":1}
	var common:={"definitionId":tool.id,"offerId":"mop-bucket@1","rank":1,"rarity":"common","costCents":8400,
		"width":1,"height":1,"stock":null,"upkeepCents":40,"capacity":"","bonuses":[],"access":"front"}
	var limited:=common.merged({"rank":8,"offerId":"mop-bucket@8.50","rarity":"epic","stock":1,
		"width":2,"costCents":45000,"bonuses":["+35% scrub radius","+7 sanitation","28% less wear each shift"]},true)
	var award:=common.merged({"rank":10,"offerId":"mop-bucket@10","rarity":"legendary",
		"stock":1,"owned":1,"width":2,"height":2,"costCents":0},true)
	var mop:={"id":"mop","level":"required","have":0,"need":1,"label":"Mop & bucket",
		"definitionIds":[tool.id],"detail":"Remove spills before someone slips."}
	var food:={"id":"stock","level":"recommended","have":0,"need":1,"label":"Opening food order",
		"action":"supplies","definitionIds":[],"detail":"Stock the walk-in before the first rush."}
	var vacuum:={"id":"vacuum","level":"optional","have":1,"need":1,"label":"Vacuum",
		"definitionIds":["vacuum"],"detail":"Included with this furnished property."}
	var data:={"width":20,"height":20,"treasuryCents":50000,"objects":[],"connections":[],
		"openingChecklist":{"ready":false,"items":[mop,food,vacuum]},
		"equipmentShop":{"monthlyCents":10000,"offers":[common,limited],"refreshAt":(Time.get_unix_time_from_system()+6500.)*1000.}}
	site.plan=data
	site.catalog[tool.id]=tool
	palette.site=site
	palette.size=Vector2(314,740)
	palette.content={"furniture":[tool],"construction":{"surfaces":[],"wallStyles":[{"id":"painted-plaster","label":"Paint","costCents":10}]}}
	palette.tool_selected.connect(site.pick_tool)
	palette.open_supplies.connect(func():supplies=true)
	palette.refresh_shop.connect(func():updates+=1)
	root.add_child(palette)
	palette.set_layout(data)
	await process_frame
	assert("0/1" in palette.checklist.text and palette.cards.get_child_count()==6)
	assert("from $84" in palette.summary.text)
	assert(palette.cards.get_child(3).get_meta("requirement")=="stock")
	palette.cards.get_child(3).pressed.emit()
	assert(supplies)
	palette.cards.get_child(1).pressed.emit()
	await process_frame
	var card=palette.tiles["object/mop-bucket"]
	assert(card.offer.rank==1 and not card.disabled and "Required" in palette.summary.text)
	card.ranks[1].pressed.emit()
	await process_frame
	assert(card.offer.rank==8 and "scrub radius" in card.features.text and "1 left" in card.area.text)
	assert(card.features.size.y>=30 and card.availability.position.y>=card.features.position.y+card.features.size.y-1)
	card.pressed.emit()
	assert(!sent and site.preview.rank==8 and site.preview.offerId==limited.offerId)
	assert("$450" in site.purchase_quote() and "$50 left" in site.purchase_quote() and "$100.40/mo" in site.purchase_quote())
	assert(site.ghost.get_child_count()==2 and site.drag.span==Vector2(1,.5))
	site.drag.rotation=90
	site.refresh_drag(site.size*.5)
	assert(site.ok and site.drag.span==Vector2(.5,1.))
	site.finish_drag()
	assert(sent.command=="place" and sent.data.rank==8 and sent.data.rotation==90)
	site.pending=false
	data.objects=[limited.merged({"id":"placed","x":4,"y":5,"rotation":90})]
	assert(not site.clear_floor({"id":""},Rect2(4,6,1,1)))
	assert(site.clear_floor({"id":""},Rect2(5,6,1,1)))
	limited.stock=0
	mop.have=1
	data.openingChecklist.ready=true
	palette.set_layout(data)
	assert(palette.tiles["object/mop-bucket"].disabled and "Ready" in palette.checklist.text)
	data.equipmentShop.offers.append(award)
	data.treasuryCents=0
	palette.set_layout(data)
	palette.specials.pressed.emit()
	card=palette.tiles["object/mop-bucket"]
	assert(card.offer.rank==10 and not card.disabled and "reward" in card.availability.text)
	card.ranks[0].pressed.emit()
	assert(card.disabled and "short" in card.availability.text)
	card.ranks[2].pressed.emit()
	card.pressed.emit()
	assert(site.preview.offerId==award.offerId and site.drag.span==Vector2.ONE)
	site.cancel()
	palette.reload_shop.pressed.emit()
	assert(updates==1)
	mop.have=0
	data.openingChecklist.ready=false
	palette.set_layout(data)
	palette.checklist.pressed.emit()
	assert("Owned" in palette.cards.get_child(1).get_child(1).text)
	data.objects[0].state="broken"
	data.objects[0].wear=100
	mop.fix={"id":"placed","issue":"repair"}
	palette.set_layout(data)
	assert("1 to fix" in palette.summary.text and not "from $" in palette.summary.text)
	palette.cards.get_child(1).pressed.emit()
	assert(site.target.ref=="placed" and site.choices.any(func(o):return o.action=="repair"))
	site.cancel()
	mop.erase("fix")
	var galley:=room(3,4).merged({"openingChecklist":data.openingChecklist,"equipmentShop":data.equipmentShop,
		"treasuryCents":50000,"walls":[{"x":1,"y":0,"edge":"south","openingType":"door"}]})
	for x in [0,2]:galley.objects.append({"id":str(x),"x":x,"y":0,"width":1,"height":4,"rotation":0})
	palette.set_layout(galley)
	assert("from $84" in palette.summary.text)
	assert(site.fit.has_space(limited) and not site.fit.has_space(award))
	palette.cards.get_child(1).pressed.emit()
	card=palette.tiles["object/mop-bucket"]
	card.ranks[2].pressed.emit()
	assert(card.disabled and card.availability.text=="No clear footprint")
	card.ranks[0].pressed.emit()
	assert(not card.disabled)
	galley.connections=[{"x":1,"y":2,"nx":1,"ny":3}]
	palette.set_layout(galley)
	palette.checklist.pressed.emit()
	assert("No space" in palette.cards.get_child(1).get_child(1).text)
	check_capacity(common)
	check_access()
	check_stock()
	print("PASS equipment checklist, supplies, ranked preview, rotated occupancy, access, stock impact, price and rewards")
	quit()

func room(w:int,h:int) -> Dictionary:
	var area:={"width":w,"height":h,"entrance":{"x":.5,"y":.5},"objects":[],"cells":[]}
	for x in w:
		for y in h:area.cells.append({"x":x,"y":y,"walkable":true})
	return area

func check_capacity(base:Dictionary) -> void:
	var floor_plan:=room(10,10)
	floor_plan.kitchen={"capacity":6}
	floor_plan.equipmentShop={"drawerSlots":{"protein":104}}
	floor_plan.activeDishMachineId="working"
	floor_plan.objects=[{"id":"working","state":"operational","wear":0,"x":4,"y":4,"rotation":0,
		"width":2,"height":1,"dishPit":{"cleanCapacity":10}}]
	site.fit.prepare(floor_plan)
	var choices:=[base.merged({"offerId":"grill","drawer":"protein","drawerSlots":80,"burners":4},true),
		base.merged({"offerId":"grill-8","drawer":"protein","drawerSlots":122,"burners":4},true),
		base.merged({"offerId":"pit","dishPit":{"cleanCapacity":8}},true)]
	var card:=preload("res://scripts/builder_offer.gd").new()
	root.add_child(card)
	card.fit=site.fit
	card.setup("Equipment",null,choices,"grill")
	assert("10 working burners" in card.features.text and "stays at 104" in card.features.text)
	card.ranks[1].pressed.emit()
	assert("+18 slots" in card.features.text)
	card.ranks[2].pressed.emit()
	assert("stays at 10 clean" in card.features.text)
	card.queue_free()

func check_access() -> void:
	var fit:=site.fit
	var area:=room(8,7)
	# Closed wall records run in one direction only. A disconnected aisle
	# looks open until the proposed station fills its only passage.
	area.walls=[]
	for x in 8:
		if x!=3:area.walls.append({"x":x,"y":3,"edge":"north","openingType":"wall"})
	fit.prepare(area)
	var counter:=Rect2i(3,2,2,1)
	var model:={"offerId":"range@1","access":"front"}
	fit.inspect(model,counter,0)
	assert(fit.warning and fit.marks.size()==2 and not fit.marks.values().has(true))
	fit.inspect(model,counter,180)
	assert(not fit.warning and not fit.marks.values().has(false))
	fit.inspect({"offerId":"pass@1","access":"pass"},counter,0)
	assert(not fit.warning and fit.status=="Back only")
	fit.inspect({"offerId":"well@1","access":"well"},counter,180)
	assert(fit.warning and "Pickup blocked" in fit.status)
	fit.inspect({"offerId":"table@1","access":[0,3,0,3]},counter,0)
	assert(not fit.warning and fit.marks.size()==4)
	fit.inspect(model,Rect2i(0,1,1,2),90)
	assert(fit.warning)
	area.objects=[{"id":"rack","access":"front","x":1,"y":4,"width":2,"height":1,"rotation":0},
		{"id":"blocked","access":"front","x":4,"y":6,"width":1,"height":1,"rotation":0},
		{"id":"broken","access":"front","x":6,"y":5,"width":1,"height":1,"rotation":0,"state":"broken"}]
	fit.prepare(area)
	var decor:={"offerId":"plant@1"}
	fit.inspect(decor,Rect2i(3,2,1,1),0)
	assert(fit.warning and fit.cut_off==1 and "Cuts off 1 fixture" in fit.status)
	fit.inspect(decor,Rect2i(1,5,1,1),0)
	assert(not fit.warning and fit.cut_off==0)
	fit.inspect(decor,Rect2i(1,5,2,1),0)
	assert(fit.warning and fit.cut_off==1)
	area.objects.clear()
	area.walls=[{"x":1,"y":0,"edge":"south","openingType":"wall"}]
	fit.prepare(area)
	fit.inspect(model,Rect2i(1,1,1,1),180)
	assert(fit.warning)
	fit.inspect(model,Rect2i(2,1,1,1),180)
	assert(not fit.warning)
	var large:=room(68,46)
	for i in 120:large.objects.append({"id":str(i),"access":[0,3,0,3],"x":1+(i%10)*4,"y":2+int(i/10)*3,"width":2,"height":1,"rotation":90})
	var start:=Time.get_ticks_usec()
	fit.prepare(large)
	var loaded:=Time.get_ticks_usec()
	for i in 100:fit.inspect(model,Rect2i(40+i%25,30+i%13,3,2),0)
	var changed:=Time.get_ticks_usec()
	for i in 1000:fit.inspect(model,Rect2i(64,38,3,2),0)
	print("68 × 46 grid with 120 tables %d µs, new position %d µs, cached %d µs"%[loaded-start,(changed-loaded)/100,(Time.get_ticks_usec()-changed)/1000])

func get_json(path:String,_callback:Callable) -> void:
	assert(path=="/v1/restaurants/test/proteins")

func check_stock() -> void:
	var stock:=preload("res://scripts/protein_orders.gd").new()
	root.add_child(stock)
	stock.setup({"api":self,"bootstrap":{}},"test")
	var plan:={"target":8,"ready":0,"sold":2,"inbound":0,"remaining":6,"needed":6}
	var cut:={"protein":"steak","menuId":"special","label":"Steak","wholeLabel":"Strip loin","unitCents":350,
		"wholeCents":1400,"yieldCount":5,"dishes":["Butter-basted steak","Steak sandwich","New York strip","Peppercorn steak","Steak and eggs"]}
	var data:={"serverTime":10,"treasuryCents":999999,"firstOrder":true,"eligible":true,"shipping":[],
		"catalog":[cut,cut.merged({"protein":"chicken","menuId":"","dishes":[]},true)],
		"stock":[],"wholeStock":[{"protein":"steak","units":1}],"pending":[],"prepTargets":{"proteins":{"steak":plan}}}
	stock._received(true,data,200)
	var row:Dictionary=stock.rows.steak
	assert("6 short" in row.impact.text and "Steak sandwich" in row.impact.text and "1 whole" in row.impact.text)
	assert(row.impact.size.y>20 and row.panel.size.y>122 and stock.rows.chicken.panel.position.y>row.panel.size.y)
	row.plus.pressed.emit()
	stock.whole_tab.pressed.emit()
	assert(stock.whole_rows.steak.impact.is_visible_in_tree())
	data.stock=[{"protein":"steak","portions":6,"thickness":0}]
	plan.ready=6
	plan.needed=0
	stock._received(true,data,200)
	assert(not stock.whole_rows.steak.impact.visible and row.panel.size.y==122)
	assert(row.qty==1 and stock.active_tab=="whole")
	stock.queue_free()
