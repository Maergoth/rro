extends SceneTree
## Exercise the same credit in the guest book, server POS and manager report.
## Invoke with --headless --path apps/client-godot --script ../../tests/alpha-dining.gd
const Menu=preload("res://scripts/dining_menu.gd")
const Orders=preload("res://scripts/pos_orders.gd")
const Care=preload("res://scripts/guest_care.gd")
const Career=preload("res://scripts/career_view.gd")

func _initialize() -> void:
	run.call_deferred()

func fail(reason:String) -> void:
	push_error(reason)
	quit(1)

func includes(view:Node,text:String) -> bool:
	for node in view.find_children("*","Label",true,false):
		if node.text.contains(text):return true
	return false

func run() -> void:
	var menu:=Menu.new()
	root.add_child(menu)
	menu.set_process(false)
	menu.paper=VBoxContainer.new()
	menu.add_child(menu.paper)
	var berry:={"id":"berry","priceCents":600,"label":"Berry cooler","temperatureLabel":"","modifierLabels":[],"modifiers":[],"temperature":"","side":""}
	menu.visit={"size":1,"total":600,"creditCents":1200,"lines":[berry,berry,berry]}
	menu._receipt()
	if not includes(menu,"House credit") or not includes(menu,"−$12") or not includes(menu,"$6"):
		return fail("Diner lost the credit or total")
	var terminal:=Orders.new()
	root.add_child(terminal)
	terminal.set_process(false)
	terminal._receipt("p",{"totalCents":600,"printedAt":12345,"creditCents":1200,"recoveryCents":1200,"percent":0,
		"discountCents":0,"locked":false},"settle")
	if not includes(terminal,"PRINTED CHECK") or not includes(terminal,"−$12.00") or terminal.discount_choices:
		return fail("Terminal offered a second discount or lost the printed credit")
	var care:=Care.new()
	root.add_child(care)
	care.pane=Control.new()
	care.add_child(care.pane)
	care.current={"id":"p","tableLabel":"T3","tableObjectId":"table","recovery":{"eligible":true,"checkLocked":true,"options":[
		{"id":"dish","label":"House credit","costCents":1200,"offset":3,"affordable":false}]}}
	care.guest("Overdue drinks","")
	if not includes(care,"Check locked") or not care.options.dish.disabled:
		return fail("Manager can act on a settled bill")
	var career:=Career.new()
	root.add_child(career)
	career.data={"lastShiftReport":{"restaurant":"The Bellwether","roleId":"manager","reviews":[],"steps":0,"score":null,
		"recoveries":[{"table":"T3","choice":"dish","costCents":1200,"dimension":"service"}]}}
	career.show_last_shift()
	if not includes(career.sheet,"House credit") or not includes(career.sheet,"T3") or not includes(career.sheet,"$12") or includes(career.sheet,"0%"):
		return fail("Missing guest care record or invented task grade")
	print("Diner, POS, locked offer and manager report verified")
	quit()
