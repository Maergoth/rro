extends SceneTree
const Header=preload("res://scripts/shift_bar.gd")
var latest_snapshot:={"shift":{"prepUntil":140000},"serverTime":0}
var current_role_id:="bartender"
var current_floor:Node
var realtime:={"authenticated":false}
var car_xp:={}
var bootstrap:={"character":{"web":[
	{"role":"bartender","key":"bartender/mixing","xp":120,"rank":1,"points":0},
	{"role":"bartender","key":"bartender/stock","xp":120,"rank":1,"points":0},
	{"role":"cook","key":"cook/tempo","xp":90,"rank":0,"points":0}]}}
var elapsed:=""

func duty_clock() -> String:
	return "Bartender    ·    "+elapsed

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var host:=Control.new()
	root.add_child(host)
	var bar:=Header.new()
	host.add_child(bar)
	bar.setup(self,"Cypress Quay")
	for w in [1100,1280,1600]:
		host.size=Vector2(w,780)
		var first:=[]
		for sample in ["11:11:11","00:00:00","09:59:59","10:00:00","08:58:58","23:45:37"]:
			elapsed=sample
			latest_snapshot.serverTime+=11000
			Header.set_time(bar.regional,sample.left(5)+" local   ·   Dinner rush")
			bar.refresh()
			for i in 4:await process_frame
			var bounds:=[bar.growth.position.x,bar.clock.get_rect(),bar.phase.get_rect(),bar.regional.get_rect()]
			if first.is_empty():first=bounds
			assert(first==bounds)
			assert(bar.clock.text==duty_clock() and bar.row.size.x<=w)
		latest_snapshot.serverTime=0
	assert(bar.growth.captions[0].text=="Bartender" and bar.growth.captions[1].text=="Cook")
	bar.growth.apply_receipt(bootstrap.character,{"role":"bartender","xp":200,"rank":2,"points":2})
	bar.growth.apply_receipt(bootstrap.character,{"role":"bartender","xp":175,"rank":1,"points":1})
	for group in bootstrap.character.web.slice(0,2):
		assert(group.xp==200 and group.points==1)
	assert(bootstrap.character.web[2].xp==90)
	host.queue_free()
	await process_frame
	print("Verified header timer spacing, class tracks and late XP receipts.")
	quit()
