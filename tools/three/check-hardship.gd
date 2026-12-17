extends SceneTree
## Exercise account hardship and spending limits without connecting to a career.
class LocalApi:
	extends RroApiClient
	var response:Dictionary
	func get_json(path:String,reply:Callable) -> void:
		assert(path=="/v1/bootstrap")
		reply.call(true,response,200)

class LocalGame:
	extends "res://scripts/main.gd"
	func _ready() -> void:
		api=LocalApi.new()
		add_child(api)

var game:=LocalGame.new()

func _initialize() -> void:run.call_deferred()

func profile(weeks:int,owner:bool) -> Dictionary:
	var area:={"id":"us-gulf-coast","name":"Gulf Coast","sites":[],"capacity":10,"restaurantCount":3}
	var limit:={"physicalMax":80,"mentalMax":80,"gearDisabled":true,"styleDisabled":true,"vehicleDisabled":true,
		"active":["Mental cap 80","Physical cap 80","No vehicle XP bonus","No clothing or accessory bonuses","No personal work gear bonuses"],"next":"Bankruptcy"}
	if weeks==12:
		limit.active.append("Bankruptcy")
		limit.next=""
	if weeks==0:limit={"physicalMax":100,"mentalMax":100,"active":[],"next":"Mental cap 95"}
	var worker:={"id":"hello","draftRevision":1,"homeRegionId":area.id,"name":"Alex","level":4,"xp":320,"starter":false,
		"appearance":{"creator":{}},"training":{"classLabel":"Chef","starter":false},"chooseTeam":false,
		"sharedCents":0 if weeks else 283450,"cashCents":0 if weeks else 283450,
		"streak":weeks,"balance":"Account"}
	return {"character":worker,"inventory":{"cashCents":worker.cashCents},"content":{"attributes":[]},
		"ownedRestaurants":[{"id":"r","name":"Twin Oaks","treasuryCents":69454 if weeks else -26454}] if owner else [],
		"employment":null,"opening":{"open":true,"recent":[]},"career":{"notice":"","debtCents":100_000,
		"aprBps":500,"balance":worker.balance,"streak":weeks,"accountCents":worker.cashCents,"hardship":limit,
		"limit":12,"nextWeekAt":Time.get_unix_time_from_datetime_string("2027-01-03T05:00:00")*1000 if weeks==11 else null},
		"world":{"calendar":{"month":12,"day":28,"monthDays":31,"year":2026,"season":"Winter"},
		"activeEvents":[],"countries":[{"id":"us","name":"United States","regions":[area]}]}}

func captions(view:Node) -> String:
	var names:=PackedStringArray()
	for label in view.find_children("*","Label",true,false):names.append(label.text)
	return "\n".join(names)

func image(title:String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await create_timer(.29).timeout
	await RenderingServer.frame_post_draw
	var name:=ProjectSettings.globalize_path("res://../../run/models/hardship-"+title+".png")
	assert(root.get_texture().get_image().save_png(name)==OK)

func run() -> void:
	create_timer(15.).timeout.connect(quit.bind(1))
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for weeks in [0,11,12]:
		# A restaurant's treasury never counts toward the shared wallet.
		game.api.response=profile(weeks,weeks!=11)
		game.load_bootstrap()
		var view=game.career_view
		var summary:=captions(view.controls.finance)
		if weeks==0:
			assert(view.controls.shared_cash.text=="$2,834.50" and captions(view).count("$2,834.50")==1)
			await image("funded")
		if weeks==11:assert(summary.contains("11/12 weeks"))
		if weeks==12:
			assert(summary.contains("Bankruptcy") and view.controls.has("owner"))
			await image("home")
		view.controls.finance.pressed.emit()
		var lines:=captions(view.sheet)
		assert(lines.contains("Next check")== (weeks==11))
		assert(lines.contains("No personal work gear bonuses")== (weeks>0))
		assert(lines.contains("Restaurant funds are separate") and lines.contains("any character"))
		if weeks==0:
			assert(lines.contains("Shared cash   $2,834.50") and lines.contains("No current restrictions"))
			assert(lines.count("$2,834.50")==1 and lines.contains("Every character can spend the full balance"))
			assert(lines.contains("Week 1   ·   Mental cap 95"))
		elif weeks==11:
			assert(lines.contains("January 3, 2027") and lines.contains("Week 12   ·   Bankruptcy"))
		else:
			assert(lines.contains("Shared cash   $0.00") and lines.contains("Keep playing"))
			assert(lines.count("Bankruptcy")==1 and lines.count("12 weeks")==1 and not lines.contains("Week 12"))
			assert(game.bootstrap.career.hardship.active.has("Bankruptcy"))
		await image("week-"+str(weeks))
		view.controls.done.pressed.emit()
	var room:=RestaurantFloor.new()
	room.local_id="hello"
	var vitals:={"physical":80,"mental":53,"physicalMax":80,"mentalMax":80,"physicalCost":1.2,"speed":1.}
	room.set_snapshot({"vitals":vitals,"presences":[{"characterId":"hello","x":1.5,"y":1.5}],
		"layout":{"collision":{"width":3,"height":3,"cells":[0,0,0,0,0,0,0,0,0],"boxes":[],"speed":1.}}})
	for i in 180:room.motion.step(Vector2.ZERO if i%2 else Vector2.RIGHT)
	assert(room.motion.energy==80.)
	room.free()
	var duty:=preload("res://scripts/duty_character.gd").new()
	duty.card=Control.new()
	duty.add_child(duty.card)
	duty.game=game
	duty._stats()
	duty._health(vitals)
	assert(duty.meters.physical.value.text.contains("80/80") and duty.meters.mental.value.text=="53/80")
	assert(duty.meters.physical.fill.size.x==308.)
	duty.catalog={"loan":{"restaurantOnly":true},"personal":{}}
	assert(not duty._bonus_paused("loan") and duty._bonus_paused("personal"))
	game.bootstrap=profile(0,true)
	assert(not duty._bonus_paused("personal"))
	duty.free()
	for weeks in [0,12]:
		game.clear_screen()
		var roster:=preload("res://scripts/character_list.gd").new()
		game.add_child(roster)
		var alex:Dictionary=profile(weeks,true).character
		var other:=alex.merged({"id":"other","name":"Morgan"},true)
		roster.setup(game,{"characters":[alex,other],"selectedId":"hello","sharedCents":alex.sharedCents,"cashCents":alex.sharedCents,"newCharacterFeeCents":100000})
		if weeks:
			assert(not roster.can_create and not roster.resume.disabled)
			assert(captions(roster).count("Bankruptcy")==1)
		else:
			assert(roster.can_create and captions(roster).count("$2,834.50")==1)
			roster.choose(1)
			assert(roster.actor_name.text=="Morgan" and captions(roster).count("$2,834.50")==1)
		await image("roster-"+str(weeks))
	game.queue_free()
	await create_timer(.2).timeout
	print("Verified account hardship, bankruptcy, recovery, roster spending and health caps.")
	quit()
