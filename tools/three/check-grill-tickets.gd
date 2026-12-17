extends SceneTree

const Queue=preload("res://scripts/grill_queue.gd")
class Board:
	var table_names:={"large":"T4+T7+T5","small":"T3"}
	func order_label(c:Dictionary)->String:return c.mealLabel

var chosen:=""
func _initialize() -> void:
	run.call_deferred()

func ticket(key:String,party:String,meal:String,side:String)->Dictionary:
	return {"id":key,"partyId":party,"phaseIndex":0,"challengeKind":"sear","claimedByCharacterId":"",
		"context":{"mealLabel":meal,"orderSide":side,"quantity":2}}

func run()->void:
	var view:=Queue.new()
	root.add_child(view)
	view.selected.connect(func(t):chosen=t.id)
	var main:=ticket("a","large","Burger","Fries")
	var second:=ticket("b","large","Tuna","Side salad")
	var other:=ticket("c","small","Soup","")
	var snap:={"tasks":[main,second,other],"kitchen":{"available":2,"burners":[]}}
	var game:={"latest_snapshot":snap,"bootstrap":{"character":{"id":"cook"}},"current_task_panel":Board.new()}
	view.refresh(game,"",false)
	assert(view.slips.size()==1 and view.heading.text.ends_with("2"))
	assert(not view.buttons.a.visible and not view.buttons.b.visible and view.buttons.c.visible)
	var slip:Button=view.slips["party/large"]
	assert(slip.get_node("Table").text.begins_with("T4+T7+T5"))
	slip.pressed.emit()
	assert(chosen=="a")
	main.context.panActive=true
	main.claimedByCharacterId="cook"
	view.refresh(game,"a",false)
	assert(view.buttons.a.visible and view.buttons.b.visible)
	assert(view.buttons.b.get_node("Table").text=="Side salad")
	slip.pressed.emit()
	assert(chosen=="b")
	view.refresh(game,"b",true)
	assert(view.slips["party/large"].disabled)
	snap.tasks.erase(main)
	view.refresh(game,"b",false)
	assert(not view.slips and view.buttons.b.visible and not view.buttons.has("a"))
	snap.tasks.erase(second)
	view.refresh(game,"",false)
	assert(view.tickets.size()==1 and view.buttons.c.visible)
	print("Grill tickets grouped by party, joined tables and pending pans OK")
	quit()
