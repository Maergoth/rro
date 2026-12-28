extends SceneTree
## A real glass, physical pad and POS, with only transport stubbed.
signal command_acknowledged(id:String,result:Dictionary)
signal command_rejected(id:String,reason:String)
var current_shift_id:="shift"
var current_floor:={"floor_hud":self}
var game=self
var realtime=self
var events:=[{"key":"bar-well","objectId":"well","jobs":[]}]
var data:={"bar":{"ready":[]}}
var room:={"iso":self}
var bar_art:=preload("res://scripts/bar_well.gd").new()
var serving_trays:=preload("res://scripts/service_props.gd").new()
var placed:={}
var used:=0
var reachable:=true
var sent:=[]
var status:=""

func _initialize() -> void:
	run.call_deferred()

func _in_reach(_place:Dictionary) -> bool:return reachable
func _require_tray(count:int) -> bool:return count<=1
func _tray_spaces_used() -> int:return used
func _close_picker() -> void:pass
func _drink_pickup(_job:Dictionary) -> bool:return true
func show_status(message:String) -> void:status=message
func send_command(action:String,shift:String,payload:Dictionary) -> String:
	assert(shift==current_shift_id)
	sent.append([action,payload])
	return str(sent.size())

func pickup() -> bool:
	var lens:=Camera3D.new()
	root.add_child(lens)
	var stage:=Node3D.new()
	root.add_child(stage)
	var model:=bar_art.place(stage,Vector3.ZERO)
	placed.well=model
	bar_art.stations.well=model.get_meta("rail")
	var glass:={"id":"prepared","slot":1,"wellId":"well","seat":0,"openPour":true,
		"drinkId":"berry","label":"Berry","color":"e1393c","glass":"tall","garnish":""}
	data.bar.ready=[glass]
	var shelf:=preload("res://scripts/drink_pickup.gd").new()
	bar_art.sync(self,data)
	shelf.sync(self)
	assert(events[0].glasses.size()==1 and not events[0].rounds)
	var p:Vector3=bar_art.stations.well[0].global_position
	lens.position=p+Vector3(0,.48,-.68)
	lens.look_at(p+Vector3.UP*.1)
	var aim:=shelf.aimed(events[0],lens)
	assert(aim.preparedId=="prepared" and "Open pour" in aim.title)
	used=1
	shelf.take(self,aim,false)
	used=0
	reachable=false
	shelf.take(self,aim,false)
	reachable=true
	glass.id="replacement"
	shelf.take(self,aim,false)
	assert(sent.is_empty() and status)
	glass.id="prepared"
	shelf.take(self,aim,true)
	shelf.take(self,aim,false)
	assert(sent.size()==1 and sent.back()==["bar.claim",{"slot":1,"wellId":"well","preparedId":"prepared","destination":"carry"}])
	command_rejected.emit("1","Tray full")
	shelf.take(self,aim,false)
	assert(sent.size()==2)
	command_acknowledged.emit("2",{"carrying":"task"})
	events[0].jobs=[{"id":"task","challengeKind":"tray","context":{"barGlass":"replacement"}}]
	data.bar.ready=[glass.merged({"id":"replacement","openPour":false,"seat":1},true)]
	bar_art.sync(self,data)
	shelf.sync(self)
	shelf.take(self,aim,false)
	assert(sent.size()==2 and shelf.aimed(events[0],lens).pickup=="task" and not shelf.claims)
	lens.free()
	stage.free()
	return true

func ring_in() -> bool:
	var plan:=preload("res://scripts/host_floor.gd").new()
	root.add_child(plan)
	plan.tables={"T1":{"party":"p","label":"T1"},"T2":{"party":"q","label":"T2"}}
	plan.groups={"p":["T1"],"q":["T2"]}
	var controls:=preload("res://scripts/pos_orders.gd").new()
	root.add_child(controls)
	var item:={"id":"served","status":"served","seat":2,"partyId":"p","label":"Berry","pendingPriceCents":780}
	var snapshot:={"hostStand":{"tables":[]},"posChecks":[{"partyId":"p","totalCents":1000,"percent":0,"locked":false,"canOrderBar":false}],
		"bar":{"orders":[item,item,item.merged({"id":"other","partyId":"q"},true),
			item.merged({"id":"waiting","status":"waiting"},true),item.merged({"id":"paid","pendingPriceCents":0},true)]}}
	var state:={}
	controls.bind_rounds(self,{"objectId":"pos","point":Vector3.ZERO},state)
	controls.setup(plan,snapshot,"T1")
	var rings=func():return controls.find_children("*","Button",true,false).filter(func(button):return "Ring in" in button.text)
	assert(rings.call().size()==1 and rings.call()[0].text=="Ring in Berry · Seat 2 · $7.80")
	reachable=false
	rings.call()[0].pressed.emit()
	reachable=true
	controls._ring_in("p",2,"paid")
	assert(sent.is_empty())
	rings.call()[0].pressed.emit()
	controls._ring_in("p",2,"served")
	assert(sent.size()==1 and sent[0]==["bar.order",{"objectId":"pos","seat":2,"partyId":"p","servedId":"served"}])
	assert(rings.call()[0].disabled)
	command_rejected.emit("1","Check changed")
	assert(not rings.call()[0].disabled)
	controls.terminal={}
	rings.call()[0].pressed.emit()
	assert(sent[1]==["bar.order",{"seat":2,"partyId":"p","servedId":"served"}])
	command_acknowledged.emit("2",{})
	controls._show_table(["T2"])
	controls._show_table(["T1"])
	controls._ring_in("p",2,"served")
	assert(sent.size()==2 and rings.call()[0].disabled)
	item.pendingPriceCents=0
	controls._show_table(["T1"])
	assert(not rings.call())
	controls.free()
	plan.free()
	return true

func run() -> void:
	create_timer(7.).timeout.connect(quit.bind(1))
	assert(pickup())
	sent.clear()
	assert(ring_in())
	print("PASS open pour pad pickup, replaced glass, tray limits, POS ring-in and retries")
	quit()
