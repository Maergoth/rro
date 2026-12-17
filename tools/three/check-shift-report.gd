extends SceneTree
## Isolated Godot recap checks. No live account or shift is modified.
const Career=preload("res://scripts/career_view.gd")
var screen:=Career.new()
var record:={"role":"server","restaurant":"The Bellwether","restaurantId":"venue","finished":true,
	"shiftId":"shift","cash":506250,"xp":1200,"tasks":12,"average":92,"closing":false,"cleanup":{},
	"pay":{"workedMs":5400000,"wagesCents":2250,"tipCents":8925,"balanceCents":519130,
		"rates":[{"roleId":"server","workedMs":5400000,"hourlyCents":1500}]},
	"progress":{"quality":92,"basis":"tips","tables":4,"tipCents":8925,"hours":1}}

func _initialize() -> void:
	run.call_deferred()

func fail(message: String) -> void:
	push_error(message)
	quit(1)

func includes(words: String) -> bool:
	for n in screen.sheet.find_children("*","Label",true,false):
		if n.text.contains(words):return true
	return false

func screenshot(name: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var dir:=ProjectSettings.globalize_path("res://").path_join("../../run/models").simplify_path()
	if root.get_texture().get_image().save_png(dir.path_join("career-report-"+name+".png"))!=OK:fail("Screenshot failed")

func run() -> void:
	root.content_scale_size=Vector2i(1600,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	var sky:=preload("res://scripts/career_sky.gd").new()
	root.add_child(sky)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stock: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://../../packages/game-data/core/role-equipment.json"))
	var pen: Dictionary=stock.items.filter(func(i):return i.id=="server-click-pen")[0]
	pen.roleStats={"server":{"dexterity":2}}
	pen.lootOnly=false
	var offer: Dictionary=record.progress.merged({"shiftId":"shift","roleId":"server","kind":"discount","id":"pen","item":pen,
		"hour":0,"score":89,"blueChance":96,"purpleChance":4,"orangeChance":0,"ownedQuantity":0,"discountPercent":35,
		"priceCents":585,"listPriceCents":900,"monthlyCents":20})
	var hourly: Dictionary=offer.duplicate(true)
	hourly.kind="hourly"
	hourly.hour=1
	hourly.id="hourly"
	hourly.item.rarity="blue"
	screen.data={"character":{"cashCents":519130,"xp":1460},"lootOffers":[offer,hourly],"content":{"roleEquipment":stock}}
	screen.data.lastShiftReport={"restaurant":record.restaurant,"roleId":"server","shiftId":"shift","score":85,"steps":20,"reviews":[
		{"table":"T4","rating":2.8,"summary":"A slow visit.","detail":"We had to repeat our order."},
		{"table":"T5","rating":4.6,"summary":"We loved the food.","detail":""}]}
	screen.show_recap(record)
	if not includes("85%") or includes("92%") or not includes("Your task quality") or not includes("20 scored steps"):return fail("Missing personal quality or sample size")
	if not includes("Guest reviews") or not includes("T4") or not includes("repeat our order") or not includes("4.6 / 5"):return fail("Missing guest evidence")
	if not includes("Paid at clock-out") or not includes("+$111.75") or not includes("$15/hr") or not includes("$5,191.30"):return fail("Incomplete settled receipt")
	if not includes("+$128.80") or not includes("+260") or not includes("1:30:00") or not includes("$22.50") or not includes("$89.25"):return fail("Wrong wages, tips, wallet or XP")
	if is_instance_valid(screen.loot_card) or not screen.controls.rewards.text.contains("2 offers"):return fail("Unexpected auto-open or incorrect offer count")
	await screenshot("server")
	screen.controls.rewards.pressed.emit()
	if not is_instance_valid(screen.loot_card) or not screen.loot_card.photo.texture:return fail("No loot reveal")
	screen.loot_card.next.pressed.emit()
	if screen.loot_card.offer.hour!=1:return fail("No hourly carousel")
	screen.loot_card.later.pressed.emit()
	if is_instance_valid(screen.sheet) or screen.data.lootOffers.size()!=2 or screen.data.character.cashCents!=519130:return fail("Closing spent an offer")
	await process_frame
	screen.show_last_shift()
	if not includes("85%") or not includes("T5") or includes("Paid at clock-out"):return fail("Last shift must open without a new pay receipt")
	screen.dismiss()
	screen.data.lastShiftReport=null
	await process_frame
	screen.data.character.cashCents+=560
	record.pay={"workedMs":1200000,"wagesCents":861,"tipCents":0,"balanceCents":519130,"rates":[
		{"roleId":"server","workedMs":600000,"hourlyCents":1555},
		{"roleId":"cook","workedMs":600000,"hourlyCents":3611}]}
	screen.show_recap(record)
	if not includes("Multiple rates") or not includes("$15.55/hr") or not includes("$36.11/hr") or not includes("0:10:00"):return fail("Missing duty split")
	if not includes("+$8.61") or not includes("$5,191.30") or includes("$5,196.90") or includes("$89.25"):return fail("An unsettled tip leaked into clock-out pay")
	screen.controls.done.pressed.emit()
	await process_frame
	record.pay.rates.pop_front()
	screen.show_recap(record)
	if not includes("Rate unavailable") or includes("$15.55/hr"):return fail("A legacy rate was invented")
	screen.controls.done.pressed.emit()
	await process_frame
	record.role="host-busser"
	record.pay={"workedMs":1800000,"wagesCents":1500,"tipCents":0}
	record.closing=true
	record.cleanup={"overtimeCents":1299}
	record.progress={"quality":92,"basis":"quality","tables":0}
	screen.data.ownedRestaurants=[{"id":"venue","treasuryCents":1203211}]
	screen.show_recap(record)
	if not includes("92%") or not includes("Host / Busser") or not includes("$12.99") or not includes("$12,032.11"):return fail("Missing job or restaurant data")
	await screenshot("owner")
	screen.controls.done.pressed.emit()
	await process_frame
	record.role="guest"
	screen.data.lastShiftReport={"shiftId":"shift","score":85,"steps":20,"reviews":[]}
	screen.data.character.cashCents=519130
	record.review={"rating":4.3}
	record.xp=1460
	record.cash=521870
	screen.show_recap(record)
	if not includes("−$27.40") or not includes("4.3 / 5") or includes("Tasks") or includes("XP") or includes("treasury"):return fail("Guest got staff results")
	if includes("Tips paid") or includes("Paid at clock-out") or includes("Your task quality"):return fail("Guest got employee earnings or scores")
	if is_instance_valid(screen.controls.get("rewards")):return fail("Guest received shift offers")
	screen.controls.done.pressed.emit()
	await process_frame
	record.role="cook"
	record.shiftId="other-shift"
	record.pay={}
	record.finished=false
	record.progress={}
	record.tasks=0
	record.average=null
	record.closing=false
	screen.data.ownedRestaurants=[]
	screen.show_recap(record)
	if not includes("Clocked out") or includes("Average") or is_instance_valid(screen.controls.get("rewards")):return fail("Empty shift leaked a score or old offer")
	print("PASS shift reports: tips, earnings, XP, optional loot with real item, treasury, overtime, guest and empty shift")
	quit()
