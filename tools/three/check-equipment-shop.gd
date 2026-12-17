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
		"width":1,"height":1,"stock":null,"upkeepCents":40,"capacity":"","bonuses":[]}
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
		"equipmentShop":{"offers":[common,limited],"refreshAt":(Time.get_unix_time_from_system()+6500.)*1000.}}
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
	print("PASS equipment checklist, supplies, ranked preview, rotated occupancy, stock, price and rewards")
	quit()
