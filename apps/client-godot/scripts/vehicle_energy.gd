extends RefCounted
## The server owns capacity, prices and refills. Integrate actual motion in
## metres locally and send only a monotonic odometer within each fill.
const Bindings=preload("res://scripts/control_bindings.gd")
const PATH:="/v1/character/energy"
const REPORT_INTERVAL:=15000
const REPORT_DISTANCE:=250.
var street
var sku:=""
var kind:="none"
var revision:=0
var meters:=0.
var range_meters:=0
var capacity:=0.
var data:Dictionary={}
var owned:=false
var confirmed:=0
var last_report:=0
var sending:=false
var electric:bool:
	get:return kind=="electric"
var level:float:
	get:return clampf(1.-meters/range_meters,0.,1.) if range_meters else 0.
var percent:int:
	get:return maxi(1,roundi(level*100.)) if level>0. else 0
var remaining:float:
	get:return capacity*level

func _init(view=null,key:="",recipe:="",owner:=false) -> void:
	street=view
	sku=key
	if not sku or recipe=="bike":return
	owned=owner
	# Unowned previews and offline street fixtures use the catalogue defaults.
	kind="electric" if recipe=="comet" else "gas"
	range_meters=18000 if electric else 24000
	capacity=60. if electric else 48.
	last_report=Time.get_ticks_msec()

func low() -> bool:
	return kind!="none" and meters>=range_meters*.85

func empty() -> bool:
	return owned and range_meters>0 and meters>=range_meters

func snapshot() -> Dictionary:
	if not owned:return {}
	return {"sku":sku,"revision":revision,"meters":floori(meters)}

func request_body(action:String,region:String,extra:Dictionary={}) -> Dictionary:
	var body:=extra.duplicate()
	body.merge({"action":action,"regionId":region,"sku":sku},true)
	body.merge(snapshot(),true)
	return body

static func sync_cash(game,state:Dictionary) -> void:
	if not state.has("cashCents"):return
	var cash:=int(state.cashCents)
	game.bootstrap.character.cashCents=cash
	if game.bootstrap.get("inventory") is Dictionary:game.bootstrap.inventory.cashCents=cash
	var phone=game.get("directory_view")
	if is_instance_valid(phone) and phone.get("supplies"):phone.supplies.cash=cash

func apply(state:Dictionary) -> void:
	if not state or state.get("sku","")!=sku:return
	var stamp:=int(state.get("revision",0))
	if stamp<revision:return
	var saved:=int(state.get("meters",0))
	if stamp==revision and saved<confirmed:return
	kind=state.kind
	range_meters=int(state.rangeMeters)
	capacity=float(state.capacity)
	confirmed=clampi(saved,0,range_meters)
	meters=confirmed if stamp>revision else minf(range_meters,maxf(meters,confirmed))
	revision=stamp
	data=state

func observe(value:int) -> void:
	# A passenger sees the driver's gauge without borrowing their account.
	if not owned:meters=range_meters*(1.-clampi(value,0,100)*.01)

func recovery_hint() -> String:
	var status:="Battery empty" if electric else "Out of gas"
	return Bindings.hint(status+"   ·   P   Phone → Tow") if street.has_phone else status+"   ·   Use Tow on a phone"

func alert() -> void:
	if not owned or not low() or not is_instance_valid(street) or not street.driving:return
	var message:="Low battery" if electric else "Low fuel"
	street.hud.tell(recovery_hint() if empty() else message+"   ·   %d%%   ·   "%percent+street.hud.meters(range_meters-meters)+" left")
	street.hud.timer=6.

func consume(distance:float) -> bool:
	if not owned or distance<=0. or empty() or not is_finite(distance):return false
	var prior:=meters
	meters=minf(range_meters,meters+distance)
	var exhausted:=empty()
	if exhausted or (prior<range_meters*.85 and low()) or (prior<range_meters*.95 and meters>=range_meters*.95):alert()
	if sending:return false
	if not exhausted and (meters-confirmed<REPORT_DISTANCE or Time.get_ticks_msec()-last_report<REPORT_INTERVAL):return false
	last_report=Time.get_ticks_msec()
	return true
